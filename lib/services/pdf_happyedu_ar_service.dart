import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class PdfHappyEduArService {
  final dateFmt = DateFormat('MMMM d, yyyy');
  final currency =
  NumberFormat.currency(locale: 'en_PH', symbol: 'P', decimalDigits: 2);

  Future<Uint8List> generate({
    required String receivedFrom,
    required DateTime receiptDate,
    required List<Map<String, dynamic>> checks,
    required String signatoryName,
    required String signatoryTitle,
    required bool duplicate, // ✅ THIS FIXES THE ERROR
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) {
          return pw.Column(
            children: duplicate
                ? [
                    _receiptBlock(
                      receivedFrom,
                      receiptDate,
                      checks,
                      signatoryName,
                      signatoryTitle,
                    ),
                    pw.Divider(),
                    _receiptBlock(
                      receivedFrom,
                      receiptDate,
                      checks,
                      signatoryName,
                      signatoryTitle,
                    ),
                  ]
                : [
                    _receiptBlock(
                      receivedFrom,
                      receiptDate,
                      checks,
                      signatoryName,
                      signatoryTitle,
                    ),
                  ],
          );
        },
      ),
    );

    return pdf.save();
  }

  pw.Widget _header() {
    return pw.Center(
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text(
            'LEVERIZALAND INCORPORATED',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 14,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'ACKNOWLEDGEMENT RECEIPT',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _ackText(String receivedFrom) {
    return pw.Text(
      'I hereby ACKNOWLEDGE receipt from $receivedFrom the check(s) listed below:',
      textAlign: pw.TextAlign.left,
    );
  }

  pw.Widget _checksTable(List<Map<String, dynamic>> checks) {
    return pw.Table(
      border: pw.TableBorder.all(),
      columnWidths: {
        0: const pw.FlexColumnWidth(3),
        1: const pw.FlexColumnWidth(2),
        2: const pw.FlexColumnWidth(3),
        3: const pw.FlexColumnWidth(2),
      },
      children: [
        _tableHeader(),
        ...checks.map(_tableRow),
      ],
    );
  }

  pw.TableRow _tableHeader() {
    return pw.TableRow(
      children: [
        _cell('Bank / Check No.', bold: true),
        _cell('Date', bold: true),
        _cell('PERIOD COVERED', bold: true),
        _cell('Amount', bold: true),
      ],
    );
  }

  pw.TableRow _tableRow(Map<String, dynamic> row) {
    return pw.TableRow(
      children: [
        _cell(row['checkNo']),
        _cell(dateFmt.format(row['date'])),
        _cell(row['period']),
        _cell(currency.format(row['amount']), alignRight: true),
      ],
    );
  }

  pw.Widget _cell(
      String text, {
        bool bold = false,
        bool alignRight = false,
      }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  pw.Widget _signature(
      String name,
      String title,
      DateTime date,
      ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.Text(title),
        pw.SizedBox(height: 8),
        pw.Text('Date: ${dateFmt.format(date)}'),
      ],
    );
  }

  // New _receiptBlock method
  pw.Widget _receiptBlock(
    String receivedFrom,
    DateTime receiptDate,
    List<Map<String, dynamic>> checks,
    String signatoryName,
    String signatoryTitle,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _header(),
        pw.SizedBox(height: 24),
        _ackText(receivedFrom),
        pw.SizedBox(height: 16),
        _checksTable(checks),
        pw.SizedBox(height: 32),
        _signature(signatoryName, signatoryTitle, receiptDate),
      ],
    );
  }

  Future<void> print(Uint8List data) async {
    await Printing.layoutPdf(onLayout: (_) => data);
  }
}
