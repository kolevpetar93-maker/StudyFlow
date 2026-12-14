import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';
import 'package:studyflow/models/study_stats.dart';

void main() {
  // Sreda, 16. 12. 2026 ob 15:00 po lokalnem času.
  final now = DateTime(2026, 12, 16, 15);

  LearningSession done(DateTime localStart, int minutes) => LearningSession(
    id: '$localStart',
    userId: 'u1',
    plannedStart: localStart.toUtc(),
    plannedMinutes: minutes,
    activeMinutes: minutes,
    state: SessionState.completed,
    updatedAt: localStart.toUtc(),
  );

  test('brez sej je vse nič', () {
    final stats = StudyStats.fromSessions([], now);
    expect(stats.todayMinutes, 0);
    expect(stats.streak, 0);
  });

  test('današnje minute in število sej', () {
    final stats = StudyStats.fromSessions([
      done(DateTime(2026, 12, 16, 9), 25),
      done(DateTime(2026, 12, 16, 11), 50),
      done(DateTime(2026, 12, 15, 11), 30),
    ], now);
    expect(stats.todayMinutes, 75);
    expect(stats.todaySessions, 2);
  });

  test('tedenske minute štejejo od ponedeljka do nedelje', () {
    final stats = StudyStats.fromSessions([
      done(DateTime(2026, 12, 14, 8), 25), // ponedeljek ta teden
      done(DateTime(2026, 12, 16, 9), 50), // danes
      done(DateTime(2026, 12, 13, 20), 40), // nedelja prejšnji teden
    ], now);
    expect(stats.weeklyMinutes, 75);
  });

  test('učni niz šteje zaporedne dni do danes', () {
    final stats = StudyStats.fromSessions([
      done(DateTime(2026, 12, 16, 9), 25),
      done(DateTime(2026, 12, 15, 9), 25),
      done(DateTime(2026, 12, 14, 9), 25),
      done(DateTime(2026, 12, 12, 9), 25), // vrzel 13. 12.
    ], now);
    expect(stats.streak, 3);
  });

  test('niz ostane, če danes še ni seje, a je bila včeraj', () {
    final stats = StudyStats.fromSessions([
      done(DateTime(2026, 12, 15, 9), 25),
      done(DateTime(2026, 12, 14, 9), 25),
    ], now);
    expect(stats.streak, 2);
  });

  test('niz je prekinjen, če ni bilo seje ne danes ne včeraj', () {
    final stats = StudyStats.fromSessions([
      done(DateTime(2026, 12, 14, 9), 25),
    ], now);
    expect(stats.streak, 0);
  });

  test('več sej v istem dnevu šteje kot en dan niza', () {
    final stats = StudyStats.fromSessions([
      done(DateTime(2026, 12, 16, 9), 25),
      done(DateTime(2026, 12, 16, 14), 25),
    ], now);
    expect(stats.streak, 1);
  });
}
