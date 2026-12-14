import 'enums.dart';
import 'model_utils.dart';

/// Učna seja (tabela STUDY_SESSION v ER diagramu).
///
/// Razred se imenuje LearningSession, ker ime StudySession že uporablja
/// Pomodoro modul (lib/models/study_session.dart). Ko Pomodoro začne
/// shranjevati seje v bazo (#16), se lahko oba razreda združita.
///
/// Odstopanje od ER diagrama: [taskId] je neobvezen, ker Pomodoro omogoča
/// tudi »splošno učenje« brez izbrane naloge. Zato ima seja tudi [userId]:
/// seja brez naloge drugače ne bi bila povezana z nobenim uporabnikom.
class LearningSession {
  final String id;
  final String userId;
  final String? taskId;
  final DateTime plannedStart;
  final int plannedMinutes;

  /// Ročno zaklenjene seje načrtovalnik ne premika.
  final bool locked;

  /// Dejanski aktivni čas učenja brez premorov in odmorov.
  final int activeMinutes;
  final SessionState state;
  final DateTime updatedAt;
  final bool deleted;

  LearningSession({
    required this.id,
    required this.userId,
    this.taskId,
    required this.plannedStart,
    required this.plannedMinutes,
    this.locked = false,
    this.activeMinutes = 0,
    this.state = SessionState.planned,
    required this.updatedAt,
    this.deleted = false,
  }) {
    if (plannedMinutes <= 0) {
      throw ArgumentError.value(plannedMinutes, 'plannedMinutes', 'mora > 0');
    }
    if (activeMinutes < 0) {
      throw ArgumentError.value(activeMinutes, 'activeMinutes', 'mora >= 0');
    }
  }

  DateTime get plannedEnd =>
      plannedStart.add(Duration(minutes: plannedMinutes));

  /// Ali se seja časovno prekriva z drugo (za preprečevanje prekrivanja).
  bool overlaps(LearningSession other) =>
      plannedStart.isBefore(other.plannedEnd) &&
      other.plannedStart.isBefore(plannedEnd);

  LearningSession copyWith({
    DateTime? plannedStart,
    int? plannedMinutes,
    bool? locked,
    int? activeMinutes,
    SessionState? state,
    DateTime? updatedAt,
    bool? deleted,
  }) => LearningSession(
    id: id,
    userId: userId,
    taskId: taskId,
    plannedStart: plannedStart ?? this.plannedStart,
    plannedMinutes: plannedMinutes ?? this.plannedMinutes,
    locked: locked ?? this.locked,
    activeMinutes: activeMinutes ?? this.activeMinutes,
    state: state ?? this.state,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'user_id': userId,
    'task_id': taskId,
    'planned_start': encodeDate(plannedStart),
    'planned_minutes': plannedMinutes,
    'locked': encodeBool(locked),
    'active_minutes': activeMinutes,
    'state': state.dbValue,
    'updated_at': encodeDate(updatedAt),
    'deleted': encodeBool(deleted),
  };

  factory LearningSession.fromMap(Map<String, Object?> map) => LearningSession(
    id: requireField<String>(map, 'id'),
    userId: requireField<String>(map, 'user_id'),
    taskId: map['task_id'] as String?,
    plannedStart: decodeDate(map['planned_start'], 'planned_start'),
    plannedMinutes: requireField<int>(map, 'planned_minutes'),
    locked: decodeBool(map['locked'], 'locked'),
    activeMinutes: requireField<int>(map, 'active_minutes'),
    state: decodeEnum(
      SessionState.values,
      (e) => e.dbValue,
      map['state'],
      'state',
    ),
    updatedAt: decodeDate(map['updated_at'], 'updated_at'),
    deleted: decodeBool(map['deleted'], 'deleted'),
  );
}
