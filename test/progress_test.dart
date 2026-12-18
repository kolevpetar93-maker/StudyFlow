import 'package:studyflow/screens/materials_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/models/models.dart';
import 'package:studyflow/models/study_stats.dart';
import 'package:studyflow/providers/data_providers.dart';
import 'package:studyflow/providers/quiz_results.dart';
import 'package:studyflow/screens/progress_screen.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/user_repository.dart';

class _Results implements QuizResults {
  @override
  Database get db => throw UnsupportedError('V pomnilniku');
  final saved = <QuizResult>[];
  @override
  Future<List<QuizResult>> history(String user) async =>
      saved.reversed.toList();
  @override
  Future<void> finish(String user, QuizResult result) async {
    saved.add(result);
  }
}

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 12, 14, 9);
  test('Čas po dnevih izpusti načrtovane in izbrisane seje', () {
    LearningSession session(int day, int n) => LearningSession(
      id: '$day-$n',
      userId: 'a',
      plannedStart: DateTime(2026, 12, day),
      plannedMinutes: n,
      activeMinutes: n,
      state: SessionState.completed,
      updatedAt: now,
    );
    final stats = StudyStats.fromSessions([
      session(13, 15),
      session(14, 25),
      session(14, 30),
      session(14, 40).copyWith(deleted: true),
      session(14, 60).copyWith(state: SessionState.planned),
    ], now);
    expect(stats.totalMinutes, 70);
    expect(stats.totalSessions, 3);
    expect(stats.weekOf(now), [55, 0, 0, 0, 0, 0, 0]);
    expect(stats.weekOf(DateTime(2026, 12, 13)).last, 15);
  });

  test('Ponovitev ohrani starejši poskus, dvojni zapis je prezrt', () async {
    final db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    await UserRepository(db).ensureUser(id: 'a');
    final store = QuizResults(db);
    for (final i in [1, 2, 2]) {
      await store.finish(
        'a',
        QuizResult(
          id: '$i',
          title: 'Kviz',
          score: i,
          total: 3,
          finished: now.add(Duration(minutes: i)),
        ),
      );
    }
    expect((await store.history('a')).map((r) => r.score), [2, 1]);
    expect(await store.history(guestUserId), isEmpty);
  });

  testWidgets('Predogled iz gradiv ne ustvari poskusa in odpre knjižnico', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _Results();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          studyStatsProvider.overrideWith((ref) async => StudyStats.empty),
          quizStoreProvider.overrideWithValue(store),
          subjectsProvider.overrideWith((ref) async => []),
          materialsProvider.overrideWith((ref) async => []),
        ],
        child: const MaterialApp(home: Scaffold(body: ProgressScreen())),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tap('Kviz iz gradiva');
    expect(find.text('Kvizov iz gradiv še ni'), findsOneWidget);
    expect(find.byType(RadioListTile<int>), findsNothing);
    expect(find.textContaining('Rezultat:'), findsNothing);
    await tap('Odpri učna gradiva');
    expect(find.byType(MaterialsScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Preizkusi znanje'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Reši kratek kviz'), findsOneWidget);
    expect(store.saved, isEmpty);
  });

  testWidgets('Mobilni graf se osveži, kviz shrani le končan poskus', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _Results();
    var stats = StudyStats.empty;
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        studyStatsProvider.overrideWith((ref) async => stats),
        quizStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ProgressScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Skupaj 0 min'), findsOneWidget);
    stats = StudyStats.fromSessions([
      LearningSession(
        id: 's',
        userId: 'guest',
        plannedStart: now,
        plannedMinutes: 25,
        activeMinutes: 25,
        state: SessionState.completed,
        updatedAt: now,
      ),
    ], now);
    container.invalidate(studyStatsProvider);
    await tester.pumpAndSettle();
    expect(find.text('Skupaj 25 min'), findsOneWidget);
    Future<void> tap(String s) async {
      final f = find.text(s);
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap('Reši kratek kviz');
    await tap('75');
    await tap('Naprej');
    await tap('10.00');
    await tap('Naprej');
    expect(store.saved, isEmpty);
    await tap('55');
    await tap('Zaključi kviz');
    expect(store.saved.single.score, 3);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
