import 'dart:typed_data';

import 'share_file.dart';

Future<ShareOutcome> shareTextFile({
  required String fileName,
  required String content,
  String mimeType = 'application/json',
}) async =>
    ShareOutcome.unavailable;

Future<ShareOutcome> shareBinaryFile({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async =>
    ShareOutcome.unavailable;
