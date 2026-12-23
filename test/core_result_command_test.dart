import 'package:bragimint/constants.dart';
import 'package:bragimint/core/command.dart';
import 'package:bragimint/core/result.dart';
import 'package:bragimint/models/app_configs.dart';
import 'package:bragimint/services/file_task_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Result', () {
    test('Ok and Err expose values, errors, equality, and fold', () {
      const ok = Result<int, String>.ok(42);
      const err = Result<int, String>.err('boom');

      expect(ok.isOk, isTrue);
      expect(ok.isErr, isFalse);
      expect(ok.valueOrNull, 42);
      expect(ok.errorOrNull, isNull);
      expect(ok, const Ok<int, String>(42));
      expect(ok.fold(ok: (v) => v + 1, err: (_) => -1), 43);

      expect(err.isOk, isFalse);
      expect(err.isErr, isTrue);
      expect(err.valueOrNull, isNull);
      expect(err.errorOrNull, 'boom');
      expect(err, const Err<int, String>('boom'));
      expect(err.fold(ok: (_) => 'ok', err: (e) => 'err:$e'), 'err:boom');
    });
  });

  group('Command', () {
    test('Command0 runs action and records Ok result', () async {
      final command = Command0<int, AppErrorCode>(() async => const Ok(7));
      expect(command.running, isFalse);
      expect(command.completed, isFalse);

      await command.execute();

      expect(command.running, isFalse);
      expect(command.completed, isTrue);
      expect(command.error, isFalse);
      expect(command.result?.valueOrNull, 7);

      command.clearResult();
      expect(command.result, isNull);
      command.dispose();
    });

    test('Command1 passes argument and records Err result', () async {
      final command = Command1<String, AppErrorCode, String>((input) async {
        if (input.isEmpty) {
          return const Err(AppErrorCode.invalidInput);
        }
        return Ok('hello $input');
      });

      await command.execute('');
      expect(command.error, isTrue);
      expect(command.result?.errorOrNull, AppErrorCode.invalidInput);

      await command.execute('world');
      expect(command.completed, isTrue);
      expect(command.result?.valueOrNull, 'hello world');
      command.dispose();
    });
  });

  group('FileTaskCoordinator modular components', () {
    test('TrackIdRegistry preserves TrackId across remap', () {
      final registry = TrackIdRegistry();
      final id1 = registry.resolve('/music/a.flac');
      expect(id1.isValid, isTrue);
      expect(registry.resolve('/music/a.flac'), id1);

      final remapped = registry.remap('/music/a.flac', '/music/b.flac');
      expect(remapped, id1);
      expect(registry.lookup('/music/a.flac'), isNull);
      expect(registry.lookup('/music/b.flac'), id1);
    });

    test(
      'emits typed WorkspaceEvent stream on rename and metadata change',
      () async {
        final coordinator = FileTaskCoordinator();
        final events = <WorkspaceEvent>[];
        final sub = coordinator.events.listen(events.add);

        coordinator.notifyFileRenamed('/music/old.flac', '/music/new.flac');
        coordinator.notifyMetadataChanged(
          filePath: '/music/new.flac',
          title: 'Title',
          artists: const ['Artist'],
          album: 'Album',
        );
        await Future<void>.delayed(Duration.zero);

        expect(events, hasLength(2));
        expect(events.first, isA<FileRenamedEvent>());
        expect(events.last, isA<MetadataChangedEvent>());
        final renamed = events.first as FileRenamedEvent;
        final meta = events.last as MetadataChangedEvent;
        expect(meta.trackId, renamed.trackId);

        await sub.cancel();
        await coordinator.dispose();
      },
    );
  });

  group('AppConfigs schema & domain views', () {
    test(
      'migrateJson upgrades missing schemaVersion and views reflect fields',
      () {
        final migrated = AppConfigs.migrateJson(const {'themeHue': 210});
        expect(migrated['schemaVersion'], AppConfigs.currentSchemaVersion);

        final configs = AppConfigs.fromJson(const {'themeHue': 210});
        expect(configs.schemaVersion, AppConfigs.currentSchemaVersion);
        expect(configs.ui.themeHue, 210);
        expect(configs.naming.pattern, configs.pattern);
        expect(configs.metadata.coverSaveTarget, configs.coverSaveTarget);
        expect(configs.transcode.outputFormat, configs.transcodeOutputFormat);
        expect(configs.lyrics.outputFormat, configs.lyricOutputFormat);
      },
    );
  });
}
