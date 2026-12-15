import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/data_providers.dart';
import '../providers/sync_providers.dart';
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
    final sync = ref.watch(syncControllerProvider);
    final problem =
        sync.phase == SyncPhase.offline || sync.phase == SyncPhase.error;
    return Tooltip(
      message: user == null
          ? 'Gostujoči način · tapni za prijavo'
          : problem
          ? 'Račun: ${user.label} · ${sync.message ?? 'ni sinhronizirano'}'
          : 'Račun: ${user.label}',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => openAccount(context, user),
        child: Badge(
          isLabelVisible: user != null && problem,
          backgroundColor: Theme.of(context).colorScheme.error,
          label: const Icon(Icons.cloud_off, size: 10, color: Colors.white),
          child: _Avatar(user: user, radius: 19),
        ),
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
            const SyncStatusPanel(),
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

/// Stanje sinhronizacije s Firestore in gumb za ročni zagon (#21).
class SyncStatusPanel extends ConsumerWidget {
  const SyncStatusPanel({super.key});

  static String _time(DateTime t) =>
      '${t.day}. ${t.month}. ob ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

  static String _changes(int n) => switch (n % 100) {
    1 => '$n sprememba čaka',
    2 => '$n spremembi čakata',
    3 || 4 => '$n spremembe čakajo',
    _ => '$n sprememb čaka',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    final (icon, title, color) = switch (sync.phase) {
      SyncPhase.syncing => (Icons.sync, 'Sinhroniziram …', scheme.primary),
      SyncPhase.offline => (Icons.cloud_off, 'Brez povezave', scheme.error),
      SyncPhase.error => (
        Icons.error_outline,
        'Napaka sinhronizacije',
        scheme.error,
      ),
      _ when sync.lastSyncedAt == null => (
        Icons.cloud_queue,
        'Še ni sinhronizirano',
        scheme.primary,
      ),
      _ => (
        Icons.cloud_done_outlined,
        sync.pending == 0
            ? 'Podatki so shranjeni v oblaku'
            : 'Nekaj sprememb še čaka',
        scheme.primary,
      ),
    };
    final details = [
      if (sync.message != null) sync.message!,
      if (sync.pending > 0) '${_changes(sync.pending)} na pošiljanje.',
      if (sync.lastSyncedAt != null)
        'Zadnja sinhronizacija: ${_time(sync.lastSyncedAt!)}.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (sync.phase == SyncPhase.syncing)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(details.join(' '), style: const TextStyle(height: 1.4)),
        ],
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: sync.phase == SyncPhase.syncing
              ? null
              : () => ref.read(syncControllerProvider.notifier).syncNow(),
          icon: const Icon(Icons.sync),
          label: const Text('Sinhroniziraj zdaj'),
        ),
      ],
    );
  }
}
