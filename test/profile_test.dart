import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/providers/settings_provider.dart';
import 'package:studyflow/models/user_settings.dart';
import 'package:studyflow/services/auth_service.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/user_repository.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/test_app.dart';

class _LocalSettings implements SettingsStore {
  UserSettings? saved;
  @override
  Database get db => throw UnsupportedError('V pomnilniku');
  @override
  Future<UserSettings> load(String userId) async =>
      saved ?? UserSettings(userId: userId, updatedAt: DateTime(2026));
  @override
  Future<void> save(UserSettings settings) async {
    saved = settings;
  }
}

void main() {
  testWidgets(
    'Nastavitve ohranijo neveljaven vnos v obrazcu, veljaven ritem uporabi časovnik',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = _LocalSettings();
      await tester.pumpWidget(testApp(settings: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nastavitve'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      Future<void> enter(String focus) async {
        await tester.enterText(fields.first, focus);
        final button = find.text('Shrani nastavitve');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await enter('181');
      expect(store.saved, isNull);
      expect(find.text('Vnesi 1–180 min.'), findsOneWidget);
      await tester.tap(find.text('Opomniki'));
      await enter('42');
      expect(store.saved?.remindersEnabled, isFalse);
      expect(store.saved?.focusMinutes, 42);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fokus'));
      await tester.pumpAndSettle();
      expect(find.text('42:00'), findsOneWidget);
    },
  );
  sqfliteFfiInit();
  test('Ločene nastavitve po ponovnem odprtju repozitorija', () async {
    final db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    await UserRepository(db).ensureUser(id: 'a');
    final store = SettingsStore(db);
    final settings = await store.load('a');
    await store.save(
      settings.copyWith(
        focusMinutes: 180,
        breakMinutes: 1,
        remindersEnabled: false,
      ),
    );
    final saved = await SettingsStore(db).load('a');
    expect(saved.focusMinutes, 180);
    expect(saved.breakMinutes, 1);
    expect(saved.remindersEnabled, isFalse);
    expect((await store.load(guestUserId)).focusMinutes, 25);
    for (final n in [0, 181]) {
      expect(() => saved.copyWith(focusMinutes: n), throwsArgumentError);
    }
    for (final n in [0, 61]) {
      expect(() => saved.copyWith(breakMinutes: n), throwsArgumentError);
    }
    expect((await store.load('a')).focusMinutes, 180);
  });

  testWidgets(
    'Profil preveri ime, ohrani podatke ob napaki in omogoči odjavo',
    (tester) async {
      const user = AuthUser(
        uid: 'a',
        displayName: 'Ana',
        email: 'ana@example.com',
      );
      final auth = FakeAuthService(signedIn: user);
      await tester.pumpWidget(testApp(auth: auth));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nastavitve'));
      await tester.pumpAndSettle();
      expect(find.text('ana@example.com'), findsOneWidget);
      final name = find.byType(TextFormField).first;
      Future<void> save(String value) async {
        await tester.enterText(name, value);
        await tester.tap(find.text('Shrani ime'));
        await tester.pumpAndSettle();
      }

      await save('   ');
      expect(find.text('Vnesi prikazno ime.'), findsOneWidget);
      auth.failWith = 'network-request-failed';
      await save('Eva');
      expect(auth.currentUser?.label, 'Ana');
      expect(find.textContaining('Ni povezave'), findsOneWidget);
      auth.failWith = null;
      await save('  Eva  ');
      expect(auth.currentUser?.label, 'Eva');
      await tester.tap(find.text('Odjava'));
      await tester.pumpAndSettle();
      expect(auth.currentUser, isNull);
      expect(find.text('ana@example.com'), findsNothing);
    },
  );
}
