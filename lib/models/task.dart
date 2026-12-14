import 'enums.dart';
import 'model_utils.dart';

/// Obveznost: naloga, izpit ali kolokvij (tabela TASK v ER diagramu).
class Task {
  final String id;
  final String subjectId;
  final String title;
  final TaskType type;
  final DateTime dueAt;

  /// Prioriteta od 1 (nizka) do 3 (visoka).
  final int priority;
  final Difficulty difficulty;

  /// Čas, ki ga je ocenil uporabnik.
  final int estimatedMinutes;

  /// Okvirni predlog aplikacije; null, dokler ga ne izračunamo.
  final int? suggestedMinutes;

  /// Vsota aktivnih minut iz zaključenih učnih sej.
  final int actualMinutes;
  final TaskStatus status;
  final DateTime? completedAt;
  final DateTime updatedAt;
  final bool deleted;

  Task({
    required this.id,
    required this.subjectId,
    required this.title,
    required this.type,
    required this.dueAt,
    required this.priority,
    required this.difficulty,
    required this.estimatedMinutes,
    this.suggestedMinutes,
    this.actualMinutes = 0,
    this.status = TaskStatus.notStarted,
    this.completedAt,
    required this.updatedAt,
    this.deleted = false,
  }) {
    if (priority < 1 || priority > 3) {
      throw ArgumentError.value(priority, 'priority', 'mora biti 1, 2 ali 3');
    }
    if (estimatedMinutes < 0 || actualMinutes < 0) {
      throw ArgumentError('Minute ne smejo biti negativne.');
    }
  }

  /// Preostali čas po oceni uporabnika (nikoli manj kot 0).
  /// Primer iz dokumentacije: 150 min ocene, 25 min opravljeno → 125 min.
  int get remainingMinutes =>
      (estimatedMinutes - actualMinutes).clamp(0, estimatedMinutes);

  Task copyWith({
    String? title,
    TaskType? type,
    DateTime? dueAt,
    int? priority,
    Difficulty? difficulty,
    int? estimatedMinutes,
    int? suggestedMinutes,
    int? actualMinutes,
    TaskStatus? status,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? updatedAt,
    bool? deleted,
  }) => Task(
    id: id,
    subjectId: subjectId,
    title: title ?? this.title,
    type: type ?? this.type,
    dueAt: dueAt ?? this.dueAt,
    priority: priority ?? this.priority,
    difficulty: difficulty ?? this.difficulty,
    estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
    suggestedMinutes: suggestedMinutes ?? this.suggestedMinutes,
    actualMinutes: actualMinutes ?? this.actualMinutes,
    status: status ?? this.status,
    // clearCompletedAt: ko uporabnik nalogo ponovno odpre.
    completedAt: clearCompletedAt ? null : completedAt ?? this.completedAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'subject_id': subjectId,
    'title': title,
    'type': type.dbValue,
    'due_at': encodeDate(dueAt),
    'priority': priority,
    'difficulty': difficulty.dbValue,
    'estimated_minutes': estimatedMinutes,
    'suggested_minutes': suggestedMinutes,
    'actual_minutes': actualMinutes,
    'status': status.dbValue,
    'completed_at': encodeNullableDate(completedAt),
    'updated_at': encodeDate(updatedAt),
    'deleted': encodeBool(deleted),
  };

  factory Task.fromMap(Map<String, Object?> map) => Task(
    id: requireField<String>(map, 'id'),
    subjectId: requireField<String>(map, 'subject_id'),
    title: requireField<String>(map, 'title'),
    type: decodeEnum(TaskType.values, (e) => e.dbValue, map['type'], 'type'),
    dueAt: decodeDate(map['due_at'], 'due_at'),
    priority: requireField<int>(map, 'priority'),
    difficulty: decodeEnum(
      Difficulty.values,
      (e) => e.dbValue,
      map['difficulty'],
      'difficulty',
    ),
    estimatedMinutes: requireField<int>(map, 'estimated_minutes'),
    suggestedMinutes: map['suggested_minutes'] as int?,
    actualMinutes: requireField<int>(map, 'actual_minutes'),
    status: decodeEnum(
      TaskStatus.values,
      (e) => e.dbValue,
      map['status'],
      'status',
    ),
    completedAt: decodeNullableDate(map['completed_at'], 'completed_at'),
    updatedAt: decodeDate(map['updated_at'], 'updated_at'),
    deleted: decodeBool(map['deleted'], 'deleted'),
  );
}
