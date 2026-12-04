import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

/// Sección de lista agrupada e insertada (Ajustes de iOS).
class GroupedSection extends StatelessWidget {
  const GroupedSection({
    super.key,
    this.header,
    this.footer,
    required this.children,
  });

  final String? header;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      rows.add(children[i]);
      if (i < children.length - 1) {
        rows.add(const Padding(
          padding: EdgeInsets.only(left: 58),
          child: Divider(height: 0.5),
        ));
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 7),
              child: Text(
                header!.toUpperCase(),
                style: text.labelMedium?.copyWith(letterSpacing: 0.1),
              ),
            )
          else
            const SizedBox(height: 22),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: ColoredBox(
              color: AppColors.surface1,
              child: Column(children: rows),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
              child: Text(footer!, style: text.labelMedium),
            ),
        ],
      ),
    );
  }
}

/// Fila de lista agrupada con icono en cuadradito de color.
class GroupedTile extends StatelessWidget {
  const GroupedTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor = AppColors.gray,
    this.value,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.showChevron,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color iconColor;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;
  final bool? showChevron;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final chevron = showChevron ?? (onTap != null && trailing == null);
    // Título como etiqueta y subtítulo como pista (VoiceOver los lee en
    // ese orden). Si hay un control a la derecha, se deja accesible.
    final merged = trailing != null;
    return Semantics(
      button: onTap != null,
      // Con un control a la derecha, la fila hereda su semántica y el texto
      // de sus hijos; así el título no se anuncia dos veces.
      label: merged ? null : title,
      value: merged ? null : value,
      hint: merged ? null : subtitle,
      excludeSemantics: !merged,
      onTap: trailing == null ? onTap : null,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: destructive ? AppColors.red : iconColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 18, color: Colors.white),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: text.bodyLarge?.copyWith(
                          color: destructive ? AppColors.red : AppColors.label,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 1),
                        Text(subtitle!, style: text.bodySmall),
                      ],
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: 8),
                  Text(value!,
                      style: text.bodyLarge?.copyWith(color: AppColors.label2)),
                ],
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
                if (chevron) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded,
                      size: 22, color: AppColors.label3),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
