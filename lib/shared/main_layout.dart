import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/app_theme.dart';
import '../features/workout/providers/rest_timer_provider.dart';
import '../features/workout/providers/workout_providers.dart';
import '../features/workout/widgets/workout_accessory.dart';
import 'shell_insets.dart';
import 'widgets/dumbbell_icon.dart';
import 'widgets/liquid_glass.dart';
import 'accessibility.dart';

const _workoutTab = 1;

class MainLayout extends ConsumerStatefulWidget {
  const MainLayout({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> {
  bool _compact = false;

  void _goTo(int index) {
    if (_compact) setState(() => _compact = false);
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  bool _onUserScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final next = switch (n.direction) {
      ScrollDirection.reverse => n.metrics.pixels > 80,
      ScrollDirection.forward => false,
      ScrollDirection.idle => _compact,
    };
    if (next != _compact) setState(() => _compact = next);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final index = widget.navigationShell.currentIndex;
    final timer = ref.watch(restTimerProvider);
    final session = ref.watch(activeSessionProvider).valueOrNull;
    final hasAccessory =
        timer != null || (session != null && index != _workoutTab);
    final keyboard = mq.viewInsets.bottom > 0;

    final safeBottom = mq.viewPadding.bottom;
    final barBottom = safeBottom > 0 ? math.max(8.0, safeBottom - 10) : 12.0;
    final barHeight = _compact ? 52.0 : 64.0;
    final insets =
        barBottom + barHeight + (hasAccessory ? WorkoutAccessory.height + 10 : 0);

    return ShellInsets(
      bottom: insets,
      child: Scaffold(
        backgroundColor: AppColors.background,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned.fill(
              child: NotificationListener<UserScrollNotification>(
                onNotification: _onUserScroll,
                child: widget.navigationShell,
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: barBottom,
              child: IgnorePointer(
                ignoring: keyboard,
                child: AnimatedSlide(
                  offset: keyboard ? const Offset(0, 1.6) : Offset.zero,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      WorkoutAccessory(
                        visible: hasAccessory,
                        onWorkoutTab: index == _workoutTab,
                        onOpenWorkout: () => _goTo(_workoutTab),
                      ),
                      _GlassTabBar(
                        currentIndex: index,
                        compact: _compact,
                        height: barHeight,
                        onTap: _goTo,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabItem {
  const _TabItem(this.label, this.icon);
  final String label;
  final IconData? icon; // null = icono de mancuerna propio
}

const _tabs = <_TabItem>[
  _TabItem('Historial', Icons.history_rounded),
  _TabItem('Entrenar', null),
  _TabItem('Salud', Icons.favorite_rounded),
  _TabItem('Perfil', Icons.person_rounded),
];

/// Barra de pestañas flotante de cristal. La pestaña activa tiene una
/// "lente" más clara que se desliza y se estira al cambiar, como una
/// gota de líquido.
class _GlassTabBar extends StatefulWidget {
  const _GlassTabBar({
    required this.currentIndex,
    required this.compact,
    required this.height,
    required this.onTap,
  });

  final int currentIndex;
  final bool compact;
  final double height;
  final ValueChanged<int> onTap;

  @override
  State<_GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<_GlassTabBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late double _from = widget.currentIndex.toDouble();
  late double _to = widget.currentIndex.toDouble();

  bool _reduceMotion = false;

  double get _position {
    if (_reduceMotion) return _to;
    final t = Curves.easeOutBack.transform(_move.value);
    return _from + (_to - _from) * t;
  }

  @override
  void didUpdateWidget(covariant _GlassTabBar old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex) {
      _from = _position;
      _to = widget.currentIndex.toDouble();
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    _reduceMotion = AppAccessibility.reduceMotionOf(context);
    const pad = 5.0;
    return AnimatedContainer(
      duration: _reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      height: widget.height,
      child: LiquidGlass(
        tint: const Color(0x26FFFFFF),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final itemW = (constraints.maxWidth - pad * 2) / _tabs.length;
            return Stack(
              children: [
                AnimatedBuilder(
                  animation: _move,
                  builder: (context, _) {
                    // Estiramiento máximo a mitad de recorrido.
                    final stretch = _reduceMotion
                        ? 1.0
                        : 1 + 0.32 * math.sin(math.pi * _move.value);
                    final w = itemW * stretch;
                    final center = pad + itemW * (_position + 0.5);
                    return Positioned(
                      left: center - w / 2,
                      top: pad,
                      bottom: pad,
                      width: w,
                      child: const _Lens(),
                    );
                  },
                ),
                Row(
                  children: [
                    const SizedBox(width: pad),
                    for (var i = 0; i < _tabs.length; i++)
                      SizedBox(
                        width: itemW,
                        child: _TabButton(
                          item: _tabs[i],
                          selected: i == widget.currentIndex,
                          compact: widget.compact,
                          accent: accent,
                          onTap: () => widget.onTap(i),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Lens extends StatelessWidget {
  const _Lens();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x33FFFFFF), Color(0x1AFFFFFF)],
        ),
        border: Border.all(color: const Color(0x2EFFFFFF), width: 0.8),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.item,
    required this.selected,
    required this.compact,
    required this.accent,
    required this.onTap,
  });

  final _TabItem item;
  final bool selected;
  final bool compact;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? accent : AppColors.label2;
    final iconSize = compact ? 23.0 : 24.0;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.0 : 0.94,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: item.icon == null
                  ? DumbbellIcon(size: iconSize, color: color)
                  : Icon(item.icon, size: iconSize, color: color),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: compact
                  ? const SizedBox(width: 1)
                  : Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        item.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.1,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          color: color,
                          letterSpacing: 0.05,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
