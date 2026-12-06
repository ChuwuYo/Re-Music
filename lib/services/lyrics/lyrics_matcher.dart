import 'package:bragimint/constants.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// Stateless weighted metadata matching for lyric candidates.
class LyricsMatcher {
  LyricsMatcher._();

  static const double _titleWeight = 0.45;
  static const double _artistWeight = 0.35;
  static const double _durationWeight = 0.15;
  static const double _albumWeight = 0.05;

  static final RegExp _versionMarker = RegExp(
    r'live|remix|\bdj\b|instrumental|伴奏|纯音乐|翻唱|\bcover\b|'
    r'acoustic|演唱会|现场',
    caseSensitive: false,
  );

  /// Folds case and full-width ASCII, removes punctuation/symbols, and
  /// collapses whitespace while preserving letters (including CJK), and
  /// digits from every Unicode script.
  static String normalizeText(String input) {
    final folded = StringBuffer();
    for (final rune in input.toLowerCase().runes) {
      folded.writeCharCode(
        rune >= 0xFF01 && rune <= 0xFF5E ? rune - 0xFEE0 : rune,
      );
    }

    final normalized = folded.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    // Remove separators rather than letters, then restore word boundaries.
    final withoutPunctuation = normalized.replaceAll(
      RegExp(r'[^\p{L}\p{N}]', unicode: true),
      ' ',
    );
    return withoutPunctuation.replaceAll(RegExp(r' +'), ' ').trim();
  }

  /// Returns a score in [0, 1]. Missing album/duration metadata is excluded
  /// from the denominator so known fields can receive the full score.
  static double score(LyricSearchQuery query, LyricCandidate candidate) {
    final hasArtists = query.artists.any((a) => normalizeText(a).isNotEmpty);
    final hasDuration =
        (query.durationMs ?? 0) > 0 && (candidate.durationMs ?? 0) > 0;
    final hasAlbum =
        normalizeText(query.album).isNotEmpty &&
        normalizeText(candidate.album).isNotEmpty;
    final presentWeight =
        _titleWeight +
        (hasArtists ? _artistWeight : 0) +
        (hasDuration ? _durationWeight : 0) +
        (hasAlbum ? _albumWeight : 0);

    final weighted =
        _scoreTitle(query.title, candidate.title) * _titleWeight +
        (hasArtists
            ? _scoreArtists(query.artists, candidate.artists) * _artistWeight
            : 0) +
        (hasDuration
            ? _scoreDuration(query.durationMs!, candidate.durationMs!) *
                  _durationWeight
            : 0) +
        (hasAlbum
            ? _similarity(
                    normalizeText(query.album),
                    normalizeText(candidate.album),
                  ) *
                  _albumWeight
            : 0);
    return (weighted / presentWeight).clamp(0.0, 1.0);
  }

  static double _scoreTitle(String queryTitle, String candidateTitle) {
    final query = normalizeText(queryTitle);
    final candidate = normalizeText(candidateTitle);
    if (query.isEmpty || candidate.isEmpty) return 0.0;
    final similarity = query == candidate ? 1.0 : _similarity(query, candidate);
    return _hasVersionMismatch(queryTitle, candidateTitle)
        ? similarity * _versionMismatchMultiplier
        : similarity;
  }

  static const double _versionMismatchMultiplier = 0.45;

  static bool _hasVersionMismatch(String queryTitle, String candidateTitle) {
    final queryTags = _versionMarker
        .allMatches(queryTitle)
        .map((match) => normalizeText(match.group(0)!));
    final candidateTags = _versionMarker
        .allMatches(candidateTitle)
        .map((match) => normalizeText(match.group(0)!));
    final querySet = queryTags.toSet();
    final candidateSet = candidateTags.toSet();
    return !querySet.containsAll(candidateSet) ||
        !candidateSet.containsAll(querySet);
  }

  /// Matches artists independently of order. The query artist set is the
  /// target; unmatched extra candidate artists receive a small penalty.
  static double _scoreArtists(List<String> query, List<String> candidate) {
    final queryArtists = query
        .map(normalizeText)
        .where((artist) => artist.isNotEmpty)
        .toSet();
    final candidateArtists = candidate
        .map(normalizeText)
        .where((artist) => artist.isNotEmpty)
        .toSet();
    if (queryArtists.isEmpty && candidateArtists.isEmpty) return 1.0;
    if (queryArtists.isEmpty || candidateArtists.isEmpty) return 0.0;

    final unmatched = candidateArtists.toSet();
    var matches = 0.0;
    for (final queryArtist in queryArtists) {
      if (unmatched.remove(queryArtist)) {
        matches += 1;
        continue;
      }
      var best = 0.0;
      for (final candidateArtist in unmatched) {
        final similarity = _similarity(queryArtist, candidateArtist);
        if (similarity > best) best = similarity;
      }
      matches += best;
      if (best >= 0.85) {
        unmatched.removeWhere(
          (artist) => _similarity(queryArtist, artist) >= 0.85,
        );
      }
    }
    final average = matches / queryArtists.length;
    final extraPenalty = candidateArtists.isEmpty
        ? 0.0
        : unmatched.length / candidateArtists.length;
    return (average * (1 - extraPenalty * 0.15)).clamp(0.0, 1.0);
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

    // Reordered multi-word Latin names should still match well.
    final aTokens = a.split(' ');
    final bTokens = b.split(' ');
    if (aTokens.length > 1 || bTokens.length > 1) {
      final remaining = bTokens.toSet();
      var matched = 0;
      for (final token in aTokens) {
        if (remaining.remove(token)) matched++;
      }
      if (matched > 0) {
        final tokenScore = 2 * matched / (aTokens.length + bTokens.length);
        final characterScore = _characterSimilarity(a, b);
        if (tokenScore > characterScore) return tokenScore;
      }
    }
    return _characterSimilarity(a, b);
  }

  static double _characterSimilarity(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    if (a == b) return 1.0;
    final maxLength = a.length > b.length ? a.length : b.length;
    return 1.0 - _levenshtein(a, b) / maxLength;
  }

  static int _levenshtein(String a, String b) {
    var previous = List<int>.generate(b.length + 1, (index) => index);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0);
      current[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final substitution =
            previous[j - 1] +
            (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1);
        current[j] = [
          previous[j] + 1,
          current[j - 1] + 1,
          substitution,
        ].reduce((left, right) => left < right ? left : right);
      }
      previous = current;
    }
    return previous[b.length];
  }

  /// Ranks candidates using two confidence tiers:
  /// 1. High-confidence matches (`score >= highConfidenceScore`)
  /// 2. Eligible fuzzy matches (`minScore <= score < highConfidenceScore`)
  /// 3. Below-threshold results (`score < minScore`)
  ///
  /// Within tier 1 and tier 2, strictly honors [preferVerbatim] (verbatim hint
  /// first), then [sourcePriority], then raw score descending.
  static List<LyricMatchResult> rankCandidates(
    LyricSearchQuery query,
    Iterable<LyricCandidate> candidates, {
    List<LyricSourceId> sourcePriority = AppConstants.defaultLyricSourceOrder,
    bool preferVerbatim = true,
    double minScore = AppConstants.lyricMinAutoMatchScore,
    double highConfidenceScore = AppConstants.lyricHighConfidenceMatchScore,
  }) {
    final priority = sourcePriority.toList();
    final results = candidates
        .map(
          (candidate) => LyricMatchResult(
            candidate: candidate,
            score: score(query, candidate),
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

      if (aTier > 0) {
        if (preferVerbatim &&
            a.candidate.hasVerbatimHint != b.candidate.hasVerbatimHint) {
          return a.candidate.hasVerbatimHint ? -1 : 1;
        }
        final aPriority = priorityIndex(a.candidate.sourceId);
        final bPriority = priorityIndex(b.candidate.sourceId);
        if (aPriority != bPriority) return aPriority - bPriority;
      }

      if (a.score != b.score) return a.score < b.score ? 1 : -1;
      final aPriority = priorityIndex(a.candidate.sourceId);
      final bPriority = priorityIndex(b.candidate.sourceId);
      return aPriority - bPriority;
    });
    return results;
  }
}
