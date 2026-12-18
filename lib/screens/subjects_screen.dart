import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'materials_screen.dart';
import 'material_quiz_preview.dart';
import '../models/models.dart';
import '../providers/data_providers.dart';
import '../services/database/data_exception.dart';
import '../widgets/study_style.dart';

/// Barve, med katerimi uporabnik izbira za predmet (ARGB in ime za
/// bralnik zaslona).
const subjectColors = <(int, String)>[
  (0xFF8C9B81, 'Žajbelj'),
  (0xFF755F4B, 'Kakav'),
  (0xFFC98B6B, 'Terakota'),
  (0xFF6F8FAF, 'Modra'),
  (0xFFB57BA6, 'Slivova'),
  (0xFFD4A84B, 'Medena'),
  (0xFF5E9C94, 'Turkizna'),
  (0xFF9A7FC4, 'Sivka'),
];

/// Ponovno naloži vse podatke, ki so odvisni od predmetov.
void _refreshSubjects(WidgetRef ref) =>
    _refreshContainer(ProviderScope.containerOf(ref.context, listen: false));

void _refreshContainer(ProviderContainer container) {
  container
    ..invalidate(subjectsProvider)
    ..invalidate(archivedSubjectsProvider)
    ..invalidate(subjectTaskCountsProvider)
    // Arhiviran ali izbrisan predmet skrije tudi svoje naloge na nadzorni
    // plošči.
    ..invalidate(openTasksProvider);
}

void _showMessage(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action));
}

/// Zaslon s seznamom predmetov (naloga #17).
class SubjectsScreen extends ConsumerWidget {
  const SubjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subjects = ref.watch(subjectsProvider);
    final archived = ref.watch(archivedSubjectsProvider).value ?? const [];
    final counts = ref.watch(subjectTaskCountsProvider).value ?? const {};
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFBDB2A7)
        : StudyColors.muted;

    return ListView(
      padding: const EdgeInsets.fromLTRB(17, 18, 17, 40),
      children: [
        const SectionLabel('Tvoji predmeti'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'Predmeti',
                style: TextStyle(
                  fontSize: 31,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: () => showSubjectForm(context),
              icon: const Icon(Icons.add),
              label: const Text('Dodaj'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Vsak predmet ima svojo barvo, pod njim pa so naloge, izpiti in '
          'kolokviji.',
          style: TextStyle(fontSize: 14, color: muted, height: 1.4),
        ),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          onPressed: () => openMaterials(context),
          icon: const Icon(Icons.auto_stories_outlined),
          label: const Text('Učna gradiva'),
        ),
        const SizedBox(height: 12),
        ...switch (subjects) {
          AsyncValue(:final value?) when value.isEmpty => [
            _EmptyState(muted: muted),
          ],
          AsyncValue(:final value?) => [
            for (final subject in value)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SubjectTile(
                  subject: subject,
                  taskCount: counts[subject.id] ?? 0,
                ),
              ),
          ],
          AsyncValue(:final error?) => [
            _ErrorState(
              message: error is DataException
                  ? error.message
                  : 'Predmetov ni bilo mogoče naložiti.',
              onRetry: () => _refreshSubjects(ref),
            ),
          ],
          _ => [
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        },
        if (archived.isNotEmpty) ...[
          const SizedBox(height: 14),
          Theme(
            // Brez črt, ki jih ExpansionTile privzeto nariše.
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(
                'Arhivirani (${archived.length})',
                style: TextStyle(color: muted, fontWeight: FontWeight.w700),
              ),
              children: [
                for (final subject in archived)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _SubjectTile(
                      subject: subject,
                      taskCount: counts[subject.id] ?? 0,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

enum _SubjectAction { edit, archive, restore, delete }

class _SubjectTile extends ConsumerWidget {
  final Subject subject;
  final int taskCount;
  const _SubjectTile({required this.subject, required this.taskCount});

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    _SubjectAction action,
  ) async {
    final repo = ref.read(subjectRepositoryProvider);
    try {
      switch (action) {
        case _SubjectAction.edit:
          await showSubjectForm(context, subject: subject);
        case _SubjectAction.archive:
          // Ploščica po arhiviranju izgine s seznama, zato si za gumb
          // »Razveljavi« zapomnimo ProviderContainer namesto ref.
          final container = ProviderScope.containerOf(context, listen: false);
          await repo.setArchived(subject.id, true);
          _refreshContainer(container);
          if (!context.mounted) return;
          _showMessage(
            context,
            'Predmet »${subject.name}« je arhiviran.',
            action: SnackBarAction(
              label: 'Razveljavi',
              onPressed: () async {
                await repo.setArchived(subject.id, false);
                _refreshContainer(container);
              },
            ),
          );
        case _SubjectAction.restore:
          await repo.setArchived(subject.id, false);
          _refreshSubjects(ref);
        case _SubjectAction.delete:
          final confirmed = await _confirmDelete(context);
          if (!confirmed) return;
          await repo.delete(subject.id);
          _refreshSubjects(ref);
          if (!context.mounted) return;
          _showMessage(context, 'Predmet »${subject.name}« je izbrisan.');
      }
    } on DataException catch (e) {
      if (!context.mounted) return;
      _showMessage(context, e.message);
    }
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Izbrišem »${subject.name}«?'),
        content: Text(
          taskCount == 0
              ? 'Predmet bo trajno odstranjen.'
              : 'Izbrisane bodo tudi naloge predmeta ($taskCount) in njihove '
                    'učne seje. Če želiš ohraniti zgodovino učenja, predmet '
                    'raje arhiviraj.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Prekliči'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Izbriši'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFBDB2A7)
        : StudyColors.muted;
    return SoftCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        onTap: subject.archived
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (ctx) => MaterialsScreen(
                    subjectId: subject.id,
                    onQuiz: (name) => Navigator.push(
                      ctx,
                      MaterialPageRoute<void>(
                        builder: (_) => MaterialQuizPreview(subjectName: name),
                      ),
                    ),
                  ),
                ),
              ),
        leading: CircleAvatar(
          radius: 18,
          backgroundColor: Color(subject.color),
          child: Text(
            subject.name.characters.first.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        title: Text(
          subject.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          [
            _taskLabel(taskCount),
            if (subject.description != null) subject.description!,
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: muted, fontSize: 12.5),
        ),
        trailing: PopupMenuButton<_SubjectAction>(
          tooltip: 'Možnosti za ${subject.name}',
          onSelected: (action) => _onAction(context, ref, action),
          itemBuilder: (_) => [
            if (!subject.archived) ...[
              const PopupMenuItem(
                value: _SubjectAction.edit,
                child: Text('Uredi'),
              ),
              const PopupMenuItem(
                value: _SubjectAction.archive,
                child: Text('Arhiviraj'),
              ),
            ] else
              const PopupMenuItem(
                value: _SubjectAction.restore,
                child: Text('Obnovi'),
              ),
            const PopupMenuItem(
              value: _SubjectAction.delete,
              child: Text('Izbriši'),
            ),
          ],
        ),
      ),
    );
  }
}

String _taskLabel(int n) => switch (n % 100) {
  1 => '$n naloga',
  2 => '$n nalogi',
  3 || 4 => '$n naloge',
  _ => '$n nalog',
};

class _EmptyState extends StatelessWidget {
  final Color muted;
  const _EmptyState({required this.muted});

  @override
  Widget build(BuildContext context) => SoftCard(
    padding: const EdgeInsets.all(28),
    child: Column(
      children: [
        Icon(
          Icons.menu_book_outlined,
          size: 40,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        const Text(
          'Še ni predmetov',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Dodaj prvi predmet, nato mu boš lahko dodajala naloge in izpite.',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted, height: 1.4),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => showSubjectForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Dodaj predmet'),
        ),
      ],
    ),
  );
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => SoftCard(
    child: Column(
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: onRetry, child: const Text('Poskusi znova')),
      ],
    ),
  );
}

/// Odpre obrazec za nov predmet ali za urejanje obstoječega [subject].
/// Vrne true, če je bil predmet shranjen.
Future<bool> showSubjectForm(BuildContext context, {Subject? subject}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => SubjectFormDialog(subject: subject),
  );
  return saved ?? false;
}

/// Obrazec za ime, opis in barvo predmeta. Sam shrani predmet v bazo,
/// da lahko napako (npr. podvojeno ime) prikaže ob ustreznem polju.
class SubjectFormDialog extends ConsumerStatefulWidget {
  final Subject? subject;
  const SubjectFormDialog({super.key, this.subject});

  @override
  ConsumerState<SubjectFormDialog> createState() => _SubjectFormDialogState();
}

class _SubjectFormDialogState extends ConsumerState<SubjectFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.subject?.name);
  late final _description = TextEditingController(
    text: widget.subject?.description,
  );
  late int _color = widget.subject?.color ?? subjectColors.first.$1;
  String? _nameError;
  String? _error;
  bool _saving = false;

  bool get _isEdit => widget.subject != null;

  @override
  void dispose() {
    // Kontrolerja sprostimo šele, ko je dialog odstranjen (glej popravek
    // dialoga »Moj ritem« v Pomodoro zaslonu).
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _nameError = null;
      _error = null;
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    final repo = ref.read(subjectRepositoryProvider);
    try {
      if (_isEdit) {
        await repo.update(
          widget.subject!.copyWith(
            name: _name.text,
            description: _description.text,
            color: _color,
          ),
        );
      } else {
        await repo.create(
          userId: ref.read(currentUserIdProvider),
          name: _name.text,
          description: _description.text,
          color: _color,
        );
      }
      _refreshSubjects(ref);
      if (mounted) Navigator.pop(context, true);
    } on DuplicateNameException catch (e) {
      setState(() => _nameError = e.message);
    } on ValidationException catch (e) {
      setState(() => _nameError = e.message);
    } on DataException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_isEdit ? 'Uredi predmet' : 'Nov predmet'),
    content: SizedBox(
      width: 400,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _name,
                autofocus: !_isEdit,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Ime predmeta',
                  errorText: _nameError,
                  errorMaxLines: 3,
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Vnesi ime predmeta.'
                    : null,
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _description,
                maxLines: 2,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Opis (neobvezno)',
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Barva',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (value, label) in subjectColors)
                    Semantics(
                      label: 'Barva $label',
                      selected: value == _color,
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => setState(() => _color = value),
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: Color(value),
                          child: value == _color
                              ? const Icon(
                                  Icons.check,
                                  color: Colors.white,
                                  size: 18,
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context, false),
        child: const Text('Prekliči'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Shrani'),
      ),
    ],
  );
}
