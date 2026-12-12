import 'package:flutter/foundation.dart';

import '../models/study_session.dart';

/// Temporary shared in-memory state; later replace with Firestore.
class StudyStore extends ChangeNotifier {
  final List<StudySession> _sessions = [];
  final List<StudyTask> tasks = [
    StudyTask('Ponovitev SQL JOIN', 'Podatkovne baze', 45),
    StudyTask('Linearna algebra – vaje', 'Matematika', 50),
    StudyTask('Pregled zapiskov', 'Strojno učenje', 25),
  ];

  List<StudySession> get sessions => List.unmodifiable(_sessions);
  int get todayMinutes => _sessions
      .where((s) => _sameDay(s.completedAt, DateTime.now()))
      .fold(0, (sum, s) => sum + s.focusMinutes);
  int get todaySessions =>
      _sessions.where((s) => _sameDay(s.completedAt, DateTime.now())).length;
  int get plannedMinutes =>
      tasks.where((t) => !t.done).fold(0, (sum, t) => sum + t.minutes);
  int get doneTasks => tasks.where((t) => t.done).length;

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
