import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../services/database/data_exception.dart';
import 'data_providers.dart';

class QuizResult {
  final String id, title;
  final int score, total;
  final DateTime finished;
  const QuizResult({
    required this.id,
    required this.title,
    required this.score,
    required this.total,
    required this.finished,
  });
}

class QuizResults {
  final Database db;
  QuizResults(this.db);

  // En poskus ima isti id tudi ob ponovnem poskusu shranjevanja.
  Future<void> finish(String user, QuizResult result) => guardDb(() async {
    if (result.total <= 0 ||
        result.score < 0 ||
        result.score > result.total ||
        result.title.trim().isEmpty ||
        result.id.isEmpty) {
      throw const ValidationException('Neveljaven rezultat kviza.');
    }
    await db.insert('quiz_results', {
      'id': result.id,
      'user_id': user,
      'title': result.title,
      'score': result.score,
      'total': result.total,
      'finished': result.finished.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  });

  Future<List<QuizResult>> history(String user) => guardDb(() async {
    final rows = await db.query(
      'quiz_results',
      where: 'user_id = ?',
      whereArgs: [user],
      orderBy: 'finished DESC, rowid DESC',
    );
    return [
      for (final r in rows)
        QuizResult(
          id: r['id'] as String,
          title: r['title'] as String,
          score: r['score'] as int,
          total: r['total'] as int,
          finished: DateTime.fromMillisecondsSinceEpoch(r['finished'] as int),
        ),
    ];
  });
}

final quizStoreProvider = Provider(
  (ref) => QuizResults(ref.watch(databaseProvider)),
);
final quizHistoryProvider = FutureProvider<List<QuizResult>>(
  (ref) =>
      ref.watch(quizStoreProvider).history(ref.watch(currentUserIdProvider)),
);
