import 'package:studyflow/services/database/user_repository.dart';

/// Uporabniki v pomnilniku za widget teste. Pravila prenosa podatkov so
/// z bazo preverjena v user_repository_test.dart.
class FakeUserRepository implements UserRepository {
  final Set<String> users = {};
  final Set<String> decided = {};

  /// Kaj vrne choiceOnLogin (npr. offerTransfer za test dialoga).
  GuestDataChoice choice;
  final List<String> transferredTo = [];

  FakeUserRepository({this.choice = GuestDataChoice.none});

  @override
  Future<void> ensureUser({
    required String id,
    String? email,
    String? displayName,
  }) async => users.add(id);

  @override
  Future<bool> hasData(String userId) async => false;

  @override
  Future<GuestDataChoice> choiceOnLogin(String userId) async =>
      decided.contains(userId) ? GuestDataChoice.none : choice;

  @override
  Future<void> markDecided(String userId) async => decided.add(userId);

  @override
  Future<int> transferGuestData(String userId) async {
    transferredTo.add(userId);
    decided.add(userId);
    return 1;
  }
}
