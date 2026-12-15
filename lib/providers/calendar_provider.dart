import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../services/database/data_exception.dart';
import 'data_providers.dart';

DateTime shiftDay(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);
DateTime mondayOf(DateTime day) => shiftDay(day, 1 - day.weekday);

class CalendarEntry {
  final LearningSession session;
  final String subject, title;
  final int? color;
  const CalendarEntry(this.session, this.subject, this.title, {this.color});
  DateTime get time => session.plannedStart.toLocal();
  DateTime get end => session.plannedEnd.toLocal();
  bool get editable =>
      session.taskId == 'plan-${session.id}' &&
      session.state == SessionState.planned;
  bool get done => session.state == SessionState.completed;
  int get minutes => session.plannedMinutes;
}

/// Vmesnik za proste in zasedene termine. Brez izrecne povezave z
/// zunanjim koledarjem se opravi le lokalno preverjanje.
abstract interface class CalendarAvailability {
  Future<bool> isBusy(String user, DateTime start, DateTime end);
}

final availabilityProvider = Provider<CalendarAvailability?>((ref) => null);

class CalendarStore {
  final Database db;
  final CalendarAvailability? availability;
  CalendarStore(this.db, {this.availability});
  // En termin ima lastno nalogo. Ob spremembi popravimo isto vrstico,
  // drugih nalog in zgodovine zaključenih intervalov ne prepišemo.
  Future<void> save(
    String user, {
    String? id,
    required String subject,
    required String title,
    required DateTime start,
    required int minutes,
    required int color,
  }) => guardDb(() async {
    final name = subject.trim();
    final end = start.add(Duration(minutes: minutes));
    if (name.isEmpty ||
        minutes < 1 ||
        minutes > 1440 ||
        end.isAfter(shiftDay(start, 1))) {
      throw const ValidationException('Preveri predmet in trajanje seje.');
    }
    // Omrežnega klica ne čakamo znotraj transakcije SQLite.
    final source = availability;
    if (source != null) {
      try {
        if (await source.isBusy(user, start, end)) {
          throw const ValidationException(
            'Termin je v zunanjem koledarju že zaseden.',
          );
        }
      } on DataException {
        rethrow;
      } catch (_) {
        throw const DataException(
          'Zasedenosti ni mogoče preveriti. Poskusi znova.',
        );
      }
    }
    await db.transaction((tx) async {
      final now = DateTime.now();
      final key = id ?? const Uuid().v4();
      final taskId = 'plan-$key';
      if (id != null) await _editable(tx, user, key);
      final clashes = await tx.rawQuery(
        '''
       SELECT 1 FROM study_sessions WHERE user_id=? AND id<>? AND deleted=0
       AND state<>? AND planned_start<? AND planned_start+planned_minutes*60000>? LIMIT 1
      ''',
        [
          user,
          key,
          SessionState.missed.dbValue,
          end.millisecondsSinceEpoch,
          start.millisecondsSinceEpoch,
        ],
      );
      if (clashes.isNotEmpty) throw const OverlapException();
      final subjects = await tx.query(
        'subjects',
        where: 'user_id=? AND deleted=0',
        whereArgs: [user],
      );
      final existing = subjects
          .where(
            (s) => (s['name'] as String).toLowerCase() == name.toLowerCase(),
          )
          .firstOrNull;
      if (existing?['archived'] == 1) {
        throw const ValidationException('Najprej obnovi arhivirani predmet.');
      }
      final subjectId = existing?['id'] as String? ?? const Uuid().v4();
      if (existing == null) {
        await tx.insert(
          'subjects',
          Subject(
            id: subjectId,
            userId: user,
            name: name,
            color: color,
            createdAt: now,
            updatedAt: now,
          ).toMap(),
        );
      }
      final task = Task(
        id: taskId,
        subjectId: subjectId,
        title: title.trim().isEmpty ? name : title.trim(),
        type: TaskType.assignment,
        dueAt: end,
        priority: 2,
        difficulty: Difficulty.medium,
        estimatedMinutes: minutes,
        updatedAt: now,
      );
      final session = LearningSession(
        id: key,
        userId: user,
        taskId: task.id,
        plannedStart: start,
        plannedMinutes: minutes,
        updatedAt: now,
      );
      if (id == null) {
        await tx.insert('tasks', task.toMap());
        await tx.insert('study_sessions', session.toMap());
      } else {
        await tx.update(
          'tasks',
          {
            'title': task.title,
            'subject_id': subjectId,
            'estimated_minutes': minutes,
            'due_at': end.millisecondsSinceEpoch,
            'updated_at': now.millisecondsSinceEpoch,
          },
          where: 'id=? AND deleted=0',
          whereArgs: [taskId],
        );
        await tx.update(
          'study_sessions',
          {
            'planned_start': start.millisecondsSinceEpoch,
            'planned_minutes': minutes,
            'updated_at': now.millisecondsSinceEpoch,
          },
          where: 'id=? AND user_id=?',
          whereArgs: [id, user],
        );
      }
    });
  });

  Future<void> _editable(Transaction tx, String user, String id) async {
    final rows = await tx.rawQuery(
      '''
      SELECT s.id FROM study_sessions s JOIN tasks t ON t.id=s.task_id JOIN subjects p ON p.id=t.subject_id
      WHERE s.user_id=? AND s.id=? AND s.deleted=0 AND s.state=? AND s.task_id=?
        AND p.user_id=s.user_id AND t.deleted=0 AND p.deleted=0
    ''',
      [user, id, SessionState.planned.dbValue, 'plan-$id'],
    );
    if (rows.isEmpty) throw const NotFoundException('Načrtovana seja');
  }

  // Opravljena seja in njena naloga se posodobita skupaj. Znova
  // oddana potrditev ne sme še enkrat povečati aktivnih minut.
  Future<void> finish(String user, String id, {int? activeMinutes}) => guardDb(
    () => db.transaction((tx) async {
      await _editable(tx, user, id);
      final rows = await tx.query(
        'study_sessions',
        where: 'id=? AND user_id=?',
        whereArgs: [id, user],
      );
      final session = LearningSession.fromMap(rows.single);
      final actual = activeMinutes ?? session.plannedMinutes;
      if (actual < 1) {
        throw const ValidationException('Vnesi pozitivno trajanje.');
      }
      final now = DateTime.now();
      final completed = session.copyWith(
        state: SessionState.completed,
        activeMinutes: actual,
        updatedAt: now,
      );
      await tx.update(
        'study_sessions',
        completed.toMap(),
        where: 'id=? AND user_id=?',
        whereArgs: [id, user],
      );
      await tx.rawUpdate(
        'UPDATE tasks SET status=?, completed_at=?, updated_at=?, actual_minutes=actual_minutes+? WHERE id=?',
        [
          TaskStatus.done.dbValue,
          now.millisecondsSinceEpoch,
          now.millisecondsSinceEpoch,
          actual,
          session.taskId,
        ],
      );
    }),
  );

  Future<void> remove(String user, String id) => guardDb(
    () => db.transaction((tx) async {
      await _editable(tx, user, id);
      final changes = {
        'deleted': 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      };
      await tx.update(
        'study_sessions',
        changes,
        where: 'id=? AND user_id=?',
        whereArgs: [id, user],
      );
      await tx.update('tasks', changes, where: 'id=?', whereArgs: ['plan-$id']);
    }),
  );

  Future<List<CalendarEntry>> week(String user, DateTime monday) =>
      guardDb(() async {
        final rows = await db.rawQuery(
          '''
     SELECT s.*, t.title, p.name, p.color
     FROM study_sessions s
     LEFT JOIN tasks t ON s.task_id=t.id AND t.deleted=0
     LEFT JOIN subjects p ON t.subject_id=p.id AND p.user_id=s.user_id AND p.deleted=0
     WHERE s.user_id=? AND s.deleted=0 AND s.planned_start>=? AND s.planned_start<?
     ORDER BY s.planned_start, s.id
   ''',
          [
            user,
            monday.millisecondsSinceEpoch,
            shiftDay(monday, 7).millisecondsSinceEpoch,
          ],
        );
        return [
          for (final r in rows)
            CalendarEntry(
              LearningSession.fromMap(r),
              r['name'] as String? ?? 'Fokus',
              r['name'] == null ? 'Splošno učenje' : r['title'] as String,
              color: r['color'] as int?,
            ),
        ];
      });
}

final calendarStoreProvider = Provider(
  (ref) => CalendarStore(
    ref.watch(databaseProvider),
    availability: ref.watch(availabilityProvider),
  ),
);
final weekProvider = FutureProvider.autoDispose
    .family<List<CalendarEntry>, DateTime>((ref, monday) {
      ref.watch(subjectsProvider);
      return ref
          .watch(calendarStoreProvider)
          .week(ref.watch(currentUserIdProvider), monday);
    });
