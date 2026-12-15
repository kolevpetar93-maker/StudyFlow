import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/models.dart';
import '../../models/model_utils.dart';
import 'data_exception.dart';

/// Branje in shranjevanje učnih sej.
class SessionRepository {
  final Database _db;
  final DateTime Function() _now;
  final String Function() _newId;

  SessionRepository(
    this._db, {
    DateTime Function()? now,
    String Function()? newId,
  }) : _now = now ?? DateTime.now,
       _newId = newId ?? const Uuid().v4;

  /// Seje uporabnika, ki se začnejo v intervalu [from, to).
  Future<List<LearningSession>> getBetween(
    String userId,
    DateTime from,
    DateTime to,
  ) => guardDb(() async {
    final rows = await _db.query(
      'study_sessions',
      where:
          'user_id = ? AND deleted = 0 AND planned_start >= ? '
          'AND planned_start < ?',
      whereArgs: [userId, encodeDate(from), encodeDate(to)],
      orderBy: 'planned_start',
    );
    return rows.map(LearningSession.fromMap).toList();
  });

  /// Opravljene seje uporabnika od [since] naprej (za statistiko).
  Future<List<LearningSession>> getCompleted(
    String userId, {
    required DateTime since,
  }) => guardDb(() async {
    final rows = await _db.query(
      'study_sessions',
      where: 'user_id = ? AND deleted = 0 AND state = ? AND planned_start >= ?',
      whereArgs: [userId, SessionState.completed.dbValue, encodeDate(since)],
      orderBy: 'planned_start',
    );
    return rows.map(LearningSession.fromMap).toList();
  });

  Future<List<LearningSession>> getForTask(String taskId) => guardDb(() async {
    final rows = await _db.query(
      'study_sessions',
      where: 'task_id = ? AND deleted = 0',
      whereArgs: [taskId],
      orderBy: 'planned_start',
    );
    return rows.map(LearningSession.fromMap).toList();
  });

  /// Načrtuje novo sejo. Seja, ki se prekriva z drugo neizbrisano sejo
  /// istega uporabnika, je zavrnjena.
  Future<LearningSession> plan({
    required String userId,
    String? taskId,
    required DateTime start,
    required int minutes,
    bool locked = false,
  }) => guardDb(() async {
    final session = LearningSession(
      id: _newId(),
      userId: userId,
      taskId: taskId,
      plannedStart: start,
      plannedMinutes: minutes,
      locked: locked,
      updatedAt: _now(),
    );
    await _db.transaction((txn) async {
      // Prekrivanje: obstoječa seja se začne pred koncem nove in
      // konča po začetku nove.
      final clash = await txn.rawQuery(
        'SELECT id FROM study_sessions '
        'WHERE user_id = ? AND deleted = 0 AND state != ? '
        'AND planned_start < ? '
        'AND planned_start + planned_minutes * 60000 > ? LIMIT 1',
        [
          userId,
          SessionState.missed.dbValue,
          encodeDate(session.plannedEnd),
          encodeDate(session.plannedStart),
        ],
      );
      if (clash.isNotEmpty) throw const OverlapException();
      await txn.insert('study_sessions', session.toMap());
    });
    return session;
  });

  /// Zabeleži opravljeno sejo (npr. iz Pomodora) in prišteje aktivne
  /// minute k nalogi. Obe spremembi sta v eni transakciji.
  Future<LearningSession> recordCompleted({
    required String userId,
    String? taskId,
    required DateTime start,
    required int activeMinutes,
  }) => guardDb(() async {
    final session = LearningSession(
      id: _newId(),
      userId: userId,
      taskId: taskId,
      plannedStart: start,
      plannedMinutes: activeMinutes,
      activeMinutes: activeMinutes,
      state: SessionState.completed,
      updatedAt: _now(),
    );
    await _db.transaction((txn) async {
      await txn.insert('study_sessions', session.toMap());
      await _addMinutesToTask(txn, taskId, activeMinutes);
    });
    return session;
  });

  /// Zaključi načrtovano sejo z dejanskimi aktivnimi minutami.
  Future<LearningSession> complete(String id, int activeMinutes) =>
      guardDb(() async {
        if (activeMinutes < 0) {
          throw const ValidationException('Minute ne smejo biti negativne.');
        }
        late LearningSession updated;
        await _db.transaction((txn) async {
          final rows = await txn.query(
            'study_sessions',
            where: 'id = ? AND deleted = 0',
            whereArgs: [id],
          );
          if (rows.isEmpty) throw const NotFoundException('Učna seja');
          final session = LearningSession.fromMap(rows.first);
          if (session.state == SessionState.completed) {
            // Prepreči podvojeno štetje minut ob ponovnem zaključku.
            throw const ValidationException('Seja je že zaključena.');
          }
          updated = session.copyWith(
            activeMinutes: activeMinutes,
            state: SessionState.completed,
            updatedAt: _now(),
          );
          await txn.update(
            'study_sessions',
            updated.toMap(),
            where: 'id = ?',
            whereArgs: [id],
          );
          await _addMinutesToTask(txn, session.taskId, activeMinutes);
        });
        return updated;
      });

  Future<void> markMissed(String id) => _setState(id, SessionState.missed);

  Future<void> delete(String id) => guardDb(() async {
    final count = await _db.update(
      'study_sessions',
      {'deleted': 1, 'updated_at': encodeDate(_now())},
      where: 'id = ? AND deleted = 0',
      whereArgs: [id],
    );
    if (count == 0) throw const NotFoundException('Učna seja');
  });

  Future<void> _setState(String id, SessionState state) => guardDb(() async {
    final count = await _db.update(
      'study_sessions',
      {'state': state.dbValue, 'updated_at': encodeDate(_now())},
      where: 'id = ? AND deleted = 0',
      whereArgs: [id],
    );
    if (count == 0) throw const NotFoundException('Učna seja');
  });

  /// Prišteje minute k nalogi in jo iz »ni začeto« premakne v »v teku«.
  Future<void> _addMinutesToTask(
    Transaction txn,
    String? taskId,
    int minutes,
  ) async {
    if (taskId == null || minutes == 0) return;
    final count = await txn.rawUpdate(
      'UPDATE tasks SET actual_minutes = actual_minutes + ?, '
      'status = CASE WHEN status = ? THEN ? ELSE status END, '
      'updated_at = ? WHERE id = ? AND deleted = 0',
      [
        minutes,
        TaskStatus.notStarted.dbValue,
        TaskStatus.inProgress.dbValue,
        encodeDate(_now()),
        taskId,
      ],
    );
    if (count == 0) throw const NotFoundException('Naloga');
  }
}
