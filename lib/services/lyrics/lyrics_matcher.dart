import 'dart:math' as math;

import 'package:bragimint/constants.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// Pre-normalized query fields so repeated scoring against many candidates
/// avoids re-running Unicode normalization and version-marker regexes.
class PreparedLyricQuery {
  PreparedLyricQuery._({
    required this.normalizedTitle,
    required this.titleTokens,
    required this.titleVersionMarkers,
    required this.normalizedArtists,
    required this.joinedArtists,
    required this.normalizedAlbum,
    required this.durationMs,
  });

  factory PreparedLyricQuery.from(LyricSearchQuery query) {
    final normalizedTitle = LyricsMatcher.normalizeText(query.title);
    final normalizedArtists = query.artists
        .map(LyricsMatcher.normalizeText)
        .where((artist) => artist.isNotEmpty)
        .toSet();
    return PreparedLyricQuery._(
      normalizedTitle: normalizedTitle,
      titleTokens: normalizedTitle.isEmpty
          ? const <String>[]
          : normalizedTitle.split(' '),
      titleVersionMarkers: LyricsMatcher._extractVersionMarkers(query.title),
      normalizedArtists: normalizedArtists,
      joinedArtists: LyricsMatcher.normalizeText(query.artists.join(' ')),
      normalizedAlbum: LyricsMatcher.normalizeText(query.album),
      durationMs: query.durationMs,
    );
  }

  final String normalizedTitle;
  final List<String> titleTokens;
  final Set<String> titleVersionMarkers;
  final Set<String> normalizedArtists;
  final String joinedArtists;
  final String normalizedAlbum;
  final int? durationMs;
}

/// Pre-normalized candidate fields for reuse across searches (e.g. AMLL index).
/// Artist and album normalization can be deferred until title scoring passes
/// a caller's threshold, avoiding wasted work on non-matching index entries.
class PreparedLyricCandidate {
  PreparedLyricCandidate({
    required this.candidate,
    required this.normalizedTitle,
    required this.titleTokens,
    required this.titleVersionMarkers,
  });

  factory PreparedLyricCandidate.from(LyricCandidate candidate) {
    final normalizedTitle = LyricsMatcher.normalizeText(candidate.title);
    return PreparedLyricCandidate(
      candidate: candidate,
      normalizedTitle: normalizedTitle,
      titleTokens: normalizedTitle.isEmpty
          ? const <String>[]
          : normalizedTitle.split(' '),
      titleVersionMarkers: LyricsMatcher._extractVersionMarkers(
        candidate.title,
      ),
    );
  }

  final LyricCandidate candidate;
  final String normalizedTitle;
  final List<String> titleTokens;
  final Set<String> titleVersionMarkers;

  Set<String>? _normalizedArtists;
  String? _joinedArtists;
  String? _normalizedAlbum;

  Set<String> get normalizedArtists => _normalizedArtists ??= candidate.artists
      .map(LyricsMatcher.normalizeText)
      .where((artist) => artist.isNotEmpty)
      .toSet();

  String get joinedArtists => _joinedArtists ??= LyricsMatcher.normalizeText(
    candidate.artists.join(' '),
  );

  String get normalizedAlbum =>
      _normalizedAlbum ??= LyricsMatcher.normalizeText(candidate.album);

  int? get durationMs => candidate.durationMs;
}

/// Stateless weighted metadata matching for lyric candidates.
class LyricsMatcher {
  LyricsMatcher._();

  static const double _titleWeight = 0.45;
  static const double _artistWeight = 0.35;
  static const double _durationWeight = 0.15;
  static const double _albumWeight = 0.05;

  static final RegExp _versionMarker = RegExp(
    r'\blive\b|\bremix\b|\bdj\b|\binstrumental\b|伴奏|纯音乐|翻唱|\bcover\b|'
    r'\bacoustic\b|演唱会|现场',
    caseSensitive: false,
  );
  static final RegExp _unicodeAlphaNum = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// Folds case and full-width ASCII, removes punctuation/symbols, and
  /// collapses whitespace while preserving letters (including CJK), and
  /// digits from every Unicode script.
  static String normalizeText(String input) {
    if (input.isEmpty) return '';
    final lowered = input.toLowerCase();
    final out = StringBuffer();
    var pendingSpace = false;
    for (final rawRune in lowered.runes) {
      final rune = rawRune >= 0xFF01 && rawRune <= 0xFF5E
          ? rawRune - 0xFEE0
          : rawRune;
      if (_isAlphaNumRune(rune)) {
        if (pendingSpace && out.isNotEmpty) {
          out.writeCharCode(0x20);
        }
        pendingSpace = false;
        out.writeCharCode(rune);
      } else if (out.isNotEmpty) {
        pendingSpace = true;
      }
    }
    return out.toString();
  }

  static bool _isAlphaNumRune(int rune) {
    if (rune < 0x80) {
      return (rune >= 0x61 && rune <= 0x7A) || (rune >= 0x30 && rune <= 0x39);
    }
    // Common CJK Unified Ideographs, Hiragana, Katakana, Hangul syllables.
    if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3041 && rune <= 0x3096) ||
        (rune >= 0x30A1 && rune <= 0x30FA) ||
        (rune >= 0xAC00 && rune <= 0xD7A3)) {
      return true;
    }
    return _unicodeAlphaNum.hasMatch(String.fromCharCode(rune));
  }

  /// Returns a score in [0, 1]. Missing album/duration metadata is excluded
  /// from the denominator so known fields can receive the full score.
  /// Candidate-missing artists remain penalized when the query provides artists
  /// so artistless title-only candidates cannot falsely reach high-confidence auto-match.
  static double score(LyricSearchQuery query, LyricCandidate candidate) {
    return scorePrepared(
      PreparedLyricQuery.from(query),
      PreparedLyricCandidate.from(candidate),
    );
  }

  /// Scores pre-normalized query/candidate fields matching [score] for all
  /// candidates meeting [minScore]; returns `0.0` early when title scoring
  /// guarantees the final score cannot reach [minScore].
  static double scorePrepared(
    PreparedLyricQuery query,
    PreparedLyricCandidate candidate, {
    double minScore = 0.0,
  }) {
    final titleFloor = minScore > 0.0
        ? math.min(minScore, AppConstants.lyricMinTitleMatchScore)
        : 0.0;
    final titleScore = _scorePreparedTitle(
      query,
      candidate,
      minTitleScore: titleFloor,
    );
    if (titleScore <= 0.0) return 0.0;
    if (minScore > 0.0 &&
        titleScore < AppConstants.lyricMinTitleMatchScore &&
        titleScore < minScore) {
      return 0.0;
    }

    final hasArtists = query.normalizedArtists.isNotEmpty;
    final hasDuration =
        (query.durationMs ?? 0) > 0 && (candidate.durationMs ?? 0) > 0;
    final hasAlbum =
        query.normalizedAlbum.isNotEmpty &&
        candidate.normalizedAlbum.isNotEmpty;
    final presentWeight =
        _titleWeight +
        (hasArtists ? _artistWeight : 0) +
        (hasDuration ? _durationWeight : 0) +
        (hasAlbum ? _albumWeight : 0);

    final weighted =
        titleScore * _titleWeight +
        (hasArtists
            ? _scorePreparedArtists(query, candidate) * _artistWeight
            : 0) +
        (hasDuration
            ? _scoreDuration(query.durationMs!, candidate.durationMs!) *
                  _durationWeight
            : 0) +
        (hasAlbum
            ? _similarity(query.normalizedAlbum, candidate.normalizedAlbum) *
                  _albumWeight
            : 0);
    final total = (weighted / presentWeight).clamp(0.0, 1.0);
    // Prevent unrelated tracks on the same album/artist/duration from passing
    // auto-match thresholds when the title itself does not match.
    if (titleScore < AppConstants.lyricMinTitleMatchScore) {
      return math.min(total, titleScore);
    }
    return total;
  }

  static double _scorePreparedTitle(
    PreparedLyricQuery query,
    PreparedLyricCandidate candidate, {
    double minTitleScore = 0.0,
  }) {
    final qTitle = query.normalizedTitle;
    final cTitle = candidate.normalizedTitle;
    if (qTitle.isEmpty || cTitle.isEmpty) return 0.0;
    final versionMismatch = _hasVersionMismatchSets(
      query.titleVersionMarkers,
      candidate.titleVersionMarkers,
    );
    final similarity = qTitle == cTitle
        ? 1.0
        : _similarityWithTokens(
            qTitle,
            cTitle,
            query.titleTokens,
            candidate.titleTokens,
            minScore: versionMismatch && minTitleScore > 0.0
                ? minTitleScore / _versionMismatchMultiplier
                : minTitleScore,
          );
    return versionMismatch
        ? similarity * _versionMismatchMultiplier
        : similarity;
  }

  static const double _versionMismatchMultiplier = 0.45;

  static Set<String> _extractVersionMarkers(String title) {
    if (!_versionMarker.hasMatch(title)) return const <String>{};
    return _versionMarker
        .allMatches(title)
        .map((match) => normalizeText(match.group(0)!))
        .toSet();
  }

  static bool _hasVersionMismatchSets(
    Set<String> querySet,
    Set<String> candidateSet,
  ) {
    if (querySet.isEmpty && candidateSet.isEmpty) return false;
    if (querySet.length != candidateSet.length) return true;
    return !querySet.containsAll(candidateSet);
  }

  /// Matches artists independently of order. The query artist set is the
  /// target; unmatched extra candidate artists receive a small penalty.
  static double _scorePreparedArtists(
    PreparedLyricQuery query,
    PreparedLyricCandidate candidate,
  ) {
    final queryArtists = query.normalizedArtists;
    final candidateArtists = candidate.normalizedArtists;
    if (queryArtists.isEmpty && candidateArtists.isEmpty) return 1.0;
    if (queryArtists.isEmpty || candidateArtists.isEmpty) return 0.0;

    final unmatched = candidateArtists.toSet();
    final remainingQuery = <String>[];
    var matches = 0.0;
    // Match exact artist names first so fuzzy matching cannot steal them.
    for (final queryArtist in queryArtists) {
      if (unmatched.remove(queryArtist)) {
        matches += 1.0;
      } else {
        remainingQuery.add(queryArtist);
      }
    }
    if (remainingQuery.isNotEmpty && unmatched.isNotEmpty) {
      final candidateList = unmatched.toList(growable: false);
      final pairs = <({int qIndex, int cIndex, double similarity})>[];
      for (var q = 0; q < remainingQuery.length; q++) {
        for (var c = 0; c < candidateList.length; c++) {
          final similarity = _similarity(remainingQuery[q], candidateList[c]);
          if (similarity > 0.0) {
            pairs.add((qIndex: q, cIndex: c, similarity: similarity));
          }
        }
      }
      pairs.sort((a, b) => b.similarity.compareTo(a.similarity));
      final usedQuery = <int>{};
      final usedCandidate = <int>{};
      for (final pair in pairs) {
        if (usedQuery.contains(pair.qIndex) ||
            usedCandidate.contains(pair.cIndex)) {
          continue;
        }
        usedQuery.add(pair.qIndex);
        usedCandidate.add(pair.cIndex);
        matches += pair.similarity;
        if (pair.similarity >= 0.85) {
          unmatched.remove(candidateList[pair.cIndex]);
        }
      }
    }
    final average = matches / queryArtists.length;
    final extraPenalty = candidateArtists.isEmpty
        ? 0.0
        : unmatched.length / candidateArtists.length;
    final setScore = (average * (1 - extraPenalty * 0.15)).clamp(0.0, 1.0);
    // Also compare joined artist strings so single acts split differently
    // (e.g. "Earth, Wind & Fire" vs ["Earth", "Wind", "Fire"]) stay accurate.
    final joinedScore = _similarity(
      query.joinedArtists,
      candidate.joinedArtists,
    );
    return math.max(setScore, joinedScore);
  }

  static double _scoreDuration(int queryMs, int candidateMs) {
    final diff = (queryMs - candidateMs).abs();
    if (diff <= 2000) return 1.0;
    if (diff <= 5000) return 0.85;
    if (diff <= 10000) return 0.5;
    if (diff <= 15000) return 0.2;
    return 0.0;
  }

  static double _similarity(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    if (a == b) return 1.0;
    return _similarityWithTokens(a, b, a.split(' '), b.split(' '));
  }

  static double _similarityWithTokens(
    String a,
    String b,
    List<String> aTokens,
    List<String> bTokens, {
    double minScore = 0.0,
  }) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    if (a == b) return 1.0;

    // Reordered multi-word Latin names should still match well.
    var tokenScore = 0.0;
    if (aTokens.length > 1 || bTokens.length > 1) {
      final remaining = bTokens.toSet();
      var matched = 0;
      for (final token in aTokens) {
        if (remaining.remove(token)) matched++;
      }
      if (matched > 0) {
        tokenScore = 2 * matched / (aTokens.length + bTokens.length);
      }
    }
    if (minScore > 0.0 && tokenScore < minScore) {
      // Exact lower bound: levenshtein(a, b) >= |a.length - b.length|, so
      // characterSimilarity(a, b) <= minLen / maxLen.
      final minLen = a.length < b.length ? a.length : b.length;
      final maxLen = a.length > b.length ? a.length : b.length;
      if (minLen / maxLen < minScore) {
        return tokenScore;
      }
    }
    final characterScore = _characterSimilarity(a, b);
    return tokenScore > characterScore ? tokenScore : characterScore;
  }

  static double _characterSimilarity(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    if (a == b) return 1.0;
    final maxLength = a.length > b.length ? a.length : b.length;
    return 1.0 - _levenshtein(a, b) / maxLength;
  }

  static int _levenshtein(String a, String b) {
    final bLen = b.length;
    var previous = List<int>.generate(bLen + 1, (index) => index);
    var current = List<int>.filled(bLen + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      final aUnit = a.codeUnitAt(i - 1);
      current[0] = i;
      for (var j = 1; j <= bLen; j++) {
        final del = previous[j] + 1;
        final ins = current[j - 1] + 1;
        final sub = previous[j - 1] + (aUnit == b.codeUnitAt(j - 1) ? 0 : 1);
        var best = del < ins ? del : ins;
        if (sub < best) best = sub;
        current[j] = best;
      }
      final swap = previous;
      previous = current;
      current = swap;
    }
    return previous[bLen];
  }

  /// Ranks candidates using three confidence tiers (higher tier wins):
  /// - Tier 2: High-confidence matches (`score >= highConfidenceScore`)
  /// - Tier 1: Eligible fuzzy matches (`minScore <= score < highConfidenceScore`)
  /// - Tier 0: Below-threshold results (`score < minScore`)
  ///
  /// Within tier 2 (`>= highConfidenceScore`), strictly honors [preferVerbatim]
  /// (verbatim hint first), then [sourcePriority], then raw score descending.
  /// Within tier 1 (fuzzy), ranks by raw score descending first.
  static List<LyricMatchResult> rankCandidates(
    LyricSearchQuery query,
    Iterable<LyricCandidate> candidates, {
    List<LyricSourceId> sourcePriority = AppConstants.defaultLyricSourceOrder,
    bool preferVerbatim = true,
    double minScore = AppConstants.lyricMinAutoMatchScore,
    double highConfidenceScore = AppConstants.lyricHighConfidenceMatchScore,
  }) {
    final priority = sourcePriority.toList();
    final preparedQuery = PreparedLyricQuery.from(query);
    final results = candidates
        .map(
          (candidate) => LyricMatchResult(
            candidate: candidate,
            score: scorePrepared(
              preparedQuery,
              PreparedLyricCandidate.from(candidate),
            ),
          ),
        )
        .toList();

    int priorityIndex(LyricSourceId source) {
      final index = priority.indexOf(source);
      return index < 0 ? priority.length : index;
    }

    int matchTier(double value) {
      if (value >= highConfidenceScore) return 2;
      if (value >= minScore) return 1;
      return 0;
    }

    results.sort((a, b) {
      final aTier = matchTier(a.score);
      final bTier = matchTier(b.score);
      if (aTier != bTier) return bTier.compareTo(aTier);

      // Strict verbatim/source-priority ordering applies only to the
      // high-confidence tier (>= highConfidenceScore). In the fuzzy tier,
      // rank by match score first so weak wrong-artist/version results from a
      // higher-priority source cannot outrank closer matches.
      if (aTier == 2) {
        if (preferVerbatim &&
            a.candidate.hasVerbatimHint != b.candidate.hasVerbatimHint) {
          return a.candidate.hasVerbatimHint ? -1 : 1;
        }
        final aPriority = priorityIndex(a.candidate.sourceId);
        final bPriority = priorityIndex(b.candidate.sourceId);
        if (aPriority != bPriority) return aPriority - bPriority;
      }

      if (a.score != b.score) return a.score < b.score ? 1 : -1;
      if (aTier == 1 &&
          preferVerbatim &&
          a.candidate.hasVerbatimHint != b.candidate.hasVerbatimHint) {
        return a.candidate.hasVerbatimHint ? -1 : 1;
      }
      final aPriority = priorityIndex(a.candidate.sourceId);
      final bPriority = priorityIndex(b.candidate.sourceId);
      return aPriority - bPriority;
    });
    return results;
  }
}
