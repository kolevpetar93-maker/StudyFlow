import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../providers/data_providers.dart';
import '../providers/quiz_results.dart';
import '../services/database/data_exception.dart';
import '../widgets/study_style.dart';
import 'material_quiz_preview.dart';

class QuizHistory extends ConsumerWidget {
  const QuizHistory({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(quizHistoryProvider);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('Rezultati kvizov'),
          const SizedBox(height: 12),
          ...history.when(
            skipLoadingOnReload: false,
            data: (rows) => <Widget>[
              if (rows.isEmpty) const Text('Še ni zaključenih kvizov.'),
              for (final row in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(row.title),
                  subtitle: Text(
                    '${row.finished.day}. ${row.finished.month}. ${row.finished.year} · ${TimeOfDay.fromDateTime(row.finished).format(context)}',
                  ),
                  trailing: Text(
                    '${row.score} / ${row.total}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                ),
            ],
            loading: () => [const LinearProgressIndicator()],
            error: (_, _) => [
              TextButton(
                onPressed: () => ref.invalidate(quizHistoryProvider),
                child: const Text('Ponovno naloži rezultate'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: const Icon(Icons.auto_stories_outlined),
            label: const Text('Kviz iz gradiva'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const MaterialQuizPreview(),
              ),
            ),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.quiz_outlined),
            label: const Text('Reši kratek kviz'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Kviz znanja')),
                  body: const SafeArea(child: PracticeQuiz()),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PracticeQuiz extends ConsumerWidget {
  const PracticeQuiz({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserIdProvider);
    return _Attempt(key: ValueKey(user), user: user);
  }
}

class _Attempt extends ConsumerStatefulWidget {
  final String user;
  const _Attempt({super.key, required this.user});
  @override
  ConsumerState<_Attempt> createState() => _AttemptState();
}

class _AttemptState extends ConsumerState<_Attempt> {
  static const title = 'Načrtovanje časa';
  static const questions = [
    (
      'Koliko minut fokusa zbereš v treh 25-minutnih intervalih?',
      ['60', '75', '90'],
      1,
    ),
    (
      'Učenje začneš ob 9.10. Kdaj se konča 50-minutna seja?',
      ['9.50', '10.10', '10.00'],
      2,
    ),
    (
      'Koliko minut traja učenje z dvema 25-minutnima intervaloma in enim 5-minutnim odmorom?',
      ['55', '50', '60'],
      0,
    ),
  ];
  String attempt = const Uuid().v4();
  int index = 0, score = 0;
  int? answer;
  bool busy = false;
  String? error;

  Future<void> next() async {
    if (busy ||
        answer == null ||
        widget.user != ref.read(currentUserIdProvider)) {
      return;
    }
    final updated = score + (questions[index].$3 == answer ? 1 : 0);
    if (index + 1 < questions.length) {
      setState(() {
        index++;
        score = updated;
        answer = null;
      });
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(quizStoreProvider)
          .finish(
            widget.user,
            QuizResult(
              id: attempt,
              title: title,
              score: updated,
              total: questions.length,
              finished: ref.read(clockProvider)(),
            ),
          );
      if (!mounted) return;
      ref.invalidate(quizHistoryProvider);
      setState(() {
        score = updated;
        index++;
      });
    } on DataException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final finished = index == questions.length;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const SectionLabel('Kviz za vajo'),
        const SizedBox(height: 8),
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 18),
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (finished) ...[
                Text(
                  'Rezultat: $score / ${questions.length}',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const Text('Poskus je shranjen v zavihku Napredek.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => setState(() {
                    index = 0;
                    score = 0;
                    answer = null;
                    attempt = const Uuid().v4();
                  }),
                  child: const Text('Ponovi kviz'),
                ),
              ] else ...[
                Text('Vprašanje ${index + 1} od ${questions.length}'),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: (index + 1) / questions.length),
                const SizedBox(height: 18),
                Text(
                  questions[index].$1,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 12),
                RadioGroup<int>(
                  groupValue: answer,
                  onChanged: (v) {
                    if (!busy) setState(() => answer = v);
                  },
                  child: Column(
                    children: [
                      for (int i = 0; i < questions[index].$2.length; i++)
                        RadioListTile<int>(
                          value: i,
                          title: Text(questions[index].$2[i]),
                        ),
                    ],
                  ),
                ),
                if (error != null) Text(error!),
                FilledButton(
                  onPressed: answer == null || busy ? null : next,
                  child: Text(
                    index + 1 == questions.length ? 'Zaključi kviz' : 'Naprej',
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
