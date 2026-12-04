import 'package:flutter/material.dart';

/// Preferencias de accesibilidad que afectan al dibujo de la app.
///
/// - [reduceMotion] viene del sistema: Safari comunica "Reducir movimiento"
///   de iOS (prefers-reduced-motion) y Flutter lo expone en
///   `MediaQuery.disableAnimations`.
/// - [reduceTransparency] es un ajuste propio de la app: Safari no comunica
///   "Reducir transparencia" a las apps web.
class AppAccessibility extends InheritedWidget {
  const AppAccessibility({
    super.key,
    required this.reduceMotion,
    required this.reduceTransparency,
    required super.child,
  });

  final bool reduceMotion;
  final bool reduceTransparency;

  static bool reduceMotionOf(BuildContext context) {
    final a = context.dependOnInheritedWidgetOfExactType<AppAccessibility>();
    return a?.reduceMotion ?? MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  static bool reduceTransparencyOf(BuildContext context) {
    final a = context.dependOnInheritedWidgetOfExactType<AppAccessibility>();
    return a?.reduceTransparency ?? false;
  }

  @override
  bool updateShouldNotify(AppAccessibility oldWidget) =>
      oldWidget.reduceMotion != reduceMotion ||
      oldWidget.reduceTransparency != reduceTransparency;
}

/// Transición de página sin desplazamiento (solo fundido), para quien
/// tiene activado "Reducir movimiento".
class FadePageTransitionsBuilder extends PageTransitionsBuilder {
  const FadePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(opacity: animation, child: child);
  }
}
