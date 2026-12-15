import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/main.dart';
import 'package:studyflow/providers/data_providers.dart';
import 'package:studyflow/services/auth_service.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/user_repository.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/fake_user_repository.dart';
import 'helpers/test_app.dart';

void main() {
  const ana = AuthUser(uid: 'ana', email: 'ana@studyflow.si');

  String activeUser(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(StudyFlowApp)))
          .read(currentUserIdProvider);

  testWidgets('prvi prijavi ponudi prenos podatkov gosta', (tester) async {
    final users = FakeUserRepository(choice: GuestDataChoice.offerTransfer);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuthService(signedIn: ana),
        users: users,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Prenesem podatke gosta?'), findsOneWidget);
    // Dokler se uporabnica ne odloči, ostanejo prikazani podatki gosta.
    expect(activeUser(tester), guestUserId);

    await tester.tap(find.text('Prenesi v račun'));
    await tester.pumpAndSettle();

    expect(users.transferredTo, ['ana']);
    expect(activeUser(tester), 'ana');
    expect(find.textContaining('prenesli predmete (1)'), findsOneWidget);
  });

  testWidgets('prazen račun pusti podatke gostu in ne vpraša znova', (
    tester,
  ) async {
    final users = FakeUserRepository(choice: GuestDataChoice.offerTransfer);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuthService(signedIn: ana),
        users: users,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Začni s praznim računom'));
    await tester.pumpAndSettle();

    expect(users.transferredTo, isEmpty);
    expect(users.decided, {'ana'});
    expect(activeUser(tester), 'ana');
  });

  testWidgets('odjava in prijava z drugim računom zamenjata podatke', (
    tester,
  ) async {
    final auth = FakeAuthService(signedIn: ana);
    auth.passwords['bor@studyflow.si'] = 'skrivnost';
    final users = FakeUserRepository();
    await tester.pumpWidget(testApp(auth: auth, users: users));
    await tester.pumpAndSettle();
    expect(activeUser(tester), 'ana');

    await auth.signOut();
    await tester.pumpAndSettle();
    expect(activeUser(tester), guestUserId);

    await auth.signIn(email: 'bor@studyflow.si', password: 'skrivnost');
    await tester.pumpAndSettle();
    expect(activeUser(tester), 'uid-bor@studyflow.si');
    expect(users.users, containsAll(['ana', 'uid-bor@studyflow.si']));
    expect(find.text('Prenesem podatke gosta?'), findsNothing);
  });

  testWidgets('brez prijave aplikacija prikazuje podatke gosta', (
    tester,
  ) async {
    await tester.pumpWidget(testApp(auth: FakeAuthService()));
    await tester.pumpAndSettle();
    expect(activeUser(tester), guestUserId);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
