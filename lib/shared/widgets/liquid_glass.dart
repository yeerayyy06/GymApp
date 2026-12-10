import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_theme.dart';
import '../accessibility.dart';

/// Material "Liquid Glass" (iOS 26) para la capa de navegación y
/// controles: desenfoca y satura lo que hay detrás, añade un tinte,
/// un brillo especular en el borde y una sombra solo exterior.
///
/// Siguiendo las guías de Apple, se usa en elementos que flotan sobre
/// el contenido (barra de pestañas, botones de barra, temporizador,
/// hojas), nunca en las tarjetas de contenido.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.padding = EdgeInsets.zero,
    this.blur = 22,
    this.saturation = 1.8,
    this.tint = const Color(0x1FFFFFFF),
    this.highlight = 1.0,
    this.shadow = true,
    this.base = const Color(0x661C1C1E),
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final double blur;
  final double saturation;
  final Color tint;

  /// Intensidad del brillo del borde (0 = sin brillo).
  final double highlight;
  final bool shadow;

  /// Capa oscura bajo el tinte (variante "regular" de Apple): mantiene
  /// legibles iconos y texto cuando pasan por encima de contenido claro.
  final Color base;

  @override
  Widget build(BuildContext context) {
    if (AppAccessibility.reduceTransparencyOf(context)) {
      // Reducir transparencia: superficie opaca con borde, sin desenfoque.
      final opaque = Color.alphaBlend(tint, AppColors.surface2);
      Widget solid = DecoratedBox(
        decoration: BoxDecoration(
          color: opaque,
          borderRadius: borderRadius,
          border: Border.all(color: AppColors.separator, width: 1),
        ),
        child: Padding(padding: padding, child: child),
      );
      if (shadow) {
        solid = CustomPaint(
          painter: _OuterShadowPainter(borderRadius: borderRadius),
          child: solid,
        );
      }
      return solid;
    }
    Widget glass = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.compose(
          outer: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          inner: ColorFilter.matrix(_saturationMatrix(saturation)),
        ),
        child: CustomPaint(
          painter: _GlassFillPainter(
            borderRadius: borderRadius,
            tint: tint,
            base: base,
          ),
          foregroundPainter: highlight > 0
              ? _GlassRimPainter(
                  borderRadius: borderRadius,
                  intensity: highlight,
                )
              : null,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    if (shadow) {
      glass = CustomPaint(
        painter: _OuterShadowPainter(borderRadius: borderRadius),
        child: glass,
      );
    }
    return glass;
  }

  static List<double> _saturationMatrix(double s) {
    const rw = 0.2126, gw = 0.7152, bw = 0.0722;
    final inv = 1 - s;
    final r = inv * rw, g = inv * gw, b = inv * bw;
    return <double>[
      r + s, g, b, 0, 0, //
      r, g + s, b, 0, 0, //
      r, g, b + s, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }
}

class _GlassFillPainter extends CustomPainter {
  _GlassFillPainter({
    required this.borderRadius,
    required this.tint,
    required this.base,
  });

  final BorderRadius borderRadius;
  final Color tint;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);
    if (base.a > 0) canvas.drawRRect(rrect, Paint()..color = base);
    canvas.drawRRect(rrect, Paint()..color = tint);
    // Brillo vertical: más luz arriba, ligera sombra abajo (volumen).
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x1AFFFFFF), Color(0x00FFFFFF), Color(0x14000000)],
          stops: [0, 0.55, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassFillPainter old) =>
      old.tint != tint || old.base != base || old.borderRadius != borderRadius;
}

class _GlassRimPainter extends CustomPainter {
  _GlassRimPainter({required this.borderRadius, required this.intensity});

  final BorderRadius borderRadius;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.5);
    final rrect = borderRadius.toRRect(rect);
    Color w(double a) => Colors.white.withValues(alpha: (a * intensity).clamp(0, 1));
    // Luz especular: fuerte arriba-izquierda, rebote abajo-derecha.
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [w(0.55), w(0.10), w(0.04), w(0.26)],
          stops: const [0, 0.32, 0.62, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassRimPainter old) =>
      old.intensity != intensity || old.borderRadius != borderRadius;
}

/// Sombra dibujada solo fuera de la forma, para que no oscurezca
/// lo que se ve a través del cristal.
class _OuterShadowPainter extends CustomPainter {
  _OuterShadowPainter({required this.borderRadius});

  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(rect.inflate(60)),
      Path()..addRRect(rrect),
    );
    canvas.save();
    canvas.clipPath(outside);
    canvas.drawRRect(
      rrect.shift(const Offset(0, 8)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawRRect(
      rrect.shift(const Offset(0, 1)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterShadowPainter old) =>
      old.borderRadius != borderRadius;
}

/// Reacción táctil del cristal: crece un poco al pulsar y vuelve con
/// un rebote, como los controles de iOS 26.
class GlassPress extends StatefulWidget {
  const GlassPress({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.pressedScale = 1.06,
    this.semanticLabel,
    this.haptic = true,
    this.excludeFromSemantics = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final String? semanticLabel;
  final bool haptic;

  /// Sin semántica propia: el contenido expone sus propios botones (p. ej.
  /// la píldora del descanso, que lleva −15, +15 y saltar dentro).
  final bool excludeFromSemantics;

  @override
  State<GlassPress> createState() => _GlassPressState();
}

class _GlassPressState extends State<GlassPress> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final detector = GestureDetector(
      excludeFromSemantics: widget.excludeFromSemantics,
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: enabled
          ? () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            }
          : null,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _pressed && !AppAccessibility.reduceMotionOf(context)
            ? widget.pressedScale
            : 1,
        duration: Duration(milliseconds: _pressed ? 120 : 320),
        curve: _pressed ? Curves.easeOut : Curves.elasticOut,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.4,
          duration: const Duration(milliseconds: 150),
          child: widget.child,
        ),
      ),
    );
    if (widget.excludeFromSemantics) return detector;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      onTap: widget.semanticLabel != null ? widget.onTap : null,
      child: detector,
    );
  }
}

/// Botón circular de cristal para barras (ajustes, buscar, más...).
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.label,
    this.size = 40,
    this.iconSize = 20,
    this.iconColor = AppColors.label,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String label;
  final double size;
  final double iconSize;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return GlassPress(
      onTap: onPressed,
      semanticLabel: label,
      pressedScale: 1.12,
      child: SizedBox.square(
        dimension: size,
        child: LiquidGlass(
          child: Center(child: Icon(icon, size: iconSize, color: iconColor)),
        ),
      ),
    );
  }
}

/// Botón cápsula de cristal. [prominent] lo tiñe con el acento
/// (equivalente a `.glassProminent`).
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.prominent = false,
    this.height = 50,
    this.expand = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool prominent;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = prominent ? scheme.onPrimary : AppColors.label;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 19, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg),
          ),
        ),
      ],
    );
    return GlassPress(
      onTap: onPressed,
      semanticLabel: label,
      pressedScale: 1.04,
      child: SizedBox(
        height: height,
        child: LiquidGlass(
          tint: prominent
              ? scheme.primary.withValues(alpha: 0.92)
              : const Color(0x24FFFFFF),
          base: prominent ? const Color(0x00000000) : const Color(0x661C1C1E),
          highlight: prominent ? 0.7 : 1,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: content,
        ),
      ),
    );
  }
}

/// Hoja modal con material de cristal grueso, esquinas amplias y
/// separada de los bordes como las hojas de iOS 26.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useRootNavigator = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    elevation: 0,
    showDragHandle: false,
    builder: (sheetContext) {
      final bottom = MediaQuery.of(sheetContext).viewPadding.bottom;
      return Padding(
        padding: EdgeInsets.fromLTRB(8, 0, 8, bottom > 0 ? bottom : 8),
        child: LiquidGlass(
          borderRadius: BorderRadius.circular(AppRadii.sheet + 4),
          tint: const Color(0xD91C1C1E),
          blur: 30,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppColors.label3,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Flexible(child: builder(sheetContext)),
              ],
            ),
          ),
        ),
      );
    },
  );
}
