import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';
import '../models/study_stats.dart';
import '../services/auth_service.dart';
import '../services/database/app_database.dart';
import '../services/database/session_repository.dart';
import '../services/database/subject_repository.dart';
import '../services/database/task_repository.dart';
import '../services/database/user_repository.dart';

/// Odprta baza SQLite. Bazo odpremo v main() pred zagonom aplikacije in
/// jo podamo z `databaseProvider.overrideWithValue(db)`; v testih podamo
/// bazo v pomnilniku.
final databaseProvider = Provider<Database>(
  (ref) => throw UnimplementedError('Baza ni bila odprta v main().'),
);

/// Trenutni čas; v testih ga zamenjamo s fiksnim časom.
/// Ali se je aplikacija ob zagonu povezala s projektom Firebase.
/// Brez povezave aplikacija deluje lokalno, prijava pa ni na voljo.
final firebaseReadyProvider = Provider<bool>((ref) => false);

/// Prijava z Firebase, oziroma nadomestek, če Firebase ni dosegljiv.
final authServiceProvider = Provider<AuthService>(
  (ref) => ref.watch(firebaseReadyProvider)
      ? FirebaseAuthService()
      : const UnavailableAuthService(),
);

/// Trenutno prijavljeni uporabnik ali null v gostujočem načinu.
final authStateProvider = StreamProvider<AuthUser?>(
  (ref) => ref.watch(authServiceProvider).authStateChanges(),
);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Čigave podatke aplikacija trenutno prikazuje. Spremeni ga le
/// AccountDataGate, ko je vrstica uporabnika v bazi pripravljena (#22).
class ActiveUser extends Notifier<String> {
  @override
  String build() => guestUserId;

  void set(String userId) => state = userId;
}

final activeUserProvider = NotifierProvider<ActiveUser, String>(ActiveUser.new);

/// Uporabnik, čigar podatke prikazujemo: gost ali prijavljeni račun.
/// Vsi providerji podatkov ga opazujejo, zato se ob prijavi ali odjavi
/// sami osvežijo.
final currentUserIdProvider = Provider<String>(
  (ref) => ref.watch(activeUserProvider),
);

final userRepositoryProvider = Provider<UserRepository>(
  (ref) => UserRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

final subjectRepositoryProvider = Provider<SubjectRepository>(
  (ref) => SubjectRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

final taskRepositoryProvider = Provider<TaskRepository>(
  (ref) => TaskRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

final sessionRepositoryProvider = Provider<SessionRepository>(
  (ref) => SessionRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

/// Statistika iz opravljenih sej zadnjega leta (dovolj za učni niz).
/// Po shranjeni seji pokličemo `ref.invalidate(studyStatsProvider)`.
final studyStatsProvider = FutureProvider<StudyStats>((ref) async {
  final now = ref.watch(clockProvider)();
  final sessions = await ref
      .watch(sessionRepositoryProvider)
      .getCompleted(
        ref.watch(currentUserIdProvider),
        since: now.subtract(const Duration(days: 366)),
      );
  return StudyStats.fromSessions(sessions, now);
});

/// Nedokončana naloga skupaj z imenom predmeta za prikaz na seznamu.
class OpenTask {
  final Task task;
  final String subjectName;
  const OpenTask(this.task, this.subjectName);
}

/// Nedokončane naloge, urejene po roku in prioriteti.
final openTasksProvider = FutureProvider<List<OpenTask>>((ref) async {
  // Vse odvisnosti preberemo pred prvim await.
  final userId = ref.watch(currentUserIdProvider);
  final now = ref.watch(clockProvider)().toLocal();
  final subjectRepo = ref.watch(subjectRepositoryProvider);
  final taskRepo = ref.watch(taskRepositoryProvider);
  final subjects = await subjectRepo.getSubjects(userId);
  final names = {for (final s in subjects) s.id: s.name};
  final tasks = await taskRepo.getOpenTasks(userId);
  final start = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return [
    for (final t in tasks)
      if (!t.id.startsWith('plan-') ||
          (t.dueAt.isAfter(start) && !t.dueAt.isAfter(tomorrow)))
        OpenTask(t, names[t.subjectId] ?? ''),
  ];
});

/// Predmeti trenutnega uporabnika (brez arhiviranih), urejeni po imenu.
/// Po spremembi predmeta pokličemo `ref.invalidate(subjectsProvider)`.
final subjectsProvider = FutureProvider<List<Subject>>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  final repo = ref.watch(subjectRepositoryProvider);
  return repo.getSubjects(userId);
});

/// Število nalog po predmetih (ključ je id predmeta).
final subjectTaskCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  final repo = ref.watch(subjectRepositoryProvider);
  return repo.taskCounts(userId);
});

/// Arhivirani predmeti, ki jih zaslon prikaže v ločenem razdelku.
final archivedSubjectsProvider = FutureProvider<List<Subject>>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  final repo = ref.watch(subjectRepositoryProvider);
  final all = await repo.getSubjects(userId, includeArchived: true);
  return [
    for (final s in all)
      if (s.archived) s,
  ];
});
