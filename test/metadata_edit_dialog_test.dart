import 'dart:typed_data';

import 'package:audiotags/audiotags.dart' as at;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/models/audio_file.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/services/cover_image_service.dart';
import 'package:bragimint/widgets/metadata/metadata_edit_dialog.dart';
import 'package:bragimint/widgets/metadata/overflow_text_field.dart';

import 'support/audio_fakes.dart';

void main() {
  testWidgets('MetadataEditDialog renders dual columns with standard fields', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final audioFile = AudioFile(
      path: 'C:/music/test_song.flac',
      extension: '.flac',
      size: 1024,
      modified: DateTime.now(),
      discNumber: 1,
      discTotal: 2,
      bpm: 128.0,
      comment: 'Initial comment',
    );

    final audioProvider = AudioProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<AudioProvider>.value(
        value: audioProvider,
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('zh'), Locale('en')],
          locale: const Locale('zh'),
          home: Scaffold(body: MetadataEditDialog(file: audioFile)),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify dialog header and filename
    expect(find.text('编辑元数据'), findsOneWidget);
    expect(find.text('test_song.flac'), findsOneWidget);

    // Verify primary and extended section headers
    expect(find.text('主要信息'), findsOneWidget);
    expect(find.text('其他项'), findsOneWidget);
    expect(find.text('光盘编号与节拍 (BPM)'), findsOneWidget);

    // Verify pre-populated metadata
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('128.0'), findsOneWidget);
    expect(find.text('Initial comment'), findsOneWidget);
  });

  testWidgets('OverflowTextField displays expand button when text is long', (
    WidgetTester tester,
  ) async {
    final controller = TextEditingController(
      text: 'Super Long Symphony Movement Title That Needs Careful Editing',
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('zh'), Locale('en')],
        locale: const Locale('en'),
        home: Scaffold(
          body: OverflowTextField(
            controller: controller,
            label: 'Title',
            enablePopout: true,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Popout icon button should be present
    final popoutIcon = find.byIcon(Icons.open_in_full);
    expect(popoutIcon, findsOneWidget);

    // Tap the popout button to open the editor dialog
    await tester.tap(popoutIcon);
    await tester.pumpAndSettle();

    // An AlertDialog with Title and Confirm button should be visible
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Title'), findsNWidgets(2)); // label and dialog title

    // Cancel the dialog
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('MetadataEditDialog saves changes to AudioProvider on confirm', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final audioFile = AudioFile(
      path: 'C:/music/test_song.flac',
      extension: '.flac',
      size: 1024,
      modified: DateTime.now(),
      discNumber: 1,
      discTotal: 2,
      bpm: 120.0,
      comment: 'Old comment',
    );

    final testProvider = RecordingAudioProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<AudioProvider>.value(
        value: testProvider,
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('zh'), Locale('en')],
          locale: const Locale('zh'),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => MetadataEditDialog(file: audioFile),
                  ),
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Open dialog
    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();
    expect(find.byType(MetadataEditDialog), findsOneWidget);

    // Enter new Title in primary section
    final titleField = find.widgetWithText(TextFormField, '标题');
    await tester.enterText(titleField, 'New Song Title');

    // Enter new Disc Number and BPM in extended section
    final discNumberField = find.widgetWithText(TextFormField, '光盘号');
    await tester.ensureVisible(discNumberField);
    await tester.enterText(discNumberField, '3');

    final bpmField = find.widgetWithText(TextFormField, 'BPM (节拍)');
    await tester.ensureVisible(bpmField);
    await tester.enterText(bpmField, '135');

    final commentField = find.widgetWithText(TextFormField, '注释');
    await tester.ensureVisible(commentField);
    await tester.enterText(commentField, 'Updated comment text');

    // Tap confirm button
    final confirmButton = find.widgetWithText(FilledButton, '确认');
    await tester.ensureVisible(confirmButton);
    await tester.tap(confirmButton);
    await tester.pumpAndSettle();

    // Dialog should be dismissed
    expect(find.byType(MetadataEditDialog), findsNothing);
    expect(find.text('标签已保存'), findsOneWidget);

    // Provider should have received updated values
    final updated = testProvider.lastUpdate;
    expect(updated, isNotNull);
    expect(updated!.file, equals(audioFile));
    expect(updated.title, equals('New Song Title'));
    expect(updated.discNumber, equals(3));
    expect(updated.bpm, equals(135.0));
    expect(updated.comment, equals('Updated comment text'));
  });

  testWidgets('MetadataEditDialog shows snackbar and stays open when update fails', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final audioFile = AudioFile(
      path: 'C:/music/test_fail.flac',
      extension: '.flac',
      size: 1024,
      modified: DateTime.now(),
      bpm: 120.5,
    );

    final testProvider = RecordingAudioProvider()
      ..updateError = Exception('Disk write failed');

    await tester.pumpWidget(
      ChangeNotifierProvider<AudioProvider>.value(
        value: testProvider,
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('zh'), Locale('en')],
          locale: const Locale('zh'),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => MetadataEditDialog(file: audioFile),
                  ),
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Open dialog
    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();
    expect(find.byType(MetadataEditDialog), findsOneWidget);

    // BPM should accept decimal prefilled value 120.5 without validation error
    final bpmField = find.widgetWithText(TextFormField, 'BPM (节拍)');
    expect(bpmField, findsOneWidget);
    expect(find.text('120.5'), findsOneWidget);

    // Apply button starts disabled until a field changes.
    final initialApply = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '应用'),
    );
    expect(initialApply.onPressed, isNull);

    // Edit a field so Confirm performs a real write and exercises error handling.
    await tester.enterText(find.byType(TextFormField).first, 'Edited Song');
    await tester.pump();

    // Tap confirm button
    final confirmButton = find.widgetWithText(FilledButton, '确认');
    await tester.ensureVisible(confirmButton);
    await tester.tap(confirmButton);
    await tester.pumpAndSettle();

    // Dialog should NOT be dismissed because save failed
    expect(find.byType(MetadataEditDialog), findsOneWidget);

    // SnackBar with localized error message should be displayed (no raw Exception)
    expect(find.text('操作失败，请查看日志了解详情'), findsOneWidget);
    expect(find.textContaining('Exception:'), findsNothing);
  });

  testWidgets(
    'OverflowTextField keeps Tooltip mounted and populates message past 25 chars without losing focus',
    (WidgetTester tester) async {
      final controller = TextEditingController(text: 'Short');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en')],
          locale: const Locale('en'),
          home: Scaffold(
            body: OverflowTextField(
              controller: controller,
              label: 'Dynamic Label',
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Initially short text should keep Tooltip mounted with empty message
      expect(find.byType(Tooltip), findsOneWidget);
      expect(tester.widget<Tooltip>(find.byType(Tooltip)).message, isEmpty);

      // Focus the field and cross the 25 -> 26 character threshold without losing focus
      await tester.tap(find.byType(TextFormField));
      await tester.pump();
      await tester.enterText(
        find.byType(TextFormField),
        'This is a long text that definitely exceeds twenty five characters',
      );
      await tester.pumpAndSettle();

      // Tooltip should now show the full text while preserving keyboard focus
      expect(find.byType(Tooltip), findsOneWidget);
      final tooltipWidget = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tooltipWidget.message, equals(controller.text));
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
    },
  );

  testWidgets(
    'OverflowTextField enforces numeric integer and decimal input limits',
    (WidgetTester tester) async {
      final intController = TextEditingController();
      final decimalController = TextEditingController();
      addTearDown(intController.dispose);
      addTearDown(decimalController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en')],
          locale: const Locale('en'),
          home: Scaffold(
            body: Column(
              children: [
                OverflowTextField(
                  controller: intController,
                  label: 'Year',
                  isNumeric: true,
                  maxLength: 4,
                ),
                OverflowTextField(
                  controller: decimalController,
                  label: 'BPM',
                  isNumeric: true,
                  allowDecimal: true,
                  maxLength: 6,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final yearField = find.widgetWithText(TextFormField, 'Year');
      await tester.enterText(yearField, '20a24b');
      expect(intController.text, '2024');

      final bpmField = find.widgetWithText(TextFormField, 'BPM');
      await tester.enterText(bpmField, '128.5');
      expect(decimalController.text, '128.5');

      await tester.enterText(bpmField, '12.3.4');
      expect(decimalController.text, '128.5');
    },
  );

  testWidgets(
    'MetadataEditDialog confirms discarding unsaved changes and closes immediately when clean',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final audioFile = AudioFile(
        path: 'C:/music/discard_test.flac',
        extension: '.flac',
        size: 1024,
        modified: DateTime.now(),
      );
      final testProvider = RecordingAudioProvider();

      await tester.pumpWidget(
        ChangeNotifierProvider<AudioProvider>.value(
          value: testProvider,
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en')],
            locale: const Locale('en'),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => MetadataEditDialog(file: audioFile),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // Clean dialog closes immediately on Cancel without confirmation.
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(MetadataEditDialog), findsNothing);

      // Dirty dialog prompts discard confirmation; Keep editing stays open, Discard closes.
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Modified');
      await tester.pump();
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved changes?'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(MetadataEditDialog), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(MetadataEditDialog), findsNothing);
    },
  );

  testWidgets(
    'MetadataEditDialog disables Save while awaiting shared sidecar confirmation and resets on cancel',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final audioFile = AudioFile(
        path: 'C:/music/song.flac',
        extension: '.flac',
        size: 1024,
        modified: DateTime.now(),
      );
      final testProvider = _SharedSidecarAudioProvider(
        SidecarCoverInfo(
          path: 'C:/music/cover.png',
          fileName: 'cover.png',
          scope: SidecarCoverScope.folderShared,
          cover: CoverImageData(
            bytes: Uint8List.fromList(const <int>[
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
              0x08,
              0xD7,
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
            ]),
            mimeType: at.MimeType.png,
            width: 1,
            height: 1,
          ),
        ),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AudioProvider>.value(
          value: testProvider,
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en')],
            locale: const Locale('en'),
            home: Scaffold(body: MetadataEditDialog(file: audioFile)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.image_outlined));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();

      final dialogConfirmButton = find.descendant(
        of: find.byType(MetadataEditDialog),
        matching: find.widgetWithText(FilledButton, 'Confirm'),
      );
      await tester.tap(dialogConfirmButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        tester.widget<FilledButton>(dialogConfirmButton).onPressed,
        isNull,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextButton, 'Cancel'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(
        tester.widget<FilledButton>(dialogConfirmButton).onPressed,
        isNotNull,
      );
      expect(testProvider.updateCallCount, 0);
    },
  );
}

class _SharedSidecarAudioProvider extends RecordingAudioProvider {
  _SharedSidecarAudioProvider(this.sidecarInfo);

  final SidecarCoverInfo sidecarInfo;

  @override
  Future<CoverImageData?> loadEmbeddedCover(AudioFile file) async => null;

  @override
  Future<SidecarCoverInfo?> loadSidecarCover(AudioFile file) async =>
      sidecarInfo;
}
