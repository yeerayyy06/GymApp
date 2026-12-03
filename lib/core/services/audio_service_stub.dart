/// Implementación no-web de [AudioService]: sin Web Audio API, todo es
/// no-op. Misma API pública que `audio_service_web.dart`.
class AudioService {
  /// Llamar en un user gesture para preparar el audio. No-op fuera de web.
  static void warmUp() {}

  /// Beep de un solo tono. No-op fuera de web.
  static void beep({double freq = 880, double duration = 0.15}) {}

  /// "¡Listo!": dos tonos descendentes. No-op fuera de web.
  static void timerEnd() {}
}
