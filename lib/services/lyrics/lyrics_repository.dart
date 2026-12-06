import 'package:http/http.dart' as http;
import 'package:remusic/constants.dart';
import 'package:remusic/models/lyric_document.dart';
import 'package:remusic/services/lyrics/amll_ttml_db_source.dart';
import 'package:remusic/services/lyrics/kugou_lyrics_source.dart';
import 'package:remusic/services/lyrics/lrclib_lyrics_source.dart';
import 'package:remusic/services/lyrics/lyrics_matcher.dart';
import 'package:remusic/services/lyrics/lyrics_source.dart';
import 'package:remusic/services/lyrics/netease_lyrics_source.dart';
import 'package:remusic/services/lyrics/qq_music_lyrics_source.dart';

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

  static const double _verbatimUpgradeScoreDelta = 0.05;

  final http.Client? _ownedClient;
  late final Map<LyricSourceId, LyricsSource> _sourcesById;

  List<LyricSourceId> get registeredSourceIds =>
      List<LyricSourceId>.unmodifiable(_sourcesById.keys);

  /// 并发搜索所有启用的在线歌词源并按加权匹配度排序。
  /// 单个源发生网络异常或超时会被局部吞掉，不影响其他源正常返回。
  Future<List<LyricMatchResult>> searchAll(
    LyricSearchQuery query, {
    List<LyricSourceId>? enabledSources,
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
    );
  }

  /// 按候选所属源拉取并解析完整歌词文档。
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final source = _sourcesById[candidate.sourceId];
    if (source == null) return null;
    return source.fetchLyrics(candidate);
  }

  /// 自动并发搜索并拉取最佳匹配歌词。
  /// 当 [preferVerbatim] 为 true 且首个命中仅含行级歌词时，会在分差相近的候选中优先尝试逐字源。
  Future<LyricMatchResult?> fetchBestMatch(
    LyricSearchQuery query, {
    List<LyricSourceId>? enabledSources,
    bool preferVerbatim = true,
    double minScore = AppConstants.lyricMinAutoMatchScore,
    int maxFetchAttempts = 3,
  }) async {
    final ranked = await searchAll(query, enabledSources: enabledSources);
    final eligible = ranked
        .where((result) => result.score >= minScore)
        .toList();
    if (eligible.isEmpty || maxFetchAttempts <= 0) return null;

    LyricMatchResult? fallback;
    var attempts = 0;

    for (final item in eligible) {
      if (attempts >= maxFetchAttempts) break;
      if (fallback != null) {
        final closeEnough =
            (fallback.score - item.score).abs() <= _verbatimUpgradeScoreDelta;
        if (!closeEnough || !item.candidate.hasVerbatimHint) continue;
      }

      attempts++;
      LyricDocument? doc;
      try {
        doc = await fetchLyrics(item.candidate);
      } on Object {
        continue;
      }
      if (doc == null || doc.isEmpty) continue;

      final populated = item.copyWith(document: doc);
      if (!preferVerbatim || doc.syncType == LyricSyncType.verbatim) {
        return populated;
      }
      fallback ??= populated;
    }

    return fallback;
  }

  void close() {
    for (final source in _sourcesById.values) {
      source.close();
    }
    _ownedClient?.close();
  }
}
