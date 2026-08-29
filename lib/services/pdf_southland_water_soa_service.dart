import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class PdfSouthlandWaterSoaService {
  // ---------- FORMATTERS ----------
  final DateFormat dateFmt = DateFormat('MMMM d, yyyy');
  final NumberFormat currency =
  NumberFormat.currency(locale: 'en_PH', symbol: 'P', decimalDigits: 2);

  // ---------- PUBLIC API ----------
  Future<Uint8List> generate({
    required DateTime date,
    required String billedTo,
    required List<Map<String, dynamic>> rows,
    required double totalAmount,

    // 🔥 NEW (explicit, required)
    required double waterRatePerCum,
    required double stpRatePerCum,

    required bool duplicate,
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
              _documentBlock(
                date: date,
                billedTo: billedTo,
                rows: rows,
                totalAmount: totalAmount,
                waterRatePerCum: waterRatePerCum,
                stpRatePerCum: stpRatePerCum,
              ),
              pw.Divider(),
              _documentBlock(
                date: date,
                billedTo: billedTo,
                rows: rows,
                totalAmount: totalAmount,
                waterRatePerCum: waterRatePerCum,
                stpRatePerCum: stpRatePerCum,
              ),
            ]
                : [
              _documentBlock(
                date: date,
                billedTo: billedTo,
                rows: rows,
                totalAmount: totalAmount,
                waterRatePerCum: waterRatePerCum,
                stpRatePerCum: stpRatePerCum,
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // ---------- DOCUMENT BLOCK ----------
  pw.Widget _documentBlock({
    required DateTime date,
    required String billedTo,
    required List<Map<String, dynamic>> rows,
    required double totalAmount,
    required double waterRatePerCum,
    required double stpRatePerCum,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _header(),
        pw.SizedBox(height: 24),
        _metaSection(date, billedTo),
        pw.SizedBox(height: 16),
        _table(
          rows,
          waterRatePerCum,
          stpRatePerCum,
        ),
        pw.SizedBox(height: 12),
        _totalSection(totalAmount),
        pw.SizedBox(height: 24),
        _certificationSection(),
        pw.SizedBox(height: 32),
        _signatureSection(),
      ],
    );
  }

  // ---------- HEADER ----------
  pw.Widget _header() {
    return pw.Center(
      child: pw.Column(
        children: [
          pw.Text(
            'SOUTHLAND PRIME PROPERTIES',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 12,
            ),
          ),
          pw.Text(
            'AND DEVELOPMENT CORP.',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 12,
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'STATEMENT OF ACCOUNT',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  // ---------- META SECTION ----------
  pw.Widget _metaSection(DateTime date, String billedTo) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Date: ${dateFmt.format(date)}'),
        pw.SizedBox(height: 6),
        pw.Text('To: $billedTo'),
        pw.SizedBox(height: 6),
        pw.Text(
          'RE: WATER AND STP BILLING',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }

  // ---------- TABLE ----------
  pw.Widget _table(
      List<Map<String, dynamic>> rows,
      double waterRatePerCum,
      double stpRatePerCum,
      ) {
    return pw.Table(
      border: pw.TableBorder.all(),
      columnWidths: {
        0: const pw.FlexColumnWidth(2),
        1: const pw.FlexColumnWidth(1.5),
        2: const pw.FlexColumnWidth(1.5),
        3: const pw.FlexColumnWidth(1.5),
        4: const pw.FlexColumnWidth(2),
        5: const pw.FlexColumnWidth(2),
        6: const pw.FlexColumnWidth(1.5),
        7: const pw.FlexColumnWidth(2),
      },
      children: [
        _tableHeader(waterRatePerCum, stpRatePerCum),
        ...rows.map(_tableRow),
      ],
    );
  }

  pw.TableRow _tableHeader(
      double waterRatePerCum,
      double stpRatePerCum,
      ) {
    return pw.TableRow(
      children: [
        _cell('Date Covered', bold: true),
        _cell('Initial Reading', bold: true),
        _cell('End Reading', bold: true),
        _cell('Consumption\n(cu.m.)', bold: true),
        _cell(
          'Water Bill\n(${currency.format(waterRatePerCum)}/cu.m.)',
          bold: true,
        ),
        _cell(
          'STP Bill\n(${currency.format(stpRatePerCum)}/cu.m.)',
          bold: true,
        ),
        _cell('VAT', bold: true),
        _cell('Total Amount', bold: true),
      ],
    );
  }

  pw.TableRow _tableRow(Map<String, dynamic> row) {
    return pw.TableRow(
      children: [
        _cell(row['dateCovered']),
        _cell(row['initialReading']),
        _cell(row['endReading']),
        _cell(row['consumption']),
        _cell(currency.format(row['waterBill']), alignRight: true),
        _cell(currency.format(row['stpBill']), alignRight: true),
        _cell(currency.format(row['vat']), alignRight: true),
        _cell(currency.format(row['total']), alignRight: true),
      ],
    );
  }

  // ---------- TOTAL ----------
  pw.Widget _totalSection(double totalAmount) {
    return pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text(
        'TOTAL   ${currency.format(totalAmount)}',
        style: pw.TextStyle(
          fontWeight: pw.FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }

  // ---------- CERTIFICATION ----------
  pw.Widget _certificationSection() {
    return pw.Text(
      'I HEREBY CERTIFY that the above are true and correct.',
    );
  }

  // ---------- SIGNATURE ----------
  pw.Widget _signatureSection() {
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

  // ---------- CELL ----------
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
          fontSize: 8,
        ),
      ),
    );
  }

  // ---------- PRINT ----------
  Future<void> print(Uint8List data) async {
    await Printing.layoutPdf(onLayout: (_) => data);
  }
}
