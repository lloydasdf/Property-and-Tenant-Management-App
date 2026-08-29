import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/pdf_southland_water_soa_service.dart';
import '../utils/pdf_preview.dart';

class SouthlandWaterSoaFormPage extends StatefulWidget {
  const SouthlandWaterSoaFormPage({super.key});

  @override
  State<SouthlandWaterSoaFormPage> createState() =>
      _SouthlandWaterSoaFormPageState();
}

class _SouthlandWaterSoaFormPageState
    extends State<SouthlandWaterSoaFormPage> {
  final _formKey = GlobalKey<FormState>();

  final DateFormat dateFmt = DateFormat('MMMM d, yyyy');
  final DateFormat monthYearFmt = DateFormat('MMMM yyyy');
  final DateFormat shortMonthYearFmt = DateFormat('MMMyyyy');

  DateTime _date = DateTime.now();
  final TextEditingController _billedToController =
  TextEditingController();

  bool _duplicate = false;

  final List<_WaterRow> _rows = [];

  // ---------- COMPUTED GRAND TOTAL ----------
  double get _grandTotal =>
      _rows.fold(0, (sum, r) => sum + r.total);

  // ---------- PREVIOUS MONTH ----------
  String get _previousMonthLabel {
    final now = DateTime.now();
    final prev = DateTime(now.year, now.month - 1);
    return monthYearFmt.format(prev);
  }

  // ---------- ADD ROW ----------
  void _addRow() {
    setState(() {
      _rows.add(_WaterRow(defaultDateCovered: _previousMonthLabel));
    });
  }

  // ---------- DATE COVERED SUFFIX ----------
  String _buildDateCoveredSuffix() {
    final seen = <String>{};
    final result = <String>[];

    for (final row in _rows) {
      final raw = row.dateCovered.text.trim();
      if (raw.isEmpty) continue;

      try {
        final parsed = DateFormat('MMMM yyyy').parse(raw);
        final formatted = shortMonthYearFmt.format(parsed);

        if (seen.add(formatted)) {
          result.add(formatted);
        }
      } catch (_) {
        final safe = raw.replaceAll(RegExp(r'\s+'), '');
        if (seen.add(safe)) {
          result.add(safe);
        }
      }
    }

    return result.isNotEmpty ? result.join('_') : 'NO_PERIOD';
  }

  // ---------- GENERATE PDF ----------
  Future<void> _generatePdf() async {
    if (!_formKey.currentState!.validate()) return;

    if (_rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one billing row'),
        ),
      );
      return;
    }

    final firstRow = _rows.first;

    final waterRate =
        double.tryParse(firstRow.waterRate.text) ?? 0;
    final stpRate =
        double.tryParse(firstRow.stpRate.text) ?? 0;

    final service = PdfSouthlandWaterSoaService();

    final pdfBytes = await service.generate(
      date: _date,
      billedTo: _billedToController.text,
      rows: _rows.map((r) => r.toMap()).toList(),
      totalAmount: _grandTotal,
      waterRatePerCum: waterRate,
      stpRatePerCum: stpRate,
      duplicate: _duplicate,
    );

    // ---------- DYNAMIC FILENAME ----------
    final billedToSafe = _billedToController.text
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');

    final periodSuffix = _buildDateCoveredSuffix();

    final fileName =
        '${billedToSafe}_Water_STP_SOA_$periodSuffix.pdf';

    await previewPdf(
      pdfBytes,
      fileName: fileName,
    );
  }

  @override
  void dispose() {
    _billedToController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Southland Water SOA'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListTile(
              title: const Text('Date'),
              subtitle: Text(dateFmt.format(_date)),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) {
                  setState(() => _date = picked);
                }
              },
            ),

            TextFormField(
              controller: _billedToController,
              decoration:
              const InputDecoration(labelText: 'Billed To'),
              validator: (v) =>
              v == null || v.isEmpty ? 'Required' : null,
            ),

            const SizedBox(height: 16),

            SwitchListTile(
              title: const Text('Print duplicate copy'),
              value: _duplicate,
              onChanged: (v) => setState(() => _duplicate = v),
            ),

            const Divider(height: 32),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Billing Rows',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                ElevatedButton(
                  onPressed: _addRow,
                  child: const Text('Add Row'),
                ),
              ],
            ),

            const SizedBox(height: 8),

            ..._rows.asMap().entries.map((entry) {
              final index = entry.key;
              final row = entry.value;

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      _rowField(row.dateCovered, 'Date Covered'),

                      _rowNumberField(
                        row.initialReading,
                        'Initial Reading',
                        onChanged: (_) =>
                            setState(row.recompute),
                      ),

                      _rowNumberField(
                        row.endReading,
                        'End Reading',
                        onChanged: (_) =>
                            setState(row.recompute),
                      ),

                      _rowReadOnly(
                        row.consumption,
                        'Consumption (cu.m.)',
                      ),

                      _rowNumberField(
                        row.waterRate,
                        'Water Rate (per cu.m.)',
                        onChanged: (_) =>
                            setState(row.recompute),
                      ),

                      _rowNumberField(
                        row.stpRate,
                        'STP Rate (per cu.m.)',
                        onChanged: (_) =>
                            setState(row.recompute),
                      ),

                      _rowReadOnly(row.waterBill, 'Water Bill'),
                      _rowReadOnly(row.stpBill, 'STP Bill'),

                      _rowNumberField(row.vat, 'VAT'),

                      const SizedBox(height: 8),

                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'Row Total: P ${row.total.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      TextButton(
                        onPressed: () {
                          setState(() => _rows.removeAt(index));
                        },
                        child: const Text('Remove Row'),
                      ),
                    ],
                  ),
                ),
              );
            }),

            const Divider(height: 32),

            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'TOTAL: P ${_grandTotal.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            const SizedBox(height: 24),

            ElevatedButton.icon(
              onPressed: _generatePdf,
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Preview PDF'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- FIELD HELPERS ----------
  Widget _rowField(
      TextEditingController controller,
      String label,
      ) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      validator: (v) =>
      v == null || v.isEmpty ? 'Required' : null,
    );
  }

  Widget _rowNumberField(
      TextEditingController controller,
      String label, {
        ValueChanged<String>? onChanged,
      }) {
    return TextFormField(
      controller: controller,
      keyboardType:
      const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      validator: (v) =>
      v == null || double.tryParse(v) == null
          ? 'Invalid number'
          : null,
      onChanged: onChanged,
    );
  }

  Widget _rowReadOnly(
      TextEditingController controller,
      String label,
      ) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      decoration: InputDecoration(labelText: label),
    );
  }
}

// ---------- INTERNAL ROW MODEL ----------
class _WaterRow {
  _WaterRow({required String defaultDateCovered}) {
    dateCovered.text = defaultDateCovered;
    recompute();
  }

  final TextEditingController dateCovered =
  TextEditingController();

  final TextEditingController initialReading =
  TextEditingController(text: '0');
  final TextEditingController endReading =
  TextEditingController(text: '0');

  final TextEditingController consumption =
  TextEditingController(text: '0');

  final TextEditingController waterRate =
  TextEditingController(text: '65');
  final TextEditingController stpRate =
  TextEditingController(text: '25');

  final TextEditingController waterBill =
  TextEditingController(text: '0');
  final TextEditingController stpBill =
  TextEditingController(text: '0');

  final TextEditingController vat =
  TextEditingController(text: '0');

  void recompute() {
    final start =
        double.tryParse(initialReading.text) ?? 0;
    final end =
        double.tryParse(endReading.text) ?? 0;

    final cons = (end - start).clamp(0, double.infinity);
    consumption.text = cons.toStringAsFixed(2);

    final wr = double.tryParse(waterRate.text) ?? 0;
    final sr = double.tryParse(stpRate.text) ?? 0;

    waterBill.text = (cons * wr).toStringAsFixed(2);
    stpBill.text = (cons * sr).toStringAsFixed(2);
  }

  double get total =>
      (double.tryParse(waterBill.text) ?? 0) +
          (double.tryParse(stpBill.text) ?? 0) +
          (double.tryParse(vat.text) ?? 0);

  Map<String, dynamic> toMap() {
    return {
      'dateCovered': dateCovered.text,
      'initialReading': initialReading.text,
      'endReading': endReading.text,
      'consumption': consumption.text,
      'waterBill': double.tryParse(waterBill.text) ?? 0,
      'stpBill': double.tryParse(stpBill.text) ?? 0,
      'vat': double.tryParse(vat.text) ?? 0,
      'total': total,
    };
  }
}
