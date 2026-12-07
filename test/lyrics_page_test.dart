import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/screens/lyrics_page.dart';
import 'package:bragimint/services/lyrics/lyrics_io_service.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

class _TestIoService extends LyricsIoService {
  _TestIoService(this.tracks);

  final Map<String, LyricTaskItem> tracks;
  final Map<String, String> written = {};

  @override
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
  }) async => tracks[audioFilePath]!;

  @override
  Future<String?> writeLyrics({
    required String audioFilePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
  }) async {
    written[audioFilePath] = formattedText;
    return null;
  }
}

class _TestLyricsSource extends LyricsSource {
  final List<LyricSearchQuery> capturedQueries = [];

  @override
  LyricSourceId get id => LyricSourceId.netease;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    capturedQueries.add(query);
    return const [
      LyricCandidate(
        sourceId: LyricSourceId.netease,
        id: '186016',
        title: '晴天',
        artists: ['周杰伦'],
        durationMs: 269000,
        hasVerbatimHint: true,
      ),
    ];
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    return const LyricDocument(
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
  }
}

void main() {
  testWidgets(
    'LyricsPage renders empty state, track badges, and manual search dialog',
    (tester) async {
      final io = _TestIoService({
        '/music/sunny.flac': const LyricTaskItem(
          filePath: '/music/sunny.flac',
          fileName: 'sunny.flac',
          title: '晴天',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
          localSyncType: LyricSyncType.line,
          hasEmbeddedLyric: true,
        ),
      });
      final source = _TestLyricsSource();
      final lyricsProvider = LyricsProvider(
        repository: LyricsRepository(sources: [source]),
        ioService: io,
      );
      addTearDown(lyricsProvider.dispose);
      final audioProvider = AudioProvider();
      addTearDown(audioProvider.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: audioProvider),
            ChangeNotifierProvider.value(value: lyricsProvider),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LyricsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Empty state shown initially.
      expect(find.text('添加音频文件以检查或获取歌词'), findsOneWidget);

      // Add a track and verify status badges.
      await lyricsProvider.addFiles(['/music/sunny.flac']);
      await tester.pumpAndSettle();

      expect(find.text('晴天'), findsOneWidget);
      expect(find.text('行级'), findsOneWidget);
      expect(find.text('内嵌'), findsOneWidget);
      expect(find.text('共 1 首曲目'), findsOneWidget);

      // Open manual search dialog, preview formatted verbatim lyrics, and apply.
      await tester.tap(find.byTooltip('手动搜词'));
      await tester.pumpAndSettle();

      const expectedOutput =
          '[ti:晴天]\n[ar:周杰伦]\n[al:叶惠美]\n[by:NetEase Cloud Music]\n'
          '[re:${AppConstants.appName}]\n[ve:${AppConstants.appVersion}]\n'
          '[00:01.00]故事的[00:01.50]小黄花[00:02.00]';
      expect(find.text('手动匹配歌词'), findsOneWidget);
      expect(find.text(expectedOutput), findsOneWidget);
      expect(source.capturedQueries, hasLength(1));
      expect(source.capturedQueries.single.title, '晴天');
      expect(source.capturedQueries.single.artists, ['周杰伦']);
      expect(source.capturedQueries.single.album, '叶惠美');

      await tester.tap(find.text('应用并保存'));
      await tester.pumpAndSettle();

      expect(io.written['/music/sunny.flac'], expectedOutput);
      expect(find.text('逐字'), findsOneWidget);
      expect(find.text('已保存'), findsOneWidget);
    },
  );
}
