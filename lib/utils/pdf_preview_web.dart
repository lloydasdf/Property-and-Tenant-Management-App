import 'dart:html' as html;
import 'dart:typed_data';

Future<void> previewPdfImpl(
    Uint8List pdfData, {
      required String fileName,
    }) async {
  final blob = html.Blob([pdfData], 'application/pdf');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.window.open(url, '_blank');
}
