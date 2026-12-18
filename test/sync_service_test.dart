import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/models/models.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/material_repository.dart';
import 'package:studyflow/services/database/session_repository.dart';
import 'package:studyflow/services/database/subject_repository.dart';
import 'package:studyflow/services/database/task_repository.dart';
import 'package:studyflow/services/database/user_repository.dart';
import 'package:studyflow/services/sync/remote_store.dart';
import 'package:studyflow/services/sync/sync_service.dart';

import 'helpers/fake_remote_store.dart';

/// Ena naprava: svoja baza SQLite in skupni (lažni) Firestore.
class Device {
  final Database db;
  final SyncService sync;
  final SubjectRepository subjects;
  final TaskRepository tasks;
  final SessionRepository sessions;
  Device._(this.db, this.sync, this.subjects, this.tasks, this.sessions);

  static Future<Device> open(
    RemoteStore remote,
    DateTime Function() now,
  ) async {
    // Vsaka naprava ima svojo datoteko (baze v pomnilniku z isto potjo
    // bi si delile isto bazo).
    final dir = await Directory.systemTemp.createTemp('studyflow_sync');
    final db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: p.join(dir.path, 'studyflow.db'),
    );
    await UserRepository(db).ensureUser(id: 'ana');
    return Device._(
      db,
      SyncService(db, remote, now: now),
      SubjectRepository(db, now: now),
      TaskRepository(db, now: now),
      SessionRepository(db, now: now),
    );
  }
}

void main() {
  sqfliteFfiInit();

  late FakeRemoteStore remote;
  late DateTime clock;
  DateTime now() => clock;
  late Device phone;

  setUp(() async {
    remote = FakeRemoteStore();
    clock = DateTime.utc(2026, 12, 15, 10);
    phone = await Device.open(remote, now);
  });

  tearDown(() => phone.db.close());

  void tick() => clock = clock.add(const Duration(minutes: 1));

  Future<Subject> addSubject(Device d, String name) =>
      d.subjects.create(userId: 'ana', name: name, color: 0xFF000000);

  test('nove spremembe so nesinhronizirane, po sinhronizaciji pa ne', () async {
    await addSubject(phone, 'Matematika');
    expect(await phone.sync.pendingChanges('ana'), 1);

    final result = await phone.sync.sync('ana');

    expect(result.pushed, 1);
    expect(await phone.sync.pendingChanges('ana'), 0);
    expect(remote.docs('ana', 'subjects').values.single['name'], 'Matematika');
    expect(await phone.sync.lastSyncedAt('ana'), isNotNull);
    // Druga sinhronizacija nima česa poslati.
    expect((await phone.sync.sync('ana')).pushed, 0);
  });

  test('brez povezave spremembe počakajo in se pošljejo pozneje', () async {
    remote.offline = true;
    await addSubject(phone, 'Matematika');

    await expectLater(
      phone.sync.sync('ana'),
      throwsA(isA<SyncException>().having((e) => e.offline, 'offline', true)),
    );
    expect(await phone.sync.pendingChanges('ana'), 1);
    // Aplikacija deluje naprej z lokalno bazo.
    expect(await phone.subjects.getSubjects('ana'), hasLength(1));

    remote.offline = false;
    await phone.sync.sync('ana');
    expect(await phone.sync.pendingChanges('ana'), 0);
    expect(remote.docs('ana', 'subjects'), hasLength(1));
  });

  test('druga naprava dobi predmete, naloge in seje', () async {
    final math = await addSubject(phone, 'Matematika');
    final task = await phone.tasks.create(
      subjectId: math.id,
      title: 'Vaje',
      type: TaskType.assignment,
      dueAt: clock.add(const Duration(days: 2)),
      priority: 2,
      difficulty: Difficulty.medium,
      estimatedMinutes: 60,
    );
    await phone.sessions.recordCompleted(
      userId: 'ana',
      taskId: task.id,
      start: clock.subtract(const Duration(minutes: 25)),
      activeMinutes: 25,
    );
    await phone.sync.sync('ana');

    final tablet = await Device.open(remote, now);
    addTearDown(tablet.db.close);
    final result = await tablet.sync.sync('ana');

    expect(result.pulled, 3);
    expect(
      (await tablet.subjects.getSubjects('ana')).single.name,
      'Matematika',
    );
    final tasks = await tablet.tasks.getForSubject(math.id);
    expect(tasks.single.actualMinutes, 25);
    expect(
      await tablet.sessions.getCompleted('ana', since: DateTime(2026)),
      hasLength(1),
    );
    // Prenesene vrstice niso spremembe, ki bi jih bilo treba poslati nazaj.
    expect(await tablet.sync.pendingChanges('ana'), 0);
  });

  test('novejša sprememba velja v obe smeri', () async {
    final math = await addSubject(phone, 'Matematika');
    await phone.sync.sync('ana');
    final tablet = await Device.open(remote, now);
    addTearDown(tablet.db.close);
    await tablet.sync.sync('ana');

    // Telefon preimenuje prej, tablica pozneje: velja tablica.
    tick();
    await phone.subjects.update(math.copyWith(name: 'Matematika 1'));
    tick();
    final onTablet = (await tablet.subjects.getById(math.id))!;
    await tablet.subjects.update(onTablet.copyWith(name: 'Matematika 2'));

    await phone.sync.sync('ana');
    final result = await tablet.sync.sync('ana');
    expect(result.keptLocal, 1);
    await phone.sync.sync('ana');

    expect((await phone.subjects.getById(math.id))!.name, 'Matematika 2');
    expect((await tablet.subjects.getById(math.id))!.name, 'Matematika 2');
  });

  test('posodobljen predmet ohrani svoje naloge', () async {
    final math = await addSubject(phone, 'Matematika');
    await phone.tasks.create(
      subjectId: math.id,
      title: 'Vaje',
      type: TaskType.assignment,
      dueAt: clock.add(const Duration(days: 2)),
      priority: 2,
      difficulty: Difficulty.medium,
      estimatedMinutes: 60,
    );
    await phone.sync.sync('ana');
    final tablet = await Device.open(remote, now);
    addTearDown(tablet.db.close);
    await tablet.sync.sync('ana');

    tick();
    await phone.subjects.update(math.copyWith(name: 'Analiza'));
    await phone.sync.sync('ana');
    await tablet.sync.sync('ana');

    expect((await tablet.subjects.getById(math.id))!.name, 'Analiza');
    expect(await tablet.tasks.getForSubject(math.id), hasLength(1));
  });

  test('izbris se prenese na drugo napravo', () async {
    final math = await addSubject(phone, 'Matematika');
    await phone.sync.sync('ana');
    final tablet = await Device.open(remote, now);
    addTearDown(tablet.db.close);
    await tablet.sync.sync('ana');

    final notes = MaterialRepository(tablet.db, 'ana', now: now);
    await notes.add(math.id, 'Vaje', 'Zapisi');
    tick();
    await phone.subjects.delete(math.id);
    await phone.sync.sync('ana');
    await tablet.sync.sync('ana');

    expect(await tablet.subjects.getSubjects('ana'), isEmpty);
    expect((await tablet.db.query('materials')).single['deleted'], 1);
    expect(await notes.list(), isEmpty);
  });

  test('enako ime z dveh naprav ohrani oba predmeta', () async {
    final tablet = await Device.open(remote, now);
    addTearDown(tablet.db.close);
    await addSubject(phone, 'Fizika');
    await addSubject(tablet, 'Fizika');

    await phone.sync.sync('ana');
    await tablet.sync.sync('ana');
    await phone.sync.sync('ana');

    final names = (await tablet.subjects.getSubjects('ana'))
        .map((s) => s.name)
        .toList();
    expect(names, ['Fizika', 'Fizika (2)']);
    expect(
      (await phone.subjects.getSubjects('ana')).map((s) => s.name),
      unorderedEquals(names),
    );
  });

  test('podatki gosta in drugih računov se ne pošiljajo', () async {
    await phone.subjects.create(
      userId: guestUserId,
      name: 'Gostov predmet',
      color: 0,
    );
    await UserRepository(phone.db).ensureUser(id: 'bor');
    await phone.subjects.create(userId: 'bor', name: 'Borov', color: 0);
    await addSubject(phone, 'Anin');

    await phone.sync.sync('ana');

    expect(remote.data.keys, ['ana']);
    expect(remote.docs('ana', 'subjects').values.single['name'], 'Anin');
    await expectLater(
      phone.sync.sync(guestUserId),
      throwsA(isA<SyncException>()),
    );
  });
}
