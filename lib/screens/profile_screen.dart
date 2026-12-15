import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/data_providers.dart';
import '../services/auth_service.dart';
import '../services/database/data_exception.dart';
import '../widgets/account_button.dart';
import '../widgets/learning_preferences.dart';
import '../widgets/study_style.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final id = ref.watch(currentUserIdProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Text(
              'Nastavitve',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 20),
            const SectionLabel('Moj profil'),
            const SizedBox(height: 10),
            SoftCard(
              child: user == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Gostujoči način',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Podatki gosta ostanejo na tej napravi. Za urejanje profila se prijavi.',
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: () => openAccount(context, null),
                          child: const Text('Prijavi se'),
                        ),
                      ],
                    )
                  : user.uid != id
                  ? const Text('Pripravljam podatke računa …')
                  : _AccountForm(
                      key: ValueKey((user.uid, user.displayName)),
                      user: user,
                    ),
            ),
            const SizedBox(height: 24),
            const SectionLabel('Učenje'),
            const SizedBox(height: 10),
            const LearningPreferences(),
          ],
        ),
      ),
    );
  }
}

class _AccountForm extends ConsumerStatefulWidget {
  final AuthUser user;
  const _AccountForm({super.key, required this.user});
  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.user.label);
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> submit({bool signOut = false}) async {
    if (busy || (!signOut && !form.currentState!.validate())) return;
    final auth = ref.read(authServiceProvider);
    final repo = ref.read(userRepositoryProvider);
    final user = widget.user;
    if (auth.currentUser?.uid != user.uid) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (signOut) {
        await auth.signOut();
        return;
      }
      final value = name.text.trim();
      await auth.updateDisplayName(value);
      await repo.ensureUser(
        id: user.uid,
        email: user.email,
        displayName: value,
      );
      if (!mounted) return;
      name.text = value;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Prikazno ime je shranjeno.')),
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } on DataException catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Ime je spremenjeno v računu. Lokalno shranjevanje ni uspelo.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(
              child: Text(
                widget.user.label.isEmpty
                    ? '?'
                    : widget.user.label.characters.first.toUpperCase(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.user.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  Text(widget.user.email ?? 'Brez e-naslova'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        TextFormField(
          controller: name,
          enabled: !busy,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Prikazno ime',
            counterText: '',
          ),
          validator: (s) =>
              s == null || s.trim().isEmpty ? 'Vnesi prikazno ime.' : null,
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: busy ? null : () => submit(),
              child: const Text('Shrani ime'),
            ),
            TextButton.icon(
              onPressed: busy ? null : () => submit(signOut: true),
              icon: const Icon(Icons.logout),
              label: const Text('Odjava'),
            ),
          ],
        ),
      ],
    ),
  );
}
