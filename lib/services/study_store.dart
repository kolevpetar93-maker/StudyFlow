import 'package:flutter/foundation.dart';

import '../models/study_session.dart';

/// Temporary shared in-memory state; later replace with Firestore.
class StudyStore extends ChangeNotifier {
  final List<StudySession> _sessions = [];
  // Naloge bo uporabnik dodal v načrtovalniku; brez izmišljenih demo nalog.
  final List<StudyTask> tasks = [];

  List<StudySession> get sessions => List.unmodifiable(_sessions);
  int get todayMinutes => _sessions
      .where((s) => _sameDay(s.completedAt, DateTime.now()))
      .fold(0, (sum, s) => sum + s.focusMinutes);
  int get todaySessions =>
      _sessions.where((s) => _sameDay(s.completedAt, DateTime.now())).length;
  int get plannedMinutes =>
      tasks.where((t) => !t.done).fold(0, (sum, t) => sum + t.minutes);
  int get doneTasks => tasks.where((t) => t.done).length;

  /// Minut zaključenih fokusnih sej v tekočem tednu (ponedeljek–nedelja).
  int get weeklyMinutes {
    final now = DateTime.now();
    final monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - DateTime.monday));
    final nextMonday = monday.add(const Duration(days: 7));
    return _sessions
        .where(
          (s) =>
              !s.completedAt.isBefore(monday) &&
              s.completedAt.isBefore(nextMonday),
        )
        .fold(0, (sum, s) => sum + s.focusMinutes);
  }

  /// Zaporedni dnevi z zaključeno fokusno sejo; danes ali do včeraj.
  int get studyStreak {
    if (_sessions.isEmpty) return 0;
    final days = _sessions
        .map(
          (s) => DateTime.utc(
            s.completedAt.year,
            s.completedAt.month,
            s.completedAt.day,
          ),
        )
        .toSet();
    final now = DateTime.now();
    var date = DateTime.utc(now.year, now.month, now.day);
    if (!days.contains(date)) {
      date = date.subtract(const Duration(days: 1));
      if (!days.contains(date)) return 0;
    }
    var streak = 0;
    while (days.contains(date)) {
      streak++;
      date = date.subtract(const Duration(days: 1));
    }
    return streak;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void completeSession(StudySession session) {
    _sessions.add(session);
    notifyListeners();
  }

  void toggleTask(int index) {
    tasks[index].done = !tasks[index].done;
    notifyListeners();
  }
}

class StudyTask {
  final String title;
  final String subject;
  final int minutes;
  bool done;
  StudyTask(this.title, this.subject, this.minutes, {this.done = false});
}
