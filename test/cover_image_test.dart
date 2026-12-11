import 'dart:io';
import 'dart:typed_data';

import 'package:audiotags/audiotags.dart' as at;
import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/models/audio_file.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/services/cover_image_service.dart';
import 'package:bragimint/widgets/common/bragimint_snack_bar.dart';
import 'package:bragimint/widgets/metadata/metadata_edit_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Builds a valid uncompressed 24-bit BMP image in memory (no external tools).
Uint8List _buildTestBmp(int width, int height) {
  final rowStride = ((width * 3) + 3) & ~3;
  final pixelBytes = rowStride * height;
  final fileSize = 54 + pixelBytes;
  final data = ByteData(fileSize);

  // BITMAPFILEHEADER (14 bytes)
  data.setUint8(0, 0x42); // 'B'
  data.setUint8(1, 0x4d); // 'M'
  data.setUint32(2, fileSize, Endian.little);
  data.setUint32(10, 54, Endian.little);

  // BITMAPINFOHEADER (40 bytes)
  data.setUint32(14, 40, Endian.little);
  data.setInt32(18, width, Endian.little);
  data.setInt32(22, height, Endian.little);
  data.setUint16(26, 1, Endian.little); // planes
  data.setUint16(28, 24, Endian.little); // 24-bit BGR
  data.setUint32(34, pixelBytes, Endian.little);

  final bytes = data.buffer.asUint8List();
  for (var y = 0; y < height; y++) {
    final rowStart = 54 + y * rowStride;
    for (var x = 0; x < width; x++) {
      final idx = rowStart + x * 3;
      bytes[idx] = (x * 7 + y * 3) & 0xff;
      bytes[idx + 1] = (x * 5 + y * 11) & 0xff;
      bytes[idx + 2] = (x * 13 + y * 2) & 0xff;
    }
  }
  return bytes;
}

class _CoverTestAudioProvider extends AudioProvider {
  CoverImageData? initialCover;
  SidecarCoverInfo? initialSidecar;
  CoverImageData? pickedCover;
  CoverCompressionResult? compressionResult;
  String? exportedPath;

  int? lastCompressQuality;
  int? lastCompressMaxDimension;
  bool? lastUpdateCover;
  CoverImageData? lastWrittenCover;
  int updateCallCount = 0;
  int sidecarSaveCount = 0;
  int sidecarRemoveCount = 0;
  CoverImageData? lastSavedSidecarCover;
  String? lastRemovedSidecarPath;

  @override
  Future<CoverImageData?> loadEmbeddedCover(AudioFile file) async =>
      initialCover;

  @override
  Future<SidecarCoverInfo?> loadSidecarCover(AudioFile file) async =>
      initialSidecar;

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
    final info = SidecarCoverInfo(
      path: existingSidecarPath ?? 'C:/music/${target.fileName}',
      fileName: target.fileName,
      scope: target.scope,
      cover: cover,
    );
    initialSidecar = info;
    return info;
  }

  @override
  Future<void> removeSidecarCover(AudioFile file, String sidecarPath) async {
    sidecarRemoveCount++;
    lastRemovedSidecarPath = sidecarPath;
    initialSidecar = null;
  }

  @override
  Future<CoverImageData?> pickReplacementCover({String? dialogTitle}) async =>
      pickedCover;

  @override
  Future<CoverCompressionResult> compressCover(
    CoverImageData cover, {
    int? quality,
    int? maxDimension,
  }) async {
    lastCompressQuality = quality;
    lastCompressMaxDimension = maxDimension;
    return compressionResult!;
  }

  @override
  Future<String?> exportCover(
    AudioFile file,
    CoverImageData cover, {
    String? dialogTitle,
  }) async => exportedPath;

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
    lastUpdateCover = updateCover;
    lastWrittenCover = cover;
  }
}

void main() {
  tearDown(BragiMintSnackBar.dismissCurrent);

  group('CoverImageService pure helpers & compression', () {
    test('detects MIME types and dimensions for PNG/BMP/GIF/JPEG/WebP', () {
      final bmp = _buildTestBmp(64, 48);
      expect(CoverImageService.detectMimeType(bmp), at.MimeType.bmp);
      expect(CoverImageService.readImageDimensions(bmp), (
        width: 64,
        height: 48,
      ));

      final pngHeader = Uint8List.fromList([
        0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, // PNG signature
        0x00, 0x00, 0x00, 0x0d, // IHDR length
        0x49, 0x48, 0x44, 0x52, // 'IHDR'
        0x00, 0x00, 0x04, 0xb0, // width = 1200
        0x00, 0x00, 0x03, 0x20, // height = 800
      ]);
      expect(CoverImageService.detectMimeType(pngHeader), at.MimeType.png);
      expect(CoverImageService.readImageDimensions(pngHeader), (
        width: 1200,
        height: 800,
      ));

      final gifHeader = Uint8List.fromList([
        0x47, 0x49, 0x46, 0x38, 0x39, 0x61, // GIF89a
        0x20, 0x01, // 288
        0x90, 0x01, // 400
      ]);
      expect(CoverImageService.detectMimeType(gifHeader), at.MimeType.gif);
      expect(CoverImageService.readImageDimensions(gifHeader), (
        width: 288,
        height: 400,
      ));

      final webpVp8x = Uint8List(30);
      webpVp8x.setRange(0, 4, 'RIFF'.codeUnits);
      webpVp8x.setRange(8, 12, 'WEBP'.codeUnits);
      webpVp8x.setRange(12, 16, 'VP8X'.codeUnits);
      // width - 1 = 999 (0x03E7), height - 1 = 499 (0x01F3)
      webpVp8x[24] = 0xe7;
      webpVp8x[25] = 0x03;
      webpVp8x[26] = 0x00;
      webpVp8x[27] = 0xf3;
      webpVp8x[28] = 0x01;
      webpVp8x[29] = 0x00;
      expect(CoverImageService.isWebpBytes(webpVp8x), isTrue);
      expect(CoverImageService.readImageDimensions(webpVp8x), (
        width: 1000,
        height: 500,
      ));

      expect(
        CoverImageService.detectMimeType(Uint8List.fromList([1, 2, 3, 4])),
        isNull,
      );
    });

    test(
      'computes aspect-ratio-preserving target dimensions and export names',
      () {
        expect(CoverImageService.computeTargetDimensions(2000, 1000, 1000), (
          width: 1000,
          height: 500,
        ));
        expect(CoverImageService.computeTargetDimensions(800, 600, 1000), (
          width: 800,
          height: 600,
        ));
        expect(CoverImageService.computeTargetDimensions(2000, 1000, 0), (
          width: 2000,
          height: 1000,
        ));

        final cover = CoverImageData(
          bytes: Uint8List.fromList([0xff, 0xd8, 0xff]),
          mimeType: at.MimeType.jpeg,
        );
        expect(
          CoverImageService.buildExportFileName(
            'C:/music/My:Track?.flac',
            cover,
          ),
          'My_Track__cover.jpg',
        );
        expect(
          CoverImageService.buildExportFileName('C:/music/..flac', cover),
          'cover_cover.jpg',
        );
      },
    );

    test(
      'compressToJpeg resizes and shrinks a real BMP to valid JPEG on Windows GDI+',
      () async {
        final bmp = _buildTestBmp(400, 200);
        final result = await CoverImageService.compressToJpeg(
          bmp,
          quality: 85,
          maxDimension: 200,
        );

        expect(result.cover.mimeType, at.MimeType.jpeg);
        expect(
          CoverImageService.detectMimeType(result.cover.bytes),
          at.MimeType.jpeg,
        );
        expect(result.cover.width, 200);
        expect(result.cover.height, 100);
        expect(result.wasResized, isTrue);
        expect(result.wasReduced, isTrue);
        expect(result.shouldApply, isTrue);
        expect(result.compressedBytes, lessThan(result.originalBytes));
      },
      skip: !Platform.isWindows,
    );

    test(
      'AudioProvider.resolvePicturesForWrite handles keep/replace/remove safely',
      () {
        final oldFront = at.Picture(
          pictureType: at.PictureType.coverFront,
          mimeType: at.MimeType.png,
          bytes: Uint8List.fromList([1, 2, 3]),
        );
        final back = at.Picture(
          pictureType: at.PictureType.coverBack,
          mimeType: at.MimeType.jpeg,
          bytes: Uint8List.fromList([4, 5, 6]),
        );
        final newCover = CoverImageData(
          bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
          mimeType: at.MimeType.jpeg,
        );

        // Untouched cover preserves existing list verbatim.
        final kept = AudioProvider.resolvePicturesForWrite([
          oldFront,
          back,
        ], updateCover: false);
        expect(kept, [oldFront, back]);

        // Replace swaps coverFront while keeping coverBack.
        final replaced = AudioProvider.resolvePicturesForWrite(
          [oldFront, back],
          updateCover: true,
          cover: newCover,
        );
        expect(replaced.length, 2);
        expect(replaced.first.pictureType, at.PictureType.coverFront);
        expect(replaced.first.bytes, newCover.bytes);
        expect(replaced.last.pictureType, at.PictureType.coverBack);

        // When existing only has PictureType.other, replace swaps it out (no bloat left behind).
        final otherOnly = at.Picture(
          pictureType: at.PictureType.other,
          mimeType: at.MimeType.png,
          bytes: Uint8List.fromList([9, 9, 9]),
        );
        final replacedOther = AudioProvider.resolvePicturesForWrite(
          [otherOnly],
          updateCover: true,
          cover: newCover,
        );
        expect(replacedOther.length, 1);
        expect(replacedOther.first.pictureType, at.PictureType.coverFront);

        // Remove clears embedded pictures.
        final removed = AudioProvider.resolvePicturesForWrite(
          [oldFront, back],
          updateCover: true,
          cover: null,
        );
        expect(removed, isEmpty);
      },
    );
  });

  group('MetadataEditDialog smooth dual-tab cover workflows', () {
    Future<void> pumpDialog(
      WidgetTester tester, {
      required _CoverTestAudioProvider provider,
      required AudioFile file,
    }) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ChangeNotifierProvider<AudioProvider>.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => MetadataEditDialog(file: file),
                    );
                  },
                  child: const Text('Open Meta'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Meta'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'switches smoothly between Tags and Cover tabs, supports replace/compress/export/remove/restore, and saves from Cover tab',
      (tester) async {
        final origBytes = _buildTestBmp(120, 120);
        final replacedBytes = _buildTestBmp(80, 80);
        final compressedBytes = Uint8List.fromList([
          0xff,
          0xd8,
          0xff,
          0xe0,
          0x00,
          0x10,
          0x4a,
          0x46,
          0x49,
          0x46,
          0x00,
          0x01,
          0x01,
          0x00,
          0x00,
          0x01,
          0x00,
          0x01,
          0x00,
          0x00,
          0xff,
          0xd9,
        ]);

        final origCover = CoverImageData(
          bytes: origBytes,
          mimeType: at.MimeType.bmp,
          width: 120,
          height: 120,
        );
        final replacedCover = CoverImageData(
          bytes: replacedBytes,
          mimeType: at.MimeType.bmp,
          width: 80,
          height: 80,
        );
        final compressedCover = CoverImageData(
          bytes: compressedBytes,
          mimeType: at.MimeType.jpeg,
          width: 80,
          height: 80,
        );

        final provider = _CoverTestAudioProvider()
          ..initialCover = origCover
          ..pickedCover = replacedCover
          ..exportedPath = 'C:/exports/demo_cover.jpg'
          ..compressionResult = CoverCompressionResult(
            cover: compressedCover,
            originalBytes: replacedBytes.length,
            compressedBytes: compressedBytes.length,
            originalWidth: 80,
            originalHeight: 80,
          );
        addTearDown(provider.dispose);

        final file = AudioFile(
          path: 'C:/music/demo.flac',
          extension: '.flac',
          size: 4096,
          modified: DateTime(2026),
          status: ProcessingStatus.success,
        );

        await pumpDialog(tester, provider: provider, file: file);

        // Default tab is Tags.
        expect(find.text('基本标签'), findsOneWidget);
        expect(find.text('封面'), findsOneWidget);
        expect(find.text('主要信息'), findsOneWidget);

        // Switch to Cover tab.
        await tester.tap(find.text('封面'));
        await tester.pumpAndSettle();

        expect(find.text('当前内嵌封面'), findsOneWidget);
        expect(find.text('BMP'), findsOneWidget);
        expect(find.text('120 × 120 px'), findsOneWidget);

        // 1) Replace cover.
        await tester.tap(find.text('更换'));
        await tester.pumpAndSettle();
        expect(find.text('已更换（保存后生效）'), findsOneWidget);
        expect(find.text('80 × 80 px'), findsOneWidget);

        // 2) Compression panel is collapsed by default; clicking 压缩 expands it.
        expect(find.text('90%'), findsNothing);
        expect(find.text('600px'), findsNothing);
        await tester.tap(find.text('压缩'));
        await tester.pumpAndSettle();
        expect(find.text('90%'), findsOneWidget);
        expect(find.text('600px'), findsOneWidget);

        await tester.tap(find.text('90%'));
        await tester.tap(find.text('600px'));
        await tester.pump();
        await tester.tap(find.text('执行压缩'));
        await tester.pumpAndSettle();
        expect(provider.lastCompressQuality, 90);
        expect(provider.lastCompressMaxDimension, 600);
        expect(find.text('已压缩（保存后生效）'), findsOneWidget);
        expect(find.text('JPEG'), findsOneWidget);

        // 3) Export cover.
        await tester.tap(find.text('导出'));
        await tester.pumpAndSettle();
        expect(find.text('已导出封面：demo_cover.jpg'), findsOneWidget);

        // 4) Remove cover, then restore original.
        await tester.tap(find.text('移除'));
        await tester.pumpAndSettle();
        expect(find.text('将移除封面（保存后生效）'), findsOneWidget);

        await tester.tap(find.text('恢复原封面'));
        await tester.pumpAndSettle();
        expect(find.text('当前内嵌封面'), findsOneWidget);

        // Remove again and press Confirm while still on Cover tab (Form unmounted).
        await tester.tap(find.text('移除'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '确认'));
        await tester.pumpAndSettle();

        expect(find.byType(MetadataEditDialog), findsNothing);
        expect(provider.updateCallCount, 1);
        expect(provider.lastUpdateCover, isTrue);
        expect(provider.lastWrittenCover, isNull);
      },
    );

    testWidgets(
      'keeps original cover and shows notice when compression yields no reduction',
      (tester) async {
        final origBytes = _buildTestBmp(40, 40);
        final origCover = CoverImageData(
          bytes: origBytes,
          mimeType: at.MimeType.bmp,
          width: 40,
          height: 40,
        );
        final provider = _CoverTestAudioProvider()
          ..initialCover = origCover
          ..compressionResult = CoverCompressionResult(
            cover: CoverImageData(
              bytes: Uint8List(origBytes.length + 100),
              mimeType: at.MimeType.jpeg,
              width: 40,
              height: 40,
            ),
            originalBytes: origBytes.length,
            compressedBytes: origBytes.length + 100,
            originalWidth: 40,
            originalHeight: 40,
          );
        addTearDown(provider.dispose);

        final file = AudioFile(
          path: 'C:/music/small.flac',
          extension: '.flac',
          size: 1024,
          modified: DateTime(2026),
          status: ProcessingStatus.success,
        );

        await pumpDialog(tester, provider: provider, file: file);
        await tester.tap(find.text('封面'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('压缩'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('执行压缩'));
        await tester.pumpAndSettle();

        expect(find.text('当前封面已足够精简，无需进一步压缩'), findsOneWidget);
        expect(find.text('当前内嵌封面'), findsOneWidget);
      },
    );

    testWidgets(
      'rapidly toggling Tags -> Cover -> Tags mid-animation never triggers Duplicate GlobalKey',
      (tester) async {
        final provider = _CoverTestAudioProvider();
        addTearDown(provider.dispose);
        final file = AudioFile(
          path: 'C:/music/rapid.flac',
          extension: '.flac',
          size: 1024,
          modified: DateTime(2026),
          status: ProcessingStatus.success,
        );

        await pumpDialog(tester, provider: provider, file: file);

        await tester.tap(find.text('封面'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text('基本标签'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text('封面'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('点击「更换」从本地选择一张图片作为封面'), findsOneWidget);
      },
    );

    testWidgets(
      'validates Tags form even when Confirm is pressed on Cover tab and switches back to Tags on error',
      (tester) async {
        final provider = _CoverTestAudioProvider();
        addTearDown(provider.dispose);
        final file = AudioFile(
          path: 'C:/music/invalid_bpm.flac',
          extension: '.flac',
          size: 1024,
          modified: DateTime(2026),
          bpm: 120.0,
          status: ProcessingStatus.success,
        );

        await pumpDialog(tester, provider: provider, file: file);

        // Enter invalid decimal-only "." in BPM, then switch to Cover tab.
        final bpmField = find.widgetWithText(TextFormField, 'BPM (节拍)');
        await tester.ensureVisible(bpmField);
        await tester.enterText(bpmField, '.');
        await tester.pump();

        await tester.tap(find.text('封面'));
        await tester.pumpAndSettle();

        // Confirm from Cover tab must fail validation and switch back to Tags.
        await tester.tap(find.widgetWithText(FilledButton, '确认'));
        await tester.pumpAndSettle();

        expect(provider.updateCallCount, 0);
        expect(find.byType(MetadataEditDialog), findsOneWidget);
        expect(find.text('主要信息'), findsOneWidget);
      },
    );

    testWidgets(
      'English Cover tab header with pending removal + Restore fits cleanly at 600px width without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(680, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final origBytes = _buildTestBmp(64, 64);
        final provider = _CoverTestAudioProvider()
          ..initialCover = CoverImageData(
            bytes: origBytes,
            mimeType: at.MimeType.bmp,
            width: 64,
            height: 64,
          );
        addTearDown(provider.dispose);
        final file = AudioFile(
          path: 'C:/music/en_layout.flac',
          extension: '.flac',
          size: 1024,
          modified: DateTime(2026),
          status: ProcessingStatus.success,
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<AudioProvider>.value(
            value: provider,
            child: MaterialApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(body: MetadataEditDialog(file: file)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Cover'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Remove'));
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Marked for removal (pending save)'), findsOneWidget);
        expect(find.text('Restore original'), findsOneWidget);
      },
    );

    testWidgets(
      'Apply button starts disabled when unchanged and Confirm closes without disk write',
      (tester) async {
        final origBytes = _buildTestBmp(64, 64);
        final provider = _CoverTestAudioProvider()
          ..initialCover = CoverImageData(
            bytes: origBytes,
            mimeType: at.MimeType.bmp,
            width: 64,
            height: 64,
          );
        addTearDown(provider.dispose);
        final file = AudioFile(
          path: 'C:/music/clean.flac',
          extension: '.flac',
          size: 1024,
          modified: DateTime(2026),
          status: ProcessingStatus.success,
        );

        await pumpDialog(tester, provider: provider, file: file);

        final applyBtn = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, '应用'),
        );
        expect(applyBtn.onPressed, isNull);

        await tester.tap(find.widgetWithText(FilledButton, '确认'));
        await tester.pumpAndSettle();

        expect(find.byType(MetadataEditDialog), findsNothing);
        expect(provider.updateCallCount, 0);
        expect(provider.sidecarSaveCount, 0);
      },
    );

    testWidgets(
      'supports sidecar cover switching, folder-shared confirmation, and sidecar-only save without rewriting audio file',
      (tester) async {
        final sidecarBytes = _buildTestBmp(64, 64);
        final replacementBytes = _buildTestBmp(80, 80);
        final sidecarCover = CoverImageData(
          bytes: sidecarBytes,
          mimeType: at.MimeType.bmp,
          width: 64,
          height: 64,
        );
        final provider = _CoverTestAudioProvider()
          ..initialCover = null
          ..initialSidecar = SidecarCoverInfo(
            path: 'C:/music/cover.bmp',
            fileName: 'cover.bmp',
            scope: SidecarCoverScope.folderShared,
            cover: sidecarCover,
          )
          ..pickedCover = CoverImageData(
            bytes: replacementBytes,
            mimeType: at.MimeType.bmp,
            width: 80,
            height: 80,
          );
        addTearDown(provider.dispose);

        final file = AudioFile(
          path: 'C:/music/demo.flac',
          extension: '.flac',
          size: 1024,
          modified: DateTime(2026),
          status: ProcessingStatus.success,
        );

        await pumpDialog(tester, provider: provider, file: file);
        await tester.tap(find.text('封面'));
        await tester.pumpAndSettle();

        // Embedded is missing while sidecar exists -> defaults to sidecar view.
        expect(find.text('当前外挂：cover.bmp'), findsOneWidget);
        expect(find.textContaining('目录共享封面（cover.bmp）'), findsOneWidget);

        // Replace sidecar cover, press Confirm -> asks confirmation for shared cover.
        await tester.tap(find.text('更换'));
        await tester.pumpAndSettle();

        final applyBtn = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, '应用'),
        );
        expect(applyBtn.onPressed, isNotNull);

        await tester.tap(find.widgetWithText(FilledButton, '确认'));
        await tester.pumpAndSettle();

        expect(find.text('确认修改目录共享封面？'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, '确认').last);
        await tester.pumpAndSettle();

        expect(find.byType(MetadataEditDialog), findsNothing);
        expect(provider.updateCallCount, 0);
        expect(provider.sidecarSaveCount, 1);
      },
    );

    testWidgets(
      'updates projected sidecar filename live when AudioProvider.coverSidecarNaming changes',
      (tester) async {
        final provider = _CoverTestAudioProvider()
          ..initialCover = null
          ..initialSidecar = null;
        addTearDown(provider.dispose);

        final file = AudioFile(
          path: 'C:/music/demo.flac',
          extension: '.flac',
          size: 1024,
          modified: DateTime(2026),
          status: ProcessingStatus.success,
        );

        await pumpDialog(tester, provider: provider, file: file);
        await tester.tap(find.text('封面'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('外挂封面'));
        await tester.pumpAndSettle();

        expect(find.text('新建时将保存为同目录 cover.jpg'), findsOneWidget);

        provider.setCoverSidecarNaming(CoverSidecarNaming.folder);
        await tester.pumpAndSettle();
        expect(find.text('新建时将保存为同目录 folder.jpg'), findsOneWidget);

        provider.setCoverSidecarNaming(CoverSidecarNaming.trackName);
        await tester.pumpAndSettle();
        expect(find.text('新建时将保存为同目录 demo.jpg'), findsOneWidget);
      },
    );
  });

  group('CoverImageService sidecar detection and atomic writes', () {
    test(
      'detects track-named over folder-shared cover and cleans up old extension on format change',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'bragimint_sidecar_test_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final audioPath = '${tempDir.path}\\song.flac';
        await File(audioPath).writeAsBytes(const [0, 1, 2]);
        final bmpBytes = _buildTestBmp(32, 32);
        final bmpCover = CoverImageService.inspectBytes(bmpBytes)!;

        // 1) Folder-shared cover.bmp detected when track-named is absent.
        await File('${tempDir.path}\\cover.bmp').writeAsBytes(bmpBytes);
        final shared = await CoverImageService.detectSidecarCover(audioPath);
        expect(shared, isNotNull);
        expect(shared!.fileName, 'cover.bmp');
        expect(shared.scope, SidecarCoverScope.folderShared);

        // 2) Track-named song.bmp takes priority over cover.bmp.
        await File('${tempDir.path}\\song.bmp').writeAsBytes(bmpBytes);
        final trackNamed = await CoverImageService.detectSidecarCover(
          audioPath,
        );
        expect(trackNamed, isNotNull);
        expect(trackNamed!.fileName, 'song.bmp');
        expect(trackNamed.scope, SidecarCoverScope.trackNamed);

        // 3) Replacing cover.bmp with JPEG writes cover.jpg and removes cover.bmp.
        final jpegBytes = Uint8List.fromList([
          0xff,
          0xd8,
          0xff,
          0xc0,
          0x00,
          0x11,
          0x08,
          0x00,
          0x10,
          0x00,
          0x10,
          0x03,
          0x01,
          0x11,
          0x00,
          0xff,
          0xd9,
        ]);
        final jpegCover = CoverImageService.inspectBytes(jpegBytes)!;
        final saved = await CoverImageService.writeSidecarCover(
          audioPath,
          jpegCover,
          naming: CoverSidecarNaming.cover,
          existingSidecarPath: shared.path,
        );
        expect(saved.fileName, 'cover.jpg');
        expect(await File('${tempDir.path}\\cover.jpg').exists(), isTrue);
        expect(await File('${tempDir.path}\\cover.bmp').exists(), isFalse);

        // 4) Reject deleting outside directory or the audio file itself.
        await expectLater(
          CoverImageService.deleteSidecarCover(
            audioPath,
            audioFilePath: audioPath,
          ),
          throwsArgumentError,
        );
        await expectLater(
          CoverImageService.deleteSidecarCover(
            '${tempDir.parent.path}\\outside.jpg',
            audioFilePath: audioPath,
          ),
          throwsArgumentError,
        );
        expect(bmpCover.width, 32);
      },
    );
  });
}
