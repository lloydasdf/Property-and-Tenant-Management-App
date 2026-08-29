import 'dart:typed_data';
import 'pdf_preview_impl.dart';

Future<void> previewPdf(
    Uint8List pdfData, {
      required String fileName,
    }) {
  return previewPdfImpl(
    pdfData,
    fileName: fileName,
  );
}
