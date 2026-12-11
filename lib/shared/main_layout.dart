import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/app_theme.dart';
import '../features/workout/providers/rest_timer_provider.dart';
import '../features/workout/providers/today_providers.dart';
import '../features/workout/providers/workout_providers.dart';
import '../features/workout/widgets/workout_accessory.dart';
import 'shell_insets.dart';
import 'widgets/dumbbell_icon.dart';
import 'widgets/liquid_glass.dart';
import 'widgets/state_glow.dart';
import 'accessibility.dart';

/// Hoy es la primera pestaña: ahí vive el entreno.
const _workoutTab = 0;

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
    final barHeight = _compact ? 52.0 : 60.0;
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
                      SizedBox(
                        height: barHeight,
                        child: Row(
                          children: [
                            _GlassTabBar(
                              currentIndex: index,
                              height: barHeight,
                              onTap: _goTo,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _StartButton(
                                visible: session == null,
                                extended: index == _workoutTab,
                                height: barHeight,
                                onOpenToday: () => _goTo(_workoutTab),
                              ),
                            ),
                          ],
                        ),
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
  final IconData icon;
}

const _tabs = <_TabItem>[
  _TabItem('Hoy', Icons.home_rounded),
  _TabItem('Progreso', Icons.show_chart_rounded),
  _TabItem('Tú', Icons.person_rounded),
];

/// Cápsula de cristal con las tres pestañas (solo iconos). La activa
/// tiene una "lente" más clara que se desliza y se estira al cambiar,
/// como una gota de líquido.
class _GlassTabBar extends StatefulWidget {
  const _GlassTabBar({
    required this.currentIndex,
    required this.height,
    required this.onTap,
  });

  final int currentIndex;
  final double height;
  final ValueChanged<int> onTap;

  static const itemWidth = 56.0;
  static const pad = 5.0;
  static const width = itemWidth * 3 + pad * 2;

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
    _reduceMotion = AppAccessibility.reduceMotionOf(context);
    const pad = _GlassTabBar.pad;
    const itemW = _GlassTabBar.itemWidth;
    return SizedBox(
      width: _GlassTabBar.width,
      height: widget.height,
      child: LiquidGlass(
        tint: const Color(0x26FFFFFF),
        child: Stack(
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
                      onTap: () => widget.onTap(i),
                    ),
                  ),
              ],
            ),
          ],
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
    required this.onTap,
  });

  final _TabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.label : AppColors.label2;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: AnimatedScale(
            scale: selected ? 1.0 : 0.94,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            child: Icon(item.icon, size: 25, color: color),
          ),
        ),
      ),
    );
  }
}

/// Botón de entrenar junto a las pestañas, del color del estado. En Hoy
/// se estira y dice qué empiezas ("Empezar Push A"); en las otras
/// pestañas es un círculo que lleva a Hoy. Con un entreno abierto se
/// oculta (el entreno ya tiene su barra).
class _StartButton extends ConsumerWidget {
  const _StartButton({
    required this.visible,
    required this.extended,
    required this.height,
    required this.onOpenToday,
  });

  final bool visible;
  final bool extended;
  final double height;
  final VoidCallback onOpenToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final record = ref.watch(glowStateProvider) == GlowState.record;
    final color = record ? AppColors.record : AppColors.ready;
    final onColor = record ? AppColors.onRecord : AppColors.onReady;
    final next = ref.watch(nextRoutineProvider).valueOrNull;
    final label = next == null ? 'Empezar' : 'Empezar ${next.routine.name}';
    final reduceMotion = AppAccessibility.reduceMotionOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 320);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = extended ? constraints.maxWidth : height;
        return Align(
          alignment: Alignment.centerRight,
          child: IgnorePointer(
            ignoring: !visible,
            child: ExcludeSemantics(
              excluding: !visible,
              child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: duration,
                child: AnimatedScale(
                  scale: visible ? 1 : 0.7,
                  duration: duration,
                  curve: Curves.easeOutBack,
                  child: GlassPress(
                    semanticLabel: extended ? label : 'Ir a Hoy para entrenar',
                    onTap: extended
                        ? () => startTraining(ref, routine: next)
                        : onOpenToday,
                    child: AnimatedContainer(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      width: width,
                      height: height,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(height / 2),
                        boxShadow: [
                          BoxShadow(
                            color: color.withValues(alpha: 0.35),
                            blurRadius: 28,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: AnimatedSwitcher(
                        duration: duration,
                        child: extended
                            ? Text(
                                label,
                                key: const ValueKey('label'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppFonts.text,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: onColor,
                                ),
                              )
                            : DumbbellIcon(
                                key: const ValueKey('icon'),
                                size: 26,
                                color: onColor,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
