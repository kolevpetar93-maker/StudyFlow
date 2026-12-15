import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/data_providers.dart';
import 'firebase_options.dart';
import 'screens/dashboard_screen.dart';
import 'screens/calendar_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/pomodoro_screen.dart';
import 'screens/subjects_screen.dart';
import 'services/database/app_database.dart';
import 'widgets/account_button.dart';
import 'widgets/account_data_gate.dart';
import 'widgets/study_style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final firebaseReady = await _initFirebase();
  try {
    // Bazo odpremo pred zagonom, da jo imajo vsi zasloni takoj na voljo.
    final db = await AppDatabase.open();
    runApp(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          firebaseReadyProvider.overrideWithValue(firebaseReady),
        ],
        child: const StudyFlowApp(),
      ),
    );
  } catch (error) {
    runApp(_DatabaseErrorApp(error: error));
  }
}

/// Poveže aplikacijo s projektom Firebase. Aplikacija deluje tudi brez
/// povezave (podatki so v SQLite), zato napaka tu ne ustavi zagona;
/// nedosegljiva je le prijava.
Future<bool> _initFirebase() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    return true;
  } catch (error) {
    debugPrint('Firebase ni na voljo: $error');
    return false;
  }
}

/// Prikaže se, če se lokalna baza ne odpre (npr. poln pomnilnik naprave).
class _DatabaseErrorApp extends StatelessWidget {
  final Object error;
  const _DatabaseErrorApp({required this.error});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Podatkov ni bilo mogoče naložiti. '
            'Preveri prostor na napravi in ponovno zaženi aplikacijo.\n\n$error',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
  );
}

final _timerKey = Provider((ref) {
  ref.watch(currentUserIdProvider);
  return GlobalKey<PomodoroScreenState>();
});

class StudyFlowApp extends StatefulWidget {
  const StudyFlowApp({super.key});

  @override
  State<StudyFlowApp> createState() => _StudyFlowAppState();
}

class _StudyFlowAppState extends State<StudyFlowApp> {
  bool _dark = false;
  int _selected = 0;

  static const _labels = [
    'Pregled',
    'Učni načrt',
    'Predmeti',
    'Pomodoro',
    'Kviz znanja',
    'Napredek',
    'Nastavitve',
  ];
  static const _icons = [
    Icons.home_outlined,
    Icons.calendar_today_outlined,
    Icons.book_outlined,
    Icons.hourglass_bottom_outlined,
    Icons.quiz_outlined,
    Icons.bar_chart_outlined,
    Icons.settings_outlined,
  ];

  // IndexedStack ohrani State posameznih zavihkov tudi med navigacijo.
  // Pomodoro zato ne izgubi aktivnega časovnika, zvoka ali senzorja premikov.
  List<Widget> _tabBodies() => [
    DashboardScreen(
      openPomodoro: () => setState(() => _selected = 3),
      openPlan: () => setState(() => _selected = 1),
      isDark: _dark,
      toggleTheme: () => setState(() => _dark = !_dark),
    ),
    Consumer(
      builder: (context, ref, _) => CalendarScreen(
        openFocus: (plan) {
          if (ref.read(_timerKey).currentState?.selectPlan(plan) == true) {
            setState(() => _selected = 3);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Najprej zaključi ali ponastavi trenutni interval.',
                ),
              ),
            );
          }
        },
      ),
    ),
    const SubjectsScreen(),
    Consumer(builder: (_, ref, _) => PomodoroScreen(key: ref.watch(_timerKey))),
    _ComingSoon(
      title: _labels[4],
      icon: _icons[4],
      onBack: () => setState(() => _selected = 0),
    ),
    _ComingSoon(
      title: _labels[5],
      icon: _icons[5],
      onBack: () => setState(() => _selected = 0),
    ),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'StudyFlow',
    locale: const Locale('sl'),
    supportedLocales: const [Locale('sl')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    theme: studyTheme(Brightness.light),
    darkTheme: studyTheme(Brightness.dark),
    themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
    home: AccountDataGate(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 1050;
          return Scaffold(
            body: SafeArea(
              child: desktop
                  ? Row(
                      children: [
                        _Sidebar(
                          selected: _selected,
                          onSelect: (i) => setState(() => _selected = i),
                          labels: _labels,
                          icons: _icons,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(35, 22, 37, 0),
                            child: Column(
                              children: [
                                _TopToolbar(
                                  title: _labels[_selected],
                                  isDark: _dark,
                                  toggleTheme: () =>
                                      setState(() => _dark = !_dark),
                                  compact: false,
                                ),
                                const SizedBox(height: 14),
                                Expanded(
                                  child: IndexedStack(
                                    index: _selected,
                                    children: _tabBodies(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        _TopToolbar(
                          title: _labels[_selected],
                          isDark: _dark,
                          toggleTheme: () => setState(() => _dark = !_dark),
                          compact: true,
                        ),
                        Expanded(
                          child: IndexedStack(
                            index: _selected,
                            children: _tabBodies(),
                          ),
                        ),
                      ],
                    ),
            ),
            bottomNavigationBar: desktop
                ? null
                : NavigationBar(
                    height: 74,
                    selectedIndex: _mobileIndex(_selected),
                    onDestinationSelected: (i) =>
                        setState(() => _selected = [0, 1, 2, 3, 5][i]),
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: 'Danes',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.calendar_today_outlined),
                        label: 'Načrt',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.book_outlined),
                        label: 'Predmeti',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.hourglass_bottom_outlined),
                        label: 'Fokus',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.bar_chart_outlined),
                        label: 'Napredek',
                      ),
                    ],
                  ),
          );
        },
      ),
    ),
  );

  int _mobileIndex(int index) {
    const mapping = {0: 0, 1: 1, 2: 2, 3: 3, 5: 4};
    return mapping[index] ?? 0;
  }
}

class _Sidebar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  final List<String> labels;
  final List<IconData> icons;
  const _Sidebar({
    required this.selected,
    required this.onSelect,
    required this.labels,
    required this.icons,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? const Color(0xFFBDB2A7) : StudyColors.muted;
    return Container(
      width: 284,
      padding: const EdgeInsets.fromLTRB(30, 31, 24, 27),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.hourglass_bottom_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 11),
              Text(
                'StudyFlow',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 55),
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: selected == i
                    ? Theme.of(context).colorScheme.surface
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: () => onSelect(i),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          icons[i],
                          size: 21,
                          color: selected == i
                              ? Theme.of(context).colorScheme.primary
                              : muted,
                        ),
                        const SizedBox(width: 15),
                        Text(
                          labels[i],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected == i
                                ? Theme.of(context).colorScheme.primary
                                : muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const Spacer(),
          Divider(color: Theme.of(context).dividerColor.withValues(alpha: .35)),
          const SizedBox(height: 16),
          AccountSummary(muted: muted),
        ],
      ),
    );
  }
}

class _TopToolbar extends StatelessWidget {
  final String title;
  final bool isDark;
  final VoidCallback toggleTheme;
  final bool compact;
  const _TopToolbar({
    required this.title,
    required this.isDark,
    required this.toggleTheme,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFBDB2A7)
        : StudyColors.muted;
    final foreground = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 17 : 0,
        compact ? 10 : 0,
        compact ? 17 : 0,
        6,
      ),
      child: Row(
        children: [
          if (compact) ...[
            Icon(
              Icons.hourglass_bottom_outlined,
              size: 25,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'StudyFlow',
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
              ),
            ),
          ] else ...[
            Icon(Icons.home_outlined, size: 17, color: muted),
            const SizedBox(width: 8),
            Text('StudyFlow', style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right, size: 17, color: muted),
            const SizedBox(width: 12),
            Text(
              title,
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ],
          if (!compact) const Spacer(),
          _ToolbarIcon(
            icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            tooltip: 'Spremeni temo',
            onTap: toggleTheme,
          ),
          const SizedBox(width: 9),
          _ToolbarIcon(
            icon: Icons.settings_outlined,
            tooltip: 'Nastavitve',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(),
                  body: const SafeArea(child: ProfileScreen()),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          const AccountButton(),
        ],
      ),
    );
  }
}

class _ToolbarIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _ToolbarIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(13),
    child: IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );
}

class _ComingSoon extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onBack;
  const _ComingSoon({
    required this.title,
    required this.icon,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 46, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 13),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 25),
          ),
          const SizedBox(height: 8),
          const Text('Ta zaslon bomo dodali v naslednji fazi projekta.'),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onBack,
            child: const Text('Nazaj na pregled'),
          ),
        ],
      ),
    ),
  );
}
