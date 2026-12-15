import 'learning_session.dart';
import 'enums.dart';

/// Povzetek učenja za nadzorno ploščo in Pomodoro zaslon.
///
/// Izračuna se iz opravljenih učnih sej v bazi, zato zanj ni posebne
/// tabele (kot piše v dokumentaciji, pogl. 8). Dneve in tedne štejemo
/// po lokalnem času uporabnika, v bazi pa so časi shranjeni v UTC.
class StudyStats {
  final int totalMinutes;
  final int totalSessions;
  final Map<DateTime, int> minutesByDay;

  List<int> weekOf(DateTime day) {
    final monday = DateTime(day.year, day.month, day.day - day.weekday + 1);
    return List.generate(
      7,
      (i) =>
          minutesByDay[DateTime(monday.year, monday.month, monday.day + i)] ??
          0,
    );
  }

  final int todayMinutes;
  final int todaySessions;
  final int weeklyMinutes;

  /// Zaporedni dnevi z vsaj eno opravljeno sejo, ki se končajo danes
  /// ali včeraj (današnji dan še ni zamujen).
  final int streak;

  const StudyStats({
    this.totalMinutes = 0,
    this.totalSessions = 0,
    this.minutesByDay = const {},
    required this.todayMinutes,
    required this.todaySessions,
    required this.weeklyMinutes,
    required this.streak,
  });

  static const empty = StudyStats(
    todayMinutes: 0,
    todaySessions: 0,
    weeklyMinutes: 0,
    streak: 0,
  );

  factory StudyStats.fromSessions(
    List<LearningSession> sessions,
    DateTime now,
  ) {
    final localNow = now.toLocal();
    final today = _day(localNow);
    // Teden od ponedeljka do nedelje.
    final monday = DateTime(
      today.year,
      today.month,
      today.day - localNow.weekday + 1,
    );
    final nextMonday = DateTime(monday.year, monday.month, monday.day + 7);

    var todayMinutes = 0, todaySessions = 0, weeklyMinutes = 0;
    final days = <DateTime, int>{};
    int total = 0, count = 0;
    for (final session in sessions) {
      if (session.state != SessionState.completed || session.deleted) continue;
      count++;
      total += session.activeMinutes;
      final day = _day(session.plannedStart.toLocal());
      days[day] = (days[day] ?? 0) + session.activeMinutes;
      if (day == today) {
        todayMinutes += session.activeMinutes;
        todaySessions++;
      }
      if (!day.isBefore(monday) && day.isBefore(nextMonday)) {
        weeklyMinutes += session.activeMinutes;
      }
    }

    var date = days.containsKey(today) ? today : _previous(today);
    var streak = 0;
    while (days.containsKey(date)) {
      streak++;
      date = _previous(date);
    }

    return StudyStats(
      totalMinutes: total,
      totalSessions: count,
      minutesByDay: Map.unmodifiable(days),
      todayMinutes: todayMinutes,
      todaySessions: todaySessions,
      weeklyMinutes: weeklyMinutes,
      streak: streak,
    );
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  // DateTime(y, m, d - 1) namesto subtract(1 dan), da prehod na poletni
  // čas ne pokvari datuma.
  static DateTime _previous(DateTime d) => DateTime(d.year, d.month, d.day - 1);
}
