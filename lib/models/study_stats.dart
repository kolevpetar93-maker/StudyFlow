import 'learning_session.dart';

/// Povzetek učenja za nadzorno ploščo in Pomodoro zaslon.
///
/// Izračuna se iz opravljenih učnih sej v bazi, zato zanj ni posebne
/// tabele (kot piše v dokumentaciji, pogl. 8). Dneve in tedne štejemo
/// po lokalnem času uporabnika, v bazi pa so časi shranjeni v UTC.
class StudyStats {
  final int todayMinutes;
  final int todaySessions;
  final int weeklyMinutes;

  /// Zaporedni dnevi z vsaj eno opravljeno sejo, ki se končajo danes
  /// ali včeraj (današnji dan še ni zamujen).
  final int streak;

  const StudyStats({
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
    final monday = today.subtract(Duration(days: localNow.weekday - 1));
    final nextMonday = DateTime(monday.year, monday.month, monday.day + 7);

    var todayMinutes = 0, todaySessions = 0, weeklyMinutes = 0;
    final days = <DateTime>{};
    for (final session in sessions) {
      final day = _day(session.plannedStart.toLocal());
      days.add(day);
      if (day == today) {
        todayMinutes += session.activeMinutes;
        todaySessions++;
      }
      if (!day.isBefore(monday) && day.isBefore(nextMonday)) {
        weeklyMinutes += session.activeMinutes;
      }
    }

    var date = days.contains(today) ? today : _previous(today);
    var streak = 0;
    while (days.contains(date)) {
      streak++;
      date = _previous(date);
    }

    return StudyStats(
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
