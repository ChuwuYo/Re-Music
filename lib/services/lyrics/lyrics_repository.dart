import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/amll_ttml_db_source.dart';
import 'package:bragimint/services/lyrics/kugou_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lrclib_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lyrics_matcher.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/netease_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qq_music_lyrics_source.dart';

/// 多源歌词聚合仓储：并发搜索、容错隔离、相似度排序与择优拉取。
class LyricsRepository {
  LyricsRepository({
    List<LyricsSource>? sources,
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) : _ownedClient = sources == null && client == null ? http.Client() : null {
    final sharedClient = client ?? _ownedClient;
    final resolvedSources =
        sources ??
        <LyricsSource>[
          NeteaseLyricsSource(client: sharedClient, timeout: timeout),
          QqMusicLyricsSource(client: sharedClient, timeout: timeout),
          KugouLyricsSource(client: sharedClient, timeout: timeout),
          AmllTtmlDbSource(client: sharedClient, timeout: timeout),
          LrclibLyricsSource(client: sharedClient, timeout: timeout),
        ];
    _sourcesById = {for (final source in resolvedSources) source.id: source};
  }

  final http.Client? _ownedClient;
  late final Map<LyricSourceId, LyricsSource> _sourcesById;

  List<LyricSourceId> get registeredSourceIds =>
      List<LyricSourceId>.unmodifiable(_sourcesById.keys);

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
      activeSources.map((source) async {
        try {
          return await source.search(query, limit: limitPerSource);
        } on Object {
          return const <LyricCandidate>[];
        }
      }),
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

  /// 按候选所属源拉取并解析完整歌词文档。
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final source = _sourcesById[candidate.sourceId];
    if (source == null) return null;
    return source.fetchLyrics(candidate);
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

      var sourceAttempts = 0;
      for (final item in bucket) {
        if (attempts >= maxAttempts ||
            sourceAttempts >= AppConstants.lyricMaxAutoFetchPerSource) {
          break;
        }
        attempts++;
        sourceAttempts++;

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
    for (final source in _sourcesById.values) {
      source.close();
    }
    _ownedClient?.close();
  }
}
