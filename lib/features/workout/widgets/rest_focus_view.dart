import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/domain/progression.dart';
import '../../../core/providers/settings_providers.dart';
import '../../../core/services/settings_service.dart';
import '../../../core/utils/weight_format.dart';
import '../../../shared/accessibility.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../../shared/widgets/state_glow.dart';
import '../providers/rest_timer_provider.dart';
import '../data/workout_repository.dart';
import '../providers/workout_providers.dart';

/// Abre el descanso a pantalla completa. Se cierra solo al saltarlo o
/// cuando termina.
Future<void> showRestFocus(BuildContext context) {
  final reduceMotion = AppAccessibility.reduceMotionOf(context);
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 320),
      reverseTransitionDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
      pageBuilder: (context, animation, secondary) => const RestFocusView(),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.05), end: Offset.zero)
                .animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

/// Descanso en modo foco: la cuenta atrás en grande, ±15 s y la
/// siguiente serie, legible desde el banco.
class RestFocusView extends ConsumerStatefulWidget {
  const RestFocusView({super.key});

  @override
  ConsumerState<RestFocusView> createState() => _RestFocusViewState();
}

class _RestFocusViewState extends ConsumerState<RestFocusView> {
  Timer? _tick;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(restTimerProvider, (previous, next) {
      if (next == null) _close();
    });
    final config = ref.watch(restTimerProvider);
    final unit = ref.watch(settingsProvider).weightUnit;
    if (config == null) {
      return const Scaffold(backgroundColor: AppColors.background);
    }

    final remaining = config.endsAt.difference(DateTime.now());
    final remainingSeconds =
        math.max(0, (remaining.inMilliseconds / 1000).ceil());
    final total = math.max(1, config.totalSeconds);
    final finished = remainingSeconds == 0;

    final session = ref.watch(activeSessionProvider).valueOrNull;
    final entries = session == null
        ? const <LoggedExerciseWithDetails>[]
        : ref.watch(loggedExercisesProvider(session.id)).valueOrNull ??
            const <LoggedExerciseWithDetails>[];
    final index = entries.indexWhere((e) => e.exercise.id == config.exerciseId);
    final entry = index < 0 ? null : entries[index];
    final sets = entry == null
        ? const <LoggedSetRow>[]
        : (ref.watch(setsProvider(entry.logged.id)).valueOrNull ??
                const <LoggedSetRow>[])
            .where((s) => !s.isWarmup)
            .toList(growable: false);
    final nextIndex = sets.indexWhere((s) => !s.isCompleted);
    final after = index >= 0 && index + 1 < entries.length
        ? entries[index + 1]
        : null;
    final afterSets = after == null
        ? 0
        : (ref.watch(setsProvider(after.logged.id)).valueOrNull ??
                const <LoggedSetRow>[])
            .where((s) => !s.isWarmup)
            .length;

    final name = config.exerciseName ?? entry?.exercise.name ?? 'Descanso';
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: StateGlow()),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      GlassIconButton(
                        icon: Icons.keyboard_arrow_down_rounded,
                        iconSize: 26,
                        label: 'Minimizar',
                        onPressed: _close,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    header: true,
                    child: Text(
                      name.toUpperCase(),
                      semanticsLabel: name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.headline.copyWith(fontSize: 30),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    _lede(sets, nextIndex, unit),
                    style: AppText.lede,
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: _CountdownRing(
                      remaining: remainingSeconds,
                      total: total,
                      finished: finished,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _RoundButton(
                        label: '−15',
                        semantic: 'Quitar 15 segundos',
                        onTap: () => ref
                            .read(restTimerProvider.notifier)
                            .addSeconds(-15),
                      ),
                      const SizedBox(width: 12),
                      GlassPress(
                        semanticLabel: 'Saltar descanso',
                        onTap: () =>
                            ref.read(restTimerProvider.notifier).skip(),
                        child: Container(
                          height: 58,
                          padding: const EdgeInsets.symmetric(horizontal: 40),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.label,
                            borderRadius: BorderRadius.circular(29),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.active.withValues(alpha: 0.35),
                                blurRadius: 32,
                              ),
                            ],
                          ),
                          child: Text(
                            'Saltar',
                            style: text.labelLarge?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.background,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _RoundButton(
                        label: '+15',
                        semantic: 'Añadir 15 segundos',
                        onTap: () => ref
                            .read(restTimerProvider.notifier)
                            .addSeconds(15),
                      ),
                    ],
                  ),
                  if (sets.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    for (var i = 0; i < sets.length; i++)
                      _SetLine(
                        number: i + 1,
                        set: sets[i],
                        isNext: i == nextIndex,
                        unit: unit,
                      ),
                  ],
                  if (after != null)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: AppColors.hairline),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text.rich(
                                TextSpan(children: [
                                  const TextSpan(text: 'Después: '),
                                  TextSpan(
                                    text: after.exercise.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.label,
                                    ),
                                  ),
                                ]),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodyMedium
                                    ?.copyWith(color: AppColors.label2),
                              ),
                            ),
                            if (afterSets > 0)
                              Text(
                                afterSets == 1 ? '1 serie' : '$afterSets series',
                                style: text.bodyMedium?.numeric.copyWith(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.label2,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "Siguiente: serie 3 de 3, 70,5 kg × 6." o lo que toque.
  TextSpan _lede(List<LoggedSetRow> sets, int nextIndex, WeightUnit unit) {
    const strong = TextStyle(fontWeight: FontWeight.w600, color: AppColors.label);
    if (sets.isEmpty) {
      return const TextSpan(text: 'Respira y prepara la siguiente serie.');
    }
    if (nextIndex < 0) {
      return const TextSpan(
        text: 'Has hecho todas las series de este ejercicio.',
      );
    }
    final next = sets[nextIndex];
    final load = next.weightKg > 0
        ? '${formatWeight(next.weightKg, unit)} × ${next.reps}'
        : '${next.reps} repeticiones';
    return TextSpan(children: [
      TextSpan(text: 'Siguiente: serie ${nextIndex + 1} de ${sets.length}, '),
      TextSpan(text: load, style: strong),
      const TextSpan(text: '.'),
    ]);
  }
}

class _CountdownRing extends StatelessWidget {
  const _CountdownRing({
    required this.remaining,
    required this.total,
    required this.finished,
  });

  final int remaining;
  final int total;
  final bool finished;

  static String _mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final fraction = finished ? 1.0 : (remaining / total).clamp(0.0, 1.0);
    return Semantics(
      label: finished
          ? 'Descanso terminado'
          : 'Quedan ${_mmss(remaining)} de ${_mmss(total)} de descanso',
      liveRegion: false,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 224,
        child: CustomPaint(
          painter: _RingPainter(fraction: fraction, finished: finished),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _mmss(remaining),
                  style: text.displayLarge?.copyWith(
                    fontSize: 78,
                    color: finished ? AppColors.readyText : AppColors.label,
                  ),
                ),
                Text(
                  finished ? '¡A por ella!' : 'de ${_mmss(total)}',
                  style: text.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: AppColors.label2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.fraction, required this.finished});

  final double fraction;
  final bool finished;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 13.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawCircle(
      rect.center,
      rect.width / 2,
      Paint()..color = const Color(0xFF0A0A0B),
    );
    canvas.drawCircle(
      rect.center,
      rect.width / 2,
      Paint()
        ..color = const Color(0xFF1C1C1F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (fraction <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = (finished
              ? const LinearGradient(
                  colors: [AppColors.ready, AppColors.readyText])
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.active, AppColors.activeWarm],
                ))
          .createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.finished != finished;
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.label,
    required this.semantic,
    required this.onTap,
  });

  final String label;
  final String semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassPress(
      semanticLabel: semantic,
      onTap: onTap,
      child: SizedBox.square(
        dimension: 58,
        child: LiquidGlass(
          borderRadius: BorderRadius.circular(29),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: AppFonts.numbers,
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.label,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SetLine extends StatelessWidget {
  const _SetLine({
    required this.number,
    required this.set,
    required this.isNext,
    required this.unit,
  });

  final int number;
  final LoggedSetRow set;
  final bool isNext;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final done = set.isCompleted;
    final load = set.weightKg > 0
        ? '${formatWeight(set.weightKg, unit, includeUnit: false)} × ${set.reps}'
        : '${set.reps} reps';
    final note = isNext
        ? 'ahora'
        : (done && set.rpe != null)
            ? 'RIR ${formatRir(set.rpe!)}'
            : '';
    final numbers = const TextStyle(
      fontFamily: AppFonts.numbers,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Semantics(
      label: 'Serie $number, $load${done ? ', hecha' : isNext ? ', la siguiente' : ''}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.hairline)),
        ),
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  '$number',
                  style: numbers.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: isNext ? AppColors.activeText : AppColors.label3,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  load,
                  style: numbers.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: done ? AppColors.label : AppColors.label2,
                  ),
                ),
              ),
              if (note.isNotEmpty)
                Text(
                  note,
                  style: text.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: isNext ? AppColors.activeText : AppColors.label2,
                  ),
                ),
              const SizedBox(width: 12),
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? AppColors.label : Colors.transparent,
                  border: done
                      ? null
                      : Border.all(color: const Color(0xFF3A3A3E), width: 2),
                ),
                child: done
                    ? const Icon(Icons.check_rounded,
                        size: 16, color: AppColors.background)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
