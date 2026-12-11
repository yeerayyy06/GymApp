import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/providers/clock_provider.dart';
import '../../features/history/providers/history_providers.dart';
import '../../features/workout/providers/workout_providers.dart';
import '../accessibility.dart';

/// Lo que cuenta el brillo de fondo de la app.
enum GlowState { ready, training, record }

/// Entrenando si hay una sesión abierta; récord si se batió alguno en
/// las últimas 48 horas; si no, listo para entrenar.
final glowStateProvider = Provider<GlowState>((ref) {
  final training = ref.watch(
    activeSessionProvider.select((s) => s.valueOrNull != null),
  );
  if (training) return GlowState.training;
  final prs = ref.watch(recentPRsProvider).valueOrNull ?? const [];
  final now = ref.watch(clockProvider)();
  final recent = prs.any(
    (p) => !p.when.isAfter(now) && now.difference(p.when).inHours < 48,
  );
  return recent ? GlowState.record : GlowState.ready;
});

extension GlowStateStyle on GlowState {
  Color get color => switch (this) {
        GlowState.ready => AppColors.ready,
        GlowState.training => AppColors.active,
        GlowState.record => AppColors.record,
      };

  /// Opacidad en el centro: el lima brilla más que los otros dos.
  double get _alpha => switch (this) {
        GlowState.ready => 0.66,
        GlowState.training => 0.66,
        GlowState.record => 0.52,
      };

  Color get glow => color.withValues(alpha: _alpha);
}

/// Luz de estado que cae desde arriba de la pantalla, detrás del
/// contenido. Cambia de color con un fundido al cambiar el estado.
class StateGlow extends ConsumerWidget {
  const StateGlow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = ref.watch(glowStateProvider).glow;
    final reduceMotion = AppAccessibility.reduceMotionOf(context);
    return IgnorePointer(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: target),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 700),
          curve: Curves.easeOut,
          builder: (context, color, _) => CustomPaint(
            painter: _GlowPainter(color ?? target),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

/// Elipse radial centrada por encima del borde superior: 120 % del ancho
/// por 50 % del alto, con el centro a −12 % del alto.
class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || color.a == 0) return;
    final h = size.height.clamp(600.0, 1000.0);
    final rx = size.width * 1.2;
    final ry = h * 0.5;
    final center = Offset(size.width / 2, -0.12 * h);
    final matrix = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(1, ry / rx, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        center,
        rx,
        [
          color,
          color.withValues(alpha: color.a * 0.25),
          color.withValues(alpha: 0),
        ],
        const [0, 0.5, 0.76],
        TileMode.clamp,
        matrix.storage,
      );
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, center.dy + ry), paint);
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.color != color;
}
