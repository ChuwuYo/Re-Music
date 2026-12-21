import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/cover_image_service.dart';
import 'package:bragimint/services/lyrics/lyrics_matcher.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';
import 'package:bragimint/services/metadata/metadata_source_registry.dart';
import 'package:bragimint/services/retry_policy.dart';

/// Concurrent multi-source metadata matching with bounded cover downloads.
class MetadataRepository {
  MetadataRepository({
    List<MetadataSource>? sources,
    http.Client? client,
    Duration timeout = AppConstants.metadataRequestTimeout,
    Duration coverTimeout = AppConstants.metadataCoverDownloadTimeout,
    int maxCoverBytes = AppConstants.metadataCoverMaxBytes,
    RetryPolicy retryPolicy = const RetryPolicy(),
    Future<CoverCompressionResult> Function(Uint8List bytes)? webpConverter,
    Future<List<InternetAddress>> Function(String host)? dnsLookup,
  }) : _timeout = timeout,
       _coverTimeout = coverTimeout,
       _maxCoverBytes = maxCoverBytes,
       _retryPolicy = retryPolicy,
       _webpConverter = webpConverter,
       _dnsLookup =
           dnsLookup ?? (client == null ? InternetAddress.lookup : null),
       _httpClient = client ?? http.Client(),
       _ownsHttpClient = client == null,
       _ownsSources = sources == null {
    _sourcesById = {
      for (final source
          in sources ??
              MetadataSourceRegistry.createAll(
                client: _httpClient,
                timeout: timeout,
              ))
        source.id: source,
    };
  }

  /// Production factory that always wires [InternetAddress.lookup] for SSRF
  /// DNS validation even when injecting a shared [http.Client].
  factory MetadataRepository.production({
    required http.Client client,
    Future<CoverCompressionResult> Function(Uint8List bytes)? webpConverter,
  }) {
    return MetadataRepository(
      client: client,
      dnsLookup: InternetAddress.lookup,
      webpConverter: webpConverter,
    );
  }

  final Duration _timeout;
  final Duration _coverTimeout;
  final int _maxCoverBytes;
  final RetryPolicy _retryPolicy;
  final Future<CoverCompressionResult> Function(Uint8List bytes)?
  _webpConverter;
  final Future<List<InternetAddress>> Function(String host)? _dnsLookup;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final bool _ownsSources;
  bool _closed = false;
  late final Map<MetadataSourceId, MetadataSource> _sourcesById;

  final LinkedHashMap<String, CoverImageData> _coverCache = LinkedHashMap();
  final LinkedHashSet<String> _notFoundCoverKeys = LinkedHashSet();
  int _cachedCoverBytes = 0;

  List<MetadataSourceId> get registeredSourceIds =>
      List<MetadataSourceId>.unmodifiable(_sourcesById.keys);

  /// Searches all enabled providers concurrently and isolates source failures.
  Future<MetadataSearchOutcome> searchAll(
    MetadataSearchQuery query, {
    Set<MetadataSourceId>? enabledSources,
    int limitPerSource = AppConstants.metadataSearchLimitPerSource,
  }) async {
    if (_closed) {
      return const MetadataSearchOutcome(
        results: [],
        totalSourceCount: 0,
        failedSourceCount: 0,
      );
    }
    final enabled = enabledSources ?? MetadataSourceRegistry.defaultEnabledIds;
    final activeSources = <MetadataSource>[
      for (final id in MetadataSourceRegistry.allIds)
        if (enabled.contains(id)) ?_sourcesById[id],
    ];
    if (activeSources.isEmpty || query.keyword.trim().isEmpty) {
      return MetadataSearchOutcome(
        results: const [],
        totalSourceCount: activeSources.length,
        failedSourceCount: 0,
      );
    }

    var failedSourceCount = 0;
    final batches = await Future.wait<List<MetadataCandidate>>(
      activeSources.map((source) async {
        try {
          return await _retryPolicy.run(
            () => source.search(query, limit: limitPerSource),
            totalTimeout: _timeout,
            isCancelled: () => _closed,
          );
        } on Object {
          failedSourceCount++;
          return const [];
        }
      }),
    );

    final candidates = <String, MetadataCandidate>{};
    for (final batch in batches) {
      for (final candidate in batch) {
        candidates.putIfAbsent(candidate.cacheKey, () => candidate);
      }
    }
    return MetadataSearchOutcome(
      results: rankCandidates(query, candidates.values),
      totalSourceCount: activeSources.length,
      failedSourceCount: failedSourceCount,
    );
  }

  /// Scores structured metadata with the lyrics matcher and keyword searches
  /// with token coverage, F1 overlap, and duration proximity.
  @visibleForTesting
  static List<MetadataMatchResult> rankCandidates(
    MetadataSearchQuery query,
    Iterable<MetadataCandidate> candidates,
  ) {
    final preparedQuery = query.hasStructuredMetadata
        ? PreparedLyricQuery.from(query.toLyricQuery())
        : null;
    final queryTokens = LyricsMatcher.normalizeText(
      query.keyword,
    ).split(' ').where((token) => token.isNotEmpty).toSet();
    final results = <MetadataMatchResult>[];
    for (final candidate in candidates) {
      final double score;
      if (preparedQuery != null) {
        score = LyricsMatcher.scorePrepared(
          preparedQuery,
          PreparedLyricCandidate.from(
            LyricCandidate(
              // scorePrepared evaluates metadata fields uniformly regardless of sourceId.
              sourceId: LyricSourceId.lrclib,
              id: candidate.id,
              title: candidate.title,
              artists: candidate.artists,
              album: candidate.album,
              durationMs: candidate.durationMs,
            ),
          ),
        );
      } else {
        score = _scoreKeywordCandidate(
          queryTokens,
          query.durationMs,
          candidate,
        );
      }
      results.add(MetadataMatchResult(candidate: candidate, score: score));
    }

    results.sort(compareMatchResults);
    return results;
  }

  /// Canonical comparator shared by [MetadataRepository] and UI sorting so
  /// candidate ordering stays identical across full and incremental searches.
  static int compareMatchResults(MetadataMatchResult a, MetadataMatchResult b) {
    if (a.score != b.score) return b.score.compareTo(a.score);
    int metadataRichness(MetadataCandidate candidate) =>
        (candidate.album.trim().isNotEmpty ? 2 : 0) +
        (candidate.hasCoverSource ? 1 : 0);
    final richnessComparison = metadataRichness(
      b.candidate,
    ).compareTo(metadataRichness(a.candidate));
    if (richnessComparison != 0) return richnessComparison;
    int sourceOrder(MetadataSourceId id) {
      final index = MetadataSourceRegistry.allIds.indexOf(id);
      return index < 0 ? MetadataSourceRegistry.allIds.length : index;
    }

    final sourceComparison = sourceOrder(
      a.candidate.sourceId,
    ).compareTo(sourceOrder(b.candidate.sourceId));
    if (sourceComparison != 0) return sourceComparison;
    return a.candidate.cacheKey.compareTo(b.candidate.cacheKey);
  }

  static double _scoreKeywordCandidate(
    Set<String> queryTokens,
    int? queryDurationMs,
    MetadataCandidate candidate,
  ) {
    if (queryTokens.isEmpty) return 0;
    final titleAndArtists = LyricsMatcher.normalizeText(
      '${candidate.title} ${candidate.artists.join(' ')}',
    );
    final combined = LyricsMatcher.normalizeText(
      '$titleAndArtists ${candidate.album}',
    );
    final titleArtistTokens = titleAndArtists
        .split(' ')
        .where((token) => token.isNotEmpty)
        .toSet();
    final combinedTokens = combined
        .split(' ')
        .where((token) => token.isNotEmpty)
        .toSet();

    var covered = 0;
    var overlap = 0;
    for (final token in queryTokens) {
      if (_containsToken(combined, combinedTokens, token)) covered++;
      if (_containsToken(titleAndArtists, titleArtistTokens, token)) overlap++;
    }
    final coverage = covered / queryTokens.length;
    final precision =
        (overlap / (titleArtistTokens.isEmpty ? 1 : titleArtistTokens.length))
            .clamp(0.0, 1.0);
    final recall = overlap / queryTokens.length;
    final f1 = precision + recall == 0
        ? 0.0
        : 2 * precision * recall / (precision + recall);
    final rawTextScore = coverage * 0.5 + f1 * 0.5;
    // Cap album-only matches so an unrelated track on the same album cannot
    // present as a strong match.
    final textScore = overlap == 0
        ? (rawTextScore > 0.25 ? 0.25 : rawTextScore)
        : rawTextScore;
    if (textScore <= 0.0) return 0.0;

    final candidateDuration = candidate.durationMs;
    final hasDuration =
        (queryDurationMs ?? 0) > 0 &&
        candidateDuration != null &&
        candidateDuration > 0;
    if (!hasDuration) return textScore;
    final difference = (queryDurationMs! - candidateDuration).abs();
    final durationScore = difference <= 2000
        ? 1.0
        : difference <= 5000
        ? 0.85
        : difference <= 10000
        ? 0.5
        : difference <= 15000
        ? 0.2
        : 0.0;
    return textScore * 0.85 + durationScore * 0.15;
  }

  static bool _containsToken(String text, Set<String> tokens, String token) {
    if (tokens.contains(token)) return true;
    // CJK and other no-space scripts are commonly indexed as one long token.
    return token.length > 1 && text.contains(token);
  }

  /// Resolves and downloads a candidate's cover, returning a typed
  /// [CoverFetchResult] that distinguishes clean 404/410 absence from
  /// retryable transport/decode errors.
  Future<CoverFetchResult> fetchCandidateCoverResult(
    MetadataCandidate candidate,
  ) async {
    if (_closed) return const CoverFetchResult.failed();
    final cached = _coverCache.remove(candidate.cacheKey);
    if (cached != null) {
      _coverCache[candidate.cacheKey] = cached;
      return CoverFetchResult.loaded(cached);
    }
    if (_notFoundCoverKeys.remove(candidate.cacheKey)) {
      _notFoundCoverKeys.add(candidate.cacheKey);
      return const CoverFetchResult.notFound();
    }

    String? primaryUrl;
    var resolveFailed = false;
    try {
      primaryUrl = await _sourcesById[candidate.sourceId]?.resolveCoverUrl(
        candidate,
      );
    } on Object {
      primaryUrl = null;
      resolveFailed = true;
    }
    primaryUrl ??= candidate.coverUrl;
    final trimmedPrimary = primaryUrl?.trim();
    final trimmedFallback = candidate.coverFallbackUrl?.trim();
    final urls = <String>[
      if (trimmedPrimary != null && trimmedPrimary.isNotEmpty) trimmedPrimary,
      if (trimmedFallback != null &&
          trimmedFallback.isNotEmpty &&
          trimmedFallback != trimmedPrimary)
        trimmedFallback,
    ];
    if (urls.isEmpty) {
      return resolveFailed
          ? const CoverFetchResult.failed()
          : const CoverFetchResult.notFound();
    }

    var sawNotFound = false;
    var sawFailure = resolveFailed;
    for (final url in urls) {
      final uri = Uri.tryParse(url);
      if (uri == null || !isSafeCoverUri(uri)) {
        sawFailure = true;
        continue;
      }
      CoverFetchResult result;
      try {
        result = await _downloadAndDecodeCover(uri);
      } on Object {
        result = const CoverFetchResult.failed();
      }
      if (result.status == CoverFetchStatus.loaded && result.cover != null) {
        _cacheCover(candidate.cacheKey, result.cover!);
        return result;
      }
      if (result.status == CoverFetchStatus.notFound) {
        sawNotFound = true;
      } else {
        sawFailure = true;
      }
    }
    if (sawNotFound && !sawFailure) {
      _cacheNotFound(candidate.cacheKey);
      return const CoverFetchResult.notFound();
    }
    return const CoverFetchResult.failed();
  }

  /// Resolves and downloads a candidate's cover, trying the fallback URL when
  /// the primary is unavailable, invalid, or unsafe.
  Future<CoverImageData?> fetchCandidateCover(
    MetadataCandidate candidate,
  ) async {
    return (await fetchCandidateCoverResult(candidate)).cover;
  }

  /// Enforces HTTPS-only transport and rejects credentials, malformed ports,
  /// and non-public destination ranges.
  @visibleForTesting
  static bool isSafeCoverUri(Uri uri) {
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return false;
    }
    final port = uri.hasPort ? uri.port : 443;
    if (port < 1 || port > 65535) return false;

    var host = uri.host.toLowerCase();
    if (host.endsWith('.')) host = host.substring(0, host.length - 1);
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host == 'local' ||
        host.endsWith('.local') ||
        host == '0.0.0.0') {
      return false;
    }

    final address = InternetAddress.tryParse(host);
    if (address == null) return true;
    return _isPublicAddress(address);
  }

  static bool _isPublicAddress(InternetAddress address) {
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
      return false;
    }
    if (address.type == InternetAddressType.IPv4) {
      return !_isPrivateIPv4(address.rawAddress);
    }
    final bytes = address.rawAddress;
    final first = bytes[0];
    final second = bytes[1];
    if (_isUnspecifiedIPv6(bytes)) return false; // ::
    if ((first & 0xfe) == 0xfc) return false; // fc00::/7 (ULA)
    if (first == 0xfe && (second & 0xc0) == 0x80) return false; // fe80::/10
    if (first == 0xfe && (second & 0xc0) == 0xc0) return false; // fec0::/10
    if (_isIpv4MappedIPv6(bytes) || _isNat64IPv6(bytes)) {
      return !_isPrivateIPv4(bytes.sublist(12, 16));
    }
    return true;
  }

  static bool _hasProxyConfigured() {
    final env = Platform.environment;
    for (final key in const [
      'HTTPS_PROXY',
      'https_proxy',
      'HTTP_PROXY',
      'http_proxy',
      'ALL_PROXY',
      'all_proxy',
    ]) {
      final value = env[key]?.trim();
      if (value != null && value.isNotEmpty) return true;
    }
    return false;
  }

  Future<bool> _isSafeCoverDestination(
    Uri uri,
    DateTime deadline,
    DateTime Function() clock,
  ) async {
    if (!isSafeCoverUri(uri)) return false;
    final lookup = _dnsLookup;
    if (lookup == null) return true;
    if (InternetAddress.tryParse(uri.host) != null) return true;
    // When an explicit proxy env var is set and default OS DNS lookup is used,
    // local DNS may be unavailable or differ from proxy resolution.
    if (identical(lookup, InternetAddress.lookup) && _hasProxyConfigured()) {
      return true;
    }
    final remaining = deadline.difference(clock());
    if (remaining <= Duration.zero) return false;
    try {
      final addresses = await lookup(uri.host).timeout(remaining);
      if (addresses.isEmpty) return false;
      return addresses.every(_isPublicAddress);
    } on Object {
      return false;
    }
  }

  static bool _isUnspecifiedIPv6(List<int> bytes) {
    if (bytes.length != 16) return false;
    for (final byte in bytes) {
      if (byte != 0) return false;
    }
    return true;
  }

  static bool _isIpv4MappedIPv6(List<int> bytes) {
    if (bytes.length != 16) return false;
    for (var i = 0; i < 10; i++) {
      if (bytes[i] != 0) return false;
    }
    return bytes[10] == 0xff && bytes[11] == 0xff;
  }

  static bool _isNat64IPv6(List<int> bytes) {
    if (bytes.length != 16) return false;
    if (bytes[0] != 0x00 ||
        bytes[1] != 0x64 ||
        bytes[2] != 0xff ||
        bytes[3] != 0x9b) {
      return false;
    }
    for (var i = 4; i < 12; i++) {
      if (bytes[i] != 0) return false;
    }
    return true;
  }

  static bool _isPrivateIPv4(List<int> bytes) {
    final a = bytes[0];
    final b = bytes[1];
    return a == 0 ||
        a == 10 ||
        a == 127 ||
        (a == 100 && b >= 64 && b <= 127) ||
        (a == 169 && b == 254) ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        a >= 240;
  }

  Future<CoverFetchResult> _downloadAndDecodeCover(Uri uri) {
    final clock = _retryPolicy.now ?? DateTime.now;
    final deadline = clock().add(_coverTimeout);
    return _retryPolicy.run<CoverFetchResult>(
      () => _downloadAndDecodeCoverOnce(uri, deadline, clock),
      totalTimeout: _coverTimeout,
      isCancelled: () => _closed,
    );
  }

  Future<CoverFetchResult> _downloadAndDecodeCoverOnce(
    Uri uri,
    DateTime deadline,
    DateTime Function() clock,
  ) async {
    var currentUri = uri;
    for (
      var redirects = 0;
      redirects <= AppConstants.metadataCoverMaxRedirects;
      redirects++
    ) {
      final remaining = deadline.difference(clock());
      if (remaining <= Duration.zero) return const CoverFetchResult.failed();
      if (!await _isSafeCoverDestination(currentUri, deadline, clock)) {
        return const CoverFetchResult.failed();
      }
      final sendRemaining = deadline.difference(clock());
      if (sendRemaining <= Duration.zero) {
        return const CoverFetchResult.failed();
      }
      final request = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers['Accept'] = 'image/jpeg, image/png;q=0.9, image/*;q=0.5'
        ..headers['User-Agent'] = AppConstants.musicBrainzUserAgent;
      final response = await _httpClient.send(request).timeout(sendRemaining);
      if (const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        final location = response.headers['location'];
        await _cancel(response);
        if (location == null ||
            redirects == AppConstants.metadataCoverMaxRedirects) {
          return const CoverFetchResult.failed();
        }
        Uri nextUri;
        try {
          nextUri = currentUri.resolve(location);
        } on FormatException {
          return const CoverFetchResult.failed();
        }
        if (!isSafeCoverUri(nextUri)) {
          return const CoverFetchResult.failed();
        }
        currentUri = nextUri;
        continue;
      }
      if (response.statusCode == 404 || response.statusCode == 410) {
        await _cancel(response);
        return const CoverFetchResult.notFound();
      }
      if (_retryPolicy.isRetryableStatusCode(response.statusCode)) {
        final retryAfter = response.headers['retry-after'];
        await _cancel(response);
        throw MetadataSourceHttpException(
          response.statusCode,
          'Cover download failed with status ${response.statusCode}',
          currentUri,
          retryAfter,
        );
      }
      if (response.statusCode != 200) {
        await _cancel(response);
        return const CoverFetchResult.failed();
      }
      final contentLength = response.contentLength;
      if (contentLength != null && contentLength > _maxCoverBytes) {
        await _cancel(response);
        return const CoverFetchResult.failed();
      }

      final builder = BytesBuilder(copy: false);
      var totalBytes = 0;
      try {
        final streamRemaining = deadline.difference(clock());
        if (streamRemaining <= Duration.zero) {
          await _cancel(response);
          return const CoverFetchResult.failed();
        }
        await for (final chunk in response.stream.timeout(streamRemaining)) {
          totalBytes += chunk.length;
          if (totalBytes > _maxCoverBytes || clock().isAfter(deadline)) {
            return const CoverFetchResult.failed();
          }
          builder.add(chunk);
        }
      } on Object {
        return const CoverFetchResult.failed();
      }
      final decoded = await _decodeCover(builder.takeBytes(), deadline, clock);
      return decoded != null
          ? CoverFetchResult.loaded(decoded)
          : const CoverFetchResult.failed();
    }
    return const CoverFetchResult.failed();
  }

  Future<CoverImageData?> _decodeCover(
    Uint8List bytes,
    DateTime deadline,
    DateTime Function() clock,
  ) async {
    if (CoverImageService.isWebpBytes(bytes)) {
      final remaining = deadline.difference(clock());
      if (remaining <= Duration.zero) return null;
      try {
        final converter =
            _webpConverter ??
            ((Uint8List source) => CoverImageService.compressToJpeg(
              source,
              quality: 95,
              maxDimension: 0,
            ));
        final result = await converter(bytes).timeout(remaining);
        return result.cover;
      } on Object {
        return null;
      }
    }
    return CoverImageService.inspectBytes(bytes);
  }

  Future<void> _cancel(http.StreamedResponse response) async {
    try {
      await response.stream.listen(null).cancel();
    } on Object {
      // The stream may already be closed after a timeout or cancellation.
    }
  }

  void _cacheCover(String key, CoverImageData cover) {
    if (cover.sizeBytes > AppConstants.metadataCoverCacheMaxTotalBytes) return;
    final previous = _coverCache.remove(key);
    if (previous != null) _cachedCoverBytes -= previous.sizeBytes;
    while (_coverCache.isNotEmpty &&
        (_coverCache.length >= AppConstants.metadataCoverCacheMaxEntries ||
            _cachedCoverBytes + cover.sizeBytes >
                AppConstants.metadataCoverCacheMaxTotalBytes)) {
      final oldest = _coverCache.remove(_coverCache.keys.first);
      if (oldest != null) _cachedCoverBytes -= oldest.sizeBytes;
    }
    _coverCache[key] = cover;
    _cachedCoverBytes += cover.sizeBytes;
  }

  void _cacheNotFound(String key) {
    _notFoundCoverKeys.remove(key);
    while (_notFoundCoverKeys.length >=
        AppConstants.metadataCoverNotFoundCacheMaxEntries) {
      _notFoundCoverKeys.remove(_notFoundCoverKeys.first);
    }
    _notFoundCoverKeys.add(key);
  }

  void clearCoverCache() {
    _coverCache.clear();
    _notFoundCoverKeys.clear();
    _cachedCoverBytes = 0;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    if (_ownsSources) {
      for (final source in _sourcesById.values) {
        source.close();
      }
    }
    if (_ownsHttpClient) _httpClient.close();
    clearCoverCache();
  }
}
