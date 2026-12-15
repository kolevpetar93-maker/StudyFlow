import 'dart:async';

import 'package:studyflow/services/auth_service.dart';

/// Prijava v pomnilniku za widget teste. Posnema napake Firebase
/// Authentication prek istih kod in sporočil (authErrorMessage).
class FakeAuthService implements AuthService {
  final Map<String, String> passwords = {};
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  /// Če je nastavljena, vsak klic vrne to kodo napake (npr. brez omrežja).
  String? failWith;

  /// Zadnji e-naslov, na katerega je bila poslana ponastavitev gesla.
  String? resetSentTo;

  FakeAuthService({AuthUser? signedIn}) : _user = signedIn;

  void _check() {
    final code = failWith;
    if (code != null) throw AuthException(authErrorMessage(code), code: code);
  }

  void _set(AuthUser? user) {
    _user = user;
    _controller.add(user);
  }

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    _check();
    final key = email.trim().toLowerCase();
    if (passwords[key] != password) {
      throw AuthException(
        authErrorMessage('invalid-credential'),
        code: 'invalid-credential',
      );
    }
    final user = AuthUser(uid: 'uid-$key', email: key);
    _set(user);
    return user;
  }

  @override
  Future<AuthUser> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    _check();
    final key = email.trim().toLowerCase();
    if (passwords.containsKey(key)) {
      throw AuthException(
        authErrorMessage('email-already-in-use'),
        code: 'email-already-in-use',
      );
    }
    passwords[key] = password;
    final name = displayName?.trim();
    final user = AuthUser(
      uid: 'uid-$key',
      email: key,
      displayName: name == null || name.isEmpty ? null : name,
    );
    _set(user);
    return user;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    _check();
    resetSentTo = email.trim();
  }

  @override
  Future<void> updateDisplayName(String name) async {
    _check();
    final user = _user!;
    _set(AuthUser(uid: user.uid, email: user.email, displayName: name));
  }

  @override
  Future<void> signOut() async {
    _check();
    _set(null);
  }
}
