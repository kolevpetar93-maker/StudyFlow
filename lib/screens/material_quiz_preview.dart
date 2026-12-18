import 'package:flutter/material.dart';

import 'materials_screen.dart';

class MaterialQuizPreview extends StatelessWidget {
  final String? subjectName;
  const MaterialQuizPreview({super.key, this.subjectName});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(subjectName ?? 'Kviz iz gradiva')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 40),
              children: [
                Text(
                  'Preizkusi znanje',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Card(
                  color: colors.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: colors.primaryContainer,
                          child: Icon(
                            Icons.quiz_outlined,
                            size: 34,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Kvizov iz gradiv še ni',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Ustvarjanje vprašanj še ni na voljo. Medtem lahko pripraviš svoje zapiske in priloge.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 22),
                        FilledButton.icon(
                          onPressed: () => subjectName == null
                              ? openMaterials(context)
                              : Navigator.pop(context),
                          icon: const Icon(Icons.auto_stories_outlined),
                          label: Text(
                            subjectName == null
                                ? 'Odpri učna gradiva'
                                : 'Nazaj na gradiva',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Kako bo potekal kviz?',
                  style: theme.textTheme.titleMedium,
                ),
                for (final step in const [
                  (Icons.folder_outlined, 'Izberi gradivo'),
                  (Icons.checklist_rounded, 'Odgovori na vprašanja'),
                  (Icons.fact_check_outlined, 'Preglej odgovore in rezultat'),
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(step.$1, color: colors.primary),
                    title: Text(step.$2),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
