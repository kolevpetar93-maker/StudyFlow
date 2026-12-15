import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/models/models.dart';
import 'package:studyflow/models/study_stats.dart';
import 'package:studyflow/providers/data_providers.dart';
import 'package:studyflow/services/database/app_database.dart';

import 'helpers/test_app.dart';

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 12, 16, 15);

  group('Providerji z bazo', () {
    late Database db;
    late ProviderContainer container;

    setUp(() async {
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('shranjena seja se pokaže v statistiki po osvežitvi', () async {
      expect((await container.read(studyStatsProvider.future)).todayMinutes, 0);

      await container
          .read(sessionRepositoryProvider)
          .recordCompleted(
            userId: container.read(currentUserIdProvider),
            start: now.subtract(const Duration(minutes: 25)),
            activeMinutes: 25,
          );
      // Tako kot Pomodoro zaslon po shranjeni seji.
      container.invalidate(studyStatsProvider);

      final stats = await container.read(studyStatsProvider.future);
      expect(stats.todayMinutes, 25);
      expect(stats.streak, 1);
    });

    test('predmeti so urejeni po imenu in imajo število nalog', () async {
      final repo = container.read(subjectRepositoryProvider);
      final math = await repo.create(
        userId: guestUserId,
        name: 'Matematika',
        color: 0xFF000000,
      );
      final physics = await repo.create(
        userId: guestUserId,
        name: 'Fizika',
        color: 0xFF000000,
      );
      await container
          .read(taskRepositoryProvider)
          .create(
            subjectId: math.id,
            title: 'Vaje',
            type: TaskType.assignment,
            dueAt: DateTime.utc(2026, 12, 20),
            priority: 2,
            difficulty: Difficulty.medium,
            estimatedMinutes: 30,
          );

      final subjects = await container.read(subjectsProvider.future);
      expect(subjects.map((s) => s.name), ['Fizika', 'Matematika']);
      final counts = await container.read(subjectTaskCountsProvider.future);
      expect(counts, {math.id: 1, physics.id: 0});
    });

    test('odprte naloge imajo ime predmeta, opravljene ne', () async {
      final subject = await container
          .read(subjectRepositoryProvider)
          .create(userId: guestUserId, name: 'Matematika', color: 0xFF000000);
      final tasks = container.read(taskRepositoryProvider);
      Future<Task> add(String title) => tasks.create(
        subjectId: subject.id,
        title: title,
        type: TaskType.assignment,
        dueAt: DateTime.utc(2026, 12, 20),
        priority: 2,
        difficulty: Difficulty.medium,
        estimatedMinutes: 60,
      );
      await add('Vaje 1');
      final finished = await add('Vaje 2');
      await tasks.setStatus(finished.id, TaskStatus.done);

      final open = await container.read(openTasksProvider.future);
      expect(open.single.task.title, 'Vaje 1');
      expect(open.single.subjectName, 'Matematika');
    });
  });

  test('seje ostanejo shranjene po ponovnem zagonu aplikacije', () async {
    final dir = await Directory.systemTemp.createTemp('studyflow_test');
    final path = p.join(dir.path, AppDatabase.fileName);
    try {
      var db = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
      var container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
        ],
      );
      await container
          .read(sessionRepositoryProvider)
          .recordCompleted(
            userId: guestUserId,
            start: now.subtract(const Duration(minutes: 50)),
            activeMinutes: 50,
          );
      container.dispose();
      await db.close();

      // »Ponovni zagon«: nova baza iz iste datoteke in nov ProviderContainer.
      db = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
        ],
      );
      final stats = await container.read(studyStatsProvider.future);
      expect(stats.todayMinutes, 50);
      container.dispose();
      await db.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });

  testWidgets('nadzorna plošča prikaže podatke iz providerjev', (tester) async {
    // Visok mobilni zaslon, da ListView zgradi vse kartice.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final task = Task(
      id: 't1',
      subjectId: 's1',
      title: 'Kolokvij iz SQL',
      type: TaskType.midterm,
      dueAt: DateTime(2026, 12, 20),
      priority: 3,
      difficulty: Difficulty.high,
      estimatedMinutes: 150,
      actualMinutes: 25,
      updatedAt: now,
    );
    await tester.pumpWidget(
      testApp(
        stats: const StudyStats(
          todayMinutes: 50,
          todaySessions: 2,
          weeklyMinutes: 95,
          streak: 3,
        ),
        tasks: [OpenTask(task, 'Podatkovne baze')],
      ),
    );
    await tester.pump();

    expect(find.text('3 dnevi'), findsOneWidget);
    expect(find.text('1 h 35 min'), findsOneWidget);
    expect(find.text('Kolokvij iz SQL'), findsOneWidget);
    expect(find.textContaining('Podatkovne baze'), findsOneWidget);
    // Preostali čas: 150 − 25 = 125 min.
    expect(find.text('2 h 5 min'), findsOneWidget);
    expect(find.text('125 min'), findsOneWidget);
    expect(find.byType(Checkbox), findsOneWidget);
  });
}
