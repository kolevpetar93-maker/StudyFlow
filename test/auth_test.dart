import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/screens/auth_screen.dart';
import 'package:studyflow/services/auth_service.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/test_app.dart';

void main() {
  group('Preverjanje vnosov', () {
    test('e-naslov', () {
      expect(validateEmail(''), 'Vnesi e-naslov.');
      expect(validateEmail('ana'), 'E-naslov ni veljaven.');
      expect(validateEmail('ana@studyflow'), 'E-naslov ni veljaven.');
      expect(validateEmail('  ana@studyflow.si '), isNull);
    });

    test('geslo', () {
      expect(validatePassword(''), 'Vnesi geslo.');
      expect(validatePassword('12345'), 'Geslo mora imeti vsaj 6 znakov.');
      expect(validatePassword('123456'), isNull);
    });
  });

  group('Sporočila napak Firebase', () {
    test('znane kode imajo slovensko sporočilo', () {
      expect(authErrorMessage('invalid-credential'), contains('ni pravilno'));
      expect(authErrorMessage('wrong-password'), contains('ni pravilno'));
      expect(authErrorMessage('email-already-in-use'), contains('že obstaja'));
      expect(authErrorMessage('network-request-failed'), contains('povezave'));
      expect(authErrorMessage('too-many-requests'), contains('Preveč'));
    });

    test('neznana koda ima splošno sporočilo', () {
      expect(
        authErrorMessage('nekaj-novega'),
        'Prijava ni uspela. Poskusi znova.',
      );
    });

    test('ime za prikaz', () {
      expect(const AuthUser(uid: '1', email: 'ana@x.si').label, 'ana');
      expect(
        const AuthUser(uid: '1', email: 'ana@x.si', displayName: 'Ana').label,
        'Ana',
      );
    });
  });

  group('Zaslon za prijavo', () {
    late FakeAuthService auth;

    setUp(() => auth = FakeAuthService());

    Future<void> openLogin(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(testApp(auth: auth));
      await tester.pump();
      await tester.tap(find.byTooltip('Gostujoči način · tapni za prijavo'));
      await tester.pumpAndSettle();
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);

    testWidgets('prazen obrazec pokaže napake ob poljih', (tester) async {
      await openLogin(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Prijava'));
      await tester.pumpAndSettle();

      expect(find.text('Vnesi e-naslov.'), findsOneWidget);
      expect(find.text('Vnesi geslo.'), findsOneWidget);
    });

    testWidgets('registracija ustvari račun in zapre zaslon', (tester) async {
      await openLogin(tester);
      await tester.tap(find.text('Nimaš računa? Registracija'));
      await tester.pumpAndSettle();

      await tester.enterText(field('Ime (neobvezno)'), 'Ana');
      await tester.enterText(field('E-naslov'), 'ana@studyflow.si');
      await tester.enterText(field('Geslo'), 'skrivnost');
      await tester.enterText(field('Ponovi geslo'), 'drugacno');
      await tester.tap(find.widgetWithText(FilledButton, 'Ustvari račun'));
      await tester.pumpAndSettle();
      expect(find.text('Gesli se ne ujemata.'), findsOneWidget);

      await tester.enterText(field('Ponovi geslo'), 'skrivnost');
      await tester.tap(find.widgetWithText(FilledButton, 'Ustvari račun'));
      await tester.pumpAndSettle();

      expect(find.byType(AuthScreen), findsNothing);
      expect(find.textContaining('Pozdravljena, Ana'), findsOneWidget);
      expect(find.byTooltip('Račun: Ana'), findsOneWidget);
      expect(auth.currentUser?.email, 'ana@studyflow.si');
    });

    testWidgets('napačno geslo pokaže sporočilo in zaslon ostane odprt', (
      tester,
    ) async {
      auth.passwords['ana@studyflow.si'] = 'pravilno';
      await openLogin(tester);

      await tester.enterText(field('E-naslov'), 'ana@studyflow.si');
      await tester.enterText(field('Geslo'), 'napacno');
      await tester.tap(find.widgetWithText(FilledButton, 'Prijava'));
      await tester.pumpAndSettle();

      expect(find.text('E-naslov ali geslo ni pravilno.'), findsOneWidget);
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(auth.currentUser, isNull);
    });

    testWidgets('brez omrežja pokaže sporočilo o povezavi', (tester) async {
      auth.failWith = 'network-request-failed';
      await openLogin(tester);

      await tester.enterText(field('E-naslov'), 'ana@studyflow.si');
      await tester.enterText(field('Geslo'), 'skrivnost');
      await tester.tap(find.widgetWithText(FilledButton, 'Prijava'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Ni povezave z internetom'), findsOneWidget);
    });

    testWidgets('pozabljeno geslo zahteva e-naslov in pošlje povezavo', (
      tester,
    ) async {
      await openLogin(tester);
      await tester.tap(find.text('Pozabljeno geslo?'));
      await tester.pumpAndSettle();
      expect(
        find.text('Za ponastavitev gesla najprej vnesi e-naslov.'),
        findsOneWidget,
      );

      await tester.enterText(field('E-naslov'), 'ana@studyflow.si');
      await tester.tap(find.text('Pozabljeno geslo?'));
      await tester.pumpAndSettle();
      expect(auth.resetSentTo, 'ana@studyflow.si');
    });

    testWidgets('prijavljena uporabnica se lahko odjavi', (tester) async {
      auth = FakeAuthService(
        signedIn: const AuthUser(uid: 'u1', email: 'ana@studyflow.si'),
      );
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(testApp(auth: auth));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Račun: ana'));
      await tester.pumpAndSettle();
      expect(find.text('ana@studyflow.si'), findsOneWidget);

      await tester.tap(find.text('Odjava'));
      await tester.pumpAndSettle();

      expect(auth.currentUser, isNull);
      expect(find.text('Odjavljena.'), findsOneWidget);
      expect(
        find.byTooltip('Gostujoči način · tapni za prijavo'),
        findsOneWidget,
      );
    });
  });

  testWidgets('brez Firebase je prijava onemogočena z razlago', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp());
    await tester.pump();
    await tester.tap(find.byTooltip('Gostujoči način · tapni za prijavo'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Povezava s Firebase ob zagonu ni uspela'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Prijava'),
    );
    expect(button.onPressed, isNull);
  });
}
