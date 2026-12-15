import 'package:sqflite/sqflite.dart';

/// Napaka podatkovnega sloja z razumljivim sporočilom za uporabnika.
///
/// Zasloni lovijo samo [DataException] in prikažejo [message]; podrobnosti
/// iz SQLite ostanejo v [cause] za razhroščevanje.
class DataException implements Exception {
  final String message;
  final Object? cause;
  const DataException(this.message, [this.cause]);

  @override
  String toString() => 'DataException: $message';
}

/// Predmet s tem imenom že obstaja.
class DuplicateNameException extends DataException {
  const DuplicateNameException(String name, [Object? cause])
    : super('Predmet z imenom »$name« že obstaja.', cause);
}

/// Zapis ne obstaja (ali je bil izbrisan).
class NotFoundException extends DataException {
  const NotFoundException(String what) : super('$what ne obstaja več.');
}

/// Seja se prekriva z drugo načrtovano sejo.
class OverlapException extends DataException {
  const OverlapException()
    : super('V tem terminu je že načrtovana druga učna seja.');
}

/// Vnos ni veljaven (npr. prazno ime).
class ValidationException extends DataException {
  const ValidationException(super.message);
}

/// Izvede operacijo nad bazo in napake SQLite pretvori v [DataException].
Future<T> guardDb<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on DataException {
    rethrow;
  } on DatabaseException catch (e) {
    final text = e.toString();
    if (text.contains('FOREIGN KEY')) {
      throw DataException('Povezan zapis ne obstaja.', e);
    }
    if (text.contains('CHECK constraint')) {
      throw DataException('Podatki niso veljavni.', e);
    }
    throw DataException('Shranjevanje podatkov ni uspelo.', e);
  } on ArgumentError catch (e) {
    // Validacija v konstruktorjih modelov (npr. prioriteta 1–3).
    throw ValidationException(e.message?.toString() ?? 'Neveljaven vnos.');
  }
}
