// Skupne pomožne funkcije za pretvorbo modelov v Map in nazaj.
//
// Isti Map uporabimo za SQLite (#15) in za Cloud Firestore (#21), zato
// uporabljamo samo tipe, ki jih podpirata oba: String, int in null.
// - Datumi so shranjeni kot milisekunde od 1. 1. 1970 (UTC).
// - Logične vrednosti so shranjene kot 0/1, ker SQLite nima tipa BOOL.

int encodeDate(DateTime value) => value.toUtc().millisecondsSinceEpoch;

int? encodeNullableDate(DateTime? value) =>
    value == null ? null : encodeDate(value);

DateTime decodeDate(Object? value, String field) {
  if (value is int) {
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }
  throw FormatException('Polje "$field" mora biti datum (int), dobil: $value');
}

DateTime? decodeNullableDate(Object? value, String field) =>
    value == null ? null : decodeDate(value, field);

int encodeBool(bool value) => value ? 1 : 0;

bool decodeBool(Object? value, String field) {
  if (value == 0 || value == false) return false;
  if (value == 1 || value == true) return true;
  throw FormatException('Polje "$field" mora biti 0 ali 1, dobil: $value');
}

T requireField<T>(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value is T) return value;
  throw FormatException('Manjka ali napačen tip polja "$field": $value');
}

/// Poišče vrednost enuma po vrednosti, shranjeni v bazi.
T decodeEnum<T>(
  List<T> values,
  String Function(T) dbValue,
  Object? value,
  String field,
) {
  for (final item in values) {
    if (dbValue(item) == value) return item;
  }
  throw FormatException('Neznana vrednost "$value" za polje "$field"');
}
