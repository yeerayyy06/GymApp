import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../accessibility.dart';

/// Control segmentado de iOS: pista gris y "pastilla" que se desliza.
/// Con [selected] a null no se marca ningún segmento.
class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final Map<T, String> segments;
  final T? selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final keys = segments.keys.toList();
    final current = selected;
    final index = current == null ? -1 : keys.indexOf(current);
    final text = Theme.of(context).textTheme;
    return Container(
      height: 32,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.fill3,
        borderRadius: BorderRadius.circular(9),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth / keys.length;
          return Stack(
            children: [
              if (index >= 0)
                AnimatedPositioned(
                  duration: AppAccessibility.reduceMotionOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  left: w * index,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF636366),
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x40000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              Row(
                children: [
                  for (final k in keys)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: k == selected,
                        label: segments[k],
                        excludeSemantics: true,
                        onTap: () => onChanged(k),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(k),
                          child: Center(
                            child: Text(
                              segments[k]!,
                              style: text.labelMedium?.copyWith(
                                color: AppColors.label,
                                fontWeight: k == selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
