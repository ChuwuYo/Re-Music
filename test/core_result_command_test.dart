import 'dart:async';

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

    test(
      'Command0 guards re-entrancy and ignores completion after dispose',
      () async {
        var runs = 0;
        final gate = Completer<Result<int, AppErrorCode>>();
        final command = Command0<int, AppErrorCode>(() {
          runs++;
          return gate.future;
        });

        final first = command.execute();
        final second = command.execute();
        expect(runs, 1);
        expect(command.running, isTrue);

        command.dispose();
        gate.complete(const Ok(1));
        await Future.wait([first, second]);
        expect(command.result, isNull);
      },
    );

    test(
      'Command0 skips action if disposed during running notification',
      () async {
        var runs = 0;
        late final Command0<int, AppErrorCode> command;
        command = Command0<int, AppErrorCode>(() async {
          runs++;
          return const Ok(1);
        });
        command.addListener(() {
          if (command.running) {
            command.dispose();
          }
        });

        await command.execute();
        expect(runs, 0);
        expect(command.running, isFalse);
      },
    );

    test(
      'Command0 resets running and rethrows unexpected action error',
      () async {
        final command = Command0<int, AppErrorCode>(() async {
          throw StateError('boom');
        });

        await expectLater(command.execute(), throwsStateError);
        expect(command.running, isFalse);
        expect(command.result, isNull);
        command.dispose();
      },
    );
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
        final artists = ['Artist'];

        coordinator.notifyFileRenamed('/music/old.flac', '/music/new.flac');
        coordinator.notifyMetadataChanged(
          filePath: '/music/new.flac',
          title: 'Title',
          artists: artists,
          album: 'Album',
        );
        artists.add('Mutated');
        await Future<void>.delayed(Duration.zero);

        expect(events, hasLength(2));
        expect(events.first, isA<FileRenamedEvent>());
        expect(events.last, isA<MetadataChangedEvent>());
        final renamed = events.first as FileRenamedEvent;
        final meta = events.last as MetadataChangedEvent;
        expect(meta.trackId, renamed.trackId);
        expect(meta.artists, const ['Artist']);

        await sub.cancel();
        await coordinator.dispose();
      },
    );
  });

  group('AppConfigs schema & domain views', () {
    test(
      'migrateJson upgrades missing schemaVersion without mutating input',
      () {
        final input = <String, dynamic>{'themeHue': 210};
        final migrated = AppConfigs.migrateJson(input);
        expect(input.containsKey('schemaVersion'), isFalse);
        expect(migrated['schemaVersion'], AppConfigs.currentSchemaVersion);
        expect(
          AppConfigs.migrateJson({'schemaVersion': -1})['schemaVersion'],
          AppConfigs.currentSchemaVersion,
        );
        expect(
          AppConfigs.migrateJson({'schemaVersion': 'bad'})['schemaVersion'],
          AppConfigs.currentSchemaVersion,
        );
        expect(
          AppConfigs.migrateJson({'schemaVersion': 0.5})['schemaVersion'],
          AppConfigs.currentSchemaVersion,
        );
        expect(
          AppConfigs.migrateJson({
            'schemaVersion': double.nan,
          })['schemaVersion'],
          AppConfigs.currentSchemaVersion,
        );
        expect(
          AppConfigs.migrateJson({
            'schemaVersion': double.infinity,
          })['schemaVersion'],
          AppConfigs.currentSchemaVersion,
        );
        expect(
          AppConfigs.migrateJson({'schemaVersion': 2})['schemaVersion'],
          2,
        );
        expect(AppConfigs.fromJson({'schemaVersion': 2}).schemaVersion, 2);
        expect(
          AppConfigs.fromJson({'schemaVersion': 0.5}).schemaVersion,
          AppConfigs.currentSchemaVersion,
        );
        expect(
          AppConfigs.fromJson({'themeHue': double.infinity}).themeHue,
          AppConstants.defaultThemeHue,
        );

        final configs = AppConfigs.fromJson(input);
        expect(configs.schemaVersion, AppConfigs.currentSchemaVersion);
        expect(configs.ui.themeHue, 210);
        expect(configs.naming.pattern, configs.pattern);
        expect(configs.metadata.coverSaveTarget, configs.coverSaveTarget);
        expect(configs.transcode.outputFormat, configs.transcodeOutputFormat);
        expect(configs.lyrics.outputFormat, configs.lyricOutputFormat);
        expect(
          configs,
          isNot(
            AppConfigs.fromJson({
              ...input,
              'metadataEnabledSources': ['itunes'],
            }),
          ),
        );
        expect(
          configs,
          isNot(
            AppConfigs.fromJson({
              ...input,
              'lyricTrackOrder': ['original', 'romanization'],
            }),
          ),
        );
      },
    );
  });
}
