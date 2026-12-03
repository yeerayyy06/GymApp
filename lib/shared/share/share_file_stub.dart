import 'share_file.dart';

Future<ShareOutcome> shareTextFile({
  required String fileName,
  required String content,
  String mimeType = 'application/json',
}) async =>
    ShareOutcome.unavailable;
