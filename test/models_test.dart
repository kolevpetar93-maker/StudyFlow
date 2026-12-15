import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

void main() {
  final created = DateTime.utc(2026, 12, 14, 10, 30);
  final updated = DateTime.utc(2026, 12, 15, 8);

  group('Subject', () {
    final subject = Subject(
      id: 's1',
      userId: 'u1',
      name: 'Podatkovne baze',
      description: 'SQL in normalizacija',
      color: 0xFF7A9E7E,
      createdAt: created,
      updatedAt: updated,
    );

    test('toMap in fromMap ohranita vse podatke', () {
      final copy = Subject.fromMap(subject.toMap());
      expect(copy.toMap(), subject.toMap());
    });

    test('logične vrednosti in datumi so shranjeni kot int', () {
      final map = subject.toMap();
      expect(map['archived'], 0);
      expect(map['deleted'], 0);
      expect(map['created_at'], created.millisecondsSinceEpoch);
    });

    test('lokalni datum se shrani kot isti trenutek v UTC', () {
      final local = DateTime(2026, 12, 14, 10, 30);
      final copy = Subject.fromMap(subject.copyWith(updatedAt: local).toMap());
      expect(copy.updatedAt.isAtSameMomentAs(local), isTrue);
    });

    test('copyWith lahko odstrani opis', () {
      expect(subject.copyWith(clearDescription: true).description, isNull);
      expect(subject.copyWith(name: 'Baze').description, isNotNull);
    });

    test('manjkajoče obvezno polje sproži FormatException', () {
      final map = subject.toMap()..remove('name');
      expect(() => Subject.fromMap(map), throwsFormatException);
    });
  });

  group('Task', () {
    Task makeTask({int priority = 2, int estimated = 150, int actual = 25}) =>
        Task(
          id: 't1',
          subjectId: 's1',
          title: 'Kolokvij iz SQL',
          type: TaskType.midterm,
          dueAt: DateTime.utc(2027, 1, 10),
          priority: priority,
          difficulty: Difficulty.high,
          estimatedMinutes: estimated,
          actualMinutes: actual,
          status: TaskStatus.inProgress,
          updatedAt: updated,
        );

    test('toMap in fromMap ohranita vse podatke', () {
      final task = makeTask().copyWith(completedAt: updated);
      expect(Task.fromMap(task.toMap()).toMap(), task.toMap());
    });

    test('enumi so shranjeni z vrednostmi iz ER diagrama', () {
      final map = makeTask().toMap();
      expect(map['type'], 'kolokvij');
      expect(map['difficulty'], 'visoka');
      expect(map['status'], 'v_teku');
    });

    test('neznana vrednost enuma sproži FormatException', () {
      final map = makeTask().toMap()..['type'] = 'seminar';
      expect(() => Task.fromMap(map), throwsFormatException);
    });

    test('preostali čas: 150 min ocene in 25 min dela da 125 min', () {
      expect(makeTask().remainingMinutes, 125);
      expect(makeTask(actual: 200).remainingMinutes, 0);
    });

    test('prioriteta mora biti med 1 in 3', () {
      expect(() => makeTask(priority: 0), throwsArgumentError);
      expect(() => makeTask(priority: 4), throwsArgumentError);
    });

    test('negativne minute niso dovoljene', () {
      expect(() => makeTask(estimated: -5), throwsArgumentError);
    });

    test('ponovno odprta naloga nima več datuma zaključka', () {
      final done = makeTask().copyWith(
        status: TaskStatus.done,
        completedAt: updated,
      );
      final reopened = done.copyWith(
        status: TaskStatus.inProgress,
        clearCompletedAt: true,
      );
      expect(reopened.completedAt, isNull);
    });
  });

  group('LearningSession', () {
    LearningSession at(int hour, {int minutes = 50, String? taskId = 't1'}) =>
        LearningSession(
          id: 'ls$hour',
          userId: 'u1',
          taskId: taskId,
          plannedStart: DateTime.utc(2026, 12, 16, hour),
          plannedMinutes: minutes,
          updatedAt: updated,
        );

    test('toMap in fromMap ohranita vse podatke, tudi brez naloge', () {
      final session = at(
        14,
        taskId: null,
      ).copyWith(activeMinutes: 25, state: SessionState.completed);
      final copy = LearningSession.fromMap(session.toMap());
      expect(copy.toMap(), session.toMap());
      expect(copy.taskId, isNull);
      expect(session.toMap()['state'], 'izvedena');
    });

    test('zaznava prekrivanja sej', () {
      expect(at(14).overlaps(at(14, minutes: 10)), isTrue);
      // 14:00–14:50 in 15:00–15:50 se ne prekrivata.
      expect(at(14).overlaps(at(15)), isFalse);
      // Seja, ki se konča točno ob začetku druge, se ne prekriva.
      expect(at(14, minutes: 60).overlaps(at(15)), isFalse);
    });

    test('trajanje mora biti pozitivno', () {
      expect(() => at(14, minutes: 0), throwsArgumentError);
    });
  });

  group('UserSettings', () {
    final settings = UserSettings(
      userId: 'u1',
      availability: [
        AvailabilityWindow(weekday: 1, startMinute: 840, endMinute: 1080),
        AvailabilityWindow(weekday: 3, startMinute: 600, endMinute: 720),
      ],
      focusMinutes: 50,
      breakMinutes: 10,
      updatedAt: updated,
    );

    test('toMap in fromMap ohranita časovna okna', () {
      final copy = UserSettings.fromMap(settings.toMap());
      expect(copy.toMap(), settings.toMap());
      expect(copy.availability, hasLength(2));
      expect(copy.availability.first.startMinute, 840);
    });

    test('skupni razpoložljivi čas v tednu', () {
      // 14:00–18:00 = 240 min, 10:00–12:00 = 120 min.
      expect(settings.weeklyAvailableMinutes, 360);
    });

    test('privzete nastavitve so 25/5 brez časovnih oken', () {
      final defaults = UserSettings(userId: 'u1', updatedAt: updated);
      expect(defaults.focusMinutes, 25);
      expect(defaults.breakMinutes, 5);
      expect(defaults.weeklyAvailableMinutes, 0);
    });

    test('neveljavna okna in trajanja niso dovoljena', () {
      expect(
        () => AvailabilityWindow(weekday: 8, startMinute: 0, endMinute: 60),
        throwsArgumentError,
      );
      expect(
        () => AvailabilityWindow(weekday: 1, startMinute: 600, endMinute: 600),
        throwsArgumentError,
      );
      expect(
        () => UserSettings(userId: 'u1', focusMinutes: 0, updatedAt: updated),
        throwsArgumentError,
      );
    });

    test('pokvarjen JSON za availability sproži FormatException', () {
      final map = settings.toMap()..['availability'] = '{"a": 1}';
      expect(() => UserSettings.fromMap(map), throwsFormatException);
    });
  });
}
