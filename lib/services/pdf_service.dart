import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class PdfService {
  // Use 'P' for PDF safety, but allow overriding if a font is loaded later
  final currency = NumberFormat.currency(locale: 'en_PH', symbol: 'P', decimalDigits: 2);
  final dateFmt = DateFormat('MMMM d, yyyy');

  Future<Uint8List> generateStatementOfAccount({
    required String tenantName,
    required String unitName,
    required List<Map<String, dynamic>> unpaidInvoices,
    required double totalDue,
    String companyName = "LEVERIZALAND INC.",
    String companyAddress = "B5 L5 Marilag Subd. Zone 1, Dasmariñas City, Cavite",
    String bankDetails = "",
    bool showBankDetails = true,
    bool includeAssignatory = true,
    String signatoryName = 'Alexander Eric R. Leveriza',
    String signatoryPosition = 'Lessor',
    bool includeESign = false,
    Uint8List? signatureImageBytes,
    DateTime? statementDate,
    String? statementDateText,
  }) async {
    final pdf = pw.Document();
    final documentDateText = statementDateText != null
        ? statementDateText.trim()
        : dateFmt.format(statementDate ?? DateTime.now());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            _buildHeader(companyName, companyAddress),
            pw.SizedBox(height: 20),
            _buildTenantInfo(tenantName, unitName, documentDateText),
            pw.SizedBox(height: 30),
            _buildInvoiceTable(unpaidInvoices),
            pw.SizedBox(height: 20),
            _buildTotal(totalDue),
            pw.SizedBox(height: 14),
            _buildCertificationBlock(
              includeAssignatory,
              signatoryName,
              signatoryPosition,
              includeESign,
              signatureImageBytes,
            ),
            pw.Spacer(),
            _buildFooter(
              companyName,
              bankDetails,
              showBankDetails,
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  pw.Widget _buildHeader(String name, String address) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: double.infinity,
          height: 30,
          child: pw.FittedBox(
            alignment: pw.Alignment.centerLeft,
            child: pw.Text(
              name,
              style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue900
              ),
            ),
          ),
        ),
        pw.SizedBox(height: 4),
        if (address.trim().isNotEmpty)
          pw.Text(address, style: const pw.TextStyle(fontSize: 10)),
        pw.Divider(thickness: 1),
        pw.Center(
          child: pw.Text(
            "STATEMENT OF ACCOUNT",
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 10),
      ],
    );
  }

  pw.Widget _buildTenantInfo(String tenantName, String unitName, String dateText) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text("Bill To:", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.Text(tenantName, style: const pw.TextStyle(fontSize: 14)),
            pw.Text("Unit: $unitName"),
          ],
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text("Date: $dateText"),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildInvoiceTable(List<Map<String, dynamic>> invoices) {
    final headers = ['Due Date', 'Description', 'Amount Due'];

    final data = invoices.map((inv) {
      final hasCustomDateText = inv.containsKey('due_date_text');
      final dueDateText = inv['due_date_text']?.toString().trim();
      final dueDate = inv['due_date'];
      final date = hasCustomDateText
          ? (dueDateText?.isNotEmpty == true ? dueDateText! : '-')
          : dueDate != null && dueDate.toString().trim().isNotEmpty
              ? dateFmt.format(DateTime.parse(dueDate.toString()))
              : '-';

      final desc = inv['category'] ?? inv['description'] ?? 'Other';

      final amount = currency.format(inv['balance'] ?? inv['amount_due'] ?? 0);
      return [date, desc, amount];
    }).toList();

    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: data,
      border: null,
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.blue700),
      cellHeight: 30,
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerRight,
      },
    );
  }

  pw.Widget _buildTotal(double total) {
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text("TOTAL OUTSTANDING:  ", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(
            currency.format(total),
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.red),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildFooter(
    String companyName,
    String bankDetails,
    bool showBankDetails,
  ) {
    if (!showBankDetails) {
      return pw.SizedBox.shrink();
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Divider(thickness: 1),
        pw.Text("Please make checks payable to $companyName", style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 4),
        pw.Text(bankDetails, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700), textAlign: pw.TextAlign.center),
      ],
    );
  }

  pw.Widget _buildCertificationBlock(
    bool includeAssignatory,
    String signatoryName,
    String signatoryPosition,
    bool includeESign,
    Uint8List? signatureImageBytes,
  ) {
    final signatureImage =
        includeESign && signatureImageBytes != null ? pw.MemoryImage(signatureImageBytes) : null;

    if (!includeAssignatory) {
      return pw.Align(
        alignment: pw.Alignment.centerLeft,
        child: pw.Text(
          'This is System Generated document. Signature is not required.',
          style: const pw.TextStyle(fontSize: 10),
        ),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'I hereby CERTIFY the above are correct.',
          style: const pw.TextStyle(fontSize: 10),
        ),
        pw.SizedBox(height: 8),
        pw.Stack(
          alignment: pw.Alignment.bottomLeft,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(height: 30),
                pw.Text(
                  signatoryName.toUpperCase(),
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
                ),
                if (signatoryPosition.trim().isNotEmpty)
                  pw.Text(signatoryPosition, style: const pw.TextStyle(fontSize: 10)),
              ],
            ),
            if (signatureImage != null)
              pw.Positioned(
                bottom: -6,
                left: 30,
                child: pw.Image(signatureImage, width: 62),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> printOrSharePdf(Uint8List pdfData, String fileName) async {
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfData,
      name: fileName,
    );
  }
}
