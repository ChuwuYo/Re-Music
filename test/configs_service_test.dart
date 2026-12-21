import 'dart:convert';
import 'dart:io';

import 'package:bragimint/services/configs_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('AppConfigsStore.load', () {
    test('prefers current exe config over current user config', () async {
      final dir = await Directory.systemTemp.createTemp('configs_test_');
      addTearDown(() => dir.delete(recursive: true));
      final exeFile = File(p.join(dir.path, 'exe.json'));
      final userFile = File(p.join(dir.path, 'user.json'));
      await exeFile.writeAsString(jsonEncode({'sidebarExpanded': false}));
      await userFile.writeAsString(jsonEncode({'sidebarExpanded': true}));

      final store = AppConfigsStore(
        currentConfigFiles: [exeFile, userFile],
        legacyConfigFiles: const [],
      );
      final loaded = await store.load();
      expect(loaded, isNotNull);
      expect(loaded!.sidebarExpanded, isFalse);
    });

    test(
      'falls back to current user config when exe config is absent',
      () async {
        final dir = await Directory.systemTemp.createTemp('configs_test_');
        addTearDown(() => dir.delete(recursive: true));
        final exeFile = File(p.join(dir.path, 'missing_exe.json'));
        final userFile = File(p.join(dir.path, 'user.json'));
        await userFile.writeAsString(jsonEncode({'sidebarExpanded': false}));

        final store = AppConfigsStore(
          currentConfigFiles: [exeFile, userFile],
          legacyConfigFiles: const [],
        );
        final loaded = await store.load();
        expect(loaded, isNotNull);
        expect(loaded!.sidebarExpanded, isFalse);
      },
    );

    test(
      'does not fall back to legacy ReMusic config when a current config file exists but is corrupt',
      () async {
        final dir = await Directory.systemTemp.createTemp('configs_test_');
        addTearDown(() => dir.delete(recursive: true));
        final currentFile = File(p.join(dir.path, 'current.json'));
        final legacyFile = File(p.join(dir.path, 'legacy.json'));
        await currentFile.writeAsString('{corrupt json');
        await legacyFile.writeAsString(jsonEncode({'sidebarExpanded': false}));

        final store = AppConfigsStore(
          currentConfigFiles: [currentFile],
          legacyConfigFiles: [legacyFile],
        );
        expect(await store.load(), isNull);
      },
    );

    test(
      'migrates from legacy ReMusic config when no current config file exists',
      () async {
        final dir = await Directory.systemTemp.createTemp('configs_test_');
        addTearDown(() => dir.delete(recursive: true));
        final currentFile = File(p.join(dir.path, 'missing_current.json'));
        final legacyFile = File(p.join(dir.path, 'legacy.json'));
        await legacyFile.writeAsString(jsonEncode({'sidebarExpanded': false}));

        final store = AppConfigsStore(
          currentConfigFiles: [currentFile],
          legacyConfigFiles: [legacyFile],
        );
        final loaded = await store.load();
        expect(loaded, isNotNull);
        expect(loaded!.sidebarExpanded, isFalse);
      },
    );

    test(
      'returns null when neither current nor legacy configs are valid',
      () async {
        final dir = await Directory.systemTemp.createTemp('configs_test_');
        addTearDown(() => dir.delete(recursive: true));
        final missingCurrent = File(p.join(dir.path, 'missing_current.json'));
        final corruptLegacy = File(p.join(dir.path, 'corrupt_legacy.json'));
        await corruptLegacy.writeAsString('[]');

        final store = AppConfigsStore(
          currentConfigFiles: [missingCurrent],
          legacyConfigFiles: [corruptLegacy],
        );
        expect(await store.load(), isNull);
      },
    );
  });
}
