import 'package:flutter/widgets.dart';

/// Espacio que ocupan los elementos flotantes inferiores del shell
/// (barra de pestañas + paneles de cristal), para que las páginas
/// dejen sitio al final del scroll.
class ShellInsets extends InheritedWidget {
  const ShellInsets({super.key, required this.bottom, required super.child});

  final double bottom;

  static double bottomOf(BuildContext context) {
    final insets = context.dependOnInheritedWidgetOfExactType<ShellInsets>();
    return insets?.bottom ?? MediaQuery.of(context).viewPadding.bottom;
  }

  @override
  bool updateShouldNotify(ShellInsets oldWidget) => oldWidget.bottom != bottom;
}
