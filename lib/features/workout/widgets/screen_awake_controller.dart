import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/pwa_service.dart';
import '../providers/workout_providers.dart';

/// Aplica el ajuste de pantalla encendida (Ajustes › Entrenamiento): pide
/// al navegador que no la apague mientras dure el descanso, o todo el
/// entreno, y la suelta después.
class ScreenAwakeController extends ConsumerStatefulWidget {
  const ScreenAwakeController({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ScreenAwakeController> createState() =>
      _ScreenAwakeControllerState();
}

class _ScreenAwakeControllerState extends ConsumerState<ScreenAwakeController> {
  @override
  void initState() {
    super.initState();
    ref.listenManual<bool>(
      keepScreenOnProvider,
      (_, on) => PwaService.keepScreenOn(on),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    PwaService.keepScreenOn(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
