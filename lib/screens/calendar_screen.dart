import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../providers/calendar_provider.dart';
import '../providers/data_providers.dart';
import '../widgets/study_style.dart';
import '../widgets/session_editor.dart';
import '../services/database/data_exception.dart';
import '../widgets/week_grid.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  final ValueChanged<CalendarEntry> openFocus;
  const CalendarScreen({super.key, required this.openFocus});
  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

String durationLabel(int m) => m < 60
    ? '$m min'
    : m % 60 == 0
    ? '${m ~/ 60} h'
    : '${m ~/ 60} h ${m % 60} min';

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime selected = DateUtils.dateOnly(ref.read(clockProvider)());
  void select(DateTime d) => setState(() => selected = DateUtils.dateOnly(d));

  Future<void> finish(CalendarEntry plan) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Zaključim sejo?'),
        content: Text('Prištejem ${plan.minutes} min učenja k statistiki?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Prekliči'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Potrdi'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    try {
      await ref
          .read(calendarStoreProvider)
          .finish(ref.read(currentUserIdProvider), plan.session.id);
      if (mounted) refresh();
    } on DataException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  void refresh() {
    ref.invalidate(weekProvider);
    ref.invalidate(openTasksProvider);
    ref.invalidate(subjectsProvider);
    ref.invalidate(subjectTaskCountsProvider);
    ref.invalidate(studyStatsProvider);
  }

  Future<void> edit([CalendarEntry? plan]) async {
    final id = ref.read(currentUserIdProvider);
    final saved = await showDialog<DateTime>(
      context: context,
      builder: (_) => SessionEditor(user: id, day: selected, plan: plan),
    );
    if (!mounted || saved == null || ref.read(currentUserIdProvider) != id) {
      return;
    }
    refresh();
    select(saved);
  }

  Future<void> remove(CalendarEntry plan) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Izbrišem učno sejo?'),
        content: Text('${plan.title} · ${sessionTime(plan)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Prekliči'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Izbriši'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    try {
      await ref
          .read(calendarStoreProvider)
          .remove(ref.read(currentUserIdProvider), plan.session.id);
      if (mounted) refresh();
    } on DataException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final monday = mondayOf(selected);
    final sunday = shiftDay(monday, 6);
    final data = ref.watch(weekProvider(monday));
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Učni načrt',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            Tooltip(
              message: 'Dodaj učno sejo',
              child: FilledButton.icon(
                onPressed: () => edit(),
                icon: const Icon(Icons.add),
                label: const Text('Dodaj sejo'),
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => select(ref.read(clockProvider)()),
            icon: const Icon(Icons.today_outlined),
            label: const Text('Danes'),
          ),
        ),
        SoftCard(
          padding: EdgeInsets.zero,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Prejšnji teden',
                onPressed: () => select(shiftDay(selected, -7)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${DateFormat("d. MMM y", "sl").format(monday)} – ${DateFormat("d. MMM y", "sl").format(sunday)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Naslednji teden',
                onPressed: () => select(shiftDay(selected, 7)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...data.when(
          skipLoadingOnReload: false,
          loading: () => [const LinearProgressIndicator()],
          error: (_, _) => [
            TextButton(
              onPressed: () => ref.invalidate(weekProvider(monday)),
              child: const Text('Ponovno naloži koledar'),
            ),
          ],
          data: (plans) {
            final day = plans.where(
              (p) => DateUtils.isSameDay(p.time, selected),
            );
            final total = plans.fold(0, (sum, p) => sum + p.minutes);
            final done = plans
                .where((p) => p.done)
                .fold(0, (sum, p) => sum + p.minutes);
            return <Widget>[
              WeekGrid(selected: selected, plans: plans, onSelect: select),
              const SizedBox(height: 14),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Tedenski načrt · ${durationLabel(total)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: total == 0 ? 0 : done / total,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(5),
                      color: StudyColors.sage,
                    ),
                    const SizedBox(height: 8),
                    Text('Opravljeno po načrtu: ${durationLabel(done)}'),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SectionLabel(DateFormat('EEEE, d. MMMM', 'sl').format(selected)),
              const SizedBox(height: 12),
              if (day.isEmpty)
                const SoftCard(child: Text('Za ta dan še ni učnih sej.')),
              for (final plan in day)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 5,
                              height: 54,
                              color: entryColor(plan),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    plan.title,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (plan.title != plan.subject)
                                    Text(plan.subject),
                                  Text(
                                    '${sessionTime(plan)} · ${plan.minutes} min',
                                  ),
                                ],
                              ),
                            ),
                            if (plan.editable) ...[
                              IconButton(
                                tooltip: 'Uredi',
                                onPressed: () => edit(plan),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Izbriši',
                                onPressed: () => remove(plan),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(switch (plan.session.state) {
                          SessionState.completed =>
                            'Opravljeno · ${plan.session.activeMinutes} min fokusa',
                          SessionState.planned => 'Načrtovano',
                          SessionState.missed => 'Izpuščeno',
                        }),
                        if (plan.editable)
                          Wrap(
                            spacing: 6,
                            children: [
                              TextButton.icon(
                                onPressed: () => finish(plan),
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Označi kot opravljeno'),
                              ),
                              TextButton.icon(
                                onPressed: () => widget.openFocus(plan),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: const Text('Odpri fokus'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ];
          },
        ),
      ],
    );
  }
}
