import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../shell_insets.dart';
import 'liquid_glass.dart';
import 'state_glow.dart';
import '../accessibility.dart';

/// Página con título grande de iOS: el título vive en el contenido y,
/// al hacer scroll, aparece en la barra superior con el efecto de
/// borde difuminado de iOS 26. Las acciones son botones de cristal.
class LargeTitlePage extends StatefulWidget {
  const LargeTitlePage({
    super.key,
    required this.title,
    required this.slivers,
    this.eyebrow,
    this.actions = const [],
    this.showBack = false,
    this.onBack,
    this.compactTitle,
    this.largeTitle = true,
    this.lede,
  });

  /// Se pinta en mayúsculas con Archivo extendida.
  final String title;

  /// Frase con datos bajo el título (p. ej. «Hace 4 días de…»).
  final Widget? lede;

  /// Texto pequeño sobre el título (p. ej. la fecha).
  final String? eyebrow;
  final List<Widget> slivers;
  final List<Widget> actions;
  final bool showBack;
  final VoidCallback? onBack;

  /// Título de la barra compacta si difiere del grande.
  final String? compactTitle;

  /// false = sin título grande (pantallas de detalle).
  final bool largeTitle;

  @override
  State<LargeTitlePage> createState() => _LargeTitlePageState();
}

class _LargeTitlePageState extends State<LargeTitlePage> {
  final _offset = ValueNotifier<double>(0);

  static const _barHeight = 52.0;

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
      _offset.value = n.metrics.pixels;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final top = mq.viewPadding.top;
    final bottom = ShellInsets.bottomOf(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: StateGlow()),
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: SizedBox(height: top + _barHeight)),
                if (widget.largeTitle)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                          AppSpace.page + 4, 0, AppSpace.page, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.eyebrow != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                widget.eyebrow!,
                                style: text.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.label2,
                                ),
                              ),
                            ),
                          Semantics(
                            header: true,
                            child: Text(
                              widget.title.toUpperCase(),
                              semanticsLabel: widget.title,
                              style: text.headlineLarge,
                            ),
                          ),
                          if (widget.lede != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: widget.lede!,
                            ),
                        ],
                      ),
                    ),
                  ),
                ...widget.slivers,
                SliverToBoxAdapter(child: SizedBox(height: bottom + 28)),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top + _barHeight,
            child: _TopBar(
              offset: _offset,
              topInset: top,
              title: widget.compactTitle ?? widget.title,
              alwaysShowTitle: !widget.largeTitle,
              leading: widget.showBack
                  ? GlassIconButton(
                      icon: Icons.chevron_left_rounded,
                      iconSize: 26,
                      label: 'Atrás',
                      onPressed:
                          widget.onBack ?? () => Navigator.of(context).maybePop(),
                    )
                  : null,
              actions: widget.actions,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.offset,
    required this.topInset,
    required this.title,
    required this.alwaysShowTitle,
    required this.leading,
    required this.actions,
  });

  final ValueNotifier<double> offset;
  final double topInset;
  final String title;
  final bool alwaysShowTitle;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ValueListenableBuilder<double>(
      valueListenable: offset,
      builder: (context, y, _) {
        final edge = (y / 18).clamp(0.0, 1.0);
        final titleT =
            alwaysShowTitle ? 1.0 : ((y - 34) / 22).clamp(0.0, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (edge > 0)
              IgnorePointer(child: _ScrollEdgeEffect(strength: edge)),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 52,
              child: Stack(
                children: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 96),
                      child: Opacity(
                        opacity: titleT,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium,
                        ),
                      ),
                    ),
                  ),
                  if (leading != null)
                    Positioned(
                      left: AppSpace.page,
                      top: 0,
                      bottom: 0,
                      child: Center(child: leading),
                    ),
                  if (actions.isNotEmpty)
                    Positioned(
                      right: AppSpace.page,
                      top: 0,
                      bottom: 0,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < actions.length; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            actions[i],
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Efecto de borde de scroll de iOS 26: el contenido se desenfoca y
/// se funde en negro al pasar por debajo de la barra.
class _ScrollEdgeEffect extends StatelessWidget {
  const _ScrollEdgeEffect({required this.strength});

  final double strength;

  @override
  Widget build(BuildContext context) {
    if (AppAccessibility.reduceTransparencyOf(context)) {
      // Barra opaca con línea separadora, sin desenfoque.
      return DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.background.withValues(alpha: strength),
          border: Border(
            bottom: BorderSide(
              color: AppColors.separator.withValues(alpha: strength),
              width: 0.5,
            ),
          ),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        FractionallySizedBox(
          alignment: Alignment.topCenter,
          heightFactor: 0.78,
          child: ClipRect(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: 10 * strength,
                sigmaY: 10 * strength,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.86 * strength),
                Colors.black.withValues(alpha: 0.6 * strength),
                Colors.black.withValues(alpha: 0),
              ],
              stops: const [0, 0.62, 1],
            ),
          ),
        ),
      ],
    );
  }
}
