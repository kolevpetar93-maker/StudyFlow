import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/models/models.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/data_exception.dart';
import 'package:studyflow/services/database/session_repository.dart';
import 'package:studyflow/services/database/subject_repository.dart';
import 'package:studyflow/services/database/task_repository.dart';
import 'package:studyflow/services/database/user_repository.dart';

void main() {
  sqfliteFfiInit();

  late Database db;
  late UserRepository users;
  late SubjectRepository subjects;
  late SessionRepository sessions;
  final now = DateTime.utc(2026, 12, 15, 10);

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    users = UserRepository(db, now: () => now);
    subjects = SubjectRepository(db, now: () => now);
    sessions = SessionRepository(db, now: () => now);
  });

  tearDown(() => db.close());

  Future<Subject> addSubject(String userId, String name) =>
      subjects.create(userId: userId, name: name, color: 0xFF000000);

  test('ensureUser ustvari račun enkrat in posodobi e-naslov', () async {
    await users.ensureUser(id: 'ana', email: 'ana@a.si');
    await users.ensureUser(id: 'ana', email: 'ana@b.si', displayName: 'Ana');

    final rows = await db.query('users', where: 'id = ?', whereArgs: ['ana']);
    expect(rows, hasLength(1));
    expect(rows.single['email'], 'ana@b.si');
    expect(rows.single['display_name'], 'Ana');
  });

  test('gost ni prijavljen uporabnik', () async {
    await expectLater(
      users.ensureUser(id: guestUserId),
      throwsA(isA<ValidationException>()),
    );
  });

  test('brez podatkov gosta ni vprašanja', () async {
    await users.ensureUser(id: 'ana');
    expect(await users.choiceOnLogin('ana'), GuestDataChoice.none);
  });

  test('s podatki gosta in praznim računom ponudi prenos', () async {
    await addSubject(guestUserId, 'Matematika');
    await users.ensureUser(id: 'ana');
    expect(await users.choiceOnLogin('ana'), GuestDataChoice.offerTransfer);
  });

  test('prenos premakne predmete, naloge in seje v eni transakciji', () async {
    final math = await addSubject(guestUserId, 'Matematika');
    await TaskRepository(db, now: () => now).create(
      subjectId: math.id,
      title: 'Vaje',
      type: TaskType.assignment,
      dueAt: now.add(const Duration(days: 3)),
      priority: 2,
      difficulty: Difficulty.medium,
      estimatedMinutes: 60,
    );
    await sessions.recordCompleted(
      userId: guestUserId,
      start: now.subtract(const Duration(minutes: 25)),
      activeMinutes: 25,
    );
    await users.ensureUser(id: 'ana');

    expect(await users.transferGuestData('ana'), 1);

    expect(await subjects.getSubjects(guestUserId), isEmpty);
    expect((await subjects.getSubjects('ana')).single.name, 'Matematika');
    expect(await users.hasData(guestUserId), isFalse);
    final moved = await db.query(
      'study_sessions',
      where: 'user_id = ?',
      whereArgs: ['ana'],
    );
    expect(moved, hasLength(1));
    // Naloga ostane pri svojem predmetu, ki je zdaj v računu.
    expect(await TaskRepository(db).getForSubject(math.id), hasLength(1));
    // Po prenosu ne vprašamo več.
    expect(await users.choiceOnLogin('ana'), GuestDataChoice.none);
  });

  test('račun s svojimi podatki ne dobi podatkov gosta', () async {
    await addSubject(guestUserId, 'Matematika');
    await users.ensureUser(id: 'ana');
    await addSubject('ana', 'Fizika');

    expect(await users.choiceOnLogin('ana'), GuestDataChoice.none);
    await expectLater(
      users.transferGuestData('ana'),
      throwsA(isA<ValidationException>()),
    );
    // Neuspešen prenos ne spremeni ničesar.
    expect((await subjects.getSubjects(guestUserId)).single.name, 'Matematika');
    expect((await subjects.getSubjects('ana')).single.name, 'Fizika');
  });

  test('zavrnitev si zapomnimo in podatki ostanejo gostu', () async {
    await addSubject(guestUserId, 'Matematika');
    await users.ensureUser(id: 'ana');
    await users.markDecided('ana');

    expect(await users.choiceOnLogin('ana'), GuestDataChoice.none);
    expect(await subjects.getSubjects('ana'), isEmpty);
    expect(await subjects.getSubjects(guestUserId), hasLength(1));
  });

  test('podatki dveh računov se ne pomešajo', () async {
    await users.ensureUser(id: 'ana');
    await users.ensureUser(id: 'bor');
    await addSubject('ana', 'Matematika');
    await addSubject('bor', 'Kemija');

    expect((await subjects.getSubjects('ana')).map((s) => s.name), [
      'Matematika',
    ]);
    expect((await subjects.getSubjects('bor')).map((s) => s.name), ['Kemija']);
    expect(await subjects.getSubjects(guestUserId), isEmpty);
  });

  test('baza različice 1 se nadgradi brez izgube podatkov', () async {
    final dir = await Directory.systemTemp.createTemp('studyflow_migration');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'v1.db');

    // Baza, kot jo je ustvarila prejšnja različica aplikacije.
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          for (final statement in AppDatabase.schemaV1) {
            await db.execute(statement);
          }
          await db.insert('users', {
            'id': guestUserId,
            'display_name': 'Gost',
            'created_at': 0,
          });
          await db.insert('subjects', {
            'id': 's1',
            'user_id': guestUserId,
            'name': 'Matematika',
            'color': 0,
            'created_at': 0,
            'updated_at': 0,
          });
        },
      ),
    );
    await old.close();

    final upgraded = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    addTearDown(upgraded.close);

    expect(await upgraded.getVersion(), AppDatabase.version);
    final guest = await upgraded.query('users');
    expect(guest.single['guest_data_decided'], 0);
    expect(
      (await SubjectRepository(upgraded).getSubjects(guestUserId)).single.name,
      'Matematika',
    );
  });
}
