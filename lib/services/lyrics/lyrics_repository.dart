import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_source_registry.dart';
import 'package:bragimint/services/lyrics/lyrics_matcher.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/retry_policy.dart';

/// 多源歌词聚合仓储：并发搜索、容错隔离、相似度排序与择优拉取。
class LyricsRepository {
  LyricsRepository({
    List<LyricsSource>? sources,
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
    RetryPolicy retryPolicy = const RetryPolicy(),
  }) : _timeout = timeout,
       _retryPolicy = retryPolicy,
       _ownedClient = sources == null && client == null ? http.Client() : null {
    final sharedClient = client ?? _ownedClient;
    final resolvedSources =
        sources ??
        LyricSourceRegistry.createAll(client: sharedClient, timeout: timeout);
    _sourcesById = {for (final source in resolvedSources) source.id: source};
  }

  final Duration _timeout;
  final RetryPolicy _retryPolicy;
  final http.Client? _ownedClient;
  bool _closed = false;
  late final Map<LyricSourceId, LyricsSource> _sourcesById;
  final Map<LyricSourceId, LyricSourceDiagnostic> _lastDiagnostics = {};

  List<LyricSourceId> get registeredSourceIds =>
      List<LyricSourceId>.unmodifiable(_sourcesById.keys);

  Map<LyricSourceId, LyricSourceDiagnostic> get lastDiagnostics =>
      Map.unmodifiable(_lastDiagnostics);

  /// 并发搜索所有启用的在线歌词源并按匹配档位、逐字偏好、来源优先级与匹配度排序。
  /// 单个源发生网络异常或超时会被局部吞掉，不影响其他源正常返回。
  Future<List<LyricMatchResult>> searchAll(
    LyricSearchQuery query, {
    List<LyricSourceId>? enabledSources,
    bool preferVerbatim = true,
    double minScore = AppConstants.lyricMinAutoMatchScore,
    double highConfidenceScore = AppConstants.lyricHighConfidenceMatchScore,
    int limitPerSource = AppConstants.lyricSearchLimit,
  }) async {
    final priority = enabledSources ?? AppConstants.defaultLyricSourceOrder;
    final activeSources = <LyricsSource>[
      for (final id in priority) ?_sourcesById[id],
    ];
    if (activeSources.isEmpty || query.keyword.isEmpty) return const [];

    final batches = await Future.wait(
      activeSources.map(
        (source) =>
            _searchWithDiagnostics(source, query, limit: limitPerSource),
      ),
    );

    final allCandidates = <LyricCandidate>[
      for (final batch in batches) ...batch,
    ];
    return LyricsMatcher.rankCandidates(
      query,
      allCandidates,
      sourcePriority: priority,
      preferVerbatim: preferVerbatim,
      minScore: minScore,
      highConfidenceScore: highConfidenceScore,
    );
  }

  Future<List<LyricCandidate>> _searchWithDiagnostics(
    LyricsSource source,
    LyricSearchQuery query, {
    required int limit,
    bool allowRetry = true,
  }) async {
    final stopwatch = Stopwatch()..start();
    LyricSourceDiagnostic diagnostic;
    try {
      final result = allowRetry
          ? await _retryPolicy.run(
              () => source.searchWithDiagnostics(query, limit: limit),
              totalTimeout: _timeout,
              isCancelled: () => _closed,
              shouldRetryResult: (res) =>
                  res.candidates.isEmpty && _isRetryableIssue(res.issue),
              retryAfterHeaderOfResult: (res) => res.issue?.retryAfterHeader,
            )
          : await source.searchWithDiagnostics(query, limit: limit);
      final results = result.candidates;
      final issue = result.issue;
      if (results.isNotEmpty) {
        diagnostic = LyricSourceDiagnostic(
          sourceId: source.id,
          state: LyricSourceHealthState.ok,
          statusCode: null,
          latencyMs: stopwatch.elapsedMilliseconds,
          candidateCount: results.length,
          errorMessage: null,
          checkedAt: DateTime.now(),
        );
      } else {
        diagnostic = LyricSourceDiagnostic(
          sourceId: source.id,
          state: issue?.state ?? LyricSourceHealthState.empty,
          statusCode: issue?.statusCode,
          latencyMs: stopwatch.elapsedMilliseconds,
          candidateCount: 0,
          errorMessage: issue?.message,
          checkedAt: DateTime.now(),
        );
      }
      stopwatch.stop();
      _lastDiagnostics[source.id] = diagnostic;
      return results;
    } on LyricSourceHttpException catch (error) {
      diagnostic = LyricSourceDiagnostic(
        sourceId: source.id,
        state: LyricSourceHealthState.httpError,
        statusCode: error.statusCode,
        latencyMs: stopwatch.elapsedMilliseconds,
        candidateCount: 0,
        errorMessage: error.message,
        checkedAt: DateTime.now(),
      );
    } on TimeoutException catch (error) {
      diagnostic = LyricSourceDiagnostic(
        sourceId: source.id,
        state: LyricSourceHealthState.timeout,
        statusCode: null,
        latencyMs: stopwatch.elapsedMilliseconds,
        candidateCount: 0,
        errorMessage: error.toString(),
        checkedAt: DateTime.now(),
      );
    } on SocketException catch (error) {
      diagnostic = LyricSourceDiagnostic(
        sourceId: source.id,
        state: LyricSourceHealthState.networkError,
        statusCode: null,
        latencyMs: stopwatch.elapsedMilliseconds,
        candidateCount: 0,
        errorMessage: error.toString(),
        checkedAt: DateTime.now(),
      );
    } on HandshakeException catch (error) {
      diagnostic = LyricSourceDiagnostic(
        sourceId: source.id,
        state: LyricSourceHealthState.networkError,
        statusCode: null,
        latencyMs: stopwatch.elapsedMilliseconds,
        candidateCount: 0,
        errorMessage: error.toString(),
        checkedAt: DateTime.now(),
      );
    } on HttpException catch (error) {
      diagnostic = LyricSourceDiagnostic(
        sourceId: source.id,
        state: LyricSourceHealthState.networkError,
        statusCode: null,
        latencyMs: stopwatch.elapsedMilliseconds,
        candidateCount: 0,
        errorMessage: error.toString(),
        checkedAt: DateTime.now(),
      );
    } on http.ClientException catch (error) {
      diagnostic = LyricSourceDiagnostic(
        sourceId: source.id,
        state: LyricSourceHealthState.networkError,
        statusCode: null,
        latencyMs: stopwatch.elapsedMilliseconds,
        candidateCount: 0,
        errorMessage: error.toString(),
        checkedAt: DateTime.now(),
      );
    } on FormatException catch (error) {
      diagnostic = LyricSourceDiagnostic(
        sourceId: source.id,
        state: LyricSourceHealthState.parseError,
        statusCode: null,
        latencyMs: stopwatch.elapsedMilliseconds,
        candidateCount: 0,
        errorMessage: error.toString(),
        checkedAt: DateTime.now(),
      );
    } on Object catch (error) {
      diagnostic = LyricSourceDiagnostic(
        sourceId: source.id,
        state: LyricSourceHealthState.unknown,
        statusCode: null,
        latencyMs: stopwatch.elapsedMilliseconds,
        candidateCount: 0,
        errorMessage: error.toString(),
        checkedAt: DateTime.now(),
      );
    }
    stopwatch.stop();
    _lastDiagnostics[source.id] = diagnostic;
    return const [];
  }

  /// Concurrently probes registered sources and updates the latest diagnostics.
  Future<Map<LyricSourceId, LyricSourceDiagnostic>> checkSourcesHealth({
    List<LyricSourceId>? sourceIds,
  }) async {
    final requested = sourceIds ?? registeredSourceIds;
    final sources = <LyricsSource>[
      for (final id in requested) ?_sourcesById[id],
    ];
    await Future.wait(
      sources.map((source) async {
        final query = LyricSourceRegistry.descriptorOf(
          source.id,
        ).healthCheckQuery;
        await _searchWithDiagnostics(
          source,
          query,
          limit: 1,
          allowRetry: false,
        );
      }),
    );
    return Map.unmodifiable({
      for (final id in requested) id: ?_lastDiagnostics[id],
    });
  }

  /// 按候选所属源拉取并解析完整歌词文档。
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    if (_closed) return null;
    final source = _sourcesById[candidate.sourceId];
    if (source == null) return null;
    return _retryPolicy.run(
      () => source.fetchLyrics(candidate),
      totalTimeout: _timeout,
      isCancelled: () => _closed,
    );
  }

  bool _isRetryableIssue(LyricSourceIssue? issue) {
    if (issue == null || !issue.retryable) return false;
    if (issue.statusCode != null) {
      return _retryPolicy.isRetryableStatusCode(issue.statusCode!);
    }
    return issue.state == LyricSourceHealthState.networkError;
  }

  /// 自动并发搜索并拉取最佳匹配歌词。
  /// 先在「精准匹配档」（`>= highConfidenceScore`）内严格遵循逐字偏好与来源顺序完成择优；
  /// 无有效歌词时回退至「模糊候选档」，以匹配度优先，避免低分翻唱或弱匹配覆盖更接近的歌词。
  Future<LyricMatchResult?> fetchBestMatch(
    LyricSearchQuery query, {
    List<LyricSourceId>? enabledSources,
    bool preferVerbatim = true,
    double minScore = AppConstants.lyricMinAutoMatchScore,
    double highConfidenceScore = AppConstants.lyricHighConfidenceMatchScore,
    int maxFetchAttempts = AppConstants.lyricMaxAutoFetchAttempts,
  }) async {
    final priority = enabledSources ?? AppConstants.defaultLyricSourceOrder;
    final ranked = await searchAll(
      query,
      enabledSources: priority,
      preferVerbatim: preferVerbatim,
      minScore: minScore,
      highConfidenceScore: highConfidenceScore,
    );
    final eligible = ranked
        .where((result) => result.score >= minScore)
        .toList();
    if (eligible.isEmpty || maxFetchAttempts <= 0) return null;

    final highTier = eligible
        .where((result) => result.score >= highConfidenceScore)
        .toList();
    final fuzzyTier = eligible
        .where((result) => result.score < highConfidenceScore)
        .toList();

    var remainingAttempts = maxFetchAttempts;
    for (final tier in [
      (items: highTier, strictPriority: true),
      (items: fuzzyTier, strictPriority: false),
    ]) {
      if (tier.items.isEmpty || remainingAttempts <= 0) continue;
      final outcome = await _fetchFromTier(
        tier.items,
        priority: priority,
        preferVerbatim: preferVerbatim,
        strictPriority: tier.strictPriority,
        maxAttempts: remainingAttempts,
      );
      remainingAttempts -= outcome.attemptsUsed;
      if (outcome.match != null) return outcome.match;
    }

    return null;
  }

  Future<({LyricMatchResult? match, int attemptsUsed})> _fetchFromTier(
    List<LyricMatchResult> tierItems, {
    required List<LyricSourceId> priority,
    required bool preferVerbatim,
    required bool strictPriority,
    required int maxAttempts,
  }) async {
    int priorityIndex(LyricSourceId source) {
      final index = priority.indexOf(source);
      return index < 0 ? priority.length : index;
    }

    bool outranksFallback(
      LyricMatchResult candidate,
      LyricMatchResult current,
    ) {
      final candSync = candidate.document!.syncType.index;
      final currSync = current.document!.syncType.index;
      if (strictPriority) {
        if (candSync != currSync) return candSync > currSync;
        return priorityIndex(candidate.candidate.sourceId) <
            priorityIndex(current.candidate.sourceId);
      }
      final candSynced = candSync >= LyricSyncType.line.index;
      final currSynced = currSync >= LyricSyncType.line.index;
      if (candSynced != currSynced) return candSynced;
      // In the fuzzy tier, prefer substantially closer metadata matches over
      // weak verbatim results; break near-ties (<= 0.05) by sync quality.
      final scoreDiff = candidate.score - current.score;
      if (scoreDiff.abs() > 0.05) return scoreDiff > 0;
      if (candSync != currSync) return candSync > currSync;
      if (scoreDiff != 0) return scoreDiff > 0;
      return priorityIndex(candidate.candidate.sourceId) <
          priorityIndex(current.candidate.sourceId);
    }

    if (!strictPriority) {
      LyricMatchResult? fallback;
      final perSourceAttempts = <LyricSourceId, int>{};
      var attempts = 0;

      for (final item in tierItems) {
        if (attempts >= maxAttempts) break;
        if (fallback != null &&
            fallback.document!.syncType.index >= LyricSyncType.line.index &&
            fallback.score - item.score > 0.05) {
          // Subsequent items are sorted by descending score and are too far
          // below our best synced fuzzy match to justify overriding it.
          break;
        }
        final used = perSourceAttempts[item.candidate.sourceId] ?? 0;
        if (used >= AppConstants.lyricMaxAutoFetchPerSource) continue;
        attempts++;
        perSourceAttempts[item.candidate.sourceId] = used + 1;

        LyricDocument? doc;
        try {
          doc = await fetchLyrics(item.candidate);
        } on Object {
          continue;
        }
        if (doc == null || doc.isEmpty) continue;

        final populated = item.copyWith(document: doc);
        final isIdeal = preferVerbatim
            ? doc.syncType == LyricSyncType.verbatim
            : doc.syncType.index >= LyricSyncType.line.index;
        if (isIdeal &&
            (fallback == null || outranksFallback(populated, fallback))) {
          return (match: populated, attemptsUsed: attempts);
        }
        if (fallback == null || outranksFallback(populated, fallback)) {
          fallback = populated;
        }
      }
      return (match: fallback, attemptsUsed: attempts);
    }

    final buckets = <List<LyricMatchResult>>[];
    final bucketByKey = <(bool, LyricSourceId), List<LyricMatchResult>>{};
    for (final item in tierItems) {
      final key = (
        preferVerbatim ? item.candidate.hasVerbatimHint : false,
        item.candidate.sourceId,
      );
      final bucket = bucketByKey.putIfAbsent(key, () {
        final created = <LyricMatchResult>[];
        buckets.add(created);
        return created;
      });
      bucket.add(item);
    }

    LyricMatchResult? fallback;
    final perSourceAttempts = <LyricSourceId, int>{};
    var attempts = 0;

    for (final bucket in buckets) {
      if (attempts >= maxAttempts) break;
      final bucketSource = bucket.first.candidate.sourceId;
      final bucketHasVerbatimHint = bucket.first.candidate.hasVerbatimHint;

      if (fallback != null &&
          fallback.document!.syncType.index >= LyricSyncType.line.index &&
          preferVerbatim &&
          !bucketHasVerbatimHint &&
          priorityIndex(bucketSource) >=
              priorityIndex(fallback.candidate.sourceId)) {
        continue;
      }

      for (final item in bucket) {
        final used = perSourceAttempts[bucketSource] ?? 0;
        if (attempts >= maxAttempts ||
            used >= AppConstants.lyricMaxAutoFetchPerSource) {
          break;
        }
        attempts++;
        perSourceAttempts[bucketSource] = used + 1;

        LyricDocument? doc;
        try {
          doc = await fetchLyrics(item.candidate);
        } on Object {
          continue;
        }
        if (doc == null || doc.isEmpty) continue;

        final populated = item.copyWith(document: doc);
        final isIdeal = preferVerbatim
            ? doc.syncType == LyricSyncType.verbatim
            : doc.syncType.index >= LyricSyncType.line.index;
        if (isIdeal) {
          return (match: populated, attemptsUsed: attempts);
        }

        if (fallback == null || outranksFallback(populated, fallback)) {
          fallback = populated;
        }
        if (doc.syncType.index >= LyricSyncType.line.index &&
            (!preferVerbatim || !bucketHasVerbatimHint)) {
          break;
        }
      }
    }

    return (match: fallback, attemptsUsed: attempts);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    for (final source in _sourcesById.values) {
      source.close();
    }
    _ownedClient?.close();
  }
}
