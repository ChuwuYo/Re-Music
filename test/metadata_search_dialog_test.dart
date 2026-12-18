import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:audiotags/audiotags.dart' as at;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/models/audio_file.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/navigation_provider.dart';
import 'package:bragimint/services/cover_image_service.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';
import 'package:bragimint/widgets/common/bragimint_snack_bar.dart';
import 'package:bragimint/widgets/metadata/metadata_search_dialog.dart';

// Valid 1x1 RGB PNG fixture.
final Uint8List _samplePng = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x02,
  0x00,
  0x00,
  0x00,
  0x90,
  0x77,
  0x53,
  0xDE,
  0x00,
  0x00,
  0x00,
  0x0C,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0x00,
  0x00,
  0x03,
  0x01,
  0x01,
  0x00,
  0x18,
  0xDD,
  0x8D,
  0xB0,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

class _CapturedUpdate {
  const _CapturedUpdate({
    required this.title,
    required this.trackArtist,
    required this.albumArtist,
    required this.album,
    required this.trackNumber,
    required this.trackTotal,
    required this.year,
    required this.genre,
    required this.comment,
    required this.discNumber,
    required this.discTotal,
    required this.bpm,
    required this.lyrics,
    required this.composer,
    required this.lyricist,
    required this.publisher,
    required this.customTags,
    required this.updateCover,
    required this.cover,
  });

  final String title;
  final String trackArtist;
  final String albumArtist;
  final String album;
  final String trackNumber;
  final String trackTotal;
  final String year;
  final String genre;
  final String comment;
  final int? discNumber;
  final int? discTotal;
  final double? bpm;
  final String? lyrics;
  final String? composer;
  final String? lyricist;
  final String? publisher;
  final Map<String, String>? customTags;
  final bool updateCover;
  final CoverImageData? cover;
}

class _FakeOnlineAudioProvider extends AudioProvider {
  _FakeOnlineAudioProvider({
    super.readExistingTag,
    this.onSearch,
    this.onFetchCover,
    this.onFetchCoverResult,
    this.onLoadSidecarCover,
    this.onApply,
    List<AudioFile>? initialFiles,
  }) : _injectedFiles = initialFiles;

  final List<AudioFile>? _injectedFiles;
  final Future<MetadataSearchOutcome> Function(
    AudioFile file,
    String? customKeyword,
    Set<MetadataSourceId>? enabledSources,
  )?
  onSearch;
  final Future<CoverImageData?> Function(MetadataCandidate candidate)?
  onFetchCover;
  final Future<CoverFetchResult> Function(MetadataCandidate candidate)?
  onFetchCoverResult;
  final Future<SidecarCoverInfo?> Function(AudioFile file)? onLoadSidecarCover;
  final Future<bool> Function(
    AudioFile file, {
    String? title,
    String? trackArtist,
    String? album,
    CoverImageData? cover,
    bool updateCover,
    CoverSaveTarget coverSaveTarget,
  })?
  onApply;

  final List<Set<MetadataSourceId>> searchCalls = [];
  _CapturedUpdate? lastCapturedUpdate;
  int updateCallCount = 0;
  SidecarCoverInfo? existingSidecar;
  int sidecarSaveCount = 0;
  CoverImageData? lastSavedSidecarCover;

  @override
  Future<SidecarCoverInfo?> loadSidecarCover(AudioFile file) async =>
      onLoadSidecarCover != null ? onLoadSidecarCover!(file) : existingSidecar;

  @override
  Future<SidecarCoverInfo> saveSidecarCover(
    AudioFile file,
    CoverImageData cover, {
    String? existingSidecarPath,
  }) async {
    sidecarSaveCount++;
    lastSavedSidecarCover = cover;
    final target = previewSidecarCoverTarget(
      file,
      cover: cover,
      existingSidecarPath: existingSidecarPath,
    );
    return SidecarCoverInfo(
      path: existingSidecarPath ?? 'C:/music/${target.fileName}',
      fileName: target.fileName,
      scope: target.scope,
      cover: cover,
    );
  }

  @override
  List<AudioFile> get files => _injectedFiles ?? super.files;

  @override
  Future<MetadataSearchOutcome> searchOnlineMetadata(
    AudioFile file, {
    String? customKeyword,
    Set<MetadataSourceId>? enabledSources,
  }) {
    if (enabledSources != null) {
      searchCalls.add(Set<MetadataSourceId>.from(enabledSources));
    }
    if (onSearch != null) {
      return onSearch!(file, customKeyword, enabledSources);
    }
    return Future.value(
      const MetadataSearchOutcome(
        results: [],
        totalSourceCount: 1,
        failedSourceCount: 0,
      ),
    );
  }

  @override
  Future<CoverFetchResult> fetchOnlineCoverResult(
    MetadataCandidate candidate,
  ) async {
    if (onFetchCoverResult != null) {
      return onFetchCoverResult!(candidate);
    }
    final cover = onFetchCover != null
        ? await onFetchCover!(candidate)
        : CoverImageService.inspectBytes(_samplePng);
    return cover != null
        ? CoverFetchResult.loaded(cover)
        : const CoverFetchResult.failed();
  }

  @override
  Future<bool> applyOnlineMetadata(
    AudioFile file, {
    String? title,
    String? trackArtist,
    String? album,
    CoverImageData? cover,
    bool updateCover = false,
    CoverSaveTarget coverSaveTarget = CoverSaveTarget.embedded,
  }) {
    if (onApply != null) {
      return onApply!(
        file,
        title: title,
        trackArtist: trackArtist,
        album: album,
        cover: cover,
        updateCover: updateCover,
        coverSaveTarget: coverSaveTarget,
      );
    }
    return super.applyOnlineMetadata(
      file,
      title: title,
      trackArtist: trackArtist,
      album: album,
      cover: cover,
      updateCover: updateCover,
      coverSaveTarget: coverSaveTarget,
    );
  }

  @override
  Future<void> updateMetadata(
    AudioFile file, {
    required String title,
    required String trackArtist,
    required String albumArtist,
    required String album,
    required String trackNumber,
    required String trackTotal,
    required String year,
    required String genre,
    required String comment,
    String? language,
    int? discNumber,
    int? discTotal,
    double? bpm,
    String? lyrics,
    String? composer,
    String? lyricist,
    String? publisher,
    Map<String, String>? customTags,
    bool updateCover = false,
    CoverImageData? cover,
  }) async {
    updateCallCount++;
    lastCapturedUpdate = _CapturedUpdate(
      title: title,
      trackArtist: trackArtist,
      albumArtist: albumArtist,
      album: album,
      trackNumber: trackNumber,
      trackTotal: trackTotal,
      year: year,
      genre: genre,
      comment: comment,
      discNumber: discNumber,
      discTotal: discTotal,
      bpm: bpm,
      lyrics: lyrics,
      composer: composer,
      lyricist: lyricist,
      publisher: publisher,
      customTags: customTags,
      updateCover: updateCover,
      cover: cover,
    );
  }
}

AudioFile _createTestFile(
  String path, {
  String title = 'Old Title',
  String artist = 'Old Artist',
  String album = 'Old Album',
  String albumArtist = 'Album Artist',
  Duration? duration = const Duration(seconds: 210),
  ProcessingStatus status = ProcessingStatus.success,
  String? errorMessage,
}) {
  final metadata = AudioMetadata(file: File(path))
    ..title = title
    ..artist = artist
    ..album = album
    ..trackNumber = 3
    ..trackTotal = 12
    ..year = DateTime(2020)
    ..genres = ['Pop']
    ..duration = duration;
  return AudioFile(
    path: path,
    extension: '.flac',
    size: 1024,
    modified: DateTime(2025, 1, 1),
    metadata: metadata,
    tagTrackArtist: artist,
    tagAlbumArtist: albumArtist,
    comment: 'keep comment',
    discNumber: 1,
    discTotal: 2,
    bpm: 120.5,
    lyrics: '[00:01.00]keep lyrics',
    composer: 'Composer A',
    lyricist: 'Lyricist B',
    publisher: 'Publisher C',
    customTags: {'ISRC': 'US1234567890'},
    status: status,
    errorMessage: errorMessage,
  );
}

Widget _wrapWithApp(
  Widget child, {
  required AudioProvider provider,
  Locale locale = const Locale('zh'),
}) {
  return ChangeNotifierProvider<AudioProvider>.value(
    value: provider,
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

Finder _fieldCheckbox(String label) {
  return find.descendant(
    of: find
        .ancestor(of: find.text(label), matching: find.byType(InkWell))
        .first,
    matching: find.byType(Checkbox),
  );
}

void main() {
  group('AudioProvider online metadata invariants', () {
    test(
      'formatCandidateTrackArtist uses round-trip split delimiter, never filename separator',
      () {
        final provider = AudioProvider();
        addTearDown(provider.dispose);

        // Default artistSeparator is '_' for filenames, but tag writeback uses '; '.
        expect(provider.artistSeparator, '_');
        expect(
          provider.formatCandidateTrackArtist(['Jay Chou', 'A-Mei']),
          'Jay Chou; A-Mei',
        );

        // If user removes ';' from split delimiters and leaves '/', adapt to ' / '.
        provider.setArtistSplitDelimiters(['/']);
        expect(
          provider.formatCandidateTrackArtist(['Jay Chou', 'A-Mei']),
          'Jay Chou / A-Mei',
        );

        // Alphanumeric delimiters are space-padded so ArtistNameService splits them back.
        provider.setArtistSplitDelimiters(['feat.']);
        expect(
          provider.formatCandidateTrackArtist(['Jay Chou', 'A-Mei']),
          'Jay Chou feat. A-Mei',
        );

        // Punctuation delimiters are preferred over alphanumeric delimiters.
        provider.setArtistSplitDelimiters(['feat.', '/']);
        expect(
          provider.formatCandidateTrackArtist(['Jay Chou', 'A-Mei']),
          'Jay Chou / A-Mei',
        );
      },
    );

    test(
      'buildInitialOnlineSearchKeyword and buildOnlineSearchQuery handle tagged and untagged files',
      () {
        final provider = AudioProvider();
        addTearDown(provider.dispose);

        final tagged = _createTestFile(
          'C:/music/01.flac',
          title: '晴天',
          artist: '周杰伦',
          album: '叶惠美',
        );
        expect(provider.buildInitialOnlineSearchKeyword(tagged), '晴天 周杰伦');
        final structured = provider.buildOnlineSearchQuery(tagged);
        expect(structured.hasStructuredMetadata, isTrue);
        expect(structured.title, '晴天');
        expect(structured.artists, ['周杰伦']);
        expect(structured.durationMs, 210000);

        final untagged = _createTestFile(
          'C:/music/周杰伦 - 晴天.flac',
          title: '',
          artist: '',
          album: '',
        );
        expect(provider.buildInitialOnlineSearchKeyword(untagged), '周杰伦 - 晴天');
        final filenameQuery = provider.buildOnlineSearchQuery(untagged);
        expect(filenameQuery.hasStructuredMetadata, isFalse);
        expect(filenameQuery.isCustomKeyword, isTrue);
        expect(filenameQuery.keyword, '周杰伦 - 晴天');
      },
    );

    test(
      'applyOnlineMetadata preserves untouched fields and refuses cover wipe on read error',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('bragimint_om_');
        addTearDown(() => tempDir.delete(recursive: true));
        final audioPath = '${tempDir.path}${Platform.pathSeparator}song.flac';
        await File(audioPath).writeAsBytes(const [0, 1, 2, 3]);

        final file = _createTestFile(audioPath);

        // When AudioTags.read throws and updateCover is false, fail loudly instead of wiping cover.
        final failingReadProvider = _FakeOnlineAudioProvider(
          readExistingTag: (_) => throw const FileSystemException('locked'),
        );
        addTearDown(failingReadProvider.dispose);
        // Register via addFiles so applyOnlineMetadata recognizes the tracked item.
        await failingReadProvider.addFiles([audioPath]);
        final trackedFile = failingReadProvider.files.isNotEmpty
            ? failingReadProvider.files.first
            : file;

        await expectLater(
          failingReadProvider.applyOnlineMetadata(
            trackedFile,
            title: 'New Title',
            updateCover: false,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(failingReadProvider.updateCallCount, 0);

        // When existing tag reads cleanly, untouched fields are preserved verbatim.
        final existingDiskTag = at.Tag(
          title: 'Disk Title',
          trackArtist: 'Disk Artist',
          albumArtist: 'Disk Album Artist',
          album: 'Disk Album',
          trackNumber: 7,
          trackTotal: 14,
          discNumber: 2,
          discTotal: 3,
          year: 2023,
          genre: 'Jazz',
          bpm: 98.5,
          lyrics: '[00:02.00]disk lyrics',
          pictures: const [],
        );
        final okProvider = _FakeOnlineAudioProvider(
          readExistingTag: (_) async => existingDiskTag,
        );
        addTearDown(okProvider.dispose);
        await okProvider.addFiles([audioPath]);
        final okFile = okProvider.files.first
          ..rawTagTrackArtists = ['Multi Artist 1', 'Multi Artist 2']
          ..rawTagAlbumArtists = ['Album Artist 1', 'Album Artist 2']
          ..comment = 'Session Comment'
          ..composer = 'Comp'
          ..lyricist = 'Lyr'
          ..publisher = 'Pub'
          ..customTags = {'TAG1': 'VAL1'};

        // Passing updateCover: true with cover: null must NOT wipe cover.
        final noOp = await okProvider.applyOnlineMetadata(
          okFile,
          updateCover: true,
          cover: null,
        );
        expect(noOp, isFalse);
        expect(okProvider.updateCallCount, 0);

        // Title-only write preserves multi-value trackArtist AND albumArtist
        // even though audiotags' existingDiskTag returned single-value strings.
        final applied = await okProvider.applyOnlineMetadata(
          okFile,
          title: 'Matched Title',
          trackArtist: null,
          album: null, // Unchecked -> preserve disk album!
          updateCover: false,
        );
        expect(applied, isTrue);
        final captured = okProvider.lastCapturedUpdate!;
        expect(captured.title, 'Matched Title');
        expect(captured.trackArtist, 'Multi Artist 1; Multi Artist 2');
        expect(captured.album, 'Disk Album');
        expect(captured.albumArtist, 'Album Artist 1; Album Artist 2');
        expect(captured.trackNumber, '7');
        expect(captured.trackTotal, '14');
        expect(captured.discNumber, 2);
        expect(captured.discTotal, 3);
        expect(captured.year, '2023');
        expect(captured.genre, 'Jazz');
        expect(captured.bpm, 98.5);
        expect(captured.lyrics, '[00:02.00]disk lyrics');
        expect(captured.comment, 'Session Comment');
        expect(captured.composer, 'Comp');
        expect(captured.lyricist, 'Lyr');
        expect(captured.publisher, 'Pub');
        expect(captured.customTags, {'TAG1': 'VAL1'});
        expect(captured.updateCover, isFalse);
        expect(captured.cover, isNull);

        // Concurrent applyOnlineMetadata calls do not interleave.
        final slowRead = Completer<at.Tag?>();
        final slowProvider = _FakeOnlineAudioProvider(
          readExistingTag: (_) => slowRead.future,
        );
        addTearDown(slowProvider.dispose);
        await slowProvider.addFiles([audioPath]);
        final slowFile = slowProvider.files.first;

        final firstCall = slowProvider.applyOnlineMetadata(
          slowFile,
          title: 'First',
        );
        final secondCall = slowProvider.applyOnlineMetadata(
          slowFile,
          title: 'Second',
        );
        expect(await secondCall, isFalse);
        slowRead.complete(existingDiskTag);
        expect(await firstCall, isTrue);
        expect(slowProvider.updateCallCount, 1);
        expect(slowProvider.lastCapturedUpdate!.title, 'First');
      },
    );
  });

  group('MetadataSearchDialog flows', () {
    testWidgets(
      'auto-searches, respects user unchecking cover while loading, filters client-side, and applies',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/demo.flac');
        final coverCompleter = Completer<CoverImageData?>();

        const neteaseCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.netease,
          id: 'n1',
          title: 'Matched Song',
          artists: ['Artist A', 'Artist B'],
          album: 'Matched Album',
          durationMs: 210000,
          coverUrl: 'https://example.com/n1.png',
        );
        const itunesCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.itunes,
          id: 'i1',
          title: 'iTunes Song',
          artists: ['Artist A'],
          album: 'iTunes Album',
          durationMs: 210000,
          coverUrl: 'https://example.com/i1.png',
        );
        const deezerCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.deezer,
          id: 'd1',
          title: 'Deezer Song',
          artists: ['Artist DZ'],
          album: 'Deezer Album',
          coverUrl: 'https://example.com/d1.png',
        );

        String? appliedTitle;
        String? appliedArtist;
        String? appliedAlbum;
        bool? appliedUpdateCover;

        final provider = _FakeOnlineAudioProvider(
          onSearch: (_, _, sources) async {
            final set = sources ?? const {};
            final results = <MetadataMatchResult>[
              if (set.contains(MetadataSourceId.netease))
                const MetadataMatchResult(
                  candidate: neteaseCandidate,
                  score: 0.96,
                ),
              if (set.contains(MetadataSourceId.itunes))
                const MetadataMatchResult(
                  candidate: itunesCandidate,
                  score: 0.85,
                ),
              if (set.contains(MetadataSourceId.deezer))
                const MetadataMatchResult(
                  candidate: deezerCandidate,
                  score: 0.90,
                ),
            ];
            return MetadataSearchOutcome(
              results: results,
              totalSourceCount: set.length,
              failedSourceCount: 0,
            );
          },
          onFetchCover: (candidate) {
            if (candidate.id == 'n1') return coverCompleter.future;
            return Future.value(CoverImageService.inspectBytes(_samplePng));
          },
          onApply:
              (
                _, {
                String? title,
                String? trackArtist,
                String? album,
                CoverImageData? cover,
                bool updateCover = false,
                CoverSaveTarget coverSaveTarget = CoverSaveTarget.embedded,
              }) async {
                appliedTitle = title;
                appliedArtist = trackArtist;
                appliedAlbum = album;
                appliedUpdateCover = updateCover;
                return true;
              },
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        // Pump initial search (cover for n1 is still pending).
        await tester.pump();
        await tester.pump();

        expect(find.text('Matched Song'), findsWidgets);
        expect(find.text('iTunes Song'), findsOneWidget);
        expect(find.text('Deezer Song'), findsNothing);
        for (final uncheckedLabel in const [
          '咪咕音乐',
          '千千音乐',
          'JOOX',
          '酷我音乐',
          'Deezer',
        ]) {
          final chip = tester.widget<FilterChip>(
            find.widgetWithText(FilterChip, uncheckedLabel),
          );
          expect(
            chip.selected,
            isFalse,
            reason: '$uncheckedLabel should default unchecked',
          );
        }

        // Apply must stay disabled while cover is still loading and checked.
        final applyButtonWhileLoading = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, '应用并保存'),
        );
        expect(applyButtonWhileLoading.onPressed, isNull);

        // User unchecks "同时写入封面" while cover is still loading -> Apply enables!
        await tester.tap(find.text('同时写入封面'));
        await tester.pump();

        final applyButtonAfterUncheck = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, '应用并保存'),
        );
        expect(applyButtonAfterUncheck.onPressed, isNotNull);

        // Now complete cover download — user's uncheck MUST remain respected!
        coverCompleter.complete(CoverImageService.inspectBytes(_samplePng));
        await tester.pumpAndSettle();

        final coverCheckbox = tester.widget<CheckboxListTile>(
          find.byType(CheckboxListTile),
        );
        expect(coverCheckbox.value, isFalse);

        // Toggling NetEase OFF filters client-side with ZERO extra search calls
        // and switches selection automatically to iTunes candidate.
        final callsBeforeToggleOff = provider.searchCalls.length;
        await tester.tap(find.widgetWithText(FilterChip, '网易云音乐'));
        await tester.pumpAndSettle();
        expect(provider.searchCalls.length, callsBeforeToggleOff);
        expect(find.text('Matched Song'), findsNothing);
        expect(find.text('iTunes Song'), findsWidgets);

        // Toggling Deezer ON incrementally fetches ONLY deezer.
        await tester.tap(find.widgetWithText(FilterChip, 'Deezer'));
        await tester.pumpAndSettle();
        expect(provider.searchCalls.length, callsBeforeToggleOff + 1);
        expect(provider.searchCalls.last, {MetadataSourceId.deezer});
        expect(find.text('Deezer Song'), findsOneWidget);

        // Apply selected candidate (iTunes Song) with cover still unchecked.
        await tester.tap(find.text('应用并保存'));
        await tester.pumpAndSettle();

        expect(appliedTitle, 'iTunes Song');
        expect(appliedArtist, 'Artist A');
        expect(appliedAlbum, 'iTunes Album');
        expect(appliedUpdateCover, isFalse);
        expect(find.text('已写入在线元数据：iTunes Song'), findsOneWidget);
      },
    );

    testWidgets(
      'shows all-failed state and stays overflow-free at narrow 640px English viewport',
      (tester) async {
        tester.view.physicalSize = const Size(640, 620);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/narrow.flac');
        final provider = _FakeOnlineAudioProvider(
          onSearch: (_, _, sources) async => MetadataSearchOutcome(
            results: const [],
            totalSourceCount: sources?.length ?? 1,
            failedSourceCount: sources?.length ?? 1,
          ),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(
            MetadataSearchDialog(file: file),
            provider: provider,
            locale: const Locale('en'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'All selected sources failed. Check your network and try again',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'preserves user candidate selection when a slower source finishes later',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/slow_source.flac');
        final slowCompleter = Completer<MetadataSearchOutcome>();

        const fastCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.netease,
          id: 'fast',
          title: 'Fast Pick',
          artists: ['Artist Fast'],
          album: 'Fast Album',
        );
        const slowCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.musicbrainz,
          id: 'slow',
          title: 'Slow Top Score',
          artists: ['Artist Slow'],
          album: 'Slow Album',
        );

        final provider = _FakeOnlineAudioProvider(
          onSearch: (_, _, sources) {
            final set = sources ?? const {};
            if (set.contains(MetadataSourceId.musicbrainz)) {
              return slowCompleter.future;
            }
            if (set.contains(MetadataSourceId.netease)) {
              return Future.value(
                const MetadataSearchOutcome(
                  results: [
                    MetadataMatchResult(candidate: fastCandidate, score: 0.75),
                  ],
                  totalSourceCount: 1,
                  failedSourceCount: 0,
                ),
              );
            }
            return Future.value(
              const MetadataSearchOutcome(
                results: [],
                totalSourceCount: 1,
                failedSourceCount: 0,
              ),
            );
          },
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pump();
        await tester.pump();

        // User selects the fast candidate while MusicBrainz is still pending.
        await tester.tap(find.text('Fast Pick'));
        await tester.pump();
        expect(find.textContaining('Fast Album'), findsWidgets);

        // Now MusicBrainz returns a higher-scoring candidate; user's selection must NOT jump!
        slowCompleter.complete(
          const MetadataSearchOutcome(
            results: [
              MetadataMatchResult(candidate: slowCandidate, score: 0.99),
            ],
            totalSourceCount: 1,
            failedSourceCount: 0,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Slow Top Score'), findsOneWidget);
        expect(find.textContaining('Old Album → Fast Album'), findsOneWidget);
      },
    );

    testWidgets(
      'starts loading first candidate cover immediately when a fast source returns while a slow source is still pending, and shows unavailable (no retry) on 404',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/streaming.flac');
        final slowSourceCompleter = Completer<MetadataSearchOutcome>();
        final requestedCoverIds = <String>[];

        const firstCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.netease,
          id: 'fast-1',
          title: 'Fast First',
          artists: ['Artist A'],
          album: 'Album A',
          coverUrl: 'https://example.com/fast-1.png',
        );
        const secondCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.netease,
          id: 'fast-2',
          title: 'Fast Second',
          artists: ['Artist A'],
          album: 'Album B',
          coverUrl: 'https://example.com/fast-2.png',
        );

        final provider = _FakeOnlineAudioProvider(
          onSearch: (_, _, sources) {
            final set = sources ?? const {};
            if (set.contains(MetadataSourceId.musicbrainz)) {
              return slowSourceCompleter.future;
            }
            if (set.contains(MetadataSourceId.netease)) {
              return Future.value(
                const MetadataSearchOutcome(
                  results: [
                    MetadataMatchResult(candidate: firstCandidate, score: 0.92),
                    MetadataMatchResult(
                      candidate: secondCandidate,
                      score: 0.80,
                    ),
                  ],
                  totalSourceCount: 1,
                  failedSourceCount: 0,
                ),
              );
            }
            return Future.value(
              const MetadataSearchOutcome(
                results: [],
                totalSourceCount: 1,
                failedSourceCount: 0,
              ),
            );
          },
          onFetchCoverResult: (candidate) async {
            requestedCoverIds.add(candidate.id);
            if (candidate.id == 'fast-2') {
              return const CoverFetchResult.notFound();
            }
            return CoverFetchResult.loaded(
              CoverImageService.inspectBytes(_samplePng)!,
            );
          },
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pump();
        await tester.pump();

        // While MusicBrainz is STILL pending, ONLY the first candidate's cover
        // was requested and loaded; the second candidate's cover is NOT fetched yet.
        expect(requestedCoverIds, ['fast-1']);
        expect(find.textContaining('1 × 1'), findsOneWidget);

        // Clicking the second candidate triggers on-demand cover load; 404 shows
        // "unavailable" WITHOUT a Retry button.
        await tester.tap(find.text('Fast Second'));
        await tester.pump();
        await tester.pump();
        expect(requestedCoverIds, ['fast-1', 'fast-2']);
        expect(find.text('此候选暂无可用封面'), findsOneWidget);
        expect(find.text('重试'), findsNothing);

        slowSourceCompleter.complete(
          const MetadataSearchOutcome(
            results: [],
            totalSourceCount: 1,
            failedSourceCount: 0,
          ),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'toggling a previously failed source off and back on re-fetches only that source',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/retry_source.flac');
        var musicBrainzAttempts = 0;

        const neteaseCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.netease,
          id: 'ne-1',
          title: 'NetEase Pick',
          artists: ['Artist A'],
          album: 'Album A',
        );
        const mbCandidate = MetadataCandidate(
          sourceId: MetadataSourceId.musicbrainz,
          id: 'mb-1',
          title: 'MusicBrainz Recovered',
          artists: ['Artist A'],
          album: 'Album MB',
        );

        final provider = _FakeOnlineAudioProvider(
          onSearch: (_, _, sources) async {
            final set = sources ?? const {};
            if (set.contains(MetadataSourceId.musicbrainz)) {
              musicBrainzAttempts++;
              if (musicBrainzAttempts == 1) {
                return const MetadataSearchOutcome(
                  results: [],
                  totalSourceCount: 1,
                  failedSourceCount: 1,
                );
              }
              return const MetadataSearchOutcome(
                results: [
                  MetadataMatchResult(candidate: mbCandidate, score: 0.96),
                ],
                totalSourceCount: 1,
                failedSourceCount: 0,
              );
            }
            if (set.contains(MetadataSourceId.netease)) {
              return const MetadataSearchOutcome(
                results: [
                  MetadataMatchResult(candidate: neteaseCandidate, score: 0.85),
                ],
                totalSourceCount: 1,
                failedSourceCount: 0,
              );
            }
            return const MetadataSearchOutcome(
              results: [],
              totalSourceCount: 1,
              failedSourceCount: 0,
            );
          },
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        expect(musicBrainzAttempts, 1);
        expect(find.text('MusicBrainz Recovered'), findsNothing);
        expect(find.textContaining('1/5'), findsOneWidget);

        // Toggle MusicBrainz OFF, then back ON: must re-fetch ONLY MusicBrainz
        // instead of treating the failed attempt as cached.
        final callsBeforeRetry = provider.searchCalls.length;
        await tester.tap(find.widgetWithText(FilterChip, 'MusicBrainz'));
        await tester.pumpAndSettle();
        expect(provider.searchCalls.length, callsBeforeRetry);

        await tester.tap(find.widgetWithText(FilterChip, 'MusicBrainz'));
        await tester.pumpAndSettle();

        expect(musicBrainzAttempts, 2);
        expect(provider.searchCalls.length, callsBeforeRetry + 1);
        expect(provider.searchCalls.last, {MetadataSourceId.musicbrainz});
        expect(find.text('MusicBrainz Recovered'), findsOneWidget);
        expect(find.textContaining('1/5'), findsNothing);
      },
    );

    testWidgets(
      'online match forwards external-only cover save target and prompts before overwriting folder-shared sidecar',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/song.flac');
        CoverSaveTarget? capturedTarget;
        bool? capturedUpdateCover;
        String? capturedTitle;

        const candidate = MetadataCandidate(
          sourceId: MetadataSourceId.itunes,
          id: 'it-cover-only',
          title: 'Matched Title',
          artists: ['Artist A'],
          album: 'Album A',
          coverUrl: 'https://example.com/cover.png',
        );

        final provider =
            _FakeOnlineAudioProvider(
                initialFiles: [file],
                onSearch: (_, _, sources) async => MetadataSearchOutcome(
                  results: (sources?.contains(MetadataSourceId.itunes) ?? false)
                      ? const [
                          MetadataMatchResult(
                            candidate: candidate,
                            score: 0.95,
                          ),
                        ]
                      : const [],
                  totalSourceCount: 1,
                  failedSourceCount: 0,
                ),
                onApply:
                    (
                      _, {
                      String? title,
                      String? trackArtist,
                      String? album,
                      CoverImageData? cover,
                      bool updateCover = false,
                      CoverSaveTarget coverSaveTarget =
                          CoverSaveTarget.embedded,
                    }) async {
                      capturedTitle = title;
                      capturedUpdateCover = updateCover;
                      capturedTarget = coverSaveTarget;
                      return true;
                    },
              )
              ..existingSidecar = SidecarCoverInfo(
                path: 'C:/music/cover.png',
                fileName: 'cover.png',
                scope: SidecarCoverScope.folderShared,
                cover: CoverImageService.inspectBytes(_samplePng)!,
              );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        // Enable cover apply (defaults to unchecked when local sidecar exists),
        // switch cover destination to external-only ("仅外挂"), and uncheck text fields.
        await tester.tap(find.widgetWithText(CheckboxListTile, '同时写入封面'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ChoiceChip, '仅外挂'));
        await tester.pump();
        await tester.tap(find.text('标题'));
        await tester.tap(find.text('曲目艺术家'));
        await tester.tap(find.text('专辑'));
        await tester.pump();

        await tester.tap(find.text('应用并保存'));
        await tester.pumpAndSettle();

        // Folder-shared existing sidecar triggers confirmation dialog first.
        expect(find.text('确认修改目录共享封面？'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, '确认'));
        await tester.pumpAndSettle();

        expect(capturedTitle, isNull);
        expect(capturedUpdateCover, isTrue);
        expect(capturedTarget, CoverSaveTarget.sidecar);
        expect(provider.updateCallCount, 0);
      },
    );

    test(
      'AudioProvider.applyOnlineMetadata writes external-only cover to disk without rewriting audio tags',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'bragimint_online_sidecar_unit_',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final audioPath = p.join(tempDir.path, 'track.flac');
        await File(audioPath).writeAsBytes(const [0, 1, 2, 3]);

        final provider = AudioProvider();
        addTearDown(provider.dispose);
        await provider.addFiles([audioPath]);
        final managedFile = provider.files.single;
        final cover = CoverImageService.inspectBytes(_samplePng)!;

        final applied = await provider.applyOnlineMetadata(
          managedFile,
          cover: cover,
          updateCover: true,
          coverSaveTarget: CoverSaveTarget.sidecar,
        );
        expect(applied, isTrue);
        final written = File(p.join(tempDir.path, 'cover.png'));
        expect(await written.exists(), isTrue);
        expect(await written.readAsBytes(), orderedEquals(_samplePng));
        expect(
          await File(audioPath).readAsBytes(),
          orderedEquals(const [0, 1, 2, 3]),
        );
      },
    );

    testWidgets(
      'unchecks tag fields that already match the current metadata and disables apply',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/same_tags.flac');
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, _) async => const MetadataSearchOutcome(
            results: [
              MetadataMatchResult(
                candidate: MetadataCandidate(
                  sourceId: MetadataSourceId.netease,
                  id: 'same',
                  title: 'Old Title',
                  artists: ['Old Artist'],
                  album: 'Old Album',
                ),
                score: 1.0,
              ),
            ],
            totalSourceCount: 1,
            failedSourceCount: 0,
          ),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        for (final label in const ['标题', '曲目艺术家', '专辑']) {
          final checkbox = tester.widget<Checkbox>(_fieldCheckbox(label));
          expect(
            checkbox.value,
            isFalse,
            reason: '$label already matches the current metadata',
          );
        }

        final applyButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, '应用并保存'),
        );
        expect(applyButton.onPressed, isNull);
      },
    );

    testWidgets(
      'defaults each tag field independently based on whether it differs from current metadata',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/mixed_tags.flac');
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, _) async => const MetadataSearchOutcome(
            results: [
              MetadataMatchResult(
                candidate: MetadataCandidate(
                  sourceId: MetadataSourceId.netease,
                  id: 'mixed',
                  title: 'Old Title',
                  artists: ['New Artist'],
                  album: 'Old Album',
                ),
                score: 1.0,
              ),
            ],
            totalSourceCount: 1,
            failedSourceCount: 0,
          ),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        expect(tester.widget<Checkbox>(_fieldCheckbox('标题')).value, isFalse);
        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isTrue);
        expect(tester.widget<Checkbox>(_fieldCheckbox('专辑')).value, isFalse);

        final applyButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, '应用并保存'),
        );
        expect(applyButton.onPressed, isNotNull);
      },
    );

    testWidgets(
      'treats equivalent artist lists as unchanged when custom split delimiters change the display separator',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile(
          'C:/music/custom_separator.flac',
          artist: 'Old Artist; Second Artist',
        );
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, _) async => const MetadataSearchOutcome(
            results: [
              MetadataMatchResult(
                candidate: MetadataCandidate(
                  sourceId: MetadataSourceId.netease,
                  id: 'custom-separator',
                  title: 'Old Title',
                  artists: ['Old Artist', 'Second Artist'],
                  album: 'Old Album',
                ),
                score: 1.0,
              ),
            ],
            totalSourceCount: 1,
            failedSourceCount: 0,
          ),
        )..setArtistSplitDelimiters(const ['/']);
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isFalse);
        expect(
          find.text('Old Artist / Second Artist → Old Artist / Second Artist'),
          findsOneWidget,
        );

        final applyButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, '应用并保存'),
        );
        expect(applyButton.onPressed, isNull);
      },
    );

    testWidgets(
      're-evaluates tag field checkboxes on candidate switch even after manual toggles',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/switch_candidates.flac');
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, enabledSources) async {
            if (enabledSources == null ||
                !enabledSources.contains(MetadataSourceId.netease)) {
              return const MetadataSearchOutcome(
                results: [],
                totalSourceCount: 1,
                failedSourceCount: 0,
              );
            }
            return const MetadataSearchOutcome(
              results: [
                MetadataMatchResult(
                  candidate: MetadataCandidate(
                    sourceId: MetadataSourceId.netease,
                    id: 'cand-1',
                    title: 'Old Title',
                    artists: ['Artist B'],
                    album: 'Old Album',
                  ),
                  score: 1.0,
                ),
                MetadataMatchResult(
                  candidate: MetadataCandidate(
                    sourceId: MetadataSourceId.netease,
                    id: 'cand-2',
                    title: 'New Title',
                    artists: ['Old Artist'],
                    album: 'New Album',
                  ),
                  score: 0.9,
                ),
              ],
              totalSourceCount: 1,
              failedSourceCount: 0,
            );
          },
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        // Candidate 1: only artist differs.
        expect(tester.widget<Checkbox>(_fieldCheckbox('标题')).value, isFalse);
        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isTrue);
        expect(tester.widget<Checkbox>(_fieldCheckbox('专辑')).value, isFalse);

        // Manually override title and artist on Candidate 1.
        await tester.tap(_fieldCheckbox('标题'));
        await tester.tap(_fieldCheckbox('曲目艺术家'));
        await tester.pump();
        expect(tester.widget<Checkbox>(_fieldCheckbox('标题')).value, isTrue);
        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isFalse);

        // Switching to Candidate 2 recomputes all field defaults from diff.
        await tester.tap(find.text('New Title'));
        await tester.pumpAndSettle();
        expect(tester.widget<Checkbox>(_fieldCheckbox('标题')).value, isTrue);
        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isFalse);
        expect(tester.widget<Checkbox>(_fieldCheckbox('专辑')).value, isTrue);

        // Switching back to Candidate 1 recomputes again rather than keeping stale overrides.
        await tester.tap(find.text('Old Title').first);
        await tester.pumpAndSettle();
        expect(tester.widget<Checkbox>(_fieldCheckbox('标题')).value, isFalse);
        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isTrue);
        expect(tester.widget<Checkbox>(_fieldCheckbox('专辑')).value, isFalse);
      },
    );

    testWidgets(
      'guards apply against re-entrancy during sidecar lookup and restores state on shared-cover cancel',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/reentrancy.flac');
        final sidecarCompleter = Completer<SidecarCoverInfo?>();
        var applySidecarLookupCount = 0;
        var applyCount = 0;
        var initialDetectionDone = false;

        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, enabledSources) async {
            if (enabledSources == null ||
                !enabledSources.contains(MetadataSourceId.netease)) {
              return const MetadataSearchOutcome(
                results: [],
                totalSourceCount: 1,
                failedSourceCount: 0,
              );
            }
            return const MetadataSearchOutcome(
              results: [
                MetadataMatchResult(
                  candidate: MetadataCandidate(
                    sourceId: MetadataSourceId.netease,
                    id: 'sidecar-check',
                    title: 'New Title',
                    artists: ['Old Artist'],
                    album: 'Old Album',
                    coverUrl: 'https://example.com/cover.png',
                  ),
                  score: 1.0,
                ),
              ],
              totalSourceCount: 1,
              failedSourceCount: 0,
            );
          },
          onLoadSidecarCover: (_) {
            if (!initialDetectionDone) {
              initialDetectionDone = true;
              return Future.value(null);
            }
            applySidecarLookupCount++;
            return sidecarCompleter.future;
          },
          onApply:
              (
                _, {
                String? title,
                String? trackArtist,
                String? album,
                CoverImageData? cover,
                bool updateCover = false,
                CoverSaveTarget coverSaveTarget = CoverSaveTarget.embedded,
              }) async {
                applyCount++;
                return true;
              },
        )..setCoverSaveTarget(CoverSaveTarget.sidecar);
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        final applyFinder = find.widgetWithText(FilledButton, '应用并保存');
        await tester.tap(applyFinder);
        await tester.pump();

        // Button must already be disabled while awaiting loadSidecarCover.
        expect(tester.widget<FilledButton>(applyFinder).onPressed, isNull);
        expect(applySidecarLookupCount, 1);

        // Second tap must not re-enter.
        await tester.tap(applyFinder, warnIfMissed: false);
        await tester.pump();
        expect(applySidecarLookupCount, 1);

        // Complete with a folder-shared sidecar and cancel the confirm dialog.
        sidecarCompleter.complete(
          SidecarCoverInfo(
            path: 'C:/music/cover.png',
            fileName: 'cover.png',
            scope: SidecarCoverScope.folderShared,
            cover: CoverImageService.inspectBytes(_samplePng)!,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.text('取消').last);
        await tester.pumpAndSettle();

        expect(applyCount, 0);
        expect(tester.widget<FilledButton>(applyFinder).onPressed, isNotNull);
      },
    );

    testWidgets(
      'pop-and-toast success SnackBar respects sidebar inset and uses existing track title when title is unchecked',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(BragiMintSnackBar.dismissCurrent);

        final file = _createTestFile(
          'C:/music/raw_filename_track.flac',
          title: 'Existing Song Title',
        );
        final navigation = NavigationController();
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, enabledSources) async {
            if (enabledSources == null ||
                !enabledSources.contains(MetadataSourceId.netease)) {
              return const MetadataSearchOutcome(
                results: [],
                totalSourceCount: 1,
                failedSourceCount: 0,
              );
            }
            return const MetadataSearchOutcome(
              results: [
                MetadataMatchResult(
                  candidate: MetadataCandidate(
                    sourceId: MetadataSourceId.netease,
                    id: 'artist-only',
                    title: 'Existing Song Title',
                    artists: ['Updated Artist'],
                    album: 'Old Album',
                  ),
                  score: 1.0,
                ),
              ],
              totalSourceCount: 1,
              failedSourceCount: 0,
            );
          },
          onApply:
              (
                _, {
                String? title,
                String? trackArtist,
                String? album,
                CoverImageData? cover,
                bool updateCover = false,
                CoverSaveTarget coverSaveTarget = CoverSaveTarget.embedded,
              }) async => true,
        );
        addTearDown(navigation.dispose);
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<NavigationController>.value(
                value: navigation,
              ),
              ChangeNotifierProvider<AudioProvider>.value(value: provider),
            ],
            child: MaterialApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => MetadataSearchDialog(file: file),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(tester.widget<Checkbox>(_fieldCheckbox('标题')).value, isFalse);
        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isTrue);

        await tester.tap(find.widgetWithText(FilledButton, '应用并保存'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // Toast should display existing track title rather than raw filename.
        final toastText = find.textContaining('Existing Song Title');
        expect(toastText, findsOneWidget);
        expect(find.textContaining('raw_filename_track.flac'), findsNothing);

        // Because coversWindow: false is passed on pop-and-toast, Positioned left inset matches sidebar width.
        final positioned = tester.widget<Positioned>(
          find.ancestor(of: toastText, matching: find.byType(Positioned)).first,
        );
        expect(positioned.left, AppConstants.sidebarExpandedWidth);
      },
    );

    testWidgets(
      'defaults cover checkbox to unchecked when track already has a local cover, while keeping preview',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final file = _createTestFile('C:/music/has_cover.flac');
        file.metadata!.pictures.add(
          Picture(
            Uint8List.fromList([1, 2, 3]),
            'image/png',
            PictureType.coverFront,
          ),
        );

        bool? capturedUpdateCover;
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, _) async => const MetadataSearchOutcome(
            results: [
              MetadataMatchResult(
                candidate: MetadataCandidate(
                  sourceId: MetadataSourceId.netease,
                  id: '1',
                  title: 'Song A',
                  artists: ['Artist A'],
                  album: 'Album A',
                  coverUrl: 'https://example.com/cover.png',
                ),
                score: 1.0,
              ),
            ],
            totalSourceCount: 1,
            failedSourceCount: 0,
          ),
          onApply:
              (
                _, {
                String? title,
                String? trackArtist,
                String? album,
                CoverImageData? cover,
                bool updateCover = false,
                CoverSaveTarget coverSaveTarget = CoverSaveTarget.embedded,
              }) async {
                capturedUpdateCover = updateCover;
                return true;
              },
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        final coverCheckbox = tester.widget<CheckboxListTile>(
          find.widgetWithText(CheckboxListTile, '同时写入封面'),
        );
        expect(coverCheckbox.value, isFalse);

        await tester.tap(find.text('应用并保存'));
        await tester.pumpAndSettle();

        expect(capturedUpdateCover, isFalse);
      },
    );

    testWidgets(
      'persists toggled metadata sources and cover save target onto AudioProvider',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final file = _createTestFile('C:/music/persist.flac');
        const candidate = MetadataCandidate(
          sourceId: MetadataSourceId.itunes,
          id: 'it-persist',
          title: 'Matched Title',
          artists: ['Artist A'],
          album: 'Album A',
          coverUrl: 'https://example.com/cover.png',
        );
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, sources) async => MetadataSearchOutcome(
            results: (sources?.contains(MetadataSourceId.itunes) ?? false)
                ? const [MetadataMatchResult(candidate: candidate, score: 0.95)]
                : const [],
            totalSourceCount: 1,
            failedSourceCount: 0,
          ),
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          _wrapWithApp(MetadataSearchDialog(file: file), provider: provider),
        );
        await tester.pumpAndSettle();

        // Enable Deezer (off by default) and switch cover target to '仅外挂'.
        await tester.tap(find.widgetWithText(FilterChip, 'Deezer'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, '仅外挂'));
        await tester.pump();

        expect(
          provider.metadataEnabledSources,
          contains(MetadataSourceId.deezer),
        );
        expect(provider.coverSaveTarget, CoverSaveTarget.sidecar);
      },
    );
  });
}
