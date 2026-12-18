import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/services/database/app_database.dart';

import 'helpers/fake_subject_repository.dart';
import 'helpers/test_app.dart';

void main() {
  late FakeSubjectRepository repo;

  setUp(() => repo = FakeSubjectRepository());

  /// Zažene aplikacijo in odpre zavihek »Predmeti«.
  Future<void> openSubjects(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(subjects: repo));
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Predmeti'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> addSubject(String name) =>
      repo.create(userId: guestUserId, name: name, color: 0xFF8C9B81);

  Finder nameField() => find.widgetWithText(TextFormField, 'Ime predmeta');

  testWidgets('brez predmetov se prikaže prazno stanje', (tester) async {
    await openSubjects(tester);
    expect(find.text('Še ni predmetov'), findsOneWidget);
    expect(find.text('Dodaj predmet'), findsOneWidget);
  });

  testWidgets('uporabnik doda predmet z opisom in barvo', (tester) async {
    await openSubjects(tester);
    await tester.tap(find.text('Dodaj'));
    await tester.pumpAndSettle();

    await tester.enterText(nameField(), '  Podatkovne baze ');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Opis (neobvezno)'),
      'SQL',
    );
    await tester.tap(find.bySemanticsLabel('Barva Modra'));
    await tester.tap(find.text('Shrani'));
    await tester.pumpAndSettle();

    expect(find.text('Nov predmet'), findsNothing);
    expect(find.text('Podatkovne baze'), findsOneWidget);
    expect(find.text('0 nalog · SQL'), findsOneWidget);
    expect(repo.subjects.single.color, 0xFF6F8FAF);
  });

  testWidgets('prazno ime ni dovoljeno', (tester) async {
    await openSubjects(tester);
    await tester.tap(find.text('Dodaj'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shrani'));
    await tester.pumpAndSettle();

    expect(find.text('Vnesi ime predmeta.'), findsOneWidget);
    expect(repo.subjects, isEmpty);
  });

  testWidgets('podvojeno ime se prikaže kot napaka ob polju', (tester) async {
    await addSubject('Matematika');
    await openSubjects(tester);
    await tester.tap(find.text('Dodaj'));
    await tester.pumpAndSettle();

    await tester.enterText(nameField(), 'MATEMATIKA');
    await tester.tap(find.text('Shrani'));
    await tester.pumpAndSettle();

    expect(
      find.text('Predmet z imenom »MATEMATIKA« že obstaja.'),
      findsOneWidget,
    );
    // Dialog ostane odprt, da uporabnik popravi ime.
    expect(find.text('Nov predmet'), findsOneWidget);
    expect(repo.subjects, hasLength(1));
  });

  testWidgets('meni predmeta odpre urejanje in shrani novo ime', (
    tester,
  ) async {
    await addSubject('Matematika');
    await openSubjects(tester);

    await tester.tap(find.byTooltip('Možnosti za Matematika'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uredi'));
    await tester.pumpAndSettle();
    expect(find.text('Uredi predmet'), findsOneWidget);

    await tester.enterText(nameField(), 'Matematika 2');
    await tester.tap(find.text('Shrani'));
    await tester.pumpAndSettle();

    expect(find.text('Matematika 2'), findsOneWidget);
    expect(repo.subjects.single.name, 'Matematika 2');
  });

  testWidgets('arhiviran predmet se premakne med arhivirane in obnovi', (
    tester,
  ) async {
    await addSubject('Fizika');
    await openSubjects(tester);

    await tester.tap(find.byTooltip('Možnosti za Fizika'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arhiviraj'));
    await tester.pumpAndSettle();

    expect(find.text('Arhivirani (1)'), findsOneWidget);
    expect(repo.subjects.single.archived, isTrue);

    await tester.tap(find.text('Razveljavi'));
    await tester.pumpAndSettle();
    expect(find.text('Arhivirani (1)'), findsNothing);
    expect(repo.subjects.single.archived, isFalse);
  });

  testWidgets('brisanje zahteva potrditev in omeni naloge', (tester) async {
    await addSubject('Kemija');
    repo.counts[repo.subjects.single.id] = 3;
    await openSubjects(tester);

    await tester.tap(find.byTooltip('Možnosti za Kemija'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Izbriši'));
    await tester.pumpAndSettle();

    expect(find.text('Izbrišem »Kemija«?'), findsOneWidget);
    expect(find.textContaining('naloge predmeta (3)'), findsOneWidget);

    // Preklic predmeta ne izbriše.
    await tester.tap(find.text('Prekliči'));
    await tester.pumpAndSettle();
    expect(repo.subjects, hasLength(1));

    await tester.tap(find.byTooltip('Možnosti za Kemija'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Izbriši'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Izbriši'));
    await tester.pumpAndSettle();

    expect(repo.subjects, isEmpty);
    expect(find.text('Še ni predmetov'), findsOneWidget);
  });
}
