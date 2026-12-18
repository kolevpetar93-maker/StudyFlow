import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/material_files.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/subject.dart';
import '../providers/data_providers.dart';
import '../services/database/material_repository.dart';

final materialRepositoryProvider = Provider(
  (ref) => MaterialRepository(
    ref.watch(databaseProvider),
    ref.watch(currentUserIdProvider),
  ),
);

final materialsProvider = FutureProvider.autoDispose((ref) {
  ref.watch(subjectsProvider);
  return ref.watch(materialRepositoryProvider).list();
});

void openMaterials(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const MaterialsScreen()));

class MaterialsScreen extends ConsumerWidget {
  final String? subjectId;
  final ValueChanged<String>? onQuiz;
  const MaterialsScreen({super.key, this.subjectId, this.onQuiz});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subjects = ref.watch(subjectsProvider);
    final notes = ref.watch(materialsProvider);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(subjectId == null ? 'Učna gradiva' : 'Predmet'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Builder(
              builder: (context) {
                if (subjects.hasError || notes.hasError) {
                  return Center(
                    child: TextButton.icon(
                      onPressed: () {
                        ref.invalidate(subjectsProvider);
                        ref.invalidate(materialsProvider);
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Nalaganje ni uspelo. Poskusi znova.'),
                    ),
                  );
                }
                if (subjects.isLoading || notes.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                final all = notes.requireValue;
                final items = subjects.requireValue
                    .where((s) => subjectId == null || s.id == subjectId)
                    .toList();
                if (subjectId != null && items.isEmpty) {
                  return const Center(child: Text('Predmet ni več na voljo.'));
                }
                final selected = subjectId == null ? null : items.single;
                return ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    Card(
                      color: colors.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.auto_stories_outlined,
                              color: colors.onPrimaryContainer,
                              size: 32,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              selected?.name ?? 'Moja knjižnica',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: colors.onPrimaryContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              selected != null
                                  ? (selected.description ??
                                        'Učna gradiva so shranjena na tej napravi.')
                                  : items.isEmpty
                                  ? 'Najprej dodaj predmet na zavihku Predmeti.'
                                  : 'Izberi predmet in dodaj gradivo. Gradiva ostanejo na tej napravi.',
                              style: TextStyle(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                            if (selected != null && onQuiz != null) ...[
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: () => onQuiz!(selected.name),
                                icon: const Icon(Icons.quiz_outlined),
                                label: const Text('Preizkusi znanje'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final subject in items)
                      _SubjectNotes(
                        key: ValueKey(subject.id),
                        subject: subject,
                        singleSubject: selected != null,
                        notes: all
                            .where((n) => n.subjectId == subject.id)
                            .toList(),
                      ),
                    const SizedBox(height: 16),
                    const ListTile(
                      leading: Icon(Icons.auto_awesome_outlined),
                      title: Text('Analiza z umetno inteligenco'),
                      subtitle: Text(
                        'Še ni na voljo. Vsebina se ne pošilja v analizo.',
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SubjectNotes extends ConsumerWidget {
  final Subject subject;
  final List<StudyNote> notes;
  final bool singleSubject;
  const _SubjectNotes({
    super.key,
    required this.singleSubject,
    required this.subject,
    required this.notes,
  });

  Future<void> _attach(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(materialRepositoryProvider);
    try {
      final file = await MaterialFiles.pick();
      if (file == null) return;
      try {
        if (!context.mounted || ref.read(materialRepositoryProvider) != repo) {
          await MaterialFiles.remove(file.key);
          return;
        }
        final size = file.size < 1048576
            ? '${(file.size / 1024).ceil()} KB'
            : '${(file.size / 1048576).toStringAsFixed(1)} MB';
        final ext = file.key.split('.').last.toUpperCase();
        await repo.add(
          subject.id,
          file.name,
          '$ext · $size',
          fileKey: file.key,
        );
      } catch (_) {
        await MaterialFiles.remove(file.key);
        rethrow;
      }
      if (context.mounted) ref.invalidate(materialsProvider);
    } catch (e) {
      if (!context.mounted) return;
      final message = switch (e) {
        PlatformException(code: 'size') =>
          'Izberi datoteko, ki ni prazna in ne presega 50 MB.',
        PlatformException(code: 'format') => 'Ta vrsta datoteke ni podprta.',
        _ => 'Datoteke ni bilo mogoče shraniti. Preveri prostor na napravi.',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _open(BuildContext context, String key) async {
    try {
      await MaterialFiles.open(key);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Preveri, ali je datoteka na voljo in imaš nameščen ustrezen pregledovalnik.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    StudyNote note,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Odstrani gradivo?'),
        content: SingleChildScrollView(
          child: Text(
            note.fileKey == null
                ? note.title
                : '${note.title}\n\nOdstranjena bo le kopija v aplikaciji. Izvirnik ostane na napravi.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Prekliči'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Odstrani'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(materialRepositoryProvider).remove(note.id);
      if (context.mounted) ref.invalidate(materialsProvider);
      if (note.fileKey != null) {
        try {
          await MaterialFiles.remove(note.fileKey!);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Zapis je odstranjen, lokalne kopije pa ni bilo mogoče izbrisati.',
                ),
              ),
            );
          }
        }
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gradiva ni bilo mogoče odstraniti.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.folder_outlined, color: Color(subject.color)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  singleSubject ? 'Učna gradiva' : subject.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text('${notes.length}'),
            ],
          ),
          if (notes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Še ni gradiv.'),
            ),
          for (final note in notes)
            ExpansionTile(
              key: ValueKey(note.id),
              tilePadding: EdgeInsets.zero,
              leading: Icon(
                note.fileKey == null ? Icons.notes_rounded : Icons.attach_file,
              ),
              title: Text(note.title),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: SelectableText(note.body),
                ),
                if (note.fileKey != null)
                  TextButton.icon(
                    onPressed: () => _open(context, note.fileKey!),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Odpri datoteko'),
                  ),
                TextButton.icon(
                  onPressed: () => _remove(context, ref, note),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Odstrani gradivo'),
                ),
              ],
            ),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
            FilledButton.tonalIcon(
              onPressed: () => _attach(context, ref),
              icon: const Icon(Icons.attach_file),
              label: const Text('Priloži datoteko'),
            ),
            const SizedBox(height: 6),
            const Text(
              'PDF, Word, PowerPoint, Excel, slike in besedilo · do 50 MB',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => _AddNote(subject),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Dodaj zapisek'),
          ),
        ],
      ),
    ),
  );
}

class _AddNote extends ConsumerStatefulWidget {
  final Subject subject;
  const _AddNote(this.subject);
  @override
  ConsumerState<_AddNote> createState() => _AddNoteState();
}

class _AddNoteState extends ConsumerState<_AddNote> {
  final form = GlobalKey<FormState>();
  String title = '', body = '';
  bool saving = false;
  String? error;
  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref
          .read(materialRepositoryProvider)
          .add(widget.subject.id, title, body);
      if (!mounted) return;
      ref.invalidate(materialsProvider);
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Shranjevanje ni uspelo. Preveri predmet in poskusi znova.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.subject.name),
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            autofocus: true,
            enabled: !saving,
            decoration: const InputDecoration(labelText: 'Naslov'),
            maxLength: 120,
            onChanged: (v) => title = v,
            validator: (v) => v!.trim().isEmpty ? 'Vnesi naslov.' : null,
          ),
          TextFormField(
            enabled: !saving,
            decoration: const InputDecoration(
              labelText: 'Zapiski ali povezava',
            ),
            minLines: 3,
            maxLines: 7,
            onChanged: (v) => body = v,
            validator: (v) => v!.trim().isEmpty ? 'Vnesi vsebino.' : null,
          ),
          if (error != null) Text(error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const Text('Prekliči'),
      ),
      FilledButton(
        onPressed: saving ? null : save,
        child: const Text('Shrani'),
      ),
    ],
  );
}
