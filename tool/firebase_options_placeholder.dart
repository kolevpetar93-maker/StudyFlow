// Nadomestna datoteka za CI, kadar skrivnost FIREBASE_OPTIONS_DART ni
// nastavljena (npr. pri PR iz forka). Omogoči prevajanje, analizo in
// teste, ki Firebase ne uporabljajo. Aplikacija s temi vrednostmi ne
// more doseči Firebase.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform =>
      throw UnsupportedError('Firebase ni nastavljen (nadomestna datoteka).');
}
