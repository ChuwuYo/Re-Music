import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bragimint/constants.dart';
import 'package:bragimint/providers/theme_provider.dart';
import 'package:bragimint/services/system_font_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFontService extends SystemFontService {
  _FakeFontService(this.results);

  final List<List<String>> results;
  int calls = 0;

  @override
  Future<List<String>> loadFamilies() async => results[calls++];
}

class _FakeProcess implements Process {
  _FakeProcess({required this.stdoutStream, required this.exitCodeCompleter});

  final Stream<List<int>> stdoutStream;
  final Completer<int> exitCodeCompleter;
  final StreamController<List<int>> _stdinController =
      StreamController<List<int>>()..stream.listen((_) {});
  @override
  late final IOSink stdin = IOSink(_stdinController.sink);
  bool killed = false;

  @override
  Stream<List<int>> get stdout => stdoutStream;

  @override
  Stream<List<int>> get stderr => const Stream<List<int>>.empty();

  @override
  Future<int> get exitCode => exitCodeCompleter.future;

  @override
  int get pid => 12345;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    return true;
  }
}

void main() {
  group('SystemFontService.parseFamilies', () {
    test('trims, drops blanks/vertical fonts/BOM, dedupes and sorts', () {
      final fonts = SystemFontService.parseFamilies(
        '\uFEFFSegoe UI\r\n  Arial \r\n\r\n@微软雅黑\r\n微软雅黑\r\narial\r\n',
      );
      expect(fonts, ['Arial', 'Segoe UI', '微软雅黑']);
    });

    test('filter is case-insensitive and ignores surrounding spaces', () {
      const fonts = ['Arial', 'Segoe UI', '微软雅黑'];
      expect(SystemFontService.filter(fonts, ' SEGOE '), ['Segoe UI']);
      expect(SystemFontService.filter(fonts, '雅黑'), ['微软雅黑']);
      expect(SystemFontService.filter(fonts, ''), fonts);
    });
  });

  group('ThemeController font family', () {
    test('normalizes blank and built-in names to default (null)', () {
      final controller = ThemeController();
      controller.setFontFamily('  Arial ');
      expect(controller.fontFamily, 'Arial');
      expect(controller.effectiveFontFamily, 'Arial');

      controller.setFontFamily('   ');
      expect(controller.fontFamily, isNull);
      expect(controller.effectiveFontFamily, AppConstants.defaultFontFamily);

      controller.setFontFamily(AppConstants.defaultFontFamily);
      expect(controller.fontFamily, isNull);
    });

    test('caches loaded fonts but retries after an empty result', () async {
      final service = _FakeFontService([
        const [],
        const ['Arial'],
      ]);
      final controller = ThemeController(fontService: service);

      expect(await controller.loadSystemFonts(), isEmpty);
      expect(await controller.loadSystemFonts(), ['Arial']);
      expect(await controller.loadSystemFonts(), ['Arial']);
      expect(service.calls, 2);
    });
  });

  group('SystemFontService.loadFamilies process handling', () {
    test('parses sorted unique families on zero exit code', () async {
      final stdoutController = StreamController<List<int>>();
      final exitCompleter = Completer<int>();
      final fakeProcess = _FakeProcess(
        stdoutStream: stdoutController.stream,
        exitCodeCompleter: exitCompleter,
      );
      final service = SystemFontService(
        timeout: const Duration(milliseconds: 200),
        processStarter: (_, _) async => fakeProcess,
      );

      final future = service.loadFamilies();
      stdoutController.add(utf8.encode('Segoe UI\n微软雅黑\nArial\n'));
      await stdoutController.close();
      exitCompleter.complete(0);

      expect(await future, ['Arial', 'Segoe UI', '微软雅黑']);
      expect(fakeProcess.killed, isFalse);
    });

    test(
      'returns empty cleanly when exit code is non-zero with malformed bytes',
      () async {
        final stdoutController = StreamController<List<int>>();
        final exitCompleter = Completer<int>();
        final fakeProcess = _FakeProcess(
          stdoutStream: stdoutController.stream,
          exitCodeCompleter: exitCompleter,
        );
        final service = SystemFontService(
          timeout: const Duration(milliseconds: 200),
          processStarter: (_, _) async => fakeProcess,
        );

        final future = service.loadFamilies();
        // Deliberate invalid UTF-8 bytes from localized OEM error output.
        stdoutController.add(const [0xff, 0xfe, 0x80]);
        exitCompleter.complete(1);
        await stdoutController.close();

        expect(await future, isEmpty);
      },
    );

    test(
      'kills process cleanly on timeout even when stdout produces truncated UTF-8 later',
      () async {
        final stdoutController = StreamController<List<int>>();
        final exitCompleter = Completer<int>();
        final fakeProcess = _FakeProcess(
          stdoutStream: stdoutController.stream,
          exitCodeCompleter: exitCompleter,
        );
        final service = SystemFontService(
          timeout: const Duration(milliseconds: 30),
          processStarter: (_, _) async => fakeProcess,
        );

        final result = await service.loadFamilies();
        expect(result, isEmpty);
        expect(fakeProcess.killed, isTrue);

        // Emit truncated UTF-8 and close after timeout cleanup to confirm no
        // unhandled async stream error escapes from the cancelled subscription.
        stdoutController.add(const [0xe5, 0xbe]);
        await stdoutController.close();
        exitCompleter.complete(-1);
        await pumpEventQueue();
      },
    );
  });
}
