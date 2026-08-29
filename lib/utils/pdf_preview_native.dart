import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

Future<void> previewPdfImpl(
    Uint8List pdfData, {
      required String fileName,
    }) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');

  await file.writeAsBytes(pdfData);
  await OpenFilex.open(file.path);
}
