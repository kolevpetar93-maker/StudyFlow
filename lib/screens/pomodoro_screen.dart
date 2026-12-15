import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/data_providers.dart';
import '../providers/calendar_provider.dart';
import '../providers/settings_provider.dart';
import '../models/user_settings.dart';
import '../services/ambient_audio_service.dart';
import '../services/database/data_exception.dart';
import '../services/movement_service.dart';
import '../widgets/study_style.dart';

class PomodoroScreen extends ConsumerStatefulWidget {
  const PomodoroScreen({super.key});
  @override
  ConsumerState<PomodoroScreen> createState() => PomodoroScreenState();
}

class PomodoroScreenState extends ConsumerState<PomodoroScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final AmbientAudioService _audio = AmbientAudioService();
  final MovementService _motion = MovementService();
  Timer? _ticker;
  DateTime? _endTime;
  UserSettings? _pending;
  bool _started = false;

  void _applyPreferences() {
    final settings = _pending;
    if (settings == null) return;
    _pending = null;
    _focusMinutes = settings.focusMinutes;
    _breakMinutes = settings.breakMinutes;
    _mode = switch ((_focusMinutes, _breakMinutes)) {
      (25, 5) => '25/5',
      (50, 10) => '50/10',
      _ => 'custom',
    };
    _remaining = (_break ? _breakMinutes : _focusMinutes) * 60;
  }

  String _mode = '25/5';
  String _subject = '';
  String? _selectedPlan;
  bool selectPlan(CalendarEntry plan) {
    if (_started || _running || _checkInOpen) return false;
    setState(() {
      _subject = plan.title;
      _selectedPlan = plan.session.id;
      _break = false;
      _remaining = _focusMinutes * 60;
    });
    return true;
  }

  int _focusMinutes = 25, _breakMinutes = 5;
  int _remaining = 25 * 60, _cycle = 1, _movements = 0;
  bool _running = false, _break = false, _trackMovement = true;
  String? _sensorError;

  // Tri zasebni zaznani premiki v 12 sekundah sprožijo nevsiljiv check-in.
  static const _checkInWindow = Duration(seconds: 12);
  static const _checkInCooldown = Duration(seconds: 90);
  final List<DateTime> _recentMovements = [];
  DateTime? _lastCheckIn;
  bool _checkInOpen = false;
  AppLifecycleState _appState = AppLifecycleState.resumed;
  late final AnimationController _grain = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(settingsProvider, (_, state) {
      final value = state.value;
      if (value == null ||
          !mounted ||
          value.userId != ref.read(currentUserIdProvider)) {
        return;
      }
      _pending = value;
      if (!_started) setState(_applyPreferences);
    }, fireImmediately: true);
    _motion.onCount = (n) {
      if (!mounted) return;
      setState(() {
        _movements = n;
        if (!_motion.available) {
          _sensorError = 'Senzor na tej napravi ni na voljo.';
        }
      });
      if (_motion.available &&
          _trackMovement &&
          _running &&
          !_break &&
          !_checkInOpen &&
          _appState == AppLifecycleState.resumed) {
        _onMovementDetected();
      }
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appState = state;
    if (state != AppLifecycleState.resumed) _recentMovements.clear();
    // DateTime-based countdown catches up after the app returns to foreground.
    if (state == AppLifecycleState.resumed && _running) _tick();
  }

  void _resetCheckInHistory() {
    _recentMovements.clear();
    _lastCheckIn = null;
    _motion.resetCount();
  }

  void _onMovementDetected() {
    final now = DateTime.now();
    _recentMovements.removeWhere(
      (time) => now.difference(time) > _checkInWindow,
    );
    _recentMovements.add(now);
    if (_recentMovements.length < 3) return;
    if (_lastCheckIn != null &&
        now.difference(_lastCheckIn!) < _checkInCooldown) {
      return;
    }
    _recentMovements.clear();
    _lastCheckIn = now;
    unawaited(_showMovementCheckIn());
  }

  Future<void> _showMovementCheckIn() async {
    if (!mounted || !_running || _break || _checkInOpen) return;
    _checkInOpen = true;
    // Ustavimo čas in senzor med uporabnikovo odločitvijo.
    final millisecondsLeft = _endTime!
        .difference(DateTime.now())
        .inMilliseconds;
    _stop();
    setState(
      () =>
          _remaining = (millisecondsLeft / 1000).ceil().clamp(0, 10800).toInt(),
    );

    final continueStudying = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Preverjanje učenja',
      barrierColor: Colors.black.withValues(alpha: .47),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final dark = Theme.of(dialogContext).brightness == Brightness.dark;
        final cs = Theme.of(dialogContext).colorScheme;
        return Stack(
          children: [
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                child: const SizedBox.expand(),
              ),
            ),
            Center(
              child: Dialog(
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                backgroundColor: dark
                    ? const Color(0xFF2C2926)
                    : StudyColors.paper,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                  side: BorderSide(
                    color: dark
                        ? const Color(0xFF4B453E)
                        : const Color(0xFFE9DFD4),
                  ),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 390),
                  child: Padding(
                    padding: const EdgeInsets.all(25),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: dark
                                ? const Color(0xFF394639)
                                : const Color(0xFFEAF0E7),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Icon(
                            Icons.self_improvement_rounded,
                            size: 29,
                            color: StudyColors.sage,
                          ),
                        ),
                        const SizedBox(height: 17),
                        Text(
                          'Si še pri učenju?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 23,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Zaznali smo nekaj premikov telefona. '
                          'To ne pomeni nujno, da si izgubil/a fokus. '
                          'Želiš nadaljevati ali si vzeti odmor?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            height: 1.5,
                            fontSize: 13,
                            color: dark
                                ? const Color(0xFFC1B6A9)
                                : StudyColors.muted,
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.play_arrow_rounded),
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(true),
                            label: const Text('Nadaljujem'),
                          ),
                        ),
                        const SizedBox(height: 9),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.coffee_outlined),
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(false),
                            label: const Text('Rabim pavzo'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: cs.onSurface,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (ctx, animation, secondaryAnimation, child) =>
          FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: .96, end: 1).animate(animation),
              child: child,
            ),
          ),
    );
    _checkInOpen = false;
    if (!mounted) return;
    // Rabim pavzo: fokus ostane premorjen, preostali čas se ohrani.
    if (continueStudying == true && !_running && !_break && _remaining > 0) {
      _startOrPause();
    }
  }

  void _stop() {
    _ticker?.cancel();
    _ticker = null;
    _endTime = null;
    _motion.stop();
    _grain.stop();
    _running = false;
  }

  void _selectMode(String mode) {
    _stop();
    _resetCheckInHistory();
    setState(() {
      _started = false;
      _pending = null;
      _mode = mode;
      _break = false;
      _cycle = 1;
      if (mode == '25/5') {
        _focusMinutes = 25;
        _breakMinutes = 5;
      }
      if (mode == '50/10') {
        _focusMinutes = 50;
        _breakMinutes = 10;
      }
      _remaining = _focusMinutes * 60;
      _movements = 0;
    });
  }

  void _startOrPause() {
    if (_running) {
      final left = _endTime!.difference(DateTime.now()).inSeconds;
      _stop();
      setState(() => _remaining = left.clamp(0, 10800).toInt());
      return;
    }
    _started = true;
    _running = true;
    _grain.repeat();
    _endTime = DateTime.now().add(Duration(seconds: _remaining));
    _recentMovements.clear();
    if (_trackMovement && !_break) _motion.start(resetCount: false);
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    setState(() {});
  }

  void _tick() {
    if (!_running || _endTime == null || !mounted) return;
    final left = _endTime!.difference(DateTime.now()).inMilliseconds;
    if (left > 0) {
      final secs = (left / 1000).ceil();
      if (secs != _remaining) setState(() => _remaining = secs);
    } else {
      _finishPhase();
    }
  }

  void _finishPhase() {
    final completedFocus = !_break;
    final moves = _movements;
    _stop();
    _resetCheckInHistory();
    if (completedFocus) {
      unawaited(_saveSession(_focusMinutes, _selectedPlan));
      _selectedPlan = null;
    }
    setState(() {
      _started = false;
      _break = completedFocus;
      _applyPreferences();
      if (!completedFocus) _cycle = _cycle == 4 ? 1 : _cycle + 1;
      _remaining = (_break ? _breakMinutes : _focusMinutes) * 60;
      _movements = 0;
    });
    if (!mounted ||
        ref.read(settingsProvider).value?.remindersEnabled == false) {
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          completedFocus ? 'Odlično opravljeno! ✨' : 'Odmor je zaključen',
        ),
        content: Text(
          completedFocus
              ? 'Zaključena je ena fokusna seja. Premikov telefona: $moves. Čas za odmor!'
              : 'Pripravljeni na naslednjo fokusno sejo?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Pozneje'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _startOrPause();
            },
            child: Text(completedFocus ? 'Začni odmor' : 'Začni fokus'),
          ),
        ],
      ),
    );
  }

  /// Shrani zaključeno fokusno sejo v bazo in osveži statistiko.
  Future<void> _saveSession(int minutes, String? plan) async {
    final now = ref.read(clockProvider)();
    try {
      if (plan != null) {
        await ref
            .read(calendarStoreProvider)
            .finish(
              ref.read(currentUserIdProvider),
              plan,
              activeMinutes: minutes,
            );
      } else {
        await ref
            .read(sessionRepositoryProvider)
            .recordCompleted(
              userId: ref.read(currentUserIdProvider),
              start: now.subtract(Duration(minutes: minutes)),
              activeMinutes: minutes,
            );
      }
      if (!mounted) return;
      ref.invalidate(weekProvider);
      ref.invalidate(openTasksProvider);
      ref.invalidate(studyStatsProvider);
    } on DataException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Seje ni bilo mogoče shraniti. ${e.message}')),
      );
    }
  }

  void _reset() {
    _selectedPlan = null;
    _stop();
    _started = false;
    _applyPreferences();
    _resetCheckInHistory();
    setState(() {
      _break = false;
      _cycle = 1;
      _movements = 0;
      _remaining = _focusMinutes * 60;
    });
  }

  Future<void> _showCustomDuration() async {
    // Dialog ima svoje kontrolerje besedila, ki jih sprosti šele, ko se
    // dialog res odstrani (po animaciji zapiranja). Prej so se sprostili
    // takoj po zaprtju in aplikacija se je sesula.
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (ctx) => _CustomDurationDialog(
        focusMinutes: _focusMinutes,
        breakMinutes: _breakMinutes,
      ),
    );
    if (result == null || !mounted) return;
    _stop();
    _resetCheckInHistory();
    setState(() {
      _started = false;
      _pending = null;
      _mode = 'custom';
      _focusMinutes = result.$1;
      _breakMinutes = result.$2;
      _break = false;
      _remaining = _focusMinutes * 60;
      _cycle = 1;
      _movements = 0;
    });
  }

  bool _soundPanelVisible = false;
  double _volume = AmbientAudioService.defaultVolume;

  Future<void> _toggleSound() async {
    try {
      await _audio.toggle();
      if (mounted) setState(() {});
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Zvoka ni bilo mogoče predvajati.')),
      );
    }
  }

  Future<void> _chooseSound(AmbientSound sound) async {
    try {
      await _audio.changeSound(sound);
      if (mounted) setState(() {});
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Izbranega zvoka ni mogoče predvajati.')),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    _grain.dispose();
    _motion.dispose();
    _audio.dispose();
    super.dispose();
  }

  String get _clock =>
      '${(_remaining ~/ 60).toString().padLeft(2, '0')}:${(_remaining % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final textColor = cs.onSurface;
    final total = (_break ? _breakMinutes : _focusMinutes) * 60;
    final fraction = total == 0 ? 1.0 : (_remaining / total).clamp(0.0, 1.0);

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, available) {
          final desktop = available.maxWidth >= 900;
          final medium = available.maxWidth >= 650;
          final rightWidth = desktop ? 345.0 : double.infinity;
          final mainCard = _buildFocusCard(
            context,
            fraction,
            dark,
            textColor,
            desktop: desktop,
          );
          final sessionPanel = _buildSessionPanel(context, dark);
          final encouragement = _buildEncouragementPanel(context, dark);
          final sensorPanel = _buildSensorPanel(context, dark);
          final side = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              sessionPanel,
              const SizedBox(height: 16),
              encouragement,
              const SizedBox(height: 16),
              sensorPanel,
            ],
          );

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              desktop ? 10 : 16,
              10,
              desktop ? 8 : 16,
              36,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1320),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionLabel('Majhen ritual za veliko koncentracije'),
                    const SizedBox(height: 7),
                    Text(
                      'Čas za fokus',
                      style: TextStyle(
                        fontSize: desktop ? 35 : 29,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                        letterSpacing: -1.1,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'Izberi svoj ritem, umiri misli in se posveti eni stvari naenkrat.',
                      style: TextStyle(fontSize: 14, color: StudyColors.muted),
                    ),
                    const SizedBox(height: 23),
                    if (desktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: mainCard),
                          const SizedBox(width: 18),
                          SizedBox(width: rightWidth, child: side),
                        ],
                      )
                    else ...[
                      mainCard,
                      const SizedBox(height: 16),
                      if (medium)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: sessionPanel),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                children: [
                                  encouragement,
                                  const SizedBox(height: 14),
                                  sensorPanel,
                                ],
                              ),
                            ),
                          ],
                        )
                      else
                        side,
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFocusCard(
    BuildContext context,
    double fraction,
    bool dark,
    Color textColor, {
    required bool desktop,
  }) {
    final cs = Theme.of(context).colorScheme;
    final border = dark ? const Color(0xFF4B453E) : const Color(0xFFE9DFD4);
    final surface = dark ? const Color(0xFF2C2926) : const Color(0xFFFFFDFB);
    final muted = dark ? const Color(0xFFC1B6A9) : StudyColors.muted;

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .15 : .04),
            blurRadius: 28,
            offset: const Offset(0, 13),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              desktop ? 28 : 17,
              24,
              desktop ? 28 : 17,
              25,
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _break ? 'Odmor' : 'Fokusna seja',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _subject.trim().isEmpty
                                ? 'Splošno učenje'
                                : _subject.trim(),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: textColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _squareIcon(
                      context,
                      icon: _audio.playing
                          ? Icons.volume_up_outlined
                          : Icons.volume_off_outlined,
                      tooltip: _audio.playing ? 'Izklopi zvok' : 'Vklopi zvok',
                      onTap: _toggleSound,
                    ),
                    const SizedBox(width: 9),
                    _squareIcon(
                      context,
                      icon: Icons.tune_rounded,
                      tooltip: 'Nastavitve zvoka',
                      onTap: () => setState(
                        () => _soundPanelVisible = !_soundPanelVisible,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 5,
                  runSpacing: 6,
                  children: [
                    _modeButton(context, '25 / 5', '25/5'),
                    _modeButton(context, '50 / 10', '50/10'),
                    _modeButton(context, 'Po meri', 'custom'),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: desktop ? 325 : 285,
                  height: desktop ? 287 : 255,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dark
                        ? const Color(0xFF39352F)
                        : const Color(0xFFF9F5EF),
                  ),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: fraction),
                    duration: const Duration(milliseconds: 420),
                    builder: (context, value, child) => AnimatedBuilder(
                      animation: _grain,
                      builder: (context, _) => CustomPaint(
                        size: Size(desktop ? 195 : 172, desktop ? 230 : 205),
                        painter: _GlassHourglassPainter(
                          fraction: value,
                          flowing: _running,
                          dark: dark,
                          tick: _grain.value, // <-- ovo je nova vrednost
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _clock,
                  style: TextStyle(
                    fontSize: desktop ? 58 : 50,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -2.0,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _running
                      ? (_break
                            ? 'Vzemi si čas za počitek.'
                            : 'Mirno. Ena naloga naenkrat.')
                      : (_break
                            ? 'Čas je za počitek.'
                            : 'Vzemi si trenutek. Potem začni.'),
                  style: TextStyle(fontSize: 13, color: muted),
                ),
                const SizedBox(height: 21),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: _startOrPause,
                      icon: Icon(
                        _running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 19,
                      ),
                      label: Text(
                        _running
                            ? 'Premor'
                            : _remaining <
                                  ((_break ? _breakMinutes : _focusMinutes) *
                                      60)
                            ? 'Nadaljuj'
                            : 'Začni',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.primary,
                        minimumSize: const Size(135, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _reset,
                      icon: const Icon(Icons.restart_alt_rounded, size: 20),
                      label: const Text('Ponastavi'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textColor,
                        minimumSize: const Size(128, 48),
                        side: BorderSide(color: border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Icon(Icons.adjust_rounded, color: muted, size: 17),
                    Text(
                      'Krog $_cycle / 4',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    Text('•', style: TextStyle(color: muted, fontSize: 12)),
                    Text(
                      '$_focusMinutes min učenja · $_breakMinutes min odmora',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_soundPanelVisible) ...[
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => _soundPanelVisible = false),
                behavior: HitTestBehavior.translucent,
                child: Container(color: Colors.transparent),
              ),
            ),
            Positioned(top: 78, right: 15, child: _soundPopup(context, dark)),
          ],
        ],
      ),
    );
  }

  Widget _squareIcon(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: dark ? const Color(0xFF37322D) : const Color(0xFFFFFDFB),
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: dark ? const Color(0xFF4B453E) : const Color(0xFFE9DFD4),
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              color: Theme.of(context).colorScheme.onSurface,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeButton(BuildContext context, String label, String key) {
    final selected = _mode == key;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () => key == 'custom' ? _showCustomDuration() : _selectMode(key),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? (dark ? const Color(0xFF5A4B3D) : Colors.white)
              : (dark ? const Color(0xFF3C3731) : const Color(0xFFF0ECE5)),
          borderRadius: BorderRadius.circular(12),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .05),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 12,
            color: selected
                ? Theme.of(context).colorScheme.onSurface
                : (dark ? const Color(0xFFB8AB9B) : StudyColors.muted),
          ),
        ),
      ),
    );
  }

  Widget _soundPopup(BuildContext context, bool dark) {
    final cs = Theme.of(context).colorScheme;
    final border = dark ? const Color(0xFF50483F) : const Color(0xFFE9DFD4);
    final surface = dark ? const Color(0xFF312C28) : const Color(0xFFFFFDFB);
    return Material(
      elevation: 13,
      shadowColor: Colors.black26,
      color: surface,
      borderRadius: BorderRadius.circular(21),
      child: Container(
        width: 292,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(21),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Zvok za učenje',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _soundPanelVisible = false),
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Zapri',
                ),
              ],
            ),
            const Text(
              'Izberi ambient in ga vključi z zvočnikom.',
              style: TextStyle(color: StudyColors.muted, fontSize: 11),
            ),
            const SizedBox(height: 12),
            for (final sound in AmbientSound.values)
              InkWell(
                onTap: () => _chooseSound(sound),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 3),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: _audio.selected == sound
                        ? (dark
                              ? const Color(0xFF4A4036)
                              : const Color(0xFFEBE4DA))
                        : Colors.transparent,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        switch (sound) {
                          AmbientSound.nature => Icons.spa_outlined,
                          AmbientSound.rain => Icons.cloud_outlined,
                          AmbientSound.piano => Icons.music_note_outlined,
                          AmbientSound.lofi => Icons.headphones_outlined,
                        },
                        color: cs.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        sound.label,
                        style: TextStyle(color: cs.onSurface, fontSize: 13),
                      ),
                      const Spacer(),
                      if (_audio.selected == sound)
                        Icon(Icons.check_rounded, color: cs.primary, size: 16),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Glasnost',
              style: TextStyle(
                color: cs.onSurface,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
            Slider(
              value: _volume,
              activeColor: cs.primary,
              onChanged: (value) {
                setState(() => _volume = value);
                _audio.setVolume(value);
              },
            ),
            const Text(
              'Predvaja se demo zvočna podlaga.',
              style: TextStyle(color: StudyColors.muted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSessionPanel(BuildContext context, bool dark) {
    final cs = Theme.of(context).colorScheme;
    final border = dark ? const Color(0xFF4B453E) : const Color(0xFFE9DFD4);
    final muted = dark ? const Color(0xFFC1B6A9) : StudyColors.muted;
    return _detailCard(
      context,
      dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Moja seja',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                  ),
                ),
              ),
              _labelPill('Fokus', dark),
            ],
          ),
          const SizedBox(height: 23),
          Text(
            'Danes se učim',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 9),
          TextFormField(
            key: _selectedPlan == null
                ? const ValueKey('focus-subject-input')
                : ValueKey(_selectedPlan),
            initialValue: _subject,
            enabled: !_running,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Npr. Matematika ali priprava na izpit',
              helperText:
                  'Predmet ali temo vnesi sama. Prazno = splošno učenje.',
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() {
              _subject = value;
              _selectedPlan = null;
            }),
          ),
          const SizedBox(height: 21),
          Divider(color: border),
          const SizedBox(height: 19),
          Consumer(
            builder: (context, ref, child) {
              final todayMinutes =
                  ref.watch(studyStatsProvider).value?.todayMinutes ?? 0;
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Danes opravljeno',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${todayMinutes ~/ 60} h ${todayMinutes % 60} min',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      minHeight: 8,
                      value: (todayMinutes / 150).clamp(0.0, 1.0),
                      color: StudyColors.sage,
                      backgroundColor: dark
                          ? const Color(0xFF4E453D)
                          : const Color(0xFFECE8E2),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Text(
                'Naslednji odmor',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const Spacer(),
              Text(
                '$_breakMinutes min',
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEncouragementPanel(BuildContext context, bool dark) {
    final cs = Theme.of(context).colorScheme;
    return _detailCard(
      context,
      dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop_outlined, color: cs.primary, size: 24),
              const Spacer(),
              _labelPill('Flow ritem', dark),
            ],
          ),
          const SizedBox(height: 23),
          Text(
            'En trenutek naenkrat.',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 19,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 19),
          const Text(
            'Ni treba biti popoln/a. Osredotoči se na sedanjo nalogo. Vsaka zaključena seja šteje.',
            style: TextStyle(
              color: StudyColors.muted,
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSensorPanel(BuildContext context, bool dark) {
    final cs = Theme.of(context).colorScheme;
    final muted = dark ? const Color(0xFFC1B6A9) : StudyColors.muted;
    return _detailCard(
      context,
      dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spremljanje premikov',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _sensorError ?? 'Zaznavanje gibanja telefona, ne merjenje pozornosti.',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _trackMovement,
                onChanged: (value) {
                  setState(() => _trackMovement = value);
                  _recentMovements.clear();
                  if (!value) _motion.stop();
                  if (value && _running && !_break) {
                    _motion.start(resetCount: false);
                  }
                },
              ),
            ],
          ),
          if (_trackMovement) ...[
            const SizedBox(height: 10),
            Text(
              'Zaznani premiki te seje: $_movements',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _labelPill(String text, bool dark) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: dark ? const Color(0xFF394639) : const Color(0xFFEAF0E7),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: dark ? const Color(0xFFC9D7C2) : StudyColors.sage,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _detailCard(BuildContext context, bool dark, {required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(23, 24, 23, 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        color: dark ? const Color(0xFF2C2926) : const Color(0xFFFFFDFB),
        border: Border.all(
          color: dark ? const Color(0xFF4B453E) : const Color(0xFFE9DFD4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .12 : .035),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// A custom painter gives the hourglass a dimensional glass body, warm sand,
/// edge highlights, and shadow without loading external images or 3D packages.
class _GlassHourglassPainter extends CustomPainter {
  final double fraction;
  final bool flowing;
  final bool dark;
  final double
  tick; // 0..1 ponavljajuća vrednost za zrna (može 0 ako ne animiraš)

  const _GlassHourglassPainter({
    required this.fraction,
    required this.flowing,
    required this.dark,
    this.tick = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final mid = w / 2;

    final wood = dark ? const Color(0xFFB89B7A) : const Color(0xFF7A5C42);
    final woodLight = dark ? const Color(0xFFE6CFAF) : const Color(0xFFB08B65);
    final woodDark = dark ? const Color(0xFF7D6650) : const Color(0xFF4F3A28);

    // ---------- Telo stakla ----------
    final body = Path()
      ..moveTo(w * .20, h * .115)
      ..cubicTo(w * .22, h * .33, w * .42, h * .42, mid, h * .50)
      ..cubicTo(w * .58, h * .58, w * .78, h * .67, w * .80, h * .885)
      ..lineTo(w * .20, h * .885)
      ..cubicTo(w * .22, h * .67, w * .42, h * .58, mid, h * .50)
      ..cubicTo(w * .58, h * .42, w * .78, h * .33, w * .80, h * .115)
      ..close();

    // ---------- 1) Senka na podlozi ----------
    final shadowRect = Rect.fromCenter(
      center: Offset(mid, h * .955),
      width: w * .85,
      height: h * .075,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? .35 : .20)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );

    // ---------- 2) Pozadinski sloj stakla (blagi tint) ----------
    canvas.drawPath(
      body,
      Paint()
        ..color = (dark ? const Color(0xFFFFFFFF) : const Color(0xFFFFFFFF))
            .withValues(alpha: dark ? .05 : .35),
    );

    // ---------- 3) Pesak (iseckan staklom) ----------
    canvas.save();
    canvas.clipPath(body);

    final top = fraction.clamp(0.0, 1.0);
    final filled = 1 - top;

    // Gornja komora
    if (top > 0.001) {
      final topLevel = h * (.50 - .34 * top);
      final halfW = w * .30 * top + w * .02;
      final upper = Path()
        ..moveTo(mid - halfW - w * .05, topLevel + 2)
        ..quadraticBezierTo(
          mid,
          topLevel - 3 - 4 * top,
          mid + halfW + w * .05,
          topLevel + 2,
        )
        ..lineTo(mid + w * .015, h * .505)
        ..lineTo(mid - w * .015, h * .505)
        ..close();
      final upperRect = Rect.fromLTWH(w * .2, h * .1, w * .6, h * .42);
      canvas.drawPath(
        upper,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: const [
              Color(0xFFB98A55),
              Color(0xFFEBCB9C),
              Color(0xFFF3DAB2),
              Color(0xFFD8AE7A),
              Color(0xFFB07F4B),
            ],
            stops: const [0, .3, .45, .75, 1],
          ).createShader(upperRect),
      );
      // Vertikalno tamnjenje ka dnu (dubina)
      canvas.drawPath(
        upper,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              const Color(0xFF6E4A24).withValues(alpha: .28),
            ],
          ).createShader(upperRect),
      );
    }

    // Donja komora (gomila sa zaobljenim vrhom)
    if (filled > 0.001) {
      final floor = h * .885;
      final peak = floor - h * .33 * filled;
      final baseHalf = w * .31 * (0.35 + 0.65 * filled);
      final pile = Path()
        ..moveTo(mid, peak)
        ..cubicTo(
          mid + baseHalf * .35,
          peak + (floor - peak) * .30,
          mid + baseHalf * .85,
          floor - (floor - peak) * .15,
          mid + baseHalf,
          floor,
        )
        ..lineTo(mid - baseHalf, floor)
        ..cubicTo(
          mid - baseHalf * .85,
          floor - (floor - peak) * .15,
          mid - baseHalf * .35,
          peak + (floor - peak) * .30,
          mid,
          peak,
        )
        ..close();
      final pileRect = Rect.fromLTWH(w * .2, h * .5, w * .6, h * .4);
      canvas.drawPath(
        pile,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: const [
              Color(0xFFB07F4B),
              Color(0xFFE3BE8D),
              Color(0xFFF1D6AB),
              Color(0xFFD3A774),
              Color(0xFFA9783F),
            ],
            stops: const [0, .3, .5, .78, 1],
          ).createShader(pileRect),
      );
      // Svetli vrh gomile (osvetljenje odozgo)
      canvas.drawPath(
        pile,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: .22), Colors.transparent],
            stops: const [0, .45],
          ).createShader(pileRect),
      );
    }

    // Mlaz peska + zrna
    if (flowing && top > 0.001) {
      final streamBottom = h * .885 - h * .33 * filled;
      final streamTop = h * .49;
      final stream = Paint()
        ..color = const Color(0xFFE9C595)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(mid, streamTop),
        Offset(mid, streamBottom),
        stream,
      );

      final grain = Paint()..color = const Color(0xFFF4DDB8);
      for (var i = 0; i < 6; i++) {
        final t = ((tick + i / 6) % 1.0);
        final y = streamTop + (streamBottom - streamTop) * t;
        final dx = ((i * 37) % 5 - 2) * 0.5;
        canvas.drawCircle(Offset(mid + dx, y), 1.1, grain);
      }
    }
    canvas.restore();

    // ---------- 4) Staklo: bocni "Fresnel" gradijent ----------
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: dark
              ? const [
                  Color(0x66FFFFFF),
                  Color(0x08FFFFFF),
                  Color(0x00FFFFFF),
                  Color(0x0AFFFFFF),
                  Color(0x44FFFFFF),
                ]
              : const [
                  Color(0x99FFFFFF),
                  Color(0x14FFFFFF),
                  Color(0x00FFFFFF),
                  Color(0x14FFFFFF),
                  Color(0x77FFFFFF),
                ],
          stops: const [0, .18, .5, .82, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // ---------- 5) Unutrasnja senka (debljina stakla) ----------
    canvas.save();
    canvas.clipPath(body);
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = (dark ? Colors.white : const Color(0xFF6B5846)).withValues(
          alpha: dark ? .10 : .10,
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.restore();

    // ---------- 6) Kontura stakla ----------
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..color = (dark ? const Color(0xFFEADBC6) : const Color(0xFF8E7760))
            .withValues(alpha: .75),
    );

    // ---------- 7) Odsjaji ----------
    final glint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final leftGlint = Path()
      ..moveTo(w * .245, h * .16)
      ..cubicTo(w * .265, h * .30, w * .38, h * .38, w * .44, h * .445);
    canvas.drawPath(
      leftGlint,
      glint
        ..strokeWidth = 3.2
        ..color = Colors.white.withValues(alpha: .85),
    );
    canvas.drawPath(
      leftGlint,
      glint
        ..strokeWidth = 7
        ..color = Colors.white.withValues(alpha: .12),
    );

    final leftLow = Path()
      ..moveTo(w * .25, h * .70)
      ..cubicTo(w * .245, h * .76, w * .235, h * .80, w * .23, h * .845);
    canvas.drawPath(
      leftLow,
      glint
        ..strokeWidth = 2.4
        ..color = Colors.white.withValues(alpha: .55),
    );

    final rightGlint = Path()
      ..moveTo(w * .765, h * .62)
      ..cubicTo(w * .73, h * .70, w * .74, h * .76, w * .76, h * .83);
    canvas.drawPath(
      rightGlint,
      glint
        ..strokeWidth = 2.0
        ..color = Colors.white.withValues(alpha: .45),
    );

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * .33, h * .205),
        width: w * .06,
        height: h * .028,
      ),
      Paint()..color = Colors.white.withValues(alpha: .55),
    );

    // ---------- 8) Gornji i donji okvir (3D ploce) ----------
    void plate(double cy) {
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(mid, cy),
          width: w * .76,
          height: h * .045,
        ),
        const Radius.circular(8),
      );
      // senka ispod ploce
      canvas.drawRRect(
        r.shift(const Offset(0, 4)),
        Paint()
          ..color = Colors.black.withValues(alpha: .22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      // telo ploce (vertikalni gradijent = zaobljenost)
      canvas.drawRRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [woodLight, wood, woodDark],
            stops: const [0, .45, 1],
          ).createShader(r.outerRect),
      );
      // horizontalni sjaj po duzini
      canvas.drawRRect(
        r,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.black.withValues(alpha: .18),
              Colors.transparent,
              Colors.white.withValues(alpha: .10),
              Colors.transparent,
              Colors.black.withValues(alpha: .18),
            ],
            stops: const [0, .25, .5, .75, 1],
          ).createShader(r.outerRect),
      );
      // tanka svetla ivica na vrhu
      canvas.drawLine(
        Offset(r.left + 8, r.top + 1.2),
        Offset(r.right - 8, r.top + 1.2),
        Paint()
          ..color = Colors.white.withValues(alpha: .35)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round,
      );
    }

    plate(h * .095);
    plate(h * .905);
  }

  @override
  bool shouldRepaint(covariant _GlassHourglassPainter old) =>
      old.fraction != fraction ||
      old.flowing != flowing ||
      old.dark != dark ||
      old.tick != tick;
}

/// Dialog »Moj ritem« za poljubno trajanje učenja in odmora.
class _CustomDurationDialog extends StatefulWidget {
  final int focusMinutes;
  final int breakMinutes;
  const _CustomDurationDialog({
    required this.focusMinutes,
    required this.breakMinutes,
  });

  @override
  State<_CustomDurationDialog> createState() => _CustomDurationDialogState();
}

class _CustomDurationDialogState extends State<_CustomDurationDialog> {
  late final _focusCtrl = TextEditingController(text: '${widget.focusMinutes}');
  late final _breakCtrl = TextEditingController(text: '${widget.breakMinutes}');

  @override
  void dispose() {
    _focusCtrl.dispose();
    _breakCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final focus = int.tryParse(_focusCtrl.text);
    final rest = int.tryParse(_breakCtrl.text);
    if (focus == null ||
        rest == null ||
        focus < 1 ||
        focus > 180 ||
        rest < 1 ||
        rest > 60) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Učenje 1–180 min, odmor 1–60 min.')),
      );
      return;
    }
    Navigator.pop(context, (focus, rest));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Moj ritem'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _focusCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Učenje (min)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _breakCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Odmor (min)'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Prekliči'),
      ),
      FilledButton(onPressed: _save, child: const Text('Shrani')),
    ],
  );
}
