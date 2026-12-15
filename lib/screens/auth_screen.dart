import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/data_providers.dart';
import '../services/auth_service.dart';
import '../widgets/study_style.dart';

/// Preprosto preverjanje oblike e-naslova (podrobno ga preveri Firebase).
final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Vnesi e-naslov.';
  if (!_emailPattern.hasMatch(email)) return 'E-naslov ni veljaven.';
  return null;
}

String? validatePassword(String? value) {
  final password = value ?? '';
  if (password.isEmpty) return 'Vnesi geslo.';
  if (password.length < 6) return 'Geslo mora imeti vsaj 6 znakov.';
  return null;
}

/// Zaslon za prijavo in registracijo (naloga #20). Ob uspehu se zapre.
class AuthScreen extends ConsumerStatefulWidget {
  /// Ali se zaslon odpre v načinu registracije.
  final bool register;
  const AuthScreen({super.key, this.register = false});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late bool _register = widget.register;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _toggleMode() => setState(() {
    _register = !_register;
    _error = null;
    _formKey.currentState?.reset();
  });

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final auth = ref.read(authServiceProvider);
    try {
      final user = _register
          ? await auth.register(
              email: _email.text,
              password: _password.text,
              displayName: _name.text,
            )
          : await auth.signIn(email: _email.text, password: _password.text);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _register
                ? 'Račun je ustvarjen. Pozdravljena, ${user.label}!'
                : 'Prijavljena kot ${user.label}.',
          ),
        ),
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final emailError = validateEmail(_email.text);
    if (emailError != null) {
      setState(() => _error = 'Za ponastavitev gesla najprej vnesi e-naslov.');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await ref.read(authServiceProvider).sendPasswordReset(_email.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Če račun obstaja, smo na ${_email.text.trim()} poslali povezavo '
            'za novo geslo.',
          ),
        ),
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(firebaseReadyProvider);
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFBDB2A7)
        : StudyColors.muted;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(_register ? 'Registracija' : 'Prijava')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SoftCard(
                padding: const EdgeInsets.all(22),
                child: Form(
                  key: _formKey,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _register ? 'Ustvari račun' : 'Dobrodošla nazaj',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'S prijavo bodo tvoji predmeti in seje lahko '
                          'shranjeni tudi v oblaku. Brez prijave aplikacija '
                          'deluje v gostujočem načinu.',
                          style: TextStyle(color: muted, height: 1.4),
                        ),
                        if (!available) ...[
                          const SizedBox(height: 14),
                          _Banner(
                            text:
                                'Povezava s Firebase ob zagonu ni uspela, '
                                'zato prijava trenutno ni na voljo.',
                            color: scheme.errorContainer,
                            textColor: scheme.onErrorContainer,
                          ),
                        ],
                        const SizedBox(height: 20),
                        if (_register) ...[
                          TextFormField(
                            controller: _name,
                            enabled: !_busy,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            decoration: const InputDecoration(
                              labelText: 'Ime (neobvezno)',
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: _email,
                          enabled: !_busy,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'E-naslov',
                          ),
                          validator: validateEmail,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          enabled: !_busy,
                          obscureText: !_showPassword,
                          textInputAction: _register
                              ? TextInputAction.next
                              : TextInputAction.done,
                          autofillHints: [
                            _register
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          onFieldSubmitted: _register ? null : (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Geslo',
                            suffixIcon: IconButton(
                              tooltip: _showPassword
                                  ? 'Skrij geslo'
                                  : 'Pokaži geslo',
                              icon: Icon(
                                _showPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              onPressed: () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                            ),
                          ),
                          validator: validatePassword,
                        ),
                        if (_register) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _confirm,
                            enabled: !_busy,
                            obscureText: !_showPassword,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: const InputDecoration(
                              labelText: 'Ponovi geslo',
                            ),
                            validator: (value) => value != _password.text
                                ? 'Gesli se ne ujemata.'
                                : null,
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          _Banner(
                            text: _error!,
                            color: scheme.errorContainer,
                            textColor: scheme.onErrorContainer,
                          ),
                        ],
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _busy || !available ? null : _submit,
                          child: _busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(_register ? 'Ustvari račun' : 'Prijava'),
                        ),
                        if (!_register)
                          TextButton(
                            onPressed: _busy || !available
                                ? null
                                : _resetPassword,
                            child: const Text('Pozabljeno geslo?'),
                          ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: _busy ? null : _toggleMode,
                          child: Text(
                            _register
                                ? 'Že imaš račun? Prijava'
                                : 'Nimaš računa? Registracija',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final String text;
  final Color color;
  final Color textColor;
  const _Banner({
    required this.text,
    required this.color,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text, style: TextStyle(color: textColor, height: 1.35)),
  );
}
