/// Compartir un archivo con la hoja de compartir del sistema (en iPhone:
/// "Guardar en Archivos", AirDrop, Mail...). En web usa la Web Share API;
/// devuelve [ShareOutcome.unavailable] si el navegador no la ofrece.
library;

export 'share_file_stub.dart' if (dart.library.js_interop) 'share_file_web.dart';

enum ShareOutcome { shared, cancelled, unavailable }
