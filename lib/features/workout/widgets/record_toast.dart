import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_theme.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../../shared/accessibility.dart';

OverlayEntry? _current;

/// Aviso de récord: cápsula de cristal que baja desde arriba y se va
/// sola, sin interrumpir el entrenamiento.
void showRecordToast(
  BuildContext context, {
  required String exerciseName,
  required String detail,
  required bool isWeight,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  HapticFeedback.heavyImpact();
  _current?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _RecordToast(
      title: isWeight ? 'Récord de peso' : 'Récord de 1RM estimado',
      subtitle: '$exerciseName · $detail',
      onDone: () {
        if (_current == entry) _current = null;
        entry.remove();
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
}

class _RecordToast extends StatefulWidget {
  const _RecordToast({
    required this.title,
    required this.subtitle,
    required this.onDone,
  });

  final String title;
  final String subtitle;
  final VoidCallback onDone;

  @override
  State<_RecordToast> createState() => _RecordToastState();
}

class _RecordToastState extends State<_RecordToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 260),
  );

  @override
  void initState() {
    super.initState();
    _c.forward();
    Future.delayed(const Duration(milliseconds: 2800), () async {
      if (!mounted) return;
      await _c.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final top = MediaQuery.of(context).viewPadding.top + 10;
    final curve = CurvedAnimation(
      parent: _c,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic,
    );
    return Positioned(
      top: top,
      left: 24,
      right: 24,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: curve,
          builder: (context, child) => Transform.translate(
            offset: AppAccessibility.reduceMotionOf(context)
                ? Offset.zero
                : Offset(0, -80 * (1 - curve.value)),
            child: Opacity(opacity: _c.value.clamp(0, 1), child: child),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: LiquidGlass(
              tint: const Color(0x33FFD60A),
              padding: const EdgeInsets.fromLTRB(14, 10, 18, 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: AppColors.record,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.emoji_events_rounded,
                        size: 20, color: Colors.black),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(widget.title,
                            style: text.titleSmall?.copyWith(color: AppColors.record)),
                        Text(
                          widget.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
