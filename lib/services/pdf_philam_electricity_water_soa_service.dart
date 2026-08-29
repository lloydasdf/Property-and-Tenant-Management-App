import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfPhilamElectricityWaterSoaService {
  // ---------- FORMATTERS ----------
  final DateFormat dateFmt = DateFormat('MMMM d, yyyy');
  final NumberFormat numberFmt = NumberFormat('#,##0.00', 'en_PH');

  // ---------- SANITIZER ----------
  String _sanitize(String input) {
    return input
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('₱', 'Php ');
  }

  String _intText(dynamic value) {
    if (value == null) return '0';
    if (value is int) return value.toString();
    if (value is double) return value.toInt().toString();
    return value.toString();
  }

  // ---------- PUBLIC API ----------
  Future<Uint8List> generate({
    required DateTime documentDate,
    required String recipient,
    required String subject,
    required List<Map<String, dynamic>> rows,
    required double totalAmount,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4, // ✅ LANDSCAPE
        margin: const pw.EdgeInsets.all(32),
        build: (_) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _header(),
              pw.SizedBox(height: 28),
              _metaSection(
                documentDate,
                _sanitize(recipient),
                _sanitize(subject),
              ),
              pw.SizedBox(height: 20),
              _table(rows),
              pw.SizedBox(height: 14),
              _total(totalAmount),
              pw.SizedBox(height: 28),
              _certification(),
              pw.SizedBox(height: 40),
              _signature(),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // ---------- HEADER ----------
  pw.Widget _header() {
    return pw.Center(
      child: pw.Column(
        children: [
          pw.Text(
            'LEVERIZALAND INCORPORATED',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 14,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Block 5, Lot 5, Marilag Subd., Zone 4',
            style: const pw.TextStyle(fontSize: 9),
          ),
          pw.Text(
            'Dasmarinas City, Cavite',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ],
      ),
    );
  }

  // ---------- META ----------
  pw.Widget _metaSection(
      DateTime date,
      String recipient,
      String subject,
      ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(dateFmt.format(date)),
        pw.SizedBox(height: 14),
        pw.Text('To: $recipient'),
        pw.SizedBox(height: 6),
        pw.Text('Re: $subject'),
      ],
    );
  }

  // ---------- TABLE ----------
  pw.Widget _table(List<Map<String, dynamic>> rows) {
    return pw.Table(
      border: pw.TableBorder.all(),
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      columnWidths: {
        0: const pw.FixedColumnWidth(60),  // Particulars
        1: const pw.FixedColumnWidth(35),  // Floor
        2: const pw.FixedColumnWidth(80),  // Period Covered
        3: const pw.FixedColumnWidth(80),  // Meter No. (NO BREAK)
        4: const pw.FixedColumnWidth(52),  // Previous
        5: const pw.FixedColumnWidth(52),  // Present
        6: const pw.FixedColumnWidth(75),  // Consumption
        7: const pw.FixedColumnWidth(75),  // Amount
        8: const pw.FixedColumnWidth(70),  // Due Date
      },
      children: [
        _tableHeader(),
        ...rows.map(_tableRow),
      ],
    );
  }

  pw.TableRow _tableHeader() {
    return pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.yellow),
      children: [
        _cellWrap('Particulars', bold: true),
        _cellWrap('Floor', bold: true),
        _cellWrap('Period Covered', bold: true),
        _cellNoBreak('Meter No.', bold: true),
        _cellWrap('Previous', bold: true, alignRight: true),
        _cellWrap('Present', bold: true, alignRight: true),
        _cellWrap('Consumption', bold: true, alignRight: true),
        _cellWrap('Amount (VAT Included)', bold: true, alignRight: true),
        _cellWrap('Due Date', bold: true),
      ],
    );
  }

  pw.TableRow _tableRow(Map<String, dynamic> row) {
    return pw.TableRow(
      children: [
        _cellWrap(_sanitize(row['particulars'])),
        _cellWrap(_sanitize(row['floor'])),
        _cellWrap(_sanitize(row['periodCovered'])),
        _cellNoBreak(_sanitize(row['meterNo'])), // ✅ NEVER BREAK

        _cellWrap(_intText(row['previous']), alignRight: true),
        _cellWrap(_intText(row['present']), alignRight: true),
        _cellWrap(_sanitize(row['consumption']), alignRight: true),

        _cellWrap(
          'Php ${numberFmt.format(row['amount'])}',
          alignRight: true,
        ),

        _cellWrap(dateFmt.format(row['dueDate'])),
      ],
    );
  }

  // ---------- TOTAL ----------
  pw.Widget _total(double amount) {
    return pw.Row(
      children: [
        pw.SizedBox(width: 360), // aligns under Amount column
        pw.Text(
          'Total: Php ${numberFmt.format(amount)}',
          style: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  // ---------- FOOTER ----------
  pw.Widget _certification() {
    return pw.Text(
      'I HEREBY CERTIFY that the above is true and correct.',
    );
  }

  pw.Widget _signature() {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'ALEXANDER ERIC R. LEVERIZA',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
        pw.Text('Corporate Secretary'),
      ],
    );
  }

  // ---------- CELLS ----------

  pw.Widget _cellWrap(
      String text, {
        bool bold = false,
        bool alignRight = false,
      }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: pw.Text(
        text,
        textAlign:
        alignRight ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight:
          bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  pw.Widget _cellNoBreak(
      String text, {
        bool bold = false,
        bool alignRight = false,
      }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: pw.Text(
        text,
        softWrap: false,
        textAlign:
        alignRight ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight:
          bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }
}
