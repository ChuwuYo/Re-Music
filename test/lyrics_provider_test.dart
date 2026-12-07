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
  _FakeLyricsIoService(this.tracks);

  final Map<String, LyricTaskItem> tracks;
  final Map<String, String> writtenTexts = {};

  @override
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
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
  }) async {
    writtenTexts[audioFilePath] = formattedText;
    return saveTarget == LyricSaveTarget.embedded
        ? null
        : resolveSidecarPath(audioFilePath, outputFormat);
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
}

class _DelayedWriteLyricsIoService extends LyricsIoService {
  _DelayedWriteLyricsIoService(this.gate);

  final Future<void> gate;

  @override
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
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
  }) async {
    await gate;
    return null;
  }
}
