import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/providers/data_providers.dart';
import 'package:studyflow/providers/sync_providers.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/user_repository.dart';

import 'helpers/fake_remote_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  late FakeRemoteStore remote;
  late StreamController<bool> online;
  late ProviderContainer container;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('studyflow_ctrl');
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'studyflow.db'),
    );
    await UserRepository(db).ensureUser(id: 'ana');
    remote = FakeRemoteStore();
    online = StreamController<bool>();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        remoteStoreProvider.overrideWithValue(remote),
        onlineProvider.overrideWith((ref) => online.stream),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    // Brez await: close() bi čakal v nedogled, če toka nihče ni poslušal.
    unawaited(online.close());
    await db.close();
  });

  /// Počaka, da se zaključijo asinhrona opravila (baza, lažni Firestore).
  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// Čaka, dokler pogoj ne velja, največ 5 sekund. Fiksen čas čakanja
  /// na počasnem strežniku GitHub Actions ni vedno dovolj.
  Future<void> waitUntil(bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!condition() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  SyncStatus current() => container.read(syncControllerProvider);

  Future<void> login() async {
    container.listen(syncControllerProvider, (_, _) {});
    container.read(activeUserProvider.notifier).set('ana');
    await settle();
  }

  Future<void> addSubject(String name) => container
      .read(subjectRepositoryProvider)
      .create(userId: 'ana', name: name, color: 0);

  test('gost se ne sinhronizira', () {
    expect(container.read(syncControllerProvider).phase, SyncPhase.guest);
  });

  test('ob prijavi s povezavo se podatki pošljejo', () async {
    online.add(true);
    await addSubject('Matematika');
    await login();
    await waitUntil(() => current().lastSyncedAt != null);

    final status = current();
    expect(status.phase, SyncPhase.idle);
    expect(status.pending, 0);
    expect(status.lastSyncedAt, isNotNull);
    expect(remote.docs('ana', 'subjects'), hasLength(1));
  });

  test('brez povezave pokaže stanje in pošlje ob obnovitvi', () async {
    online.add(false);
    await addSubject('Matematika');
    await login();
    await waitUntil(() => current().phase == SyncPhase.offline);

    var status = current();
    expect(status.phase, SyncPhase.offline);
    expect(status.pending, 1);
    expect(status.message, contains('Ni povezave'));
    expect(remote.docs('ana', 'subjects'), isEmpty);

    online.add(true);
    await waitUntil(
      () => current().phase == SyncPhase.idle && current().pending == 0,
    );

    status = current();
    expect(status.phase, SyncPhase.idle);
    expect(status.pending, 0);
    expect(remote.docs('ana', 'subjects'), hasLength(1));
  });

  test('napaka strežnika je prikazana, spremembe ostanejo', () async {
    online.add(true);
    remote.offline = true;
    await addSubject('Matematika');
    await login();
    await waitUntil(() => current().phase == SyncPhase.offline);

    final status = current();
    expect(status.phase, SyncPhase.offline);
    expect(status.message, isNotNull);
    expect(status.pending, 1);
  });

  test('brez Firebase pove, da sinhronizacija ni mogoča', () async {
    final noFirebase = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        remoteStoreProvider.overrideWithValue(null),
        onlineProvider.overrideWith((ref) => Stream.value(true)),
      ],
    );
    addTearDown(noFirebase.dispose);
    noFirebase.listen(syncControllerProvider, (_, _) {});
    noFirebase.read(activeUserProvider.notifier).set('ana');
    await waitUntil(
      () => noFirebase.read(syncControllerProvider).phase == SyncPhase.error,
    );

    final status = noFirebase.read(syncControllerProvider);
    expect(status.phase, SyncPhase.error);
    expect(status.message, contains('Firebase'));
  });
}
