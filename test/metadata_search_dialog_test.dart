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

import 'support/audio_fakes.dart';
import 'support/image_fixtures.dart';

const _withMusicBrainz = [
  ...AppConstants.defaultMetadataEnabledSources,
  MetadataSourceId.musicbrainz,
];

MetadataMatchResult _match(
  String id, {
  MetadataSourceId sourceId = MetadataSourceId.netease,
  String title = 'Old Title',
  List<String> artists = const ['Old Artist'],
  String album = 'Old Album',
  double score = 1.0,
  int? durationMs,
  String? coverUrl,
}) => MetadataMatchResult(
  candidate: MetadataCandidate(
    sourceId: sourceId,
    id: id,
    title: title,
    artists: artists,
    album: album,
    durationMs: durationMs,
    coverUrl: coverUrl,
  ),
  score: score,
);

MetadataSearchOutcome _outcome([
  List<MetadataMatchResult> results = const [],
  int total = 1,
  int failed = 0,
]) => MetadataSearchOutcome(
  results: results,
  totalSourceCount: total,
  failedSourceCount: failed,
);

class _FakeOnlineAudioProvider extends RecordingAudioProvider {
  _FakeOnlineAudioProvider({
    super.readExistingTag,
    this.onSearch,
    this.onFetchCover,
    this.onFetchCoverResult,
    this.onLoadSidecarCover,
    this.onApply,
    List<AudioFile>? initialFiles,
    List<MetadataSourceId>? enabledSources,
  }) : _injectedFiles = initialFiles {
    if (enabledSources != null) setMetadataEnabledSources(enabledSources);
  }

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
  SidecarCoverInfo? existingSidecar;

  @override
  Future<SidecarCoverInfo?> loadSidecarCover(AudioFile file) async =>
      onLoadSidecarCover != null ? onLoadSidecarCover!(file) : existingSidecar;

  @override
  Future<SidecarCoverInfo> saveSidecarCover(
    AudioFile file,
    CoverImageData cover, {
    String? existingSidecarPath,
  }) async {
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
    return onSearch != null
        ? onSearch!(file, customKeyword, enabledSources)
        : Future.value(_outcome());
  }

  @override
  Future<CoverFetchResult> fetchOnlineCoverResult(
    MetadataCandidate candidate,
  ) async {
    if (onFetchCoverResult != null) return onFetchCoverResult!(candidate);
    final cover = onFetchCover != null
        ? await onFetchCover!(candidate)
        : CoverImageService.inspectBytes(samplePngBytes);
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
  }) => onApply != null
      ? onApply!(
          file,
          title: title,
          trackArtist: trackArtist,
          album: album,
          cover: cover,
          updateCover: updateCover,
          coverSaveTarget: coverSaveTarget,
        )
      : super.applyOnlineMetadata(
          file,
          title: title,
          trackArtist: trackArtist,
          album: album,
          cover: cover,
          updateCover: updateCover,
          coverSaveTarget: coverSaveTarget,
        );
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

void _useViewport(WidgetTester tester, [Size size = const Size(1100, 800)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openDialog(
  WidgetTester tester,
  AudioFile file,
  AudioProvider provider, {
  Locale locale = const Locale('zh'),
  bool settle = true,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AudioProvider>.value(
      value: provider,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: MetadataSearchDialog(file: file)),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
}

Finder _fieldCheckbox(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first,
  matching: find.byType(Checkbox),
);

Finder get _applyButton => find.widgetWithText(FilledButton, '应用并保存');

bool _isApplyEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(_applyButton).onPressed != null;

void _expectFields(
  WidgetTester tester, {
  required bool title,
  required bool artist,
  required bool album,
}) {
  expect(tester.widget<Checkbox>(_fieldCheckbox('标题')).value, title);
  expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, artist);
  expect(tester.widget<Checkbox>(_fieldCheckbox('专辑')).value, album);
}

void main() {
  group('AudioProvider online metadata invariants', () {
    test(
      'formatCandidateTrackArtist uses round-trip split delimiter, never filename separator',
      () {
        final provider = AudioProvider();
        addTearDown(provider.dispose);

        expect(provider.artistSeparator, '_');
        expect(
          provider.formatCandidateTrackArtist(['Jay Chou', 'A-Mei']),
          'Jay Chou; A-Mei',
        );

        provider.setArtistSplitDelimiters(['/']);
        expect(
          provider.formatCandidateTrackArtist(['Jay Chou', 'A-Mei']),
          'Jay Chou / A-Mei',
        );

        provider.setArtistSplitDelimiters(['feat.']);
        expect(
          provider.formatCandidateTrackArtist(['Jay Chou', 'A-Mei']),
          'Jay Chou feat. A-Mei',
        );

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
        final audioPath = p.join(tempDir.path, 'song.flac');
        await File(audioPath).writeAsBytes(const [0, 1, 2, 3]);

        final file = _createTestFile(audioPath);

        // When AudioTags.read throws and updateCover is false, fail loudly instead of wiping cover.
        final failingReadProvider = _FakeOnlineAudioProvider(
          readExistingTag: (_) => throw const FileSystemException('locked'),
        );
        addTearDown(failingReadProvider.dispose);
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
        expect(
          await okProvider.applyOnlineMetadata(
            okFile,
            updateCover: true,
            cover: null,
          ),
          isFalse,
        );
        expect(okProvider.updateCallCount, 0);

        // Title-only write preserves multi-value trackArtist AND albumArtist.
        expect(
          await okProvider.applyOnlineMetadata(
            okFile,
            title: 'Matched Title',
            trackArtist: null,
            album: null,
            updateCover: false,
          ),
          isTrue,
        );
        final c = okProvider.lastUpdate!;
        expect(c.title, 'Matched Title');
        expect(c.trackArtist, 'Multi Artist 1; Multi Artist 2');
        expect(c.album, 'Disk Album');
        expect(c.albumArtist, 'Album Artist 1; Album Artist 2');
        expect(c.trackNumber, '7');
        expect(c.trackTotal, '14');
        expect(c.discNumber, 2);
        expect(c.discTotal, 3);
        expect(c.year, '2023');
        expect(c.genre, 'Jazz');
        expect(c.bpm, 98.5);
        expect(c.lyrics, '[00:02.00]disk lyrics');
        expect(c.comment, 'Session Comment');
        expect(c.composer, 'Comp');
        expect(c.lyricist, 'Lyr');
        expect(c.publisher, 'Pub');
        expect(c.customTags, {'TAG1': 'VAL1'});
        expect(c.updateCover, isFalse);
        expect(c.cover, isNull);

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
        expect(slowProvider.lastUpdate!.title, 'First');
      },
    );
  });

  group('MetadataSearchDialog flows', () {
    testWidgets(
      'auto-searches, respects user unchecking cover while loading, filters client-side, and applies',
      (tester) async {
        _useViewport(tester);
        final file = _createTestFile('C:/music/demo.flac');
        final coverCompleter = Completer<CoverImageData?>();
        String? appliedTitle, appliedArtist, appliedAlbum;
        bool? appliedUpdateCover;

        final provider = _FakeOnlineAudioProvider(
          onSearch: (_, _, sources) async {
            final set = sources ?? const {};
            return _outcome([
              if (set.contains(MetadataSourceId.netease))
                _match(
                  'n1',
                  title: 'Matched Song',
                  artists: const ['Artist A', 'Artist B'],
                  album: 'Matched Album',
                  durationMs: 210000,
                  coverUrl: 'https://example.com/n1.png',
                  score: 0.96,
                ),
              if (set.contains(MetadataSourceId.itunes))
                _match(
                  'i1',
                  sourceId: MetadataSourceId.itunes,
                  title: 'iTunes Song',
                  artists: const ['Artist A'],
                  album: 'iTunes Album',
                  durationMs: 210000,
                  coverUrl: 'https://example.com/i1.png',
                  score: 0.85,
                ),
              if (set.contains(MetadataSourceId.deezer))
                _match(
                  'd1',
                  sourceId: MetadataSourceId.deezer,
                  title: 'Deezer Song',
                  artists: const ['Artist DZ'],
                  album: 'Deezer Album',
                  coverUrl: 'https://example.com/d1.png',
                  score: 0.90,
                ),
            ], set.length);
          },
          onFetchCover: (candidate) => candidate.id == 'n1'
              ? coverCompleter.future
              : Future.value(CoverImageService.inspectBytes(samplePngBytes)),
          onApply:
              (
                _, {
                title,
                trackArtist,
                album,
                cover,
                updateCover = false,
                coverSaveTarget = CoverSaveTarget.embedded,
              }) async {
                appliedTitle = title;
                appliedArtist = trackArtist;
                appliedAlbum = album;
                appliedUpdateCover = updateCover;
                return true;
              },
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider, settle: false);

        expect(find.text('Matched Song'), findsWidgets);
        expect(find.text('iTunes Song'), findsOneWidget);
        expect(find.text('Deezer Song'), findsNothing);
        for (final label in const ['咪咕音乐', '千千音乐', 'JOOX', '酷我音乐', 'Deezer']) {
          final chip = tester.widget<FilterChip>(
            find.widgetWithText(FilterChip, label),
          );
          expect(chip.selected, isFalse, reason: '$label should default off');
        }

        expect(_isApplyEnabled(tester), isFalse);
        await tester.tap(find.text('同时写入封面'));
        await tester.pump();
        expect(_isApplyEnabled(tester), isTrue);

        coverCompleter.complete(CoverImageService.inspectBytes(samplePngBytes));
        await tester.pumpAndSettle();
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isFalse,
        );

        final callsBeforeToggleOff = provider.searchCalls.length;
        await tester.tap(find.widgetWithText(FilterChip, '网易云音乐'));
        await tester.pumpAndSettle();
        expect(provider.searchCalls.length, callsBeforeToggleOff);
        expect(find.text('Matched Song'), findsNothing);
        expect(find.text('iTunes Song'), findsWidgets);

        await tester.tap(find.widgetWithText(FilterChip, 'Deezer'));
        await tester.pumpAndSettle();
        expect(provider.searchCalls.length, callsBeforeToggleOff + 1);
        expect(provider.searchCalls.last, {MetadataSourceId.deezer});
        expect(find.text('Deezer Song'), findsOneWidget);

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
        _useViewport(tester, const Size(640, 620));
        final file = _createTestFile('C:/music/narrow.flac');
        final provider = _FakeOnlineAudioProvider(
          onSearch: (_, _, sources) async =>
              _outcome(const [], sources?.length ?? 1, sources?.length ?? 1),
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider, locale: const Locale('en'));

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
        _useViewport(tester);
        final file = _createTestFile('C:/music/slow_source.flac');
        final slowCompleter = Completer<MetadataSearchOutcome>();
        final provider = _FakeOnlineAudioProvider(
          enabledSources: _withMusicBrainz,
          onSearch: (_, _, sources) {
            final set = sources ?? const {};
            if (set.contains(MetadataSourceId.musicbrainz)) {
              return slowCompleter.future;
            }
            if (set.contains(MetadataSourceId.netease)) {
              return Future.value(
                _outcome([
                  _match(
                    'fast',
                    title: 'Fast Pick',
                    artists: const ['Artist Fast'],
                    album: 'Fast Album',
                    score: 0.75,
                  ),
                ]),
              );
            }
            return Future.value(_outcome());
          },
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider, settle: false);

        await tester.tap(find.text('Fast Pick'));
        await tester.pump();
        expect(find.textContaining('Fast Album'), findsWidgets);

        slowCompleter.complete(
          _outcome([
            _match(
              'slow',
              sourceId: MetadataSourceId.musicbrainz,
              title: 'Slow Top Score',
              artists: const ['Artist Slow'],
              album: 'Slow Album',
              score: 0.99,
            ),
          ]),
        );
        await tester.pumpAndSettle();

        expect(find.text('Slow Top Score'), findsOneWidget);
        expect(find.textContaining('Old Album → Fast Album'), findsOneWidget);
      },
    );

    testWidgets(
      'starts loading first candidate cover immediately when a fast source returns while a slow source is still pending, and shows unavailable (no retry) on 404',
      (tester) async {
        _useViewport(tester);
        final file = _createTestFile('C:/music/streaming.flac');
        final slowSourceCompleter = Completer<MetadataSearchOutcome>();
        final requestedCoverIds = <String>[];
        final provider = _FakeOnlineAudioProvider(
          enabledSources: _withMusicBrainz,
          onSearch: (_, _, sources) {
            final set = sources ?? const {};
            if (set.contains(MetadataSourceId.musicbrainz)) {
              return slowSourceCompleter.future;
            }
            if (set.contains(MetadataSourceId.netease)) {
              return Future.value(
                _outcome([
                  _match(
                    'fast-1',
                    title: 'Fast First',
                    artists: const ['Artist A'],
                    album: 'Album A',
                    coverUrl: 'https://example.com/fast-1.png',
                    score: 0.92,
                  ),
                  _match(
                    'fast-2',
                    title: 'Fast Second',
                    artists: const ['Artist A'],
                    album: 'Album B',
                    coverUrl: 'https://example.com/fast-2.png',
                    score: 0.80,
                  ),
                ]),
              );
            }
            return Future.value(_outcome());
          },
          onFetchCoverResult: (candidate) async {
            requestedCoverIds.add(candidate.id);
            return candidate.id == 'fast-2'
                ? const CoverFetchResult.notFound()
                : CoverFetchResult.loaded(
                    CoverImageService.inspectBytes(samplePngBytes)!,
                  );
          },
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider, settle: false);

        expect(requestedCoverIds, ['fast-1']);
        expect(find.textContaining('1 × 1'), findsOneWidget);

        await tester.tap(find.text('Fast Second'));
        await tester.pump();
        await tester.pump();
        expect(requestedCoverIds, ['fast-1', 'fast-2']);
        expect(find.text('此候选暂无可用封面'), findsOneWidget);
        expect(find.text('重试'), findsNothing);

        slowSourceCompleter.complete(_outcome());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'toggling a previously failed source off and back on re-fetches only that source',
      (tester) async {
        _useViewport(tester);
        final file = _createTestFile('C:/music/retry_source.flac');
        var musicBrainzAttempts = 0;
        final provider = _FakeOnlineAudioProvider(
          enabledSources: _withMusicBrainz,
          onSearch: (_, _, sources) async {
            final set = sources ?? const {};
            if (set.contains(MetadataSourceId.musicbrainz)) {
              musicBrainzAttempts++;
              return musicBrainzAttempts == 1
                  ? _outcome(const [], 1, 1)
                  : _outcome([
                      _match(
                        'mb-1',
                        sourceId: MetadataSourceId.musicbrainz,
                        title: 'MusicBrainz Recovered',
                        artists: const ['Artist A'],
                        album: 'Album MB',
                        score: 0.96,
                      ),
                    ]);
            }
            if (set.contains(MetadataSourceId.netease)) {
              return _outcome([
                _match(
                  'ne-1',
                  title: 'NetEase Pick',
                  artists: const ['Artist A'],
                  album: 'Album A',
                  score: 0.85,
                ),
              ]);
            }
            return _outcome();
          },
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

        expect(musicBrainzAttempts, 1);
        expect(find.text('MusicBrainz Recovered'), findsNothing);
        expect(find.textContaining('1/5'), findsOneWidget);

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
        _useViewport(tester);
        final file = _createTestFile('C:/music/song.flac');
        CoverSaveTarget? capturedTarget;
        bool? capturedUpdateCover;
        String? capturedTitle;

        final provider =
            _FakeOnlineAudioProvider(
                initialFiles: [file],
                onSearch: (_, _, sources) async => _outcome([
                  if (sources?.contains(MetadataSourceId.itunes) ?? false)
                    _match(
                      'it-cover-only',
                      sourceId: MetadataSourceId.itunes,
                      title: 'Matched Title',
                      artists: const ['Artist A'],
                      album: 'Album A',
                      coverUrl: 'https://example.com/cover.png',
                      score: 0.95,
                    ),
                ]),
                onApply:
                    (
                      _, {
                      title,
                      trackArtist,
                      album,
                      cover,
                      updateCover = false,
                      coverSaveTarget = CoverSaveTarget.embedded,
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
                cover: CoverImageService.inspectBytes(samplePngBytes)!,
              );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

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
        final cover = CoverImageService.inspectBytes(samplePngBytes)!;

        expect(
          await provider.applyOnlineMetadata(
            provider.files.single,
            cover: cover,
            updateCover: true,
            coverSaveTarget: CoverSaveTarget.sidecar,
          ),
          isTrue,
        );
        final written = File(p.join(tempDir.path, 'cover.png'));
        expect(await written.exists(), isTrue);
        expect(await written.readAsBytes(), orderedEquals(samplePngBytes));
        expect(
          await File(audioPath).readAsBytes(),
          orderedEquals(const [0, 1, 2, 3]),
        );
      },
    );

    testWidgets(
      'unchecks tag fields that already match the current metadata and disables apply',
      (tester) async {
        _useViewport(tester);
        final file = _createTestFile('C:/music/same_tags.flac');
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, _) async => _outcome([_match('same')]),
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

        _expectFields(tester, title: false, artist: false, album: false);
        expect(_isApplyEnabled(tester), isFalse);
      },
    );

    testWidgets(
      'defaults each tag field independently based on whether it differs from current metadata',
      (tester) async {
        _useViewport(tester);
        final file = _createTestFile('C:/music/mixed_tags.flac');
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, _) async => _outcome([
            _match('mixed', artists: const ['New Artist']),
          ]),
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

        _expectFields(tester, title: false, artist: true, album: false);
        expect(_isApplyEnabled(tester), isTrue);
      },
    );

    testWidgets(
      'treats equivalent artist lists as unchanged when custom split delimiters change the display separator',
      (tester) async {
        _useViewport(tester);
        final file = _createTestFile(
          'C:/music/custom_separator.flac',
          artist: 'Old Artist; Second Artist',
        );
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, _) async => _outcome([
            _match(
              'custom-separator',
              artists: const ['Old Artist', 'Second Artist'],
            ),
          ]),
        )..setArtistSplitDelimiters(const ['/']);
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isFalse);
        expect(
          find.text('Old Artist / Second Artist → Old Artist / Second Artist'),
          findsOneWidget,
        );
        expect(_isApplyEnabled(tester), isFalse);
      },
    );

    testWidgets(
      're-evaluates tag field checkboxes on candidate switch even after manual toggles',
      (tester) async {
        _useViewport(tester);
        final file = _createTestFile('C:/music/switch_candidates.flac');
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, sources) async =>
              sources?.contains(MetadataSourceId.netease) ?? false
              ? _outcome([
                  _match('cand-1', artists: const ['Artist B']),
                  _match(
                    'cand-2',
                    title: 'New Title',
                    album: 'New Album',
                    score: 0.9,
                  ),
                ])
              : _outcome(),
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

        _expectFields(tester, title: false, artist: true, album: false);

        await tester.tap(_fieldCheckbox('标题'));
        await tester.tap(_fieldCheckbox('曲目艺术家'));
        await tester.pump();
        expect(tester.widget<Checkbox>(_fieldCheckbox('标题')).value, isTrue);
        expect(tester.widget<Checkbox>(_fieldCheckbox('曲目艺术家')).value, isFalse);

        await tester.tap(find.text('New Title'));
        await tester.pumpAndSettle();
        _expectFields(tester, title: true, artist: false, album: true);

        await tester.tap(find.text('Old Title').first);
        await tester.pumpAndSettle();
        _expectFields(tester, title: false, artist: true, album: false);
      },
    );

    testWidgets(
      'guards apply against re-entrancy during sidecar lookup and restores state on shared-cover cancel',
      (tester) async {
        _useViewport(tester);
        final file = _createTestFile('C:/music/reentrancy.flac');
        final sidecarCompleter = Completer<SidecarCoverInfo?>();
        var applySidecarLookupCount = 0;
        var applyCount = 0;
        var initialDetectionDone = false;

        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, sources) async =>
              sources?.contains(MetadataSourceId.netease) ?? false
              ? _outcome([
                  _match(
                    'sidecar-check',
                    title: 'New Title',
                    coverUrl: 'https://example.com/cover.png',
                  ),
                ])
              : _outcome(),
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
                title,
                trackArtist,
                album,
                cover,
                updateCover = false,
                coverSaveTarget = CoverSaveTarget.embedded,
              }) async {
                applyCount++;
                return true;
              },
        )..setCoverSaveTarget(CoverSaveTarget.sidecar);
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

        await tester.tap(_applyButton);
        await tester.pump();
        expect(_isApplyEnabled(tester), isFalse);
        expect(applySidecarLookupCount, 1);

        await tester.tap(_applyButton, warnIfMissed: false);
        await tester.pump();
        expect(applySidecarLookupCount, 1);

        sidecarCompleter.complete(
          SidecarCoverInfo(
            path: 'C:/music/cover.png',
            fileName: 'cover.png',
            scope: SidecarCoverScope.folderShared,
            cover: CoverImageService.inspectBytes(samplePngBytes)!,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.text('取消').last);
        await tester.pumpAndSettle();

        expect(applyCount, 0);
        expect(_isApplyEnabled(tester), isTrue);
      },
    );

    testWidgets(
      'pop-and-toast success SnackBar respects sidebar inset and uses existing track title when title is unchecked',
      (tester) async {
        _useViewport(tester, const Size(1280, 800));
        addTearDown(BragiMintSnackBar.dismissCurrent);

        final file = _createTestFile(
          'C:/music/raw_filename_track.flac',
          title: 'Existing Song Title',
        );
        final navigation = NavigationController();
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, sources) async =>
              sources?.contains(MetadataSourceId.netease) ?? false
              ? _outcome([
                  _match(
                    'artist-only',
                    title: 'Existing Song Title',
                    artists: const ['Updated Artist'],
                  ),
                ])
              : _outcome(),
          onApply:
              (
                _, {
                title,
                trackArtist,
                album,
                cover,
                updateCover = false,
                coverSaveTarget = CoverSaveTarget.embedded,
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

        await tester.tap(_applyButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final toastText = find.textContaining('Existing Song Title');
        expect(toastText, findsOneWidget);
        expect(find.textContaining('raw_filename_track.flac'), findsNothing);

        final positioned = tester.widget<Positioned>(
          find.ancestor(of: toastText, matching: find.byType(Positioned)).first,
        );
        expect(positioned.left, AppConstants.sidebarExpandedWidth);
      },
    );

    testWidgets(
      'defaults cover checkbox to unchecked when track already has a local cover, while keeping preview',
      (tester) async {
        _useViewport(tester);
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
          onSearch: (_, _, _) async => _outcome([
            _match(
              '1',
              title: 'Song A',
              artists: const ['Artist A'],
              album: 'Album A',
              coverUrl: 'https://example.com/cover.png',
            ),
          ]),
          onApply:
              (
                _, {
                title,
                trackArtist,
                album,
                cover,
                updateCover = false,
                coverSaveTarget = CoverSaveTarget.embedded,
              }) async {
                capturedUpdateCover = updateCover;
                return true;
              },
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

        expect(
          tester
              .widget<CheckboxListTile>(
                find.widgetWithText(CheckboxListTile, '同时写入封面'),
              )
              .value,
          isFalse,
        );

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
        final provider = _FakeOnlineAudioProvider(
          initialFiles: [file],
          onSearch: (_, _, sources) async => _outcome([
            if (sources?.contains(MetadataSourceId.itunes) ?? false)
              _match(
                'it-persist',
                sourceId: MetadataSourceId.itunes,
                title: 'Matched Title',
                artists: const ['Artist A'],
                album: 'Album A',
                coverUrl: 'https://example.com/cover.png',
                score: 0.95,
              ),
          ]),
        );
        addTearDown(provider.dispose);

        await _openDialog(tester, file, provider);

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
