import 'offline_state.dart';

export 'offline_state.dart';

/// Stub para la VM y plataformas sin web: nada que hacer.
class PwaService {
  PwaService._();

  static OfflineState get offlineState => OfflineState.unsupported;

  static bool get canKeepScreenOn => false;

  static void keepScreenOn(bool on) {}
}
