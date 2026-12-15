import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user_settings.dart';
import '../providers/data_providers.dart';
import '../providers/settings_provider.dart';
import '../services/database/data_exception.dart';
import 'study_style.dart';

class LearningPreferences extends ConsumerWidget {
  const LearningPreferences({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(settingsProvider);
    final id = ref.watch(currentUserIdProvider);
    final value = state.value;
    if (state.hasError) {
      return TextButton(
        onPressed: () => ref.invalidate(settingsProvider),
        child: const Text('Nastavitev ni mogoče naložiti. Poskusi znova.'),
      );
    }
    if (value == null || value.userId != id) {
      return const LinearProgressIndicator();
    }
    return _Editor(key: ValueKey((id, value.updatedAt)), settings: value);
  }
}

class _Editor extends ConsumerStatefulWidget {
  final UserSettings settings;
  const _Editor({super.key, required this.settings});
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final form = GlobalKey<FormState>();
  late bool reminders = widget.settings.remindersEnabled;
  late int focus = widget.settings.focusMinutes;
  late int rest = widget.settings.breakMinutes;
  bool busy = false;
  String? error;

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    form.currentState!.save();
    final initial = widget.settings;
    if (initial.userId != ref.read(currentUserIdProvider)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(settingsStoreProvider)
          .save(
            initial.copyWith(
              focusMinutes: focus,
              breakMinutes: rest,
              remindersEnabled: reminders,
              updatedAt: DateTime.now(),
            ),
          );
      if (!mounted) return;
      ref.invalidate(settingsProvider);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Nastavitve so shranjene.')));
    } on DataException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget minutes(
    String label,
    int initial,
    int max,
    ValueChanged<int> update,
  ) => TextFormField(
    initialValue: '$initial',
    enabled: !busy,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label, suffixText: 'min'),
    validator: (value) {
      final n = int.tryParse(value?.trim() ?? '');
      return n == null || n < 1 || n > max ? 'Vnesi 1–$max min.' : null;
    },
    onSaved: (value) => update(int.parse(value!.trim())),
  );

  @override
  Widget build(BuildContext context) => SoftCard(
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Privzeti ritem',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text('Spremembe veljajo od naslednjega intervala.'),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: minutes('Fokus', focus, 180, (v) => focus = v)),
              const SizedBox(width: 10),
              Expanded(child: minutes('Odmor', rest, 60, (v) => rest = v)),
            ],
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Opomniki'),
            subtitle: const Text(
              'Obvestilo v aplikaciji ob koncu fokusa ali odmora.',
            ),
            value: reminders,
            onChanged: busy ? null : (v) => setState(() => reminders = v),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            onPressed: busy ? null : save,
            child: const Text('Shrani nastavitve'),
          ),
        ],
      ),
    ),
  );
}
