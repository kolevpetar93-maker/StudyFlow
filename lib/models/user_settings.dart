import 'dart:convert';

import 'model_utils.dart';

/// Časovno okno, v katerem se uporabnik želi učiti,
/// npr. ponedeljek 14:00–18:00.
class AvailabilityWindow {
  /// 1 = ponedeljek … 7 = nedelja (kot DateTime.weekday).
  final int weekday;

  /// Minute od polnoči, npr. 14:00 = 840.
  final int startMinute;
  final int endMinute;

  AvailabilityWindow({
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
  }) {
    if (weekday < 1 || weekday > 7) {
      throw ArgumentError.value(weekday, 'weekday', 'mora biti 1–7');
    }
    if (startMinute < 0 || endMinute > 24 * 60 || startMinute >= endMinute) {
      throw ArgumentError('Neveljavno časovno okno $startMinute–$endMinute.');
    }
  }

  int get minutes => endMinute - startMinute;

  Map<String, Object?> toMap() => {
    'weekday': weekday,
    'start': startMinute,
    'end': endMinute,
  };

  factory AvailabilityWindow.fromMap(Map<String, Object?> map) =>
      AvailabilityWindow(
        weekday: requireField<int>(map, 'weekday'),
        startMinute: requireField<int>(map, 'start'),
        endMinute: requireField<int>(map, 'end'),
      );
}

/// Nastavitve uporabnika (tabela USER_SETTINGS v ER diagramu).
class UserSettings {
  final String userId;
  final List<AvailabilityWindow> availability;
  final int focusMinutes;
  final int breakMinutes;
  final bool remindersEnabled;
  final String? calendarId;
  final DateTime updatedAt;

  UserSettings({
    required this.userId,
    this.availability = const [],
    this.focusMinutes = 25,
    this.breakMinutes = 5,
    this.remindersEnabled = true,
    this.calendarId,
    required this.updatedAt,
  }) {
    // Iste meje kot pri nastavitvi »Moj ritem« v Pomodoro zaslonu.
    if (focusMinutes < 1 || focusMinutes > 180) {
      throw ArgumentError.value(
        focusMinutes,
        'focusMinutes',
        'mora biti 1–180',
      );
    }
    if (breakMinutes < 1 || breakMinutes > 60) {
      throw ArgumentError.value(breakMinutes, 'breakMinutes', 'mora biti 1–60');
    }
  }

  /// Skupni razpoložljivi čas v tednu.
  int get weeklyAvailableMinutes =>
      availability.fold(0, (sum, window) => sum + window.minutes);

  UserSettings copyWith({
    List<AvailabilityWindow>? availability,
    int? focusMinutes,
    int? breakMinutes,
    bool? remindersEnabled,
    String? calendarId,
    DateTime? updatedAt,
  }) => UserSettings(
    userId: userId,
    availability: availability ?? this.availability,
    focusMinutes: focusMinutes ?? this.focusMinutes,
    breakMinutes: breakMinutes ?? this.breakMinutes,
    remindersEnabled: remindersEnabled ?? this.remindersEnabled,
    calendarId: calendarId ?? this.calendarId,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toMap() => {
    'user_id': userId,
    // V ER diagramu je availability tipa JSON, zato ga shranimo kot besedilo.
    'availability': jsonEncode([for (final w in availability) w.toMap()]),
    'focus_minutes': focusMinutes,
    'break_minutes': breakMinutes,
    'reminders_enabled': encodeBool(remindersEnabled),
    'calendar_id': calendarId,
    'updated_at': encodeDate(updatedAt),
  };

  factory UserSettings.fromMap(Map<String, Object?> map) {
    final List<Object?> windows;
    try {
      windows = jsonDecode(requireField<String>(map, 'availability')) as List;
    } on TypeError {
      throw const FormatException('Polje "availability" ni seznam.');
    }
    return UserSettings(
      userId: requireField<String>(map, 'user_id'),
      availability: [
        for (final w in windows)
          AvailabilityWindow.fromMap(Map<String, Object?>.from(w as Map)),
      ],
      focusMinutes: requireField<int>(map, 'focus_minutes'),
      breakMinutes: requireField<int>(map, 'break_minutes'),
      remindersEnabled: decodeBool(
        map['reminders_enabled'],
        'reminders_enabled',
      ),
      calendarId: map['calendar_id'] as String?,
      updatedAt: decodeDate(map['updated_at'], 'updated_at'),
    );
  }
}
