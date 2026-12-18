import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/model_utils.dart';
import 'data_exception.dart';

typedef StudyNote = ({
  String id,
  String subjectId,
  String title,
  String body,
  String? fileKey,
});

class MaterialRepository {
  final Database db;
  final String userId;
  final DateTime Function() _now;
  final String Function() _newId;
  MaterialRepository(
    this.db,
    this.userId, {
    DateTime Function()? now,
    String Function()? newId,
  }) : _now = now ?? DateTime.now,
       _newId = newId ?? const Uuid().v4;

  static const _active =
      'SELECT id FROM subjects WHERE user_id = ? AND archived = 0 AND deleted = 0';

  Future<List<StudyNote>> list() => guardDb(() async {
    final rows = await db.query(
      'materials',
      where: 'deleted = 0 AND subject_id IN ($_active)',
      whereArgs: [userId],
      orderBy: 'created_at DESC, rowid DESC',
    );
    return [
      for (final row in rows)
        (
          id: row['id'] as String,
          subjectId: row['subject_id'] as String,
          title: row['title'] as String,
          body: row['body'] as String,
          fileKey: row['file_key'] as String?,
        ),
    ];
  });

  Future<void> add(
    String subjectId,
    String title,
    String body, {
    String? fileKey,
  }) => guardDb(() async {
    if (title.trim().isEmpty || body.trim().isEmpty) {
      throw const ValidationException('Manjka naslov ali vsebina.');
    }
    await db.transaction((txn) async {
      final match = await txn.rawQuery('$_active AND id = ?', [
        userId,
        subjectId,
      ]);
      if (match.isEmpty) throw const NotFoundException('Predmet');
      final now = encodeDate(_now());
      await txn.insert('materials', {
        'id': _newId(),
        'created_at': now,
        'updated_at': now,
        'subject_id': subjectId,
        'title': title.trim(),
        'body': body.trim(),
        'file_key': fileKey,
      });
    });
  });

  Future<void> remove(String id) => guardDb(() async {
    final count = await db.update(
      'materials',
      {'deleted': 1, 'updated_at': encodeDate(_now()), 'synced_at': null},
      where: 'id = ? AND deleted = 0 AND subject_id IN ($_active)',
      whereArgs: [id, userId],
    );
    if (count == 0) throw const NotFoundException('Gradivo');
  });
}
