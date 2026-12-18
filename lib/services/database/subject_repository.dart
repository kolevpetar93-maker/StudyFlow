import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/models.dart';
import '../../models/model_utils.dart';
import 'data_exception.dart';

/// Branje in shranjevanje predmetov v lokalni bazi.
///
/// Brisanje je mehko (deleted = 1), da ga lahko pozneje sinhroniziramo
/// s Firestore (#21). Vse poizvedbe izbrisane zapise izpustijo.
class SubjectRepository {
  final Database _db;
  final DateTime Function() _now;
  final String Function() _newId;

  SubjectRepository(
    this._db, {
    DateTime Function()? now,
    String Function()? newId,
  }) : _now = now ?? DateTime.now,
       _newId = newId ?? const Uuid().v4;

  Future<List<Subject>> getSubjects(
    String userId, {
    bool includeArchived = false,
  }) => guardDb(() async {
    final rows = await _db.query(
      'subjects',
      where: includeArchived
          ? 'user_id = ? AND deleted = 0'
          : 'user_id = ? AND deleted = 0 AND archived = 0',
      whereArgs: [userId],
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Subject.fromMap).toList();
  });

  Future<Subject?> getById(String id) => guardDb(() async {
    final rows = await _db.query(
      'subjects',
      where: 'id = ? AND deleted = 0',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : Subject.fromMap(rows.first);
  });

  Future<Subject> create({
    required String userId,
    required String name,
    String? description,
    required int color,
  }) => guardDb(() async {
    final now = _now();
    final subject = Subject(
      id: _newId(),
      userId: userId,
      name: _validName(name),
      description: _cleanDescription(description),
      color: color,
      createdAt: now,
      updatedAt: now,
    );
    await _insertOrDuplicate(subject.name, () async {
      await _db.insert('subjects', subject.toMap());
    });
    return subject;
  });

  /// Shrani spremenjeno ime, opis, barvo ali arhiviranje.
  Future<Subject> update(Subject subject) => guardDb(() async {
    final updated = subject.copyWith(
      name: _validName(subject.name),
      description: _cleanDescription(subject.description),
      clearDescription: _cleanDescription(subject.description) == null,
      updatedAt: _now(),
    );
    await _insertOrDuplicate(updated.name, () async {
      final count = await _db.update(
        'subjects',
        updated.toMap(),
        where: 'id = ? AND deleted = 0',
        whereArgs: [subject.id],
      );
      if (count == 0) throw const NotFoundException('Predmet');
    });
    return updated;
  });

  /// Arhiviran predmet se skrije s seznama, zgodovina učenja pa ostane.
  Future<void> setArchived(String id, bool archived) => guardDb(() async {
    final count = await _db.update(
      'subjects',
      {'archived': encodeBool(archived), 'updated_at': encodeDate(_now())},
      where: 'id = ? AND deleted = 0',
      whereArgs: [id],
    );
    if (count == 0) throw const NotFoundException('Predmet');
  });

  /// Izbriše predmet, naloge in seje. Sprožilec mark_materials_deleted
  /// v isti transakciji označi za izbris tudi gradiva predmeta.
  /// Vse se zgodi v eni transakciji: ali se izbriše vse ali nič.
  Future<void> delete(String id) => guardDb(() async {
    final now = encodeDate(_now());
    await _db.transaction((txn) async {
      final count = await txn.update(
        'subjects',
        {'deleted': 1, 'updated_at': now},
        where: 'id = ? AND deleted = 0',
        whereArgs: [id],
      );
      if (count == 0) throw const NotFoundException('Predmet');
      await txn.rawUpdate(
        'UPDATE study_sessions SET deleted = 1, updated_at = ? '
        'WHERE deleted = 0 AND task_id IN '
        '(SELECT id FROM tasks WHERE subject_id = ?)',
        [now, id],
      );
      await txn.update(
        'tasks',
        {'deleted': 1, 'updated_at': now},
        where: 'subject_id = ? AND deleted = 0',
        whereArgs: [id],
      );
    });
  });

  /// Število neizbrisanih nalog po predmetih (za seznam predmetov).
  Future<Map<String, int>> taskCounts(String userId) => guardDb(() async {
    final rows = await _db.rawQuery(
      'SELECT s.id AS subject_id, COUNT(t.id) AS count '
      'FROM subjects s '
      'LEFT JOIN tasks t ON t.subject_id = s.id AND t.deleted = 0 '
      'WHERE s.user_id = ? AND s.deleted = 0 '
      'GROUP BY s.id',
      [userId],
    );
    return {
      for (final row in rows) row['subject_id'] as String: row['count'] as int,
    };
  });

  String _validName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Ime predmeta je obvezno.');
    }
    if (trimmed.length > 60) {
      throw const ValidationException('Ime predmeta je predolgo (največ 60).');
    }
    return trimmed;
  }

  String? _cleanDescription(String? description) {
    final trimmed = description?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _insertOrDuplicate(
    String name,
    Future<void> Function() write,
  ) async {
    try {
      await write();
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw DuplicateNameException(name, e);
      rethrow;
    }
  }
}
