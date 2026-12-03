/// Pitidos del temporizador de descanso (Web Audio API).
///
/// Fachada con import condicional: en web se usa la implementación real
/// (`audio_service_web.dart`, que depende de `package:web`) y en el resto
/// de plataformas (VM de tests, apps nativas) un stub que hace no-op. La
/// API pública ([AudioService]) es idéntica en ambas.
library;

export 'audio_service_stub.dart'
    if (dart.library.js_interop) 'audio_service_web.dart';
