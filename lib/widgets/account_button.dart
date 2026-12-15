import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/data_providers.dart';
import '../screens/auth_screen.dart';
import '../services/auth_service.dart';
import 'study_style.dart';

/// Odpre prijavo, če uporabnik ni prijavljen, sicer podatke o računu.
Future<void> openAccount(BuildContext context, AuthUser? user) {
  if (user == null) {
    return Navigator.of(context)
        .push(MaterialPageRoute<bool>(builder: (_) => const AuthScreen()));
  }
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _AccountSheet(user: user),
  );
}

/// Okrogla ikona računa v zgornji vrstici.
class AccountButton extends ConsumerWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    return Tooltip(
      message: user == null
          ? 'Gostujoči način · tapni za prijavo'
          : 'Račun: ${user.label}',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => openAccount(context, user),
        child: _Avatar(user: user, radius: 19),
      ),
    );
  }
}

/// Podatki o računu na dnu stranske vrstice (širok zaslon).
class AccountSummary extends ConsumerWidget {
  final Color muted;
  const AccountSummary({super.key, required this.muted});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => openAccount(context, user),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            _Avatar(user: user, radius: 21),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user == null ? 'Gostujoči način' : user.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    user == null ? 'Tapni za prijavo' : (user.email ?? ''),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final AuthUser? user;
  final double radius;
  const _Avatar({required this.user, required this.radius});

  @override
  Widget build(BuildContext context) {
    final label = user?.label ?? '';
    return CircleAvatar(
      radius: radius,
      backgroundColor: user == null
          ? const Color(0xFFE9DED1)
          : StudyColors.sage,
      child: user == null || label.isEmpty
          ? const Icon(Icons.person_outline_rounded, color: StudyColors.cocoa)
          : Text(
              label.characters.first.toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
    );
  }
}

class _AccountSheet extends ConsumerStatefulWidget {
  final AuthUser user;
  const _AccountSheet({required this.user});

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  bool _busy = false;

  Future<void> _signOut() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(authServiceProvider).signOut();
      if (mounted) Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Odjavljena.')));
    } on AuthException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _Avatar(user: user, radius: 24),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.label,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (user.email != null) Text(user.email!),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Podatki so zaenkrat shranjeni na tej napravi.',
              style: TextStyle(height: 1.4),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _busy ? null : _signOut,
              icon: const Icon(Icons.logout),
              label: const Text('Odjava'),
            ),
          ],
        ),
      ),
    );
  }
}
