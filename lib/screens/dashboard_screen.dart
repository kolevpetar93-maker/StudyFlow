import 'package:flutter/material.dart';

import '../services/study_store.dart';
import '../widgets/study_style.dart';

/// Desktop: the sidebar and top toolbar are provided by main.dart.
/// Mobile: the same dashboard content automatically stacks vertically.
class DashboardScreen extends StatelessWidget {
  final StudyStore store;
  final VoidCallback openPomodoro;
  final VoidCallback toggleTheme;
  final bool isDark;
  final VoidCallback? openPlan;

  const DashboardScreen({
    super.key,
    required this.store,
    required this.openPomodoro,
    required this.toggleTheme,
    required this.isDark,
    this.openPlan,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => LayoutBuilder(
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
              const SizedBox(height: 27),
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
                                  Text(
                                    'Čas zase in za znanje',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: dark
                                          ? const Color(0xFFBDD4B5)
                                          : const Color(0xFF60765A),
                                      fontWeight: FontWeight.w700,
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
                  value: _duration(store.plannedMinutes),
                  detail: '${store.tasks.length} učne naloge',
                  background: panel,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MetricCard(
                        title: 'Tvoj niz učenja',
                        value: '7 dni',
                        detail: 'Predogled',
                        background: dark ? const Color(0xFF364037) : sageBg,
                        icon: Icons.local_fire_department_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricCard(
                        title: 'Tedenski cilj',
                        value: '70 %',
                        detail: 'Predogled',
                        background: dark ? const Color(0xFF40362B) : honeyBg,
                        progress: .7,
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
                        value: _duration(store.plannedMinutes),
                        detail: '${store.tasks.length} učne naloge',
                        background: panel,
                      ),
                    ),
                    const SizedBox(width: 17),
                    Expanded(
                      child: _MetricCard(
                        title: 'Tvoj niz učenja',
                        value: '7 dni',
                        detail: 'Predogled — Kar tako naprej!',
                        background: dark ? const Color(0xFF364037) : sageBg,
                        icon: Icons.local_fire_department_outlined,
                      ),
                    ),
                    const SizedBox(width: 17),
                    Expanded(
                      child: _MetricCard(
                        title: 'Tedenski cilj',
                        value: '70 %',
                        detail: 'Predogled',
                        background: dark ? const Color(0xFF40362B) : honeyBg,
                        progress: .7,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 19),
              if (compact) ...[
                _TodayTasks(store: store, openPlan: openPlan),
                const SizedBox(height: 17),
                const _SuggestionPanel(),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: _TodayTasks(store: store, openPlan: openPlan),
                    ),
                    const SizedBox(width: 17),
                    const Expanded(flex: 5, child: _SuggestionPanel()),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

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
  final double? progress;
  const _MetricCard({
    required this.title,
    required this.value,
    required this.detail,
    required this.background,
    this.icon,
    this.progress,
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
          if (progress != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: const Color(0xFFE7E3DE),
                valueColor: const AlwaysStoppedAnimation<Color>(
                  StudyColors.sage,
                ),
              ),
            ),
          if (progress == null)
            Text(detail, style: TextStyle(fontSize: 12, color: muted)),
          if (progress != null) const SizedBox(height: 8),
          if (progress != null)
            Text(detail, style: TextStyle(fontSize: 11, color: muted)),
        ],
      ),
    );
  }
}

class _TodayTasks extends StatelessWidget {
  final StudyStore store;
  final VoidCallback? openPlan;
  const _TodayTasks({required this.store, this.openPlan});

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFBDB2A7)
        : StudyColors.muted;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const times = [
      '15:00',
      '16:00',
      '18:00',
    ]; // demo schedule until calendar integration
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
          for (var i = 0; i < store.tasks.length; i++)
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
                      value: store.tasks[i].done,
                      onChanged: (_) => store.toggleTask(i),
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
                          store.tasks[i].title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            decoration: store.tasks[i].done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${store.tasks[i].subject} · ${store.tasks[i].minutes} min',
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
                        times[i % times.length],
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
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Pri zadnjem kvizu si dobro obvladal/a ',
                  ),
                  TextSpan(
                    text: 'INNER JOIN',
                    style: TextStyle(fontWeight: FontWeight.w800, color: ink),
                  ),
                  const TextSpan(
                    text: '. Predlagamo kratko ponavljanje LEFT JOIN.',
                  ),
                ],
              ),
              style: TextStyle(color: muted, fontSize: 14, height: 1.7),
            ),
            const SizedBox(height: 14),
            Text(
              'Predogled priporočila · AI povezava sledi',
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
