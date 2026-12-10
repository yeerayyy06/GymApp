/// Funciones de la app web instalada: modo sin conexión (service worker
/// propio, `web/sw.js`) y pantalla encendida (Screen Wake Lock).
///
/// Fachada con import condicional, como [AudioService]: en web la
/// implementación real (`pwa_service_web.dart`, con `package:web`) y en el
/// resto (VM de tests) un stub que no hace nada.
library;

export 'pwa_service_stub.dart'
    if (dart.library.js_interop) 'pwa_service_web.dart';
