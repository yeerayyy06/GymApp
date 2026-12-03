/// Implementación no-web de [WebNotificationService]: no hay Notifications
/// API, así que todo es no-op. Misma API pública que
/// `notification_service_web.dart`.
class WebNotificationService {
  static bool get isSupported => false;

  static String get permission => 'unsupported';

  /// Pide permiso (debe llamarse en respuesta a un user gesture).
  /// Devuelve true si queda granted. Fuera de web siempre es false.
  static Future<bool> requestPermission() async => false;

  /// Muestra una notificación si tenemos permiso y el documento NO
  /// está visible. Fuera de web no hace nada.
  static void show(String title, {String? body}) {}
}
