import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../models/study_stats.dart';
import '../providers/data_providers.dart';
import '../providers/calendar_provider.dart';
import '../services/database/data_exception.dart';
import '../widgets/study_style.dart';

/// Desktop: the sidebar and top toolbar are provided by main.dart.
/// Mobile: the same dashboard content automatically stacks vertically.
class DashboardScreen extends ConsumerWidget {
  final VoidCallback openPomodoro;
  final VoidCallback toggleTheme;
  final bool isDark;
  final VoidCallback? openPlan;

  const DashboardScreen({
    super.key,
    required this.openPomodoro,
    required this.toggleTheme,
    required this.isDark,
    this.openPlan,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Dokler se podatki nalagajo, pokažemo ničle namesto izmišljenih vrednosti.
    final stats = ref.watch(studyStatsProvider).value ?? StudyStats.empty;
    final openTasks = ref.watch(openTasksProvider);
    final tasks = openTasks.value ?? const <OpenTask>[];
    final plannedMinutes = tasks.fold(
      0,
      (sum, t) => sum + t.task.remainingMinutes,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 740;
        final panel = Theme.of(context).colorScheme.surface;
        final ink = Theme.of(context).colorScheme.onSurface;
        final muted = Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFFBDB2A7)
            : const Color(0xFF8A8177);
        const sageBg = Color(0xFFE9EFE6);
        const honeyBg = Color(0xFFF8ECD5);
        final dark = Theme.of(context).brightness == Brightness.dark;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            compact ? 17 : 4,
            compact ? 18 : 20,
            compact ? 17 : 4,
            40,
          ),
          children: [
            Text(
              'TVOJ PROSTOR ZA NAPREDEK',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 2.5,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Dober dan! ✳',
              style: TextStyle(
                fontSize: compact ? 31 : 35,
                height: 1.15,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.1,
                color: ink,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'Majhni koraki, velike spremembe. Učenje naj teče v tvojem ritmu.',
              style: TextStyle(fontSize: 14, color: muted),
            ),
            const SizedBox(height: 12),
            const SizedBox(height: 22),
            _DashboardPanel(
              color: panel,
              padding: EdgeInsets.all(compact ? 23 : 35),
              child: Stack(
                children: [
                  if (!compact)
                    Positioned(
                      right: -10,
                      top: -48,
                      child: SizedBox(
                        width: 245,
                        height: 245,
                        child: CustomPaint(
                          painter: _HourglassDecoration(
                            line: dark
                                ? const Color(0xFF6E6051)
                                : const Color(0xFFE9DED2),
                            accent: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.only(right: compact ? 0 : 215),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: dark
                                ? const Color(0xFF364037)
                                : const Color(0xFFE9F0E7),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 7,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.eco_outlined,
                                  size: 15,
                                  color: StudyColors.sage,
                                ),
                                const SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    'Čas zase in za znanje',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: dark
                                          ? const Color(0xFFBDD4B5)
                                          : const Color(0xFF60765A),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        Text(
                          'Tvoj fokus. Tvoj tempo.',
                          style: TextStyle(
                            fontSize: compact ? 24 : 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.8,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '»Uspeh je vsota majhnih prizadevanj, ki jih ponavljamo iz dneva v dan.«',
                          style: TextStyle(
                            color: muted,
                            height: 1.5,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: openPomodoro,
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 17,
                          ),
                          label: const Text('Začni fokusno sejo'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 18,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 19),
            if (compact) ...[
              _MetricCard(
                title: 'Danes načrtovano',
                value: _duration(plannedMinutes),
                detail: _taskCount(tasks.length),
                background: panel,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      title: 'Tvoj niz učenja',
                      value: _days(stats.streak),
                      detail: 'Zaključene fokusne seje',
                      background: dark ? const Color(0xFF364037) : sageBg,
                      icon: Icons.local_fire_department_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricCard(
                      title: 'Ta teden opravljeno',
                      value: _duration(stats.weeklyMinutes),
                      detail: 'Zaključene fokusne seje',
                      background: dark ? const Color(0xFF40362B) : honeyBg,
                    ),
                  ),
                ],
              ),
            ] else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _MetricCard(
                      title: 'Danes načrtovano',
                      value: _duration(plannedMinutes),
                      detail: _taskCount(tasks.length),
                      background: panel,
                    ),
                  ),
                  const SizedBox(width: 17),
                  Expanded(
                    child: _MetricCard(
                      title: 'Tvoj niz učenja',
                      value: _days(stats.streak),
                      detail: 'Zaključene fokusne seje',
                      background: dark ? const Color(0xFF364037) : sageBg,
                      icon: Icons.local_fire_department_outlined,
                    ),
                  ),
                  const SizedBox(width: 17),
                  Expanded(
                    child: _MetricCard(
                      title: 'Ta teden opravljeno',
                      value: _duration(stats.weeklyMinutes),
                      detail: 'Zaključene fokusne seje',
                      background: dark ? const Color(0xFF40362B) : honeyBg,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 19),
            if (compact) ...[
              _TodayTasks(tasks: openTasks, openPlan: openPlan),
              const SizedBox(height: 17),
              const _SuggestionPanel(),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 7,
                    child: _TodayTasks(tasks: openTasks, openPlan: openPlan),
                  ),
                  const SizedBox(width: 17),
                  const Expanded(flex: 5, child: _SuggestionPanel()),
                ],
              ),
          ],
        );
      },
    );
  }
}

String _date(DateTime d) {
  final local = d.toLocal();
  return '${local.day}. ${local.month}.';
}

String _days(int n) => switch (n % 100) {
  1 => '$n dan',
  2 => '$n dneva',
  3 || 4 => '$n dnevi',
  _ => '$n dni',
};

String _taskCount(int n) => switch (n % 100) {
  1 => '$n odprta naloga',
  2 => '$n odprti nalogi',
  3 || 4 => '$n odprte naloge',
  _ => '$n odprtih nalog',
};

String _duration(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

class _DashboardPanel extends StatelessWidget {
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  const _DashboardPanel({
    required this.child,
    required this.color,
    this.padding = const EdgeInsets.all(23),
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: dark ? const Color(0xFF4A433C) : const Color(0xFFE8DFD4),
        ),
        boxShadow: dark
            ? null
            : [
                const BoxShadow(
                  color: Color(0x0B755F4B),
                  blurRadius: 30,
                  offset: Offset(0, 10),
                ),
              ],
      ),
      child: child,
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title, value, detail;
  final Color background;
  final IconData? icon;
  const _MetricCard({
    required this.title,
    required this.value,
    required this.detail,
    required this.background,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFBDB2A7)
        : StudyColors.muted;
    return _DashboardPanel(
      color: background,
      padding: const EdgeInsets.fromLTRB(23, 19, 23, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 12.5, color: muted)),
          const SizedBox(height: 12),
          Row(
            children: [
              Flexible(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.9,
                    color: ink,
                  ),
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: 5),
                Icon(icon, size: 23, color: StudyColors.sage),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(detail, style: TextStyle(fontSize: 12, color: muted)),
        ],
      ),
    );
  }
}

class _TodayTasks extends ConsumerWidget {
  final AsyncValue<List<OpenTask>> tasks;
  final VoidCallback? openPlan;
  const _TodayTasks({required this.tasks, this.openPlan});

  Future<void> _markDone(
    BuildContext context,
    WidgetRef ref,
    OpenTask item,
  ) async {
    try {
      if (item.task.id.startsWith('plan-')) {
        final user = ref.read(currentUserIdProvider);
        await ref
            .read(calendarStoreProvider)
            .finish(user, item.task.id.substring(5));
        if (!context.mounted) return;
        ref.invalidate(weekProvider);
        ref.invalidate(studyStatsProvider);
      } else {
        await ref
            .read(taskRepositoryProvider)
            .setStatus(item.task.id, TaskStatus.done);
      }
      if (context.mounted) ref.invalidate(openTasksProvider);
    } on DataException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = tasks.value ?? const <OpenTask>[];
    final ink = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFBDB2A7)
        : StudyColors.muted;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const icons = [
      Icons.menu_book_outlined,
      Icons.functions,
      Icons.article_outlined,
    ];
    return _DashboardPanel(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(21, 21, 21, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Danes na tvojem urniku',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: openPlan,
                child: const Text('Celoten načrt'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (tasks.isLoading && !tasks.hasValue)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (tasks.hasError && !tasks.hasValue)
            Text(
              'Nalog ni bilo mogoče naložiti.',
              style: TextStyle(color: muted, fontSize: 13, height: 1.5),
            )
          else if (items.isEmpty)
            Text(
              'Ni odprtih nalog. Dodaj jih pri predmetih.',
              style: TextStyle(color: muted, fontSize: 13, height: 1.5),
            ),
          for (var i = 0; i < items.length; i++)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: i.isOdd
                    ? (dark ? const Color(0xFF35312D) : const Color(0xFFF8F5F1))
                    : null,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 35,
                    height: 38,
                    child: Checkbox(
                      value: false,
                      semanticLabel: 'Označi kot opravljeno',
                      onChanged: (_) => _markDone(context, ref, items[i]),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: dark
                          ? const Color(0xFF453C34)
                          : const Color(0xFFF0E8DE),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      icons[i % icons.length],
                      color: Theme.of(context).colorScheme.primary,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[i].task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${items[i].subjectName} · rok ${_date(items[i].task.dueAt)}',
                          style: TextStyle(color: muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: dark
                          ? const Color(0xFF473D33)
                          : const Color(0xFFF0EAE2),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      child: Text(
                        '${items[i].task.remainingMinutes} min',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SuggestionPanel extends StatelessWidget {
  const _SuggestionPanel();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? const Color(0xFFBDB2A7) : StudyColors.muted;
    final ink = Theme.of(context).colorScheme.onSurface;
    return _DashboardPanel(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 202),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'StudyFlow predlaga',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                ),
                Icon(
                  Icons.auto_awesome_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  size: 20,
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              'Še ni rešenih kvizov. Priporočila na podlagi rezultatov '
              'bodo na voljo po uvedbi kvizov.',
              style: TextStyle(color: muted, fontSize: 14, height: 1.7),
            ),
            const SizedBox(height: 14),
            Text(
              'Priporočila še niso na voljo',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _HourglassDecoration extends CustomPainter {
  final Color line, accent;
  const _HourglassDecoration({required this.line, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .52, size.height * .53);
    final outer = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, size.width * .45, outer);
    canvas.drawCircle(
      center,
      size.width * .32,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final p = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final x = center.dx, y = center.dy;
    canvas.drawLine(Offset(x - 20, y - 30), Offset(x + 20, y - 30), p);
    canvas.drawLine(Offset(x - 20, y + 30), Offset(x + 20, y + 30), p);
    final hourglass = Path()
      ..moveTo(x - 15, y - 28)
      ..cubicTo(x - 15, y - 9, x + 15, y - 9, x, y)
      ..cubicTo(x - 15, y + 14, x - 15, y + 27, x - 15, y + 28)
      ..moveTo(x + 15, y - 28)
      ..cubicTo(x + 15, y - 9, x - 15, y - 9, x, y)
      ..cubicTo(x + 15, y + 14, x + 15, y + 27, x + 15, y + 28);
    canvas.drawPath(hourglass, p);
  }

  @override
  bool shouldRepaint(covariant _HourglassDecoration oldDelegate) =>
      oldDelegate.line != line || oldDelegate.accent != accent;
}
