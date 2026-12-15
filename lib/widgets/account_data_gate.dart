import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/data_providers.dart';
import '../services/auth_service.dart';
import '../services/database/app_database.dart';
import '../services/database/data_exception.dart';
import '../services/database/user_repository.dart';

/// Ob prijavi in odjavi zamenja, čigave podatke aplikacija prikazuje
/// (naloga #22):
/// - prijava: pripravi vrstico računa v bazi; ob prvi prijavi na napravi
///   vpraša, ali naj podatke gosta prenese v račun,
/// - odjava: prikaže spet podatke gosta, podatki računa niso vidni.
///
/// Mora biti pod MaterialApp, ker prikaže dialog in obvestila.
class AccountDataGate extends ConsumerStatefulWidget {
  final Widget child;
  const AccountDataGate({super.key, required this.child});

  @override
  ConsumerState<AccountDataGate> createState() => _AccountDataGateState();
}

class _AccountDataGateState extends ConsumerState<AccountDataGate> {
  /// Poveča se ob vsaki spremembi prijave, da zastarela opravila (npr.
  /// hitra odjava med prijavo) ne prepišejo novejšega stanja.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<AuthUser?>>(authStateProvider, (
      previous,
      next,
    ) {
      if (next.isLoading) return;
      final before = previous?.value?.uid;
      final after = next.value?.uid;
      if (previous != null && !previous.isLoading && before == after) {
        return;
      }
      _onUserChanged(next.value);
    }, fireImmediately: true);
  }

  Future<void> _onUserChanged(AuthUser? user) async {
    final generation = ++_generation;
    final active = ref.read(activeUserProvider.notifier);
    if (user == null) {
      active.set(guestUserId);
      return;
    }

    final users = ref.read(userRepositoryProvider);
    try {
      await users.ensureUser(
        id: user.uid,
        email: user.email,
        displayName: user.displayName,
      );
      if (!mounted || generation != _generation) return;

      if (await users.choiceOnLogin(user.uid) ==
          GuestDataChoice.offerTransfer) {
        if (!mounted || generation != _generation) return;
        final transfer = await _askTransfer();
        if (!mounted || generation != _generation) return;
        if (transfer) {
          final moved = await users.transferGuestData(user.uid);
          _show(
            moved == 0
                ? 'Podatki gosta so preneseni v tvoj račun.'
                : 'V tvoj račun smo prenesli predmete ($moved) in učne seje.',
          );
        } else {
          await users.markDecided(user.uid);
        }
      }
      if (!mounted || generation != _generation) return;
      active.set(user.uid);
    } on DataException catch (e) {
      // Brez pripravljenega računa ostanemo pri podatkih gosta, da se nič
      // ne shrani pod napačnega uporabnika.
      if (!mounted || generation != _generation) return;
      active.set(guestUserId);
      _show('Podatkov računa ni bilo mogoče pripraviti: ${e.message}');
    }
  }

  Future<bool> _askTransfer() async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Prenesem podatke gosta?'),
        content: const Text(
          'Na tej napravi imaš predmete ali učne seje iz gostujočega '
          'načina. Lahko jih preneseš v svoj račun ali pa začneš s praznim '
          'računom. Podatki gosta v tem primeru ostanejo v gostujočem '
          'načinu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Začni s praznim računom'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Prenesi v račun'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
