import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/models.dart';
import '../../models/model_utils.dart';
import 'data_exception.dart';

/// Branje in shranjevanje obveznosti (nalog, izpitov, kolokvijev).
class TaskRepository {
  final Database _db;
  final DateTime Function() _now;
  final String Function() _newId;

  TaskRepository(this._db, {DateTime Function()? now, String Function()? newId})
    : _now = now ?? DateTime.now,
      _newId = newId ?? const Uuid().v4;

  Future<List<Task>> getForSubject(String subjectId) => guardDb(() async {
    final rows = await _db.query(
      'tasks',
      where: 'subject_id = ? AND deleted = 0',
      whereArgs: [subjectId],
      orderBy: 'due_at, priority DESC',
    );
    return rows.map(Task.fromMap).toList();
  });

  /// Nedokončane naloge uporabnika, najprej najbližji roki in višja
  /// prioriteta (vrstni red, ki ga bo uporabil načrtovalnik).
  Future<List<Task>> getOpenTasks(String userId) => guardDb(() async {
    final rows = await _db.rawQuery(
      'SELECT t.* FROM tasks t '
      'JOIN subjects s ON s.id = t.subject_id '
      'WHERE s.user_id = ? AND s.deleted = 0 AND s.archived = 0 '
      'AND t.deleted = 0 AND t.status != ? '
      'ORDER BY t.due_at, t.priority DESC',
      [userId, TaskStatus.done.dbValue],
    );
    return rows.map(Task.fromMap).toList();
  });

  Future<Task?> getById(String id) => guardDb(() async {
    final rows = await _db.query(
      'tasks',
      where: 'id = ? AND deleted = 0',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : Task.fromMap(rows.first);
  });

  Future<Task> create({
    required String subjectId,
    required String title,
    required TaskType type,
    required DateTime dueAt,
    required int priority,
    required Difficulty difficulty,
    required int estimatedMinutes,
  }) => guardDb(() async {
    final task = Task(
      id: _newId(),
      subjectId: subjectId,
      title: _validTitle(title),
      type: type,
      dueAt: dueAt,
      priority: priority,
      difficulty: difficulty,
      estimatedMinutes: estimatedMinutes,
      updatedAt: _now(),
    );
    // Tuji ključ zavrne nalogo za neobstoječ predmet; preverimo še,
    // da predmet ni mehko izbrisan.
    final subject = await _db.query(
      'subjects',
      columns: ['id'],
      where: 'id = ? AND deleted = 0',
      whereArgs: [subjectId],
    );
    if (subject.isEmpty) throw const NotFoundException('Predmet');
    await _db.insert('tasks', task.toMap());
    return task;
  });

  Future<Task> update(Task task) => guardDb(() async {
    final updated = task.copyWith(
      title: _validTitle(task.title),
      updatedAt: _now(),
    );
    final count = await _db.update(
      'tasks',
      updated.toMap(),
      where: 'id = ? AND deleted = 0',
      whereArgs: [task.id],
    );
    if (count == 0) throw const NotFoundException('Naloga');
    return updated;
  });

  /// Spremeni stanje naloge. Datum zaključka se nastavi samo, ko je
  /// naloga opravljena, in se pobriše, če jo uporabnik ponovno odpre.
  Future<Task> setStatus(String id, TaskStatus status) => guardDb(() async {
    final task = await getById(id);
    if (task == null) throw const NotFoundException('Naloga');
    final now = _now();
    return update(
      task.copyWith(
        status: status,
        completedAt: status == TaskStatus.done ? now : null,
        clearCompletedAt: status != TaskStatus.done,
      ),
    );
  });

  /// Izbriše nalogo in njene učne seje v eni transakciji.
  Future<void> delete(String id) => guardDb(() async {
    final now = encodeDate(_now());
    await _db.transaction((txn) async {
      final count = await txn.update(
        'tasks',
        {'deleted': 1, 'updated_at': now},
        where: 'id = ? AND deleted = 0',
        whereArgs: [id],
      );
      if (count == 0) throw const NotFoundException('Naloga');
      await txn.update(
        'study_sessions',
        {'deleted': 1, 'updated_at': now},
        where: 'task_id = ? AND deleted = 0',
        whereArgs: [id],
      );
    });
  });

  String _validTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Naslov naloge je obvezen.');
    }
    return trimmed;
  }
}
