import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/models/models.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/data_exception.dart';
import 'package:studyflow/services/database/material_repository.dart';
import 'package:studyflow/services/database/session_repository.dart';
import 'package:studyflow/services/database/subject_repository.dart';
import 'package:studyflow/services/database/task_repository.dart';

void main() {
  // Testi uporabljajo pravo SQLite bazo v pomnilniku (sqflite_common_ffi),
  // zato preverijo tudi SQL, tuje ključe in omejitve CHECK.
  sqfliteFfiInit();

  late Database db;
  late SubjectRepository subjects;
  late TaskRepository tasks;
  late SessionRepository sessions;
  var clock = DateTime.utc(2026, 12, 14, 9);
  var nextId = 0;

  DateTime now() => clock;
  String newId() => 'id${nextId++}';

  setUp(() async {
    clock = DateTime.utc(2026, 12, 14, 9);
    nextId = 0;
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    subjects = SubjectRepository(db, now: now, newId: newId);
    tasks = TaskRepository(db, now: now, newId: newId);
    sessions = SessionRepository(db, now: now, newId: newId);
  });

  tearDown(() => db.close());

  Future<Subject> addSubject([String name = 'Podatkovne baze']) =>
      subjects.create(userId: guestUserId, name: name, color: 0xFF7A9E7E);

  Future<Task> addTask(String subjectId, {int estimated = 150}) => tasks.create(
    subjectId: subjectId,
    title: 'Kolokvij iz SQL',
    type: TaskType.midterm,
    dueAt: DateTime.utc(2027, 1, 10),
    priority: 3,
    difficulty: Difficulty.high,
    estimatedMinutes: estimated,
  );

  test('Gradivo je vezano na aktiven predmet in račun', () async {
    final subject = await addSubject();
    final notes = MaterialRepository(db, guestUserId);
    final other = MaterialRepository(db, 'other');
    await expectLater(
      notes.add(subject.id, ' ', 'x'),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      other.add(subject.id, 'A', 'x'),
      throwsA(isA<NotFoundException>()),
    );
    await notes.add(subject.id, ' A ', 'Zapisi');
    final note = (await notes.list()).single;
    expect(note.title, 'A');
    expect(note.body, 'Zapisi');
    expect(await other.list(), isEmpty);
    await expectLater(other.remove(note.id), throwsA(isA<NotFoundException>()));
    await notes.remove(note.id);
    expect(await notes.list(), isEmpty);
  });

  test('Arhiviranje skrije le gradiva izbranega predmeta', () async {
    final first = await addSubject('A');
    final second = await addSubject('B');
    final notes = MaterialRepository(db, guestUserId);
    await notes.add(first.id, 'Prvi', 'Vsebina A');
    await notes.add(second.id, 'Drugi', 'Vsebina B');
    final hiddenId = (await notes.list())
        .firstWhere((n) => n.subjectId == first.id)
        .id;
    await subjects.setArchived(first.id, true);
    await expectLater(
      notes.remove(hiddenId),
      throwsA(isA<NotFoundException>()),
    );
    expect((await notes.list()).single.subjectId, second.id);
    await expectLater(
      notes.add(first.id, 'X', 'Y'),
      throwsA(isA<NotFoundException>()),
    );
    await subjects.setArchived(first.id, false);
    final restored = await notes.list();
    expect(restored.map((n) => n.title), ['Drugi', 'Prvi']);
    expect(restored.last.body, 'Vsebina A');
  });

  test('UUID v4, vrstni red in mehki izbris gradiva', () async {
    final subject = await addSubject();
    final notes = MaterialRepository(db, guestUserId, now: now);
    await notes.add(subject.id, 'Prvi', 'A');
    await notes.add(subject.id, 'Drugi', 'B');
    final saved = await notes.list();
    expect(saved.map((note) => note.title), ['Drugi', 'Prvi']);
    expect(saved.map((note) => note.id).toSet(), hasLength(2));
    for (final note in saved) {
      expect(
        note.id,
        matches(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      );
    }
    await db.rawUpdate('UPDATE materials SET synced_at = updated_at');
    clock = clock.add(const Duration(seconds: 1));
    final id = saved.first.id;
    await notes.remove(id);
    expect((await notes.list()).single.id, saved.last.id);
    final row = (await db.query(
      'materials',
      where: 'id = ?',
      whereArgs: [id],
    )).single;
    expect(row['deleted'], 1);
    expect(row['updated_at'], clock.millisecondsSinceEpoch);
    expect(row['synced_at'], isNull);
    await expectLater(notes.remove(id), throwsA(isA<NotFoundException>()));
  });

  test('Izbris predmeta označi le njegova gradiva', () async {
    final a = await addSubject('A');
    final b = await addSubject('B');
    final notes = MaterialRepository(db, guestUserId, now: now);
    await notes.add(a.id, 'A', 'X');
    await notes.add(b.id, 'B', 'Y');
    clock = clock.add(const Duration(minutes: 1));
    await subjects.delete(a.id);
    final row = (await db.query(
      'materials',
      where: 'subject_id = ?',
      whereArgs: [a.id],
    )).single;
    expect(row['deleted'], 1);
    expect(row['updated_at'], clock.millisecondsSinceEpoch);
    expect((await notes.list()).single.subjectId, b.id);
  });

  test('Napaka SQLite se pretvori v DataException', () async {
    final subject = await addSubject();
    final notes = MaterialRepository(db, guestUserId, newId: () => 'duplicate');
    await notes.add(subject.id, 'A', 'X');
    await expectLater(
      notes.add(subject.id, 'B', 'Y'),
      throwsA(isA<DataException>()),
    );
    expect((await notes.list()).single.title, 'A');
  });

  test('Odstranitev priloge z enakim imenom ohrani drugo kopijo', () async {
    final subject = await addSubject();
    final notes = MaterialRepository(db, guestUserId);
    await notes.add(
      subject.id,
      'Vaje.pdf',
      'PDF · 50 KB',
      fileKey: 'local.pdf',
    );
    await notes.add(
      subject.id,
      'Vaje.pdf',
      'PDF · 30 KB',
      fileKey: 'other.pdf',
    );
    final files = await notes.list();
    final selected = files.singleWhere((note) => note.fileKey == 'other.pdf');
    expect(selected.subjectId, subject.id);
    expect(selected.title, 'Vaje.pdf');
    await notes.remove(selected.id);
    expect((await notes.list()).single.fileKey, 'local.pdf');
    final removed = await db.query(
      'materials',
      where: 'id = ?',
      whereArgs: [selected.id],
    );
    expect(removed.single['deleted'], 1);
  });

  group('Baza', () {
    test('ustvari tabele in gostujočega uporabnika', () async {
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(
        tables.map((t) => t['name']),
        containsAll(['users', 'subjects', 'tasks', 'study_sessions']),
      );
      final users = await db.query('users');
      expect(users.single['id'], guestUserId);
    });

    test('tuji ključi so vklopljeni', () async {
      final result = await db.rawQuery('PRAGMA foreign_keys');
      expect(result.single.values.single, 1);
    });

    test('omejitev CHECK zavrne neveljavno prioriteto', () async {
      final subject = await addSubject();
      final row = (await addTask(subject.id)).toMap()
        ..['id'] = 'x'
        ..['priority'] = 7;
      await expectLater(
        () => db.insert('tasks', row),
        throwsA(isA<DatabaseException>()),
      );
    });
  });

  group('SubjectRepository', () {
    test('doda in prebere predmet, ime je obrezano', () async {
      await addSubject('  Matematika  ');
      final list = await subjects.getSubjects(guestUserId);
      expect(list.single.name, 'Matematika');
      expect(list.single.createdAt, clock);
    });

    test('seznam je urejen po imenu', () async {
      await addSubject('strojno učenje');
      await addSubject('Algebra');
      final names = (await subjects.getSubjects(guestUserId))
          .map((s) => s.name);
      expect(names, ['Algebra', 'strojno učenje']);
    });

    test('prazno ime ni dovoljeno', () async {
      await expectLater(
        () => addSubject('   '),
        throwsA(isA<ValidationException>()),
      );
    });

    test('podvojeno ime (ne glede na velike črke) ni dovoljeno', () async {
      await addSubject('Matematika');
      await expectLater(
        () => addSubject('MATEMATIKA'),
        throwsA(isA<DuplicateNameException>()),
      );
    });

    test('ime izbrisanega predmeta je spet prosto', () async {
      final subject = await addSubject('Matematika');
      await subjects.delete(subject.id);
      await addSubject('Matematika');
      expect(await subjects.getSubjects(guestUserId), hasLength(1));
    });

    test('posodobitev shrani spremembe in nov updatedAt', () async {
      final subject = await addSubject();
      clock = clock.add(const Duration(hours: 1));
      await subjects.update(
        subject.copyWith(name: 'Baze', description: '  SQL  '),
      );
      final saved = await subjects.getById(subject.id);
      expect(saved!.name, 'Baze');
      expect(saved.description, 'SQL');
      expect(saved.updatedAt, clock);
    });

    test('posodobitev na podvojeno ime ni dovoljena', () async {
      await addSubject('Matematika');
      final other = await addSubject('Fizika');
      await expectLater(
        () => subjects.update(other.copyWith(name: 'matematika')),
        throwsA(isA<DuplicateNameException>()),
      );
    });

    test('arhiviran predmet je skrit, a ga lahko prikažemo', () async {
      final subject = await addSubject();
      await subjects.setArchived(subject.id, true);
      expect(await subjects.getSubjects(guestUserId), isEmpty);
      final all = await subjects.getSubjects(
        guestUserId,
        includeArchived: true,
      );
      expect(all.single.archived, isTrue);
    });

    test('brisanje predmeta izbriše tudi njegove naloge in seje', () async {
      final subject = await addSubject();
      final task = await addTask(subject.id);
      await sessions.plan(
        userId: guestUserId,
        taskId: task.id,
        start: DateTime.utc(2026, 12, 15, 14),
        minutes: 50,
      );
      await subjects.delete(subject.id);

      expect(await subjects.getById(subject.id), isNull);
      expect(await tasks.getById(task.id), isNull);
      expect(await sessions.getForTask(task.id), isEmpty);
      // Mehko brisanje: vrstice ostanejo za sinhronizacijo.
      final raw = await db.query(
        'tasks',
        where: 'id = ?',
        whereArgs: [task.id],
      );
      expect(raw.single['deleted'], 1);
    });

    test('brisanje neobstoječega predmeta sproži NotFoundException', () async {
      await expectLater(
        () => subjects.delete('ne-obstaja'),
        throwsA(isA<NotFoundException>()),
      );
    });

    test('šteje naloge po predmetih', () async {
      final a = await addSubject('A');
      final b = await addSubject('B');
      await addTask(a.id);
      await addTask(a.id);
      expect(await subjects.taskCounts(guestUserId), {a.id: 2, b.id: 0});
    });
  });

  group('TaskRepository', () {
    test('naloga za izbrisan predmet ni dovoljena', () async {
      final subject = await addSubject();
      await subjects.delete(subject.id);
      await expectLater(
        () => addTask(subject.id),
        throwsA(isA<NotFoundException>()),
      );
    });

    test('neveljavna prioriteta je ValidationException', () async {
      final subject = await addSubject();
      await expectLater(
        () => tasks.create(
          subjectId: subject.id,
          title: 'Vaje',
          type: TaskType.assignment,
          dueAt: DateTime.utc(2027),
          priority: 9,
          difficulty: Difficulty.low,
          estimatedMinutes: 30,
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('odprte naloge so urejene po roku, brez opravljenih', () async {
      final subject = await addSubject();
      final later = await addTask(subject.id);
      final sooner = await tasks.create(
        subjectId: subject.id,
        title: 'Domača naloga',
        type: TaskType.assignment,
        dueAt: DateTime.utc(2026, 12, 20),
        priority: 1,
        difficulty: Difficulty.low,
        estimatedMinutes: 30,
      );
      final done = await addTask(subject.id);
      await tasks.setStatus(done.id, TaskStatus.done);

      final open = await tasks.getOpenTasks(guestUserId);
      expect(open.map((t) => t.id), [sooner.id, later.id]);
    });

    test('opravljena naloga dobi datum zaključka, odprta ga izgubi', () async {
      final task = await addTask((await addSubject()).id);
      final done = await tasks.setStatus(task.id, TaskStatus.done);
      expect(done.completedAt, clock);
      final reopened = await tasks.setStatus(task.id, TaskStatus.inProgress);
      expect(reopened.completedAt, isNull);
      expect((await tasks.getById(task.id))!.completedAt, isNull);
    });

    test('brisanje naloge izbriše tudi njene seje', () async {
      final task = await addTask((await addSubject()).id);
      await sessions.plan(
        userId: guestUserId,
        taskId: task.id,
        start: DateTime.utc(2026, 12, 15, 14),
        minutes: 25,
      );
      await tasks.delete(task.id);
      expect(await sessions.getForTask(task.id), isEmpty);
    });
  });

  group('SessionRepository', () {
    test('seje v izbranem tednu, urejene po začetku', () async {
      final monday = DateTime.utc(2026, 12, 14);
      await sessions.plan(
        userId: guestUserId,
        start: monday.add(const Duration(days: 2, hours: 10)),
        minutes: 30,
      );
      await sessions.plan(
        userId: guestUserId,
        start: monday.add(const Duration(hours: 14)),
        minutes: 30,
      );
      await sessions.plan(
        userId: guestUserId,
        start: monday.add(const Duration(days: 8)),
        minutes: 30,
      );
      final week = await sessions.getBetween(
        guestUserId,
        monday,
        monday.add(const Duration(days: 7)),
      );
      expect(week, hasLength(2));
      expect(week.first.plannedStart, monday.add(const Duration(hours: 14)));
    });

    test('prekrivajoča seja je zavrnjena, zaporedna pa ne', () async {
      final start = DateTime.utc(2026, 12, 15, 14);
      await sessions.plan(userId: guestUserId, start: start, minutes: 50);
      await expectLater(
        () => sessions.plan(
          userId: guestUserId,
          start: start.add(const Duration(minutes: 30)),
          minutes: 30,
        ),
        throwsA(isA<OverlapException>()),
      );
      await sessions.plan(
        userId: guestUserId,
        start: start.add(const Duration(minutes: 50)),
        minutes: 30,
      );
    });

    test('termin izpuščene seje se lahko ponovno uporabi', () async {
      final start = DateTime.utc(2026, 12, 15, 14);
      final missed = await sessions.plan(
        userId: guestUserId,
        start: start,
        minutes: 50,
      );
      await sessions.markMissed(missed.id);
      await sessions.plan(userId: guestUserId, start: start, minutes: 50);
    });

    test('zaključek seje prišteje minute nalogi in jo začne', () async {
      final task = await addTask((await addSubject()).id);
      final session = await sessions.plan(
        userId: guestUserId,
        taskId: task.id,
        start: DateTime.utc(2026, 12, 15, 14),
        minutes: 50,
      );
      await sessions.complete(session.id, 25);

      final saved = await tasks.getById(task.id);
      expect(saved!.actualMinutes, 25);
      expect(saved.remainingMinutes, 125);
      expect(saved.status, TaskStatus.inProgress);
    });

    test('ponovni zaključek iste seje ne podvoji minut', () async {
      final task = await addTask((await addSubject()).id);
      final session = await sessions.plan(
        userId: guestUserId,
        taskId: task.id,
        start: DateTime.utc(2026, 12, 15, 14),
        minutes: 50,
      );
      await sessions.complete(session.id, 25);
      await expectLater(
        () => sessions.complete(session.id, 25),
        throwsA(isA<ValidationException>()),
      );
      expect((await tasks.getById(task.id))!.actualMinutes, 25);
    });

    test('Pomodoro seja brez naloge se shrani', () async {
      final saved = await sessions.recordCompleted(
        userId: guestUserId,
        start: DateTime.utc(2026, 12, 14, 8),
        activeMinutes: 25,
      );
      expect(saved.taskId, isNull);
      expect(saved.state, SessionState.completed);
    });

    test('napaka pri nalogi razveljavi celotno transakcijo', () async {
      // Naloga ne obstaja: tudi seja se ne sme shraniti.
      await expectLater(
        () => sessions.recordCompleted(
          userId: guestUserId,
          taskId: 'ne-obstaja',
          start: DateTime.utc(2026, 12, 14, 8),
          activeMinutes: 25,
        ),
        throwsA(isA<DataException>()),
      );
      expect(await db.query('study_sessions'), isEmpty);
    });
  });
}
