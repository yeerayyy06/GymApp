/// Notificaciones del navegador (Notifications API).
///
/// Fachada con import condicional: en web se usa la implementación real
/// (`notification_service_web.dart`, que depende de `dart:js_interop` y
/// `package:web`) y en el resto de plataformas (VM de tests, apps nativas)
/// un stub sin dependencias web que hace no-op. La API pública
/// ([WebNotificationService]) es idéntica en ambas.
library;

export 'notification_service_stub.dart'
    if (dart.library.js_interop) 'notification_service_web.dart';
