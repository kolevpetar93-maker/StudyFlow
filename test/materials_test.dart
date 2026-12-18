import 'package:flutter/material.dart';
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
  @override
  Future<List<StudyNote>> list() async => List.of(entries);
  @override
  Future<void> add(String subjectId, String title, String body) async {
    entries.add((id: '1', subjectId: subjectId, title: title, body: body));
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
      (id: '1', subjectId: b.id, title: 'Sile', body: 'F'),
      (id: '2', subjectId: a.id, title: 'Matrike', body: 'M'),
      (id: '3', subjectId: a.id, title: 'Vektorji', body: 'V'),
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
}
