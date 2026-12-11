import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/providers/settings_providers.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../providers/rest_timer_provider.dart';
import '../providers/workout_providers.dart';
import 'elapsed_timer.dart';
import '../../../shared/accessibility.dart';
import 'rest_focus_view.dart';

/// Panel de cristal sobre la barra de pestañas (como una Live
/// Activity): muestra el descanso en curso o, fuera de la pestaña
/// Entrenar, que hay un entrenamiento abierto.
class WorkoutAccessory extends ConsumerWidget {
  const WorkoutAccessory({
    super.key,
    required this.visible,
    required this.onWorkoutTab,
    required this.onOpenWorkout,
  });

  static const height = 62.0;

  final bool visible;
  final bool onWorkoutTab;
  final VoidCallback onOpenWorkout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(restTimerProvider);
    final session = ref.watch(activeSessionProvider).valueOrNull;

    Widget child = const SizedBox.shrink(key: ValueKey('none'));
    if (visible && timer != null) {
      child = Padding(
        key: ValueKey('rest-${timer.startedAt.microsecondsSinceEpoch}'),
        padding: const EdgeInsets.only(bottom: 10),
        child: _RestTimerPill(
          config: timer,
          onOpen: () => showRestFocus(context),
        ),
      );
    } else if (visible && session != null && !onWorkoutTab) {
      child = Padding(
        key: const ValueKey('session'),
        padding: const EdgeInsets.only(bottom: 10),
        child: _ActiveSessionPill(session: session, onOpen: onOpenWorkout),
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.bottomCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) =>
          AppAccessibility.reduceMotionOf(context)
          ? FadeTransition(opacity: animation, child: child)
          : FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.3),
                  end: Offset.zero,
                ).animate(animation),
                child: ScaleTransition(
                  scale: Tween(begin: 0.94, end: 1.0).animate(animation),
                  child: child,
                ),
              ),
            ),
      child: child,
    );
  }
}

class _RestTimerPill extends ConsumerStatefulWidget {
  const _RestTimerPill({required this.config, required this.onOpen});

  final RestTimerConfig config;
  final VoidCallback onOpen;

  @override
  ConsumerState<_RestTimerPill> createState() => _RestTimerPillState();
}

class _RestTimerPillState extends ConsumerState<_RestTimerPill> {
  Timer? _ticker;
  Timer? _autoDismiss;
  bool _alerted = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant _RestTimerPill old) {
    super.didUpdateWidget(old);
    // +15 s después de terminar: vuelve a contar.
    if (widget.config.endsAt.isAfter(DateTime.now())) {
      _alerted = false;
      _autoDismiss?.cancel();
      _autoDismiss = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _autoDismiss?.cancel();
    super.dispose();
  }

  void _onFinished() {
    _alerted = true;
    HapticFeedback.heavyImpact();
    AudioService.timerEnd();
    if (ref.read(settingsProvider).restNotificationsEnabled) {
      final name = widget.config.exerciseName;
      WebNotificationService.show(
        'Descanso terminado',
        body: name == null ? 'Siguiente serie' : 'Siguiente serie de $name',
      );
    }
    _autoDismiss = Timer(const Duration(seconds: 5), () {
      if (mounted) ref.read(restTimerProvider.notifier).skip();
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final remaining = config.endsAt.difference(DateTime.now());
    final finished = remaining.inMilliseconds <= 0;
    if (finished && !_alerted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_alerted) _onFinished();
      });
    }
    final shown = finished ? Duration.zero : remaining;
    final total = math.max(1, config.totalSeconds) * 1000;
    final progress = (1 - shown.inMilliseconds / total).clamp(0.0, 1.0);
    final accent = finished ? AppColors.ready : AppColors.active;
    final text = Theme.of(context).textTheme;
    final secs = (shown.inMilliseconds / 1000).ceil();
    final time =
        '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';

    final title = finished
        ? 'Descanso terminado'
        : config.exerciseName == null
        ? 'Descanso'
        : 'Descanso · ${config.exerciseName}';
    // La píldora entera abre el entreno, pero lleva botones dentro: cada
    // parte expone su propia semántica (si no, VoiceOver no los ve).
    return GlassPress(
      onTap: widget.onOpen,
      pressedScale: 1.02,
      excludeFromSemantics: true,
      child: SizedBox(
        height: WorkoutAccessory.height,
        child: LiquidGlass(
          tint: const Color(0x2EFFFFFF),
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 0),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: finished ? title : '$title, $time',
                  hint: 'Abre el descanso a pantalla completa',
                  excludeSemantics: true,
                  onTap: widget.onOpen,
                  child: Row(
                    children: [
                      SizedBox.square(
                        dimension: 42,
                        child: CustomPaint(
                          painter: _RingPainter(
                            progress: progress,
                            color: accent,
                          ),
                          child: Icon(
                            finished
                                ? Icons.check_rounded
                                : Icons.timer_outlined,
                            size: 19,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              time,
                              style: text.headlineSmall?.copyWith(
                                height: 1.1,
                                color: finished
                                    ? AppColors.readyText
                                    : AppColors.label,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _RoundAction(
                label: '−15',
                onTap: () =>
                    ref.read(restTimerProvider.notifier).addSeconds(-15),
              ),
              const SizedBox(width: 8),
              _RoundAction(
                label: '+15',
                onTap: () =>
                    ref.read(restTimerProvider.notifier).addSeconds(15),
              ),
              const SizedBox(width: 8),
              _RoundAction(
                icon: Icons.close_rounded,
                semantic: 'Saltar descanso',
                onTap: () => ref.read(restTimerProvider.notifier).skip(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.onTap,
    this.label,
    this.icon,
    this.semantic,
  });

  final VoidCallback onTap;
  final String? label;
  final IconData? icon;
  final String? semantic;

  @override
  Widget build(BuildContext context) {
    return GlassPress(
      onTap: onTap,
      pressedScale: 1.15,
      semanticLabel: semantic ?? label,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.fill2,
          shape: BoxShape.circle,
        ),
        child: icon != null
            ? Icon(icon, size: 18, color: AppColors.label)
            : Text(
                label!,
                style: Theme.of(context).textTheme.labelMedium?.tabular
                    .copyWith(
                      color: AppColors.label,
                      fontWeight: FontWeight.w600,
                    ),
              ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 2.5;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..color = color.withValues(alpha: 0.22);
    canvas.drawCircle(center, radius, track);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}

class _ActiveSessionPill extends StatelessWidget {
  const _ActiveSessionPill({required this.session, required this.onOpen});

  final WorkoutSessionRow session;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GlassPress(
      onTap: onOpen,
      pressedScale: 1.02,
      semanticLabel: 'Volver al entrenamiento',
      child: SizedBox(
        height: WorkoutAccessory.height,
        child: LiquidGlass(
          tint: const Color(0x2EFFFFFF),
          padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
          child: Row(
            children: [
              const _LiveDot(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Entrenamiento en curso', style: text.titleSmall),
                    Text('Toca para volver', style: text.labelMedium),
                  ],
                ),
              ),
              ElapsedTimer(
                startedAt: session.startedAt,
                style: text.titleMedium?.tabular,
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: AppColors.label3),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = AppAccessibility.reduceMotionOf(context);
    if (reduce && _c.isAnimating) _c.stop();
    if (!reduce && !_c.isAnimating) _c.repeat(reverse: true);
    return FadeTransition(
      opacity: reduce
          ? const AlwaysStoppedAnimation(1.0)
          : Tween(begin: 0.45, end: 1.0).animate(_c),
      child: Container(
        width: 9,
        height: 9,
        decoration: const BoxDecoration(
          color: AppColors.active,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
