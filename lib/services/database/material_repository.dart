import 'package:sqflite/sqflite.dart';

typedef StudyNote = ({
  int id,
  String subjectId,
  String title,
  String body,
  String? fileKey,
});

class MaterialRepository {
  final Database db;
  final String userId;
  MaterialRepository(this.db, this.userId);

  static const _active =
      'SELECT id FROM subjects WHERE user_id = ? AND archived = 0 AND deleted = 0';

  Future<List<StudyNote>> list() async {
    final rows = await db.query(
      'materials',
      where: 'subject_id IN ($_active)',
      whereArgs: [userId],
      orderBy: 'id DESC',
    );
    return [
      for (final row in rows)
        (
          id: row['id'] as int,
          subjectId: row['subject_id'] as String,
          title: row['title'] as String,
          body: row['body'] as String,
          fileKey: row['file_key'] as String?,
        ),
    ];
  }

  Future<void> add(
    String subjectId,
    String title,
    String body, {
    String? fileKey,
  }) async {
    if (title.trim().isEmpty || body.trim().isEmpty) {
      throw ArgumentError('Manjka naslov ali vsebina.');
    }
    await db.transaction((txn) async {
      final match = await txn.rawQuery('$_active AND id = ?', [
        userId,
        subjectId,
      ]);
      if (match.isEmpty) throw StateError('Predmet ni na voljo.');
      await txn.insert('materials', {
        'subject_id': subjectId,
        'title': title.trim(),
        'body': body.trim(),
        'file_key': fileKey,
      });
    });
  }

  Future<void> remove(int id) async {
    final count = await db.delete(
      'materials',
      where: 'id = ? AND subject_id IN ($_active)',
      whereArgs: [id, userId],
    );
    if (count == 0) throw StateError('Gradivo ni na voljo.');
  }
}
