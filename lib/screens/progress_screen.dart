import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/study_stats.dart';
import 'quiz_screen.dart';
import '../providers/data_providers.dart';
import '../widgets/study_style.dart';

class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});
  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

String _duration(int m) => m < 60
    ? '$m min'
    : m % 60 == 0
    ? '${m ~/ 60} h'
    : '${m ~/ 60} h ${m % 60} min';
String _date(DateTime d) => '${d.day}. ${d.month}. ${d.year}';

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  int offset = 0;
  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)().toLocal();
    final monday = DateTime(
      now.year,
      now.month,
      now.day - now.weekday + 1 + offset * 7,
    );
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);
    final stats = ref.watch(studyStatsProvider);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        Text(
          'Napredek',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 18),
        ...stats.when(
          skipLoadingOnReload: false,
          loading: () => [const LinearProgressIndicator()],
          error: (_, _) => [
            TextButton(
              onPressed: () => ref.invalidate(studyStatsProvider),
              child: const Text('Poskusi znova'),
            ),
          ],
          data: (s) => <Widget>[
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionLabel('Čas v fokusu'),
                  const SizedBox(height: 10),
                  Text(
                    _duration(s.totalMinutes),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text('Zaključene seje: ${s.totalSessions}'),
                  const Divider(height: 30),
                  Row(
                    children: [
                      Expanded(
                        child: _Metric('Danes', _duration(s.todayMinutes)),
                      ),
                      Expanded(
                        child: _Metric('Ta teden', _duration(s.weeklyMinutes)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Prejšnji teden',
                        onPressed: () => setState(() => offset--),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${_date(monday)} – ${_date(sunday)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Naslednji teden',
                        onPressed: offset < 0
                            ? () => setState(() => offset++)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  _Chart(stats: s, monday: monday),
                  if (offset != 0)
                    TextButton(
                      onPressed: () => setState(() => offset = 0),
                      child: const Text('Tekoči teden'),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const QuizHistory(),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  final String label, value;
  const _Metric(this.label, this.value);
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      Text(
        value,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
      ),
    ],
  );
}

class _Chart extends StatelessWidget {
  final StudyStats stats;
  final DateTime monday;
  const _Chart({required this.stats, required this.monday});
  static const names = ['Pon', 'Tor', 'Sre', 'Čet', 'Pet', 'Sob', 'Ned'];
  @override
  Widget build(BuildContext context) {
    final days = stats.weekOf(monday);
    final top = days.reduce(math.max);
    final total = days.reduce((a, b) => a + b);
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          'Skupaj $total min',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Semantics(
                  label: '${names[i]}, ${days[i]} min',
                  excludeSemantics: true,
                  child: Column(
                    children: [
                      FittedBox(
                        child: Text(
                          '${days[i]}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 22,
                        height: days[i] == 0
                            ? 3
                            : math.max(6.0, 116 * days[i] / top),
                        decoration: BoxDecoration(
                          color: days[i] == 0
                              ? colors.outlineVariant
                              : days[i] == top
                              ? colors.primary
                              : StudyColors.sage,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 7),
                      FittedBox(
                        child: Text(
                          names[i],
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (total == 0)
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: Text(
              'V tem tednu še ni zaključenih sej.',
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}
