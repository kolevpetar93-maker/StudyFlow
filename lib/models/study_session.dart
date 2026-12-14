class StudySession {
  final String subject;
  final DateTime completedAt;
  final int focusMinutes;
  final int movementCount;

  const StudySession({
    required this.subject,
    required this.completedAt,
    required this.focusMinutes,
    required this.movementCount,
  });
}
