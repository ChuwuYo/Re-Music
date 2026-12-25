import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/services/lyrics/lyrics_io_service.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:path/path.dart' as p;

typedef LyricWriteLogEntry = ({
  String path,
  LyricSaveTarget target,
  LyricOutputFormat format,
  String? sidecarDirectory,
});

class StubLyricsSource extends LyricsSource {
  StubLyricsSource({
    LyricSourceId id = LyricSourceId.netease,
    this.candidates = const [],
    this.documents = const {},
    this.issue,
    this.onSearch,
    this.onSearchWithDiagnostics,
    this.onFetch,
  }) : assert(
         onSearch == null || onSearchWithDiagnostics == null,
         'Provide only one of onSearch or onSearchWithDiagnostics',
       ),
       _id = id;

  final LyricSourceId _id;
  final List<LyricCandidate> candidates;
  final Map<String, LyricDocument> documents;
  final LyricSourceIssue? issue;
  final Future<List<LyricCandidate>> Function(
    LyricSearchQuery query,
    int limit,
  )?
  onSearch;
  final Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  Function(LyricSearchQuery query, int limit, int attempt)?
  onSearchWithDiagnostics;
  final Future<LyricDocument?> Function(LyricCandidate candidate, int attempt)?
  onFetch;

  final List<LyricSearchQuery> capturedQueries = [];
  int searchAttempts = 0;
  int fetchAttempts = 0;

  @override
  LyricSourceId get id => _id;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    if (onSearchWithDiagnostics != null) {
      return (await searchWithDiagnostics(query, limit: limit)).candidates;
    }
    capturedQueries.add(query);
    searchAttempts++;
    if (onSearch != null) return onSearch!(query, limit);
    return candidates;
  }

  @override
  Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  searchWithDiagnostics(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    if (onSearchWithDiagnostics != null) {
      capturedQueries.add(query);
      return onSearchWithDiagnostics!(query, limit, ++searchAttempts);
    }
    final results = await search(query, limit: limit);
    return (candidates: results, issue: issue);
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final attempt = ++fetchAttempts;
    if (onFetch != null) return onFetch!(candidate, attempt);
    return documents[candidate.id];
  }
}

class FakeLyricsIoService extends LyricsIoService {
  FakeLyricsIoService([
    Map<String, LyricTaskItem> tracks = const {},
    Map<String, LocalLyricInspection>? inspections,
  ]) : tracks = Map<String, LyricTaskItem>.from(tracks),
       inspections = inspections ?? const {};

  final Map<String, LyricTaskItem> tracks;
  final Map<String, LocalLyricInspection> inspections;
  final Map<String, String> writtenTexts = {};
  final List<LyricWriteLogEntry> writeLog = [];
  int inspectCalls = 0;

  Future<LocalLyricInspection> Function(
    String audioFilePath,
    String? sidecarDirectory,
  )?
  onInspect;
  Future<String?> Function({
    required String audioFilePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
    String? sidecarDirectory,
  })?
  onWrite;

  @override
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
    String? sidecarDirectory,
  }) async {
    return tracks[audioFilePath] ??
        LyricTaskItem(
          filePath: audioFilePath,
          fileName: p.basename(audioFilePath),
          title: p.basenameWithoutExtension(audioFilePath),
        );
  }

  @override
  Future<LocalLyricInspection> inspectLocalLyrics(
    String audioFilePath, {
    bool hasPreloadedEmbeddedLyrics = false,
    String? preloadedEmbeddedLyrics,
    String? sidecarDirectory,
    bool throwOnReadError = false,
  }) async {
    inspectCalls++;
    if (onInspect != null) {
      return onInspect!(audioFilePath, sidecarDirectory);
    }
    final configured = inspections[audioFilePath];
    if (configured != null) return configured;
    final item = tracks[audioFilePath];
    return LocalLyricInspection(
      syncType: item?.localSyncType ?? LyricSyncType.none,
      hasEmbeddedLyric: item?.hasEmbeddedLyric ?? false,
      sidecarPath: item?.sidecarPath,
      rawText: item?.existingLyricsText,
      embeddedText: (item?.hasEmbeddedLyric ?? false)
          ? item?.existingLyricsText
          : null,
      sidecarText: item?.sidecarPath != null ? item?.existingLyricsText : null,
      hasDecodingWarning: item?.hasDecodingWarning ?? false,
    );
  }

  @override
  Future<String?> writeLyrics({
    required String audioFilePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
    String? sidecarDirectory,
  }) async {
    String? result;
    if (onWrite != null) {
      result = await onWrite!(
        audioFilePath: audioFilePath,
        formattedText: formattedText,
        saveTarget: saveTarget,
        outputFormat: outputFormat,
        sidecarDirectory: sidecarDirectory,
      );
    } else if (saveTarget != LyricSaveTarget.embedded) {
      result = resolveSidecarPath(
        audioFilePath,
        outputFormat,
        sidecarDirectory: sidecarDirectory,
      );
    }
    writtenTexts[audioFilePath] = formattedText;
    writeLog.add((
      path: audioFilePath,
      target: saveTarget,
      format: outputFormat,
      sidecarDirectory: sidecarDirectory,
    ));
    return result;
  }
}
