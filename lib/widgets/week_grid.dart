import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../providers/calendar_provider.dart';
import 'study_style.dart';

String sessionTime(CalendarEntry plan) {
  final format = DateFormat('HH:mm', 'sl');
  return '${format.format(plan.time)}–${format.format(plan.end)}';
}

Color subjectColor(String subject) {
  const colors = [
    Color(0xFF9273BA),
    Color(0xFFC17A43),
    Color(0xFF987449),
    Color(0xFF568964),
    Color(0xFF587FA9),
    Color(0xFFB16383),
    Color(0xFF378981),
  ];
  var index = 0;
  for (final char in subject.trim().toLowerCase().runes) {
    index = (index * 31 + char) % colors.length;
  }
  return colors[index];
}

Color entryColor(CalendarEntry plan) =>
    plan.color == null ? subjectColor(plan.subject) : Color(plan.color!);

class WeekGrid extends StatelessWidget {
  final DateTime selected;
  final List<CalendarEntry> plans;
  final ValueChanged<DateTime> onSelect;
  const WeekGrid({
    super.key,
    required this.selected,
    required this.plans,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final monday = mondayOf(selected);
    final days = List.generate(7, (i) => shiftDay(monday, i));
    final timeFormat = DateFormat('HH:mm', 'sl');
    final starts = plans.map((p) => timeFormat.format(p.time)).toSet().toList()
      ..sort();
    final scheme = Theme.of(context).colorScheme;
    final subjects = plans.map((p) => p.subject).toSet();
    return SoftCard(
      padding: const EdgeInsets.all(6),
      child: LayoutBuilder(
        builder: (context, box) {
          final compact = box.maxWidth < 610;
          return Column(
            children: [
              Table(
                columnWidths: {0: FixedColumnWidth(compact ? 45 : 60)},
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                border: TableBorder.symmetric(
                  inside: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: .28),
                  ),
                ),
                children: [
                  TableRow(
                    children: [
                      Icon(Icons.schedule, size: 17, color: scheme.primary),
                      for (final day in days)
                        Semantics(
                          selected: day.weekday == selected.weekday,
                          button: true,
                          label: DateFormat('EEEE, d. MMMM', 'sl').format(day),
                          child: InkWell(
                            onTap: () => onSelect(day),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                vertical: 10,
                                horizontal: 1,
                              ),
                              decoration: BoxDecoration(
                                border:
                                    DateUtils.isSameDay(day, DateTime.now()) &&
                                        day.weekday != selected.weekday
                                    ? Border.all(color: scheme.primary)
                                    : null,
                                color: day.weekday == selected.weekday
                                    ? scheme.primary
                                    : null,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: DefaultTextStyle.merge(
                                style: TextStyle(
                                  color: day.weekday == selected.weekday
                                      ? scheme.onPrimary
                                      : scheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                                child: Column(
                                  children: [
                                    FittedBox(
                                      child: Text(
                                        [
                                          'Pon',
                                          'Tor',
                                          'Sre',
                                          'Čet',
                                          'Pet',
                                          'Sob',
                                          'Ned',
                                        ][day.weekday - 1],
                                        style: TextStyle(
                                          fontSize: compact ? 11 : 13,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        '${day.day}',
                                        style: const TextStyle(fontSize: 16),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  for (final start in starts)
                    TableRow(
                      children: [
                        Center(
                          child: FittedBox(
                            child: Text(
                              start,
                              style: TextStyle(
                                fontSize: compact ? 12 : 13,
                                fontWeight: FontWeight.w600,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                        ),
                        for (final day in days)
                          TableCell(
                            verticalAlignment:
                                TableCellVerticalAlignment.intrinsicHeight,
                            child: InkWell(
                              onTap: () => onSelect(day),
                              child: Container(
                                color: day.weekday == selected.weekday
                                    ? scheme.primary.withValues(alpha: .05)
                                    : null,
                                constraints: const BoxConstraints(
                                  minHeight: 42,
                                ),
                                padding: const EdgeInsets.all(2),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final plan in plans)
                                      if (plan.time.weekday == day.weekday &&
                                          timeFormat.format(plan.time) == start)
                                        _Slot(plan, compact),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
              if (compact && subjects.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      for (final subject in subjects)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 5,
                              backgroundColor: entryColor(
                                plans.firstWhere((p) => p.subject == subject),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                subject,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Slot extends StatelessWidget {
  final CalendarEntry plan;
  final bool compact;
  const _Slot(this.plan, this.compact);

  @override
  Widget build(BuildContext context) {
    final color = entryColor(plan);
    return Tooltip(
      message: '${plan.subject} · ${sessionTime(plan)}',
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .17),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: .45)),
        ),
        child: Column(
          children: [
            Icon(
              plan.done ? Icons.check_circle : Icons.menu_book_rounded,
              size: 15,
              color: color,
            ),
            if (compact)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  plan.subject.characters.take(3).toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                ),
              )
            else ...[
              Text(
                plan.subject,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              FittedBox(
                child: Text(
                  sessionTime(plan),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
