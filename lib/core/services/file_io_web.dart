import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Abre el selector de archivos del navegador y devuelve el contenido del
/// archivo elegido como texto (UTF-8), o null si el usuario cancela.
///
/// Usa un `<input type="file">` oculto. Debe llamarse directamente desde el
/// manejador de un gesto del usuario (onTap/onPressed), SIN `await` previos:
/// los navegadores (Safari en especial) solo abren el selector durante la
/// activación del gesto. La cancelación se detecta con el evento `cancel`
/// del input (Chrome 113+, Safari 16.4+, Firefox 91+); en navegadores más
/// antiguos, si se cancela, el Future no se completa.
Future<String?> pickTextFile({String accept = '.json,application/json'}) {
  final completer = Completer<String?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept;
  // Fuera de la vista pero en el DOM: iOS Safari no abre inputs desconectados.
  input.style
    ..position = 'fixed'
    ..left = '-10000px'
    ..top = '0'
    ..opacity = '0';
  web.document.body?.appendChild(input);

  void finish(String? text) {
    if (!completer.isCompleted) completer.complete(text);
    input.remove();
  }

  void fail(Object error) {
    if (!completer.isCompleted) completer.completeError(error);
    input.remove();
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      final files = input.files;
      if (files == null || files.length == 0) {
        finish(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        finish(null);
        return;
      }
      file.text().toDart.then(
            (text) => finish(text.toDart),
            onError: (Object error) => fail(error),
          );
    }).toJS,
  );
  input.addEventListener('cancel', ((web.Event _) => finish(null)).toJS);

  input.click();
  return completer.future;
}
