/// Guardar y abrir archivos de texto (copias de seguridad, CSV).
///
/// [saveTextFile] usa `file_saver`, igual que la exportación CSV: en web
/// descarga el archivo (Blob + enlace `download`) y en apps nativas lo
/// guarda en la carpeta de documentos.
///
/// [pickTextFile] se resuelve con import condicional: en web abre el
/// selector de archivos del navegador (`file_io_web.dart`); en el resto de
/// plataformas (VM de tests incluida) devuelve null (`file_io_stub.dart`).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';

export 'file_io_stub.dart' if (dart.library.js_interop) 'file_io_web.dart';

/// Guarda [content] (UTF-8) como un archivo llamado [fileName] (con
/// extensión, p. ej. `gym-tracker-backup-2026-12-03.json`).
///
/// En web dispara la descarga del navegador. Lanza si `file_saver` falla.
Future<void> saveTextFile({
  required String fileName,
  required String content,
  String mimeType = 'application/json',
}) async {
  final dot = fileName.lastIndexOf('.');
  final hasExtension = dot > 0 && dot < fileName.length - 1;
  await FileSaver.instance.saveFile(
    name: hasExtension ? fileName.substring(0, dot) : fileName,
    bytes: Uint8List.fromList(utf8.encode(content)),
    ext: hasExtension ? fileName.substring(dot + 1) : '',
    mimeType: MimeType.custom,
    customMimeType: mimeType,
  );
}

/// Como [saveTextFile], con el contenido en bytes (p. ej. una imagen PNG).
Future<void> saveBinaryFile({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final dot = fileName.lastIndexOf('.');
  final hasExtension = dot > 0 && dot < fileName.length - 1;
  await FileSaver.instance.saveFile(
    name: hasExtension ? fileName.substring(0, dot) : fileName,
    bytes: bytes,
    ext: hasExtension ? fileName.substring(dot + 1) : '',
    mimeType: MimeType.custom,
    customMimeType: mimeType,
  );
}
