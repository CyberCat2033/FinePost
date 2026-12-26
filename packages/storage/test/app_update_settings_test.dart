import 'dart:io';

import 'package:finepost_storage/finepost_storage.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late SqliteWorkspaceRepository repo;
  late String path;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('update-settings-');
    path = '${dir.path}/workspace.sqlite';
    repo = SqliteWorkspaceRepository.open(databasePath: path);
  });
  tearDown(() async {
    await repo.close();
    dir.deleteSync(recursive: true);
  });

  test(
    'update keys survive Studio snapshots, restart and failed handoff',
    () async {
      expect(await repo.loadUpdatePreferences(), (
        autoCheckUpdates: true,
        notifyUpdates: true,
      ));
      await repo.saveUpdatePreferences(autoCheckUpdates: false);
      await repo.saveUpdatePreferences(notifyUpdates: false);
      final record = AppUpdateRecord(
        maxSeenBuild: 200,
        confirmedBuild: 100,
        pendingBuild: 200,
        dismissedBuild: 200,
        lastCheckedAt: DateTime.utc(2026, 12, 25),
      );
      await repo.saveUpdateRecord(record);
      await repo.saveSettings(const AppSettings(localeCode: 'ru'));
      await repo.close();
      repo.reopenAfterUpdateFailure();
      expect((await repo.loadSettings()).localeCode, 'ru');
      expect(await repo.loadUpdatePreferences(), (
        autoCheckUpdates: false,
        notifyUpdates: false,
      ));
      expect((await repo.loadUpdateRecord()).toJson(), record.toJson());
      await expectLater(
        repo.saveUpdateRecord(const AppUpdateRecord(maxSeenBuild: 100)),
        throwsA(
          isA<AppUpdateFailure>().having(
            (e) => e.code,
            'code',
            AppUpdateCode.replay,
          ),
        ),
      );
      expect((await repo.loadUpdateRecord()).maxSeenBuild, 200);
    },
  );

  test(
    'corrupt update JSON does not prevent loading ordinary settings',
    () async {
      await repo.saveSettings(const AppSettings(localeCode: 'ru'));
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      expect(db.userVersion, SqliteWorkspaceRepository.schemaVersion);
      for (final invalid in [
        '{',
        '[]',
        '{"version":1,"confirmedBuild":100,"maxSeenBuild":-1}',
        '{"version":1,"confirmedBuild":100,"maxSeenBuild":150,"lastCheckedAt":"bad"}',
      ]) {
        db.execute(
          'INSERT OR REPLACE INTO app_settings(key,value_json) VALUES (?,?)',
          ['appUpdateState', invalid],
        );
        expect(
          (await repo.loadUpdateRecord()).toJson(),
          const AppUpdateRecord().toJson(),
        );
        expect((await repo.loadSettings()).localeCode, 'ru');
      }
    },
  );
}
