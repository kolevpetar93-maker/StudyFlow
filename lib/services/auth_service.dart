import 'package:firebase_auth/firebase_auth.dart';

/// Prijavljeni uporabnik, kot ga vidi aplikacija (brez podrobnosti
/// Firebase).
class AuthUser {
  final String uid;
  final String? email;
  final String? displayName;
  const AuthUser({required this.uid, this.email, this.displayName});

  /// Ime za prikaz: ime, sicer del e-naslova pred @.
  String get label {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = email ?? '';
    final at = mail.indexOf('@');
    return at > 0 ? mail.substring(0, at) : mail;
  }
}

/// Napaka pri prijavi z razumljivim slovenskim sporočilom za uporabnika.
class AuthException implements Exception {
  final String message;
  final String? code;
  const AuthException(this.message, {this.code});

  @override
  String toString() => 'AuthException($code): $message';
}

/// Prevede kodo napake Firebase Authentication v slovensko sporočilo.
String authErrorMessage(String code) => switch (code) {
  'invalid-email' => 'E-naslov ni veljaven.',
  'user-disabled' => 'Ta račun je onemogočen.',
  'user-not-found' ||
  'wrong-password' ||
  'invalid-credential' ||
  'INVALID_LOGIN_CREDENTIALS' => 'E-naslov ali geslo ni pravilno.',
  'email-already-in-use' => 'Račun s tem e-naslovom že obstaja.',
  'weak-password' => 'Geslo je prešibko. Uporabi vsaj 6 znakov.',
  'operation-not-allowed' =>
    'Prijava z e-naslovom in geslom v projektu Firebase ni vklopljena.',
  'too-many-requests' =>
    'Preveč poskusov. Počakaj nekaj minut in poskusi znova.',
  'network-request-failed' =>
    'Ni povezave z internetom. Preveri povezavo in poskusi znova.',
  _ => 'Prijava ni uspela. Poskusi znova.',
};

/// Prijava, registracija in odjava. Zasloni uporabljajo ta vmesnik, zato
/// jih lahko testiramo brez Firebase (glej FakeAuthService v testih).
abstract class AuthService {
  /// Trenutni uporabnik ob vsaki spremembi (prijava, odjava, zagon).
  Stream<AuthUser?> authStateChanges();

  AuthUser? get currentUser;

  Future<AuthUser> signIn({required String email, required String password});

  Future<AuthUser> register({
    required String email,
    required String password,
    String? displayName,
  });

  Future<void> sendPasswordReset(String email);

  Future<void> updateDisplayName(String name);

  Future<void> signOut();
}

/// Izvedba z Firebase Authentication.
class FirebaseAuthService implements AuthService {
  final FirebaseAuth _auth;
  FirebaseAuthService([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;

  static AuthUser? _toUser(User? user) => user == null
      ? null
      : AuthUser(
          uid: user.uid,
          email: user.email,
          displayName: user.displayName,
        );

  /// Pretvori napake Firebase v AuthException s slovenskim sporočilom.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (e) {
      throw AuthException(authErrorMessage(e.code), code: e.code);
    } on FirebaseException catch (e) {
      throw AuthException(authErrorMessage(e.code), code: e.code);
    }
  }

  @override
  Stream<AuthUser?> authStateChanges() => _auth.userChanges().map(_toUser);

  @override
  AuthUser? get currentUser => _toUser(_auth.currentUser);

  @override
  Future<AuthUser> signIn({required String email, required String password}) =>
      _guard(() async {
        final result = await _auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        return _toUser(result.user)!;
      });

  @override
  Future<AuthUser> register({
    required String email,
    required String password,
    String? displayName,
  }) => _guard(() async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = result.user!;
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) {
      await user.updateDisplayName(name);
      await user.reload();
    }
    return _toUser(_auth.currentUser ?? user)!;
  });

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<void> updateDisplayName(String name) => _guard(() async {
    final user = _auth.currentUser;
    if (user == null) throw const AuthException('Najprej se prijavi.');
    if (name.trim().isEmpty) throw const AuthException('Vnesi prikazno ime.');
    await user.updateDisplayName(name.trim());
  });

  @override
  Future<void> signOut() => _guard(_auth.signOut);
}

/// Uporabi se, ko Firebase ob zagonu ni dosegljiv: aplikacija deluje
/// lokalno, vsak poskus prijave pa vrne razumljivo napako.
class UnavailableAuthService implements AuthService {
  const UnavailableAuthService();

  static const _error = AuthException(
    'Prijava trenutno ni na voljo. Aplikacija deluje brez povezave, '
    'podatki ostanejo shranjeni na napravi.',
    code: 'unavailable',
  );

  @override
  Stream<AuthUser?> authStateChanges() => Stream.value(null);

  @override
  AuthUser? get currentUser => null;

  @override
  Future<AuthUser> signIn({required String email, required String password}) =>
      Future.error(_error);

  @override
  Future<AuthUser> register({
    required String email,
    required String password,
    String? displayName,
  }) => Future.error(_error);

  @override
  Future<void> sendPasswordReset(String email) => Future.error(_error);

  @override
  Future<void> updateDisplayName(String name) => Future.error(_error);

  @override
  Future<void> signOut() async {}
}
