import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/services/lyrics/lyrics_io_service.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

class _FakeLyricsIoService extends LyricsIoService {
  _FakeLyricsIoService(this.tracks, {this.inspections = const {}});

  final Map<String, LyricTaskItem> tracks;
  final Map<String, LocalLyricInspection> inspections;
  final Map<String, String> writtenTexts = {};
  final List<
    ({
      String path,
      LyricSaveTarget target,
      LyricOutputFormat format,
      String? sidecarDirectory,
    })
  >
  writeLog = [];

  @override
  Future<LocalLyricInspection> inspectLocalLyrics(
    String audioFilePath, {
    bool hasPreloadedEmbeddedLyrics = false,
    String? preloadedEmbeddedLyrics,
    String? sidecarDirectory,
  }) async {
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
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
    String? sidecarDirectory,
  }) async {
    return tracks[audioFilePath] ??
        LyricTaskItem(
          filePath: audioFilePath,
          fileName: audioFilePath.split('/').last,
          title: audioFilePath.split('/').last,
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
    writtenTexts[audioFilePath] = formattedText;
    writeLog.add((
      path: audioFilePath,
      target: saveTarget,
      format: outputFormat,
      sidecarDirectory: sidecarDirectory,
    ));
    return saveTarget == LyricSaveTarget.embedded
        ? null
        : resolveSidecarPath(
            audioFilePath,
            outputFormat,
            sidecarDirectory: sidecarDirectory,
          );
  }
}

class _StubLyricsSource extends LyricsSource {
  _StubLyricsSource({
    required this.id,
    this.candidates = const [],
    this.documents = const {},
  });

  @override
  final LyricSourceId id;
  final List<LyricCandidate> candidates;
  final Map<String, LyricDocument> documents;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async => candidates;

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async =>
      documents[candidate.id];
}

void main() {
  group('LyricsProvider settings and ordering', () {
    test('enforces original track and at least one enabled source', () {
      final provider = LyricsProvider();
      addTearDown(provider.dispose);

      expect(provider.trackOrder, [
        LyricTrackType.original,
        LyricTrackType.translation,
      ]);
      provider.toggleTrack(LyricTrackType.original);
      expect(provider.trackOrder, contains(LyricTrackType.original));

      provider.toggleTrack(LyricTrackType.romanization);
      expect(provider.trackOrder, [
        LyricTrackType.original,
        LyricTrackType.translation,
        LyricTrackType.romanization,
      ]);

      provider.setEnabledSources([LyricSourceId.qq]);
      provider.toggleSource(LyricSourceId.qq);
      expect(provider.enabledSources, [LyricSourceId.qq]);

      provider.toggleSource(LyricSourceId.netease);
      expect(provider.enabledSources, [
        LyricSourceId.qq,
        LyricSourceId.netease,
      ]);

      provider.moveSource(LyricSourceId.netease, -1);
      expect(provider.enabledSources, [
        LyricSourceId.netease,
        LyricSourceId.qq,
      ]);
    });
  });

  group('LyricsProvider batch fetch and manual apply', () {
    test('respects skipVerbatim policy and writes matched lyrics', () async {
      final io = _FakeLyricsIoService({
        '/music/a.flac': const LyricTaskItem(
          filePath: '/music/a.flac',
          fileName: 'a.flac',
          title: '晴天',
          artists: ['周杰伦'],
          durationMs: 269000,
          localSyncType: LyricSyncType.line,
          hasEmbeddedLyric: true,
        ),
        '/music/b.flac': const LyricTaskItem(
          filePath: '/music/b.flac',
          fileName: 'b.flac',
          title: '已有逐字',
          artists: ['歌手'],
          localSyncType: LyricSyncType.verbatim,
          hasEmbeddedLyric: true,
        ),
      });

      final repo = LyricsRepository(
        sources: [
          _StubLyricsSource(
            id: LyricSourceId.netease,
            candidates: const [
              LyricCandidate(
                sourceId: LyricSourceId.netease,
                id: 'song-1',
                title: '晴天',
                artists: ['周杰伦'],
                durationMs: 269000,
                hasVerbatimHint: true,
              ),
            ],
            documents: const {
              'song-1': LyricDocument(
                lines: [
                  LyricLine(
                    startMs: 1000,
                    endMs: 2000,
                    originalText: '故事的小黄花',
                    translationText: 'Little yellow flower',
                    syllables: [
                      LyricSyllable(startMs: 1000, endMs: 1500, text: '故事的'),
                      LyricSyllable(startMs: 1500, endMs: 2000, text: '小黄花'),
                    ],
                  ),
                ],
              ),
            },
          ),
        ],
      );

      final provider = LyricsProvider(repository: repo, ioService: io);
      addTearDown(provider.dispose);

      await provider.addFiles(['/music/a.flac', '/music/b.flac']);
      expect(provider.totalFilesCount, 2);

      provider.setFilter(LyricItemFilter.lineOnly);
      expect(provider.displayItems.map((e) => e.fileName), ['a.flac']);
      provider.setFilter(LyricItemFilter.all);

      final summary = await provider.startBatchFetch();
      expect(summary.saved, 1);
      expect(summary.skipped, 1);
      expect(summary.notFound, 0);
      expect(summary.failed, 0);

      expect(
        io.writtenTexts['/music/a.flac'],
        '[ti:晴天]\n[ar:周杰伦]\n[by:NetEase Cloud Music]\n'
        '[re:${AppConstants.appName}]\n[ve:${AppConstants.appVersion}]\n'
        '[00:01.00]故事的[00:01.50]小黄花[00:02.00]\n'
        '[00:01.00]Little yellow flower',
      );
      expect(io.writtenTexts.containsKey('/music/b.flac'), isFalse);

      final updatedA = provider.items.firstWhere(
        (e) => e.filePath == '/music/a.flac',
      );
      expect(updatedA.status, LyricItemStatus.saved);
      expect(updatedA.effectiveSyncType, LyricSyncType.verbatim);
      expect(updatedA.matchedSource, LyricSourceId.netease);
    });

    test(
      'manual apply writes formatted document and updates item status',
      () async {
        final io = _FakeLyricsIoService({
          '/music/c.mp3': const LyricTaskItem(
            filePath: '/music/c.mp3',
            fileName: 'c.mp3',
            title: 'Yellow',
            artists: ['Coldplay'],
            localSyncType: LyricSyncType.none,
          ),
        });
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );
        addTearDown(provider.dispose);

        await provider.addFiles(['/music/c.mp3']);
        const doc = LyricDocument(
          lines: [LyricLine(startMs: 34000, originalText: 'Look at the stars')],
        );
        await provider.applyDocumentToItem(
          '/music/c.mp3',
          doc,
          sourceId: LyricSourceId.lrclib,
          score: 0.96,
        );

        expect(
          io.writtenTexts['/music/c.mp3'],
          '[ti:Yellow]\n[ar:Coldplay]\n[by:LRCLIB]\n'
          '[re:${AppConstants.appName}]\n[ve:${AppConstants.appVersion}]\n'
          '[00:34.00]Look at the stars',
        );
        expect(provider.items.single.status, LyricItemStatus.saved);
        expect(provider.items.single.effectiveSyncType, LyricSyncType.line);

        // Disabling metadata headers omits header tags cleanly.
        provider.setIncludeMetadataHeaders(false);
        await provider.applyDocumentToItem(
          '/music/c.mp3',
          doc,
          sourceId: LyricSourceId.lrclib,
          score: 0.96,
        );
        expect(io.writtenTexts['/music/c.mp3'], '[00:34.00]Look at the stars');
      },
    );

    test(
      'records persisted line syncType when lineLrc downgrades a verbatim document',
      () async {
        final io = _FakeLyricsIoService({
          '/music/d.flac': const LyricTaskItem(
            filePath: '/music/d.flac',
            fileName: 'd.flac',
            title: '晴天',
            artists: ['周杰伦'],
            localSyncType: LyricSyncType.none,
          ),
        });
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );
        addTearDown(provider.dispose);

        await provider.addFiles(['/music/d.flac']);
        provider.setOutputFormat(LyricOutputFormat.lineLrc);
        const verbatimDoc = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 2000,
              originalText: '故事的小黄花',
              syllables: [
                LyricSyllable(startMs: 1000, endMs: 1500, text: '故事的'),
                LyricSyllable(startMs: 1500, endMs: 2000, text: '小黄花'),
              ],
            ),
          ],
        );
        await provider.applyDocumentToItem('/music/d.flac', verbatimDoc);
        expect(provider.items.single.localSyncType, LyricSyncType.line);
        expect(provider.items.single.effectiveSyncType, LyricSyncType.line);
      },
    );

    test(
      'dispose during in-flight async apply does not throw after completion',
      () async {
        final writeGate = Completer<void>();
        final io = _DelayedWriteLyricsIoService(writeGate.future);
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );
        await provider.addFiles(['/music/e.flac']);

        const doc = LyricDocument(
          lines: [LyricLine(startMs: 1000, originalText: 'Hello')],
        );
        final future = provider.applyDocumentToItem('/music/e.flac', doc);
        provider.dispose();
        writeGate.complete();
        await future;
      },
    );
  });

  group('Phase 5 Increment 1: offset, instrumental skip, cancel, transfer', () {
    test(
      'LyricDocument.shiftTimestamps shifts synced/verbatim lines and clamps at zero',
      () {
        const doc = LyricDocument(
          metadata: LyricMetadata(offsetMs: 250),
          lines: [
            LyricLine(
              startMs: 300,
              endMs: 1200,
              originalText: '你好',
              syllables: [
                LyricSyllable(startMs: 300, endMs: 700, text: '你'),
                LyricSyllable(startMs: 700, endMs: 1200, text: '好'),
              ],
            ),
            LyricLine(startMs: -1, originalText: 'Plain line'),
          ],
        );

        final delayed = doc.shiftTimestamps(500);
        expect(delayed.metadata.offsetMs, 250);
        expect(delayed.lines.first.startMs, 800);
        expect(delayed.lines.first.endMs, 1700);
        expect(delayed.lines.first.syllables.first.startMs, 800);
        expect(delayed.lines.first.syllables.last.endMs, 1700);
        expect(delayed.lines.last.startMs, -1);

        final clamped = doc.shiftTimestamps(-500);
        expect(clamped.metadata.offsetMs, 250);
        expect(clamped.lines.first.startMs, 0);
        expect(clamped.lines.first.syllables.first.startMs, 0);
        expect(clamped.lines.first.syllables.first.endMs, 200);
        expect(clamped.lines.first.syllables.last.startMs, 200);
        expect(clamped.lines.first.endMs, 700);
      },
    );

    test(
      'LyricSyllable, LyricLine, and LyricMetadata copyWith support clearing nullable fields',
      () {
        const syl = LyricSyllable(startMs: 100, endMs: 500, text: 'A');
        expect(syl.copyWith(clearEndMs: true).endMs, isNull);

        const line = LyricLine(
          startMs: 100,
          endMs: 500,
          originalText: 'A',
          translationText: 'T',
          romanizationText: 'R',
        );
        final clearedLine = line.copyWith(
          clearEndMs: true,
          clearTranslationText: true,
          clearRomanizationText: true,
        );
        expect(clearedLine.endMs, isNull);
        expect(clearedLine.translationText, isNull);
        expect(clearedLine.romanizationText, isNull);

        const meta = LyricMetadata(
          title: 'T',
          artist: 'A',
          album: 'Al',
          by: 'By',
          source: 'netease',
        );
        final clearedMeta = meta.copyWith(
          clearTitle: true,
          clearArtist: true,
          clearAlbum: true,
          clearBy: true,
          clearSource: true,
        );
        expect(clearedMeta.title, isNull);
        expect(clearedMeta.artist, isNull);
        expect(clearedMeta.album, isNull);
        expect(clearedMeta.by, isNull);
        expect(clearedMeta.source, isNull);
      },
    );

    test(
      'LyricTaskItem.effectiveSyncType reflects localSyncType even with stale fetchedDocument',
      () {
        const verbatimDoc = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 2000,
              originalText: 'Hi',
              syllables: [
                LyricSyllable(startMs: 1000, endMs: 2000, text: 'Hi'),
              ],
            ),
          ],
        );
        const item = LyricTaskItem(
          filePath: '/music/stale.flac',
          fileName: 'stale.flac',
          title: 'Stale',
          localSyncType: LyricSyncType.none,
          status: LyricItemStatus.skipped,
          fetchedDocument: verbatimDoc,
        );
        expect(item.effectiveSyncType, LyricSyncType.none);
      },
    );

    test(
      'LyricDocument.isInstrumentalPlaceholder detects placeholders without false positives',
      () {
        const placeholder = LyricDocument(
          lines: [
            LyricLine(startMs: 0, originalText: '晴天 - 周杰伦'),
            LyricLine(startMs: 1000, originalText: '纯音乐，请欣赏'),
          ],
        );
        const normalSong = LyricDocument(
          lines: [
            LyricLine(startMs: 1000, originalText: '纯音乐，请欣赏'),
            LyricLine(startMs: 5000, originalText: '故事的小黄花'),
          ],
        );
        const singleInstrumental = LyricDocument(
          lines: [LyricLine(startMs: 0, originalText: '[Instrumental]')],
        );

        expect(placeholder.isInstrumentalPlaceholder, isTrue);
        expect(singleInstrumental.isInstrumentalPlaceholder, isTrue);
        expect(normalSong.isInstrumentalPlaceholder, isFalse);
      },
    );

    test(
      'startBatchFetch skips instrumental titles and placeholder lyrics when enabled',
      () async {
        final io = _FakeLyricsIoService({
          '/music/inst.flac': const LyricTaskItem(
            filePath: '/music/inst.flac',
            fileName: 'inst.flac',
            title: 'Lemon (Instrumental)',
            artists: ['米津玄师'],
          ),
          '/music/placeholder.flac': const LyricTaskItem(
            filePath: '/music/placeholder.flac',
            fileName: 'placeholder.flac',
            title: 'Interlude',
            artists: ['Artist'],
          ),
        });
        final source = _StubLyricsSource(
          id: LyricSourceId.netease,
          candidates: const [
            LyricCandidate(
              sourceId: LyricSourceId.netease,
              id: 'p1',
              title: 'Interlude',
              artists: ['Artist'],
            ),
          ],
          documents: const {
            'p1': LyricDocument(
              lines: [LyricLine(startMs: 0, originalText: '纯音乐，请欣赏')],
            ),
          },
        );
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: [source]),
          ioService: io,
        );
        addTearDown(provider.dispose);

        await provider.addFiles([
          '/music/inst.flac',
          '/music/placeholder.flac',
        ]);
        final summary = await provider.startBatchFetch();
        expect(summary.saved, 0);
        expect(summary.skipped, 2);
        expect(io.writtenTexts, isEmpty);
      },
    );

    test(
      'cancelBatch stops pending slices and avoids writing cancelled in-flight items',
      () async {
        final gate = Completer<void>();
        final tracks = {
          for (var i = 1; i <= 4; i++)
            '/music/$i.flac': LyricTaskItem(
              filePath: '/music/$i.flac',
              fileName: '$i.flac',
              title: 'Song $i',
              artists: const ['Artist'],
            ),
        };
        final io = _FakeLyricsIoService(tracks);
        final source = _GatedLyricsSource(gate.future);
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: [source]),
          ioService: io,
        );
        addTearDown(provider.dispose);

        await provider.addFiles(tracks.keys.toList());
        final future = provider.startBatchFetch();
        await Future<void>.delayed(Duration.zero);
        provider.cancelBatch();
        expect(provider.isCancelling, isTrue);
        gate.complete();

        final summary = await future;
        expect(summary.cancelled, isTrue);
        expect(summary.saved, 0);
        expect(io.writtenTexts, isEmpty);
        expect(provider.isBusy, isFalse);
        expect(provider.isCancelling, isFalse);
      },
    );

    test(
      'shiftRawLyricsText and saveRawLyricsToItem work offline and update state',
      () async {
        final io = _FakeLyricsIoService({
          '/music/local.flac': const LyricTaskItem(
            filePath: '/music/local.flac',
            fileName: 'local.flac',
            title: 'Local Song',
            hasEmbeddedLyric: true,
            localSyncType: LyricSyncType.line,
            existingLyricsText: '[00:01.00]Hello',
          ),
        });
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );
        addTearDown(provider.dispose);

        await provider.addFiles(['/music/local.flac']);
        final shifted = provider.shiftRawLyricsText(
          '[00:01.00]Hello',
          500,
          item: provider.items.single,
          outputFormat: LyricOutputFormat.lineLrc,
        );
        expect(shifted, contains('[00:01.50]Hello'));

        final ok = await provider.saveRawLyricsToItem(
          '/music/local.flac',
          shifted,
          saveTarget: LyricSaveTarget.sidecar,
        );
        expect(ok, isTrue);
        expect(io.writeLog.single.target, LyricSaveTarget.sidecar);
        expect(provider.items.single.sidecarPath, '/music/local.lrc');
        expect(provider.items.single.status, LyricItemStatus.saved);
      },
    );

    test(
      'batchTransferLyrics extracts embedded to sidecar and blocks garbled sidecar embed',
      () async {
        final io = _FakeLyricsIoService(
          {
            '/music/a.flac': const LyricTaskItem(
              filePath: '/music/a.flac',
              fileName: 'a.flac',
              title: 'A',
              hasEmbeddedLyric: true,
              localSyncType: LyricSyncType.line,
            ),
            '/music/b.flac': const LyricTaskItem(
              filePath: '/music/b.flac',
              fileName: 'b.flac',
              title: 'B',
              sidecarPath: '/music/b.lrc',
              localSyncType: LyricSyncType.line,
              hasDecodingWarning: true,
            ),
            '/music/c.flac': const LyricTaskItem(
              filePath: '/music/c.flac',
              fileName: 'c.flac',
              title: 'C',
              sidecarPath: '/music/c.lrc',
              localSyncType: LyricSyncType.line,
            ),
          },
          inspections: {
            '/music/a.flac': const LocalLyricInspection(
              syncType: LyricSyncType.line,
              hasEmbeddedLyric: true,
              rawText: '[00:01.00]From tag',
              embeddedText: '[00:01.00]From tag',
            ),
            '/music/b.flac': const LocalLyricInspection(
              syncType: LyricSyncType.line,
              hasEmbeddedLyric: false,
              sidecarPath: '/music/b.lrc',
              rawText: '[00:01.00]\uFFFD\uFFFD',
              sidecarText: '[00:01.00]\uFFFD\uFFFD',
              hasDecodingWarning: true,
            ),
            '/music/c.flac': const LocalLyricInspection(
              syncType: LyricSyncType.line,
              hasEmbeddedLyric: false,
              sidecarPath: '/music/c.lrc',
              rawText: '[00:01.00]Clean sidecar',
              sidecarText: '[00:01.00]Clean sidecar',
            ),
          },
        );
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );
        addTearDown(provider.dispose);

        await provider.addFiles([
          '/music/a.flac',
          '/music/b.flac',
          '/music/c.flac',
        ]);

        final extractSummary = await provider.batchTransferLyrics(
          LyricTransferDirection.embeddedToSidecar,
        );
        expect(extractSummary.transferred, 1);
        expect(extractSummary.skipped, 2);
        expect(extractSummary.failed, 0);
        expect(io.writeLog.single.path, '/music/a.flac');
        expect(io.writeLog.single.target, LyricSaveTarget.sidecar);

        io.writeLog.clear();
        final embedSummary = await provider.batchTransferLyrics(
          LyricTransferDirection.sidecarToEmbedded,
        );
        expect(embedSummary.transferred, 1);
        expect(embedSummary.skipped, 1);
        expect(embedSummary.failed, 1);
        expect(io.writeLog.single.path, '/music/c.flac');
        expect(io.writeLog.single.target, LyricSaveTarget.embedded);
        final itemB = provider.items.firstWhere(
          (i) => i.filePath == '/music/b.flac',
        );
        expect(itemB.errorMessage, AppConstants.errorLyricDecodingWarning);
      },
    );

    test(
      'setSidecarDirectory during busy task defers rescan until task finishes',
      () async {
        final gate = Completer<void>();
        final track = const LyricTaskItem(
          filePath: '/music/song.flac',
          fileName: 'song.flac',
          title: 'Song',
          artists: ['Artist'],
          album: 'Album',
        );
        final io = _DeferredRescanIoService(
          tracks: {'/music/song.flac': track},
          writeGate: gate,
        );
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );
        addTearDown(provider.dispose);

        await provider.addFiles(const ['/music/song.flac']);
        final initialInspects = io.inspectCalls;
        final saveFuture = provider.saveRawLyricsToItem(
          '/music/song.flac',
          '[00:01.00]Busy',
        );
        await Future<void>.delayed(Duration.zero);
        expect(provider.isBusy, isTrue);

        provider.setSidecarDirectory('/custom/lrc');
        expect(io.inspectCalls, initialInspects);

        gate.complete();
        await saveFuture;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(io.inspectCalls, greaterThan(initialInspects));
        expect(provider.items.single.sidecarPath, '/custom/lrc/song.lrc');
      },
    );

    test(
      'saveRawLyricsToItem returns false when disposed during pending write',
      () async {
        final gate = Completer<void>();
        const track = LyricTaskItem(
          filePath: '/music/song.flac',
          fileName: 'song.flac',
          title: 'Song',
          artists: ['Artist'],
          album: 'Album',
        );
        final io = _DeferredRescanIoService(
          tracks: {'/music/song.flac': track},
          writeGate: gate,
        );
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );

        await provider.addFiles(const ['/music/song.flac']);
        final saveFuture = provider.saveRawLyricsToItem(
          '/music/song.flac',
          '[00:01.00]Disposed',
        );
        await Future<void>.delayed(Duration.zero);
        expect(provider.isBusy, isTrue);

        provider.dispose();
        gate.complete();

        expect(await saveFuture, isFalse);
      },
    );

    test(
      'batchTransferLyrics converts embedded YRC into standard LRC instead of writing raw YRC',
      () async {
        final track = const LyricTaskItem(
          filePath: '/music/yrc.flac',
          fileName: 'yrc.flac',
          title: 'YRC Song',
          artists: ['Artist'],
          album: 'Album',
          hasEmbeddedLyric: true,
          localSyncType: LyricSyncType.verbatim,
        );
        final io = _FakeLyricsIoService(
          {'/music/yrc.flac': track},
          inspections: const {
            '/music/yrc.flac': LocalLyricInspection(
              syncType: LyricSyncType.verbatim,
              hasEmbeddedLyric: true,
              rawText: '[1000,2000](1000,1000,0)Hel(2000,1000,0)lo',
              embeddedText: '[1000,2000](1000,1000,0)Hel(2000,1000,0)lo',
            ),
          },
        );
        final provider = LyricsProvider(
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );
        addTearDown(provider.dispose);

        await provider.addFiles(const ['/music/yrc.flac']);
        final summary = await provider.batchTransferLyrics(
          LyricTransferDirection.embeddedToSidecar,
        );
        expect(summary.transferred, 1);
        final written = io.writtenTexts['/music/yrc.flac'];
        expect(written, isNotNull);
        expect(written, contains('[00:01.00]'));
        expect(written, isNot(contains('[1000,2000]')));
      },
    );
  });
}

class _GatedLyricsSource extends LyricsSource {
  _GatedLyricsSource(this.gate);

  final Future<void> gate;

  @override
  LyricSourceId get id => LyricSourceId.netease;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    await gate;
    return [
      LyricCandidate(
        sourceId: LyricSourceId.netease,
        id: '1',
        title: query.title,
        artists: query.artists,
      ),
    ];
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    return const LyricDocument(
      lines: [LyricLine(startMs: 1000, originalText: 'Hello')],
    );
  }
}

class _DelayedWriteLyricsIoService extends LyricsIoService {
  _DelayedWriteLyricsIoService(this.gate);

  final Future<void> gate;

  @override
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
    String? sidecarDirectory,
  }) async {
    return LyricTaskItem(
      filePath: audioFilePath,
      fileName: 'e.flac',
      title: 'Delayed',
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
    await gate;
    return null;
  }
}

class _DeferredRescanIoService extends _FakeLyricsIoService {
  _DeferredRescanIoService({
    required Map<String, LyricTaskItem> tracks,
    required this.writeGate,
  }) : super(tracks);

  final Completer<void> writeGate;
  int inspectCalls = 0;

  @override
  Future<LocalLyricInspection> inspectLocalLyrics(
    String audioFilePath, {
    bool hasPreloadedEmbeddedLyrics = false,
    String? preloadedEmbeddedLyrics,
    String? sidecarDirectory,
  }) async {
    inspectCalls++;
    if (sidecarDirectory == '/custom/lrc') {
      return const LocalLyricInspection(
        syncType: LyricSyncType.line,
        hasEmbeddedLyric: false,
        sidecarPath: '/custom/lrc/song.lrc',
        rawText: '[00:01.00]Deferred',
        sidecarText: '[00:01.00]Deferred',
      );
    }
    return const LocalLyricInspection(
      syncType: LyricSyncType.none,
      hasEmbeddedLyric: false,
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
    await writeGate.future;
    return super.writeLyrics(
      audioFilePath: audioFilePath,
      formattedText: formattedText,
      saveTarget: saveTarget,
      outputFormat: outputFormat,
      sidecarDirectory: sidecarDirectory,
    );
  }
}
