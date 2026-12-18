import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/providers/data_providers.dart';
import 'package:studyflow/screens/materials_screen.dart';
import 'package:studyflow/screens/subjects_screen.dart';
import 'package:studyflow/services/database/material_repository.dart';
import 'package:studyflow/services/database/app_database.dart';

import 'helpers/fake_subject_repository.dart';

class _Notes extends Fake implements MaterialRepository {
  final entries = <StudyNote>[];
  bool failRemoval = false;
  @override
  Future<void> remove(String id) async {
    if (failRemoval) throw StateError('Napaka pri brisanju');
    entries.removeWhere((note) => note.id == id);
  }

  @override
  Future<List<StudyNote>> list() async => List.of(entries);
  @override
  Future<void> add(
    String subjectId,
    String title,
    String body, {
    String? fileKey,
  }) async {
    entries.add((
      id: '1',
      subjectId: subjectId,
      title: title,
      body: body,
      fileKey: fileKey,
    ));
  }
}

void main() {
  testWidgets('Iz Predmetov v knjižnico z gradivi po predmetih', (t) async {
    final subjects = FakeSubjectRepository();
    final a = await subjects.create(
      userId: guestUserId,
      name: 'Algebra',
      color: 0xff112233,
    );
    final b = await subjects.create(
      userId: guestUserId,
      name: 'Fizika',
      color: 0xff332211,
    );
    final notes = _Notes();
    notes.entries.addAll([
      (id: '1', subjectId: b.id, title: 'Sile', body: 'F', fileKey: null),
      (id: '2', subjectId: a.id, title: 'Matrike', body: 'M', fileKey: null),
      (id: '3', subjectId: a.id, title: 'Vektorji', body: 'V', fileKey: null),
    ]);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          subjectRepositoryProvider.overrideWithValue(subjects),
          materialRepositoryProvider.overrideWithValue(notes),
        ],
        child: const MaterialApp(home: Scaffold(body: SubjectsScreen())),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Učna gradiva'));
    await t.pumpAndSettle();
    Finder group(String id, String label) => find.descendant(
      of: find.byKey(ValueKey(id)),
      matching: find.text(label),
    );
    expect(group(a.id, 'Matrike'), findsOneWidget);
    expect(group(a.id, 'Vektorji'), findsOneWidget);
    expect(group(a.id, 'Sile'), findsNothing);
    expect(group(a.id, '2'), findsOneWidget);
    expect(group(b.id, 'Sile'), findsOneWidget);
    expect(group(b.id, 'Matrike'), findsNothing);
    expect(group(b.id, '1'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(SubjectsScreen), findsOneWidget);
  });

  testWidgets('Predogled kviza se vrne na gradiva izbranega predmeta', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final subjects = FakeSubjectRepository();
    final a = await subjects.create(
      userId: guestUserId,
      name: 'Algebra',
      color: 0xff112233,
    );
    final b = await subjects.create(
      userId: guestUserId,
      name: 'Fizika',
      color: 0xff332211,
    );
    final notes = _Notes();
    notes.entries.addAll([
      (id: '1', subjectId: b.id, title: 'Sile', body: 'F', fileKey: null),
      (id: '2', subjectId: a.id, title: 'Matrike', body: 'M', fileKey: null),
    ]);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          subjectRepositoryProvider.overrideWithValue(subjects),
          materialRepositoryProvider.overrideWithValue(notes),
        ],
        child: const MaterialApp(home: Scaffold(body: SubjectsScreen())),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await tap('Algebra');
    expect(find.text('Matrike'), findsOneWidget);
    expect(find.text('Sile'), findsNothing);
    await tap('Preizkusi znanje');
    expect(find.text('Algebra'), findsOneWidget);
    expect(find.text('Kvizov iz gradiv še ni'), findsOneWidget);
    await tap('Nazaj na gradiva');
    expect(find.text('Matrike'), findsOneWidget);
    expect(find.text('Sile'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap('Fizika');
    expect(find.text('Sile'), findsOneWidget);
    expect(find.text('Matrike'), findsNothing);
  });

  testWidgets('Predmet brez gradiv', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final subjects = FakeSubjectRepository();
    await subjects.create(userId: guestUserId, name: 'SQL', color: 0xff112233);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          subjectRepositoryProvider.overrideWithValue(subjects),
          materialRepositoryProvider.overrideWithValue(_Notes()),
        ],
        child: const MaterialApp(home: MaterialsScreen()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('SQL'), findsOneWidget);
    expect(find.text('Še ni gradiv.'), findsOneWidget);
  });

  testWidgets('Preklic, preverjanje vnosa in dodajanje zapiska', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final subjects = FakeSubjectRepository();
    await subjects.create(userId: guestUserId, name: 'SQL', color: 0xff112233);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          subjectRepositoryProvider.overrideWithValue(subjects),
          materialRepositoryProvider.overrideWithValue(_Notes()),
        ],
        child: const MaterialApp(home: MaterialsScreen()),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      await t.ensureVisible(find.text(text));
      await t.tap(find.text(text));
      await t.pumpAndSettle();
    }

    expect(find.text('Še ni gradiv.'), findsOneWidget);
    await tap('Dodaj zapisek');
    await tap('Prekliči');
    expect(find.text('Še ni gradiv.'), findsOneWidget);
    await tap('Dodaj zapisek');
    await t.enterText(find.byType(TextFormField).first, '   ');
    await tap('Shrani');
    expect(find.text('Vnesi vsebino.'), findsOneWidget);
    expect(find.text('Vnesi naslov.'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, 'Poizvedbe');
    await t.enterText(find.byType(TextFormField).last, 'SELECT');
    await tap('Shrani');
    expect(find.text('Poizvedbe'), findsOneWidget);
  });

  testWidgets('Pregled, preklic in odstranitev samo izbranega gradiva', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final subjects = FakeSubjectRepository();
    final subject = await subjects.create(
      userId: guestUserId,
      name: 'SQL',
      color: 0xff112233,
    );
    final notes = _Notes();
    notes.entries.addAll([
      (
        id: '1',
        subjectId: subject.id,
        title: 'Poizvedbe',
        body: 'SELECT',
        fileKey: null,
      ),
      (
        id: '2',
        subjectId: subject.id,
        title: 'Tabele',
        body: 'CREATE',
        fileKey: null,
      ),
    ]);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          subjectRepositoryProvider.overrideWithValue(subjects),
          materialRepositoryProvider.overrideWithValue(notes),
        ],
        child: const MaterialApp(home: MaterialsScreen()),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      await t.ensureVisible(find.text(text));
      await t.tap(find.text(text));
      await t.pumpAndSettle();
    }

    await tap('Poizvedbe');
    expect(find.text('SELECT'), findsOneWidget);
    await tap('Odstrani gradivo');
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Poizvedbe'),
      ),
      findsOneWidget,
    );
    await tap('Prekliči');
    expect(notes.entries, hasLength(2));
    notes.failRemoval = true;
    await tap('Odstrani gradivo');
    await tap('Odstrani');
    expect(find.text('Gradiva ni bilo mogoče odstraniti.'), findsOneWidget);
    expect(notes.entries, hasLength(2));
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    notes.failRemoval = false;
    await tap('Odstrani gradivo');
    await tap('Odstrani');
    expect(find.text('Poizvedbe'), findsNothing);
    expect(find.text('Tabele'), findsOneWidget);
    expect(notes.entries.single.id, '2');
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('Preklic izbire, prikaz, odpiranje in odstranitev priloge', (
    t,
  ) async {
    const channel = MethodChannel('studyflow/materials');
    final messenger = t.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'pick' && calls.length > 1) {
        return {'key': 'a.pdf', 'name': 'Vaje.pdf', 'size': 2048};
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final subjects = FakeSubjectRepository();
    final subject = await subjects.create(
      userId: guestUserId,
      name: 'SQL',
      color: 0xff112233,
    );
    final notes = _Notes();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          subjectRepositoryProvider.overrideWithValue(subjects),
          materialRepositoryProvider.overrideWithValue(notes),
        ],
        child: const MaterialApp(home: MaterialsScreen()),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      await t.ensureVisible(find.text(text));
      await t.tap(find.text(text));
      await t.pumpAndSettle();
    }

    await tap('Priloži datoteko');
    expect(notes.entries, isEmpty);
    await tap('Priloži datoteko');
    expect(notes.entries.single.subjectId, subject.id);
    await tap('Vaje.pdf');
    expect(find.text('PDF · 2 KB'), findsOneWidget);
    await tap('Odpri datoteko');
    expect(calls.last.method, 'open');
    expect(calls.last.arguments, 'a.pdf');
    await tap('Odstrani gradivo');
    await tap('Prekliči');
    expect(calls.last.method, 'open');
    await tap('Odstrani gradivo');
    await tap('Odstrani');
    expect(calls.last.method, 'remove');
    expect(calls.last.arguments, 'a.pdf');
    expect(notes.entries, isEmpty);
  });
}
