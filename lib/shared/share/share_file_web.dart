import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'share_file.dart';

/// Abre la hoja de compartir con [content] como archivo [fileName].
///
/// Debe llamarse desde el manejador de un toque sin esperas previas
/// largas: Safari solo permite compartir durante el gesto del usuario.
Future<ShareOutcome> shareTextFile({
  required String fileName,
  required String content,
  String mimeType = 'application/json',
}) async {
  try {
    final navigator = web.window.navigator;
    if (!navigator.has('share') || !navigator.has('canShare')) {
      return ShareOutcome.unavailable;
    }
    final file = web.File(
      <JSAny>[content.toJS].toJS,
      fileName,
      web.FilePropertyBag(type: mimeType),
    );
    final data = web.ShareData(files: <web.File>[file].toJS, title: fileName);
    if (!navigator.canShare(data)) return ShareOutcome.unavailable;
    await navigator.share(data).toDart;
    return ShareOutcome.shared;
  } catch (e) {
    // El usuario cerró la hoja: no es un error.
    if (e.toString().contains('AbortError')) return ShareOutcome.cancelled;
    return ShareOutcome.unavailable;
  }
}

/// Como [shareTextFile], con el contenido en bytes (p. ej. una imagen PNG).
Future<ShareOutcome> shareBinaryFile({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  try {
    final navigator = web.window.navigator;
    if (!navigator.has('share') || !navigator.has('canShare')) {
      return ShareOutcome.unavailable;
    }
    final file = web.File(
      <JSAny>[bytes.toJS].toJS,
      fileName,
      web.FilePropertyBag(type: mimeType),
    );
    final data = web.ShareData(files: <web.File>[file].toJS);
    if (!navigator.canShare(data)) return ShareOutcome.unavailable;
    await navigator.share(data).toDart;
    return ShareOutcome.shared;
  } catch (e) {
    if (e.toString().contains('AbortError')) return ShareOutcome.cancelled;
    return ShareOutcome.unavailable;
  }
}
