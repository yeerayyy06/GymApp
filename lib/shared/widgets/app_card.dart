import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../accessibility.dart';

/// Panel de contenido: casi negro con un filete fino, sin degradados.
/// El color y el cristal se reservan para datos y navegación.
class AppCard extends StatefulWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.color = AppColors.panel,
    this.radius = AppRadii.card,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color color;
  final double radius;
  final String? semanticLabel;

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: _pressed
            ? Color.lerp(widget.color, Colors.white, 0.06)
            : widget.color,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: AppColors.hairline),
      ),
      child: widget.child,
    );
    if (widget.onTap == null && widget.onLongPress == null) return body;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      container: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedScale(
          scale: _pressed && !AppAccessibility.reduceMotionOf(context) ? 0.985 : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: body,
        ),
      ),
    );
  }
}

/// Cabecera de tarjeta al estilo de Salud: icono y título en el color
/// semántico de la métrica, y a la derecha un dato o un chevron.
class CardHeader extends StatelessWidget {
  const CardHeader({
    super.key,
    required this.title,
    this.icon,
    this.color,
    this.trailing,
    this.showChevron = false,
  });

  final String title;
  final IconData? icon;
  final Color? color;
  final String? trailing;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.label2;
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 17, color: c),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.copyWith(color: c),
          ),
        ),
        if (trailing != null)
          Text(trailing!, style: text.labelMedium),
        if (showChevron) ...[
          const SizedBox(width: 2),
          Icon(Icons.chevron_right_rounded,
              size: 20, color: AppColors.label3),
        ],
      ],
    );
  }
}

/// Valor grande con su unidad más pequeña y gris ("73,1 kg").
class MetricText extends StatelessWidget {
  const MetricText({
    super.key,
    required this.value,
    this.unit,
    this.size = MetricSize.large,
    this.color = AppColors.label,
  });

  final String value;
  final String? unit;
  final MetricSize size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final valueStyle = switch (size) {
      MetricSize.hero => text.displayMedium,
      MetricSize.large => text.displaySmall,
      MetricSize.medium => text.headlineSmall,
      MetricSize.small => text.titleMedium?.tabular,
    };
    final unitStyle = switch (size) {
      MetricSize.hero || MetricSize.large => text.titleMedium,
      MetricSize.medium => text.titleSmall,
      MetricSize.small => text.labelMedium,
    };
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: value, style: valueStyle?.copyWith(color: color)),
          if (unit != null && unit!.isNotEmpty)
            TextSpan(
              text: ' $unit',
              style: unitStyle?.copyWith(color: AppColors.label2),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

enum MetricSize { hero, large, medium, small }

/// Fila de métricas con etiqueta pequeña encima (estilo Hevy).
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.stats, this.dense = false});

  final List<StatItem> stats;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in stats)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(s.label, style: text.labelMedium, maxLines: 1),
                const SizedBox(height: 2),
                Text(
                  s.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (dense ? text.titleMedium : text.headlineSmall)
                      ?.tabular
                      .copyWith(color: s.color ?? AppColors.label),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class StatItem {
  const StatItem(this.label, this.value, {this.color});
  final String label;
  final String value;
  final Color? color;
}

/// Título de sección de página (como "Tendencias" en Fitness).
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(
        AppSpace.page + 4, AppSpace.section, AppSpace.page, 10),
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title.toUpperCase(), style: AppText.section),
            ),
          ),
          if (actionLabel != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 2),
                child: Text(
                  actionLabel!,
                  style: text.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pequeña etiqueta de estado ("PR", "−5,5 kg"...).
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, Color? color, this.icon}) : _color = color;

  final String label;
  final Color? _color;
  final IconData? icon;

  Color get color => _color ?? AppColors.label2;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.tabular.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
