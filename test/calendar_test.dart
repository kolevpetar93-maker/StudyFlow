import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/models/models.dart';
import 'package:studyflow/models/study_stats.dart';
import 'package:studyflow/providers/calendar_provider.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/data_exception.dart';
import 'package:studyflow/services/database/session_repository.dart';
import 'package:studyflow/services/database/task_repository.dart';
import 'package:studyflow/services/database/user_repository.dart';

import 'helpers/test_app.dart';

class _Busy implements CalendarAvailability {
  @override
  Future<bool> isBusy(String user, DateTime start, DateTime end) async =>
      start.isBefore(DateTime(2026, 12, 15, 10)) &&
      end.isAfter(DateTime(2026, 12, 15, 9));
}

class _MemoryCalendar extends CalendarStore {
  _MemoryCalendar(super.db);
  final items = <CalendarEntry>[];
  @override
  Future<List<CalendarEntry>> week(String user, DateTime monday) async => items
      .where((p) => p.session.userId == user && mondayOf(p.time) == monday)
      .toList();
  @override
  Future<void> save(
    String user, {
    String? id,
    required String subject,
    required String title,
    required DateTime start,
    required int minutes,
    required int color,
  }) async {
    items.removeWhere((e) => e.session.id == id);
    items.add(
      CalendarEntry(
        LearningSession(
          id: '1',
          userId: user,
          taskId: 'plan-1',
          plannedStart: start,
          plannedMinutes: minutes,
          updatedAt: start,
        ),
        subject,
        title,
        color: color,
      ),
    );
  }

  @override
  Future<void> remove(String user, String id) async =>
      items.removeWhere((e) => e.session.id == id);
}

class _NoDb implements Database {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnsupportedError('Widget test');
}

void main() {
  sqfliteFfiInit();
  group('Trajni koledar', () {
    late Database db;
    late CalendarStore store;
    final day = DateTime(2026, 12, 15, 9);
    final monday = mondayOf(day);
    setUp(() async {
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      store = CalendarStore(db);
      await UserRepository(db).ensureUser(id: 'student');
    });
    tearDown(() => db.close());
    Future<void> add(
      DateTime at, {
      String? id,
      String user = guestUserId,
      int minutes = 30,
    }) => store.save(
      user,
      id: id,
      subject: 'Fizika',
      title: 'Optika',
      start: at,
      minutes: minutes,
      color: 0xFF334455,
    );

    test('Teden zajame oba robova, tudi pri prehodu leta', () async {
      final start = mondayOf(DateTime(2027, 1, 1));
      expect(start, DateTime(2026, 12, 28));
      for (final n in [-1, 0, 6, 7]) {
        await add(shiftDay(start, n));
      }
      final rows = await CalendarStore(db).week(guestUserId, start);
      expect(rows.map((e) => e.time.day), [28, 3]);
      expect(rows.fold<int>(0, (n, e) => n + e.minutes), 60);
      expect(rows.first.color, 0xFF334455);
      expect(await store.week(guestUserId, shiftDay(start, 14)), isEmpty);
    });
    test('Urejanje ohrani id, sosednji termini so dovoljeni, prekrivanje se zavrne', () async {
      await add(day);
      final first = (await store.week(guestUserId, monday)).single;
      await add(day, id: first.session.id, minutes: 60);
      await expectLater(
        add(DateTime(2026, 12, 15, 9, 30)),
        throwsA(isA<OverlapException>()),
      );
      await add(DateTime(2026, 12, 15, 10));
      expect(await store.week(guestUserId, monday), hasLength(2));
      await expectLater(
        add(DateTime(2026, 12, 15, 23, 50)),
        throwsA(isA<ValidationException>()),
      );
      await store.remove(guestUserId, first.session.id);
      expect((await store.week(guestUserId, monday)).single.time.hour, 10);
      expect(await TaskRepository(db).getOpenTasks(guestUserId), hasLength(1));
    });
    test('Računa ne moreta spreminjati sej drug drugega', () async {
      await add(day, user: 'student');
      final id = (await store.week('student', monday)).single.session.id;
      expect(await store.week(guestUserId, monday), isEmpty);
      await expectLater(
        store.remove(guestUserId, id),
        throwsA(isA<NotFoundException>()),
      );
      await expectLater(add(day, id: id), throwsA(isA<NotFoundException>()));
      await expectLater(
        store.finish(guestUserId, id),
        throwsA(isA<NotFoundException>()),
      );
      await add(day);
      expect(await store.week('student', monday), hasLength(1));
    });
    test('Zaključek upošteva dejanski fokus le enkrat', () async {
      await add(day);
      final id = (await store.week(guestUserId, monday)).single.session.id;
      await store.finish(guestUserId, id, activeMinutes: 19);
      await expectLater(
        store.finish(guestUserId, id),
        throwsA(isA<NotFoundException>()),
      );
      final rows = await SessionRepository(db)
          .getCompleted(guestUserId, since: monday);
      expect(StudyStats.fromSessions(rows, day).todayMinutes, 19);
      expect(rows.single.plannedMinutes, 30);
      expect(await TaskRepository(db).getOpenTasks(guestUserId), isEmpty);
      expect((await store.week(guestUserId, monday)).single.done, isTrue);
    });
    test('Zunanja zasedenost varuje tudi urejanje, meja je prosta', () async {
      store = CalendarStore(db, availability: _Busy());
      final clash = DateTime(2026, 12, 15, 9, 30);
      await expectLater(add(clash), throwsA(isA<ValidationException>()));
      await add(DateTime(2026, 12, 15, 10));
      final id = (await store.week(guestUserId, monday)).single.session.id;
      await expectLater(
        add(clash, id: id),
        throwsA(isA<ValidationException>()),
      );
      expect((await store.week(guestUserId, monday)).single.time.hour, 10);
    });
  });

  testWidgets('Mobilni tedenski načrt, urejanje, preklop in preklic brisanja', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final calendar = _MemoryCalendar(_NoDb());
    await tester.pumpWidget(testApp(calendar: calendar));
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Načrt'));
    for (final name in ['Pon', 'Tor', 'Sre', 'Čet', 'Pet', 'Sob', 'Ned']) {
      expect(find.text(name), findsOneWidget);
    }
    await tap(find.text('Tor'));
    await tap(find.text('Dodaj sejo'));
    final fields = find.byType(TextFormField);
    await tap(find.text('Shrani'));
    expect(find.text('Vnesi predmet.'), findsOneWidget);
    await tester.enterText(fields.first, 'Fizika');
    await tester.enterText(fields.at(1), 'Optika');
    await tap(find.text('Shrani'));
    expect(calendar.items.single.time.weekday, 2);
    await tap(find.byTooltip('Uredi'));
    await tester.enterText(fields.at(1), 'Svetloba');
    await tap(find.text('Shrani'));
    expect(calendar.items.single.title, 'Svetloba');
    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Naslednji teden'));
    expect(find.text('Svetloba'), findsNothing);
    await tap(find.byTooltip('Prejšnji teden'));
    expect(find.text('Svetloba'), findsOneWidget);
    await tap(find.byTooltip('Izbriši'));
    await tap(find.text('Prekliči'));
    expect(calendar.items, hasLength(1));
    await tap(find.byTooltip('Izbriši'));
    await tap(find.text('Izbriši'));
    expect(calendar.items, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
