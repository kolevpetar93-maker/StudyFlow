import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyflow/main.dart';
import 'package:studyflow/models/study_stats.dart';
import 'package:studyflow/providers/data_providers.dart';
import 'package:studyflow/providers/sync_providers.dart';

import 'package:studyflow/providers/settings_provider.dart';
import 'package:studyflow/models/user_settings.dart';

import 'package:studyflow/providers/quiz_results.dart';

import 'package:studyflow/providers/calendar_provider.dart';

import 'fake_auth_service.dart';
import 'fake_subject_repository.dart';
import 'fake_user_repository.dart';

/// Aplikacija za widget teste: podatke iz baze zamenjamo s fiksnimi
/// vrednostmi oziroma s predmeti v pomnilniku, ker prava SQLite baza ne
/// deluje v lažnem času widget testov.
Widget testApp({
  CalendarStore? calendar,
  StudyStats stats = StudyStats.empty,
  List<OpenTask> tasks = const [],
  FakeSubjectRepository? subjects,
  FakeAuthService? auth,
  FakeUserRepository? users,
  SettingsStore? settings,
}) => ProviderScope(
  overrides: [
    if (calendar != null)
      calendarStoreProvider.overrideWithValue(calendar)
    else
      weekProvider.overrideWith((ref, monday) async => []),
    quizHistoryProvider.overrideWith((ref) async => []),
    if (settings != null)
      settingsStoreProvider.overrideWithValue(settings)
    else
      settingsProvider.overrideWith(
        (ref) async => UserSettings(
          userId: ref.watch(currentUserIdProvider),
          updatedAt: DateTime(2026),
        ),
      ),
    studyStatsProvider.overrideWith((ref) async => stats),
    openTasksProvider.overrideWith((ref) async => tasks),
    subjectRepositoryProvider.overrideWithValue(
      subjects ?? FakeSubjectRepository(),
    ),
    userRepositoryProvider.overrideWithValue(users ?? FakeUserRepository()),
    // Widget testi ne sinhronizirajo s Firestore (logiko preveri
    // sync_service_test.dart).
    autoSyncProvider.overrideWithValue(false),
    syncServiceProvider.overrideWithValue(null),
    if (auth != null) ...[
      firebaseReadyProvider.overrideWithValue(true),
      authServiceProvider.overrideWithValue(auth),
    ],
  ],
  child: const StudyFlowApp(),
);
