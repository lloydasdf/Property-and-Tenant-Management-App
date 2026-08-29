import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/pdf_philam_electricity_water_soa_service.dart';
import '../utils/pdf_preview.dart';

class PhilamSoaFormPage extends StatefulWidget {
  const PhilamSoaFormPage({super.key});

  @override
  State<PhilamSoaFormPage> createState() => _PhilamSoaFormPageState();
}

class _PhilamSoaFormPageState extends State<PhilamSoaFormPage> {
  final _formKey = GlobalKey<FormState>();

  final _recipientCtrl = TextEditingController(
    text: 'AIA PHILIPPINES LIFE AND GENERAL INSURANCE COMPANY, INC.',
  );

  final _subjectCtrl = TextEditingController(
    text:
    'Statement of Account (Meralco and Water November - December 2025)',
  );

  DateTime _documentDate = DateTime(2025, 12, 11);

  final List<_SoaRow> _rows = [];

  final DateFormat _dateFmt = DateFormat('MMMM d, yyyy');

  @override
  void initState() {
    super.initState();
    _addDefaultRows();
  }

  @override
  void dispose() {
    _recipientCtrl.dispose();
    _subjectCtrl.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  // ---------- DEFAULT ROWS ----------
  void _addDefaultRows() {
    _rows.addAll([
      _SoaRow(
        defaultParticulars: 'Electricity',
        defaultFloor: '2/F',
        defaultMeterNo: '112BAG221839',
        defaultPeriodCovered: 'Nov. 8 - Dec. 7, 2025',
        defaultDueDate: DateTime(2025, 12, 20),
      ),
      _SoaRow(
        defaultParticulars: 'Electricity',
        defaultFloor: '3/F',
        defaultMeterNo: '112BAG225210',
        defaultPeriodCovered: 'Nov. 8 - Dec. 7, 2025',
        defaultDueDate: DateTime(2025, 12, 20),
      ),
      _SoaRow(
        defaultParticulars: 'Water',
        defaultFloor: '2/F',
        defaultMeterNo: '110-81632-01',
        defaultPeriodCovered: 'Nov. 1 - Dec. 7, 2025',
        defaultDueDate: DateTime(2025, 12, 19),
      ),
      _SoaRow(
        defaultParticulars: 'Water',
        defaultFloor: '3/F',
        defaultMeterNo: '110-81633-01',
        defaultPeriodCovered: 'Nov. 1 - Dec. 7, 2025',
        defaultDueDate: DateTime(2025, 12, 19),
      ),
    ]);
  }

  double get _totalAmount {
    return _rows.fold(
      0,
          (sum, r) => sum + (r.amount ?? 0),
    );
  }

  Future<void> _pickDate({
    required DateTime initial,
    required void Function(DateTime) onSelected,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (picked != null) {
      onSelected(picked);
    }
  }

  Future<void> _onGenerate() async {
    if (!_formKey.currentState!.validate()) return;

    final service = PdfPhilamElectricityWaterSoaService();

    final pdfBytes = await service.generate(
      documentDate: _documentDate,
      recipient: _recipientCtrl.text.trim(),
      subject: _subjectCtrl.text.trim(),
      rows: _rows.map((r) => r.toMap()).toList(),
      totalAmount: _totalAmount,
    );

    final fileName =
        'Philam_Electricity_Water_SOA_${DateFormat('yyyy-MM-dd').format(_documentDate)}.pdf';

    await previewPdf(
      pdfBytes,
      fileName: fileName,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Philam SOA')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildHeaderSection(),
            const SizedBox(height: 24),
            _buildRowsSection(),
            const SizedBox(height: 24),
            _buildTotal(),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: _onGenerate,
              child: const Text('Preview PDF'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Document Date'),
          subtitle: Text(_dateFmt.format(_documentDate)),
          trailing: IconButton(
            icon: const Icon(Icons.calendar_today),
            onPressed: () => _pickDate(
              initial: _documentDate,
              onSelected: (d) => setState(() => _documentDate = d),
            ),
          ),
        ),
        TextFormField(
          controller: _recipientCtrl,
          decoration: const InputDecoration(labelText: 'Recipient'),
          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
        ),
        TextFormField(
          controller: _subjectCtrl,
          decoration: const InputDecoration(labelText: 'Subject'),
          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
        ),
      ],
    );
  }

  Widget _buildRowsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Billing Rows',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ..._rows.map((row) => _RowCard(row: row)),
      ],
    );
  }

  Widget _buildTotal() {
    return Padding(
      padding: const EdgeInsets.only(right: 90),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          'Total: ${_totalAmount.toStringAsFixed(2)}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

/* ============================
   INTERNAL ROW MODEL
============================ */

class _SoaRow {
  final particularsCtrl = TextEditingController();
  final floorCtrl = TextEditingController();
  final periodCtrl = TextEditingController();
  final meterCtrl = TextEditingController();

  double? previous;
  double? present;
  double? amount;

  DateTime dueDate = DateTime.now();

  _SoaRow({
    String? defaultParticulars,
    String? defaultFloor,
    String? defaultMeterNo,
    String? defaultPeriodCovered,
    DateTime? defaultDueDate,
  }) {
    if (defaultParticulars != null) particularsCtrl.text = defaultParticulars;
    if (defaultFloor != null) floorCtrl.text = defaultFloor;
    if (defaultMeterNo != null) meterCtrl.text = defaultMeterNo;
    if (defaultPeriodCovered != null) {
      periodCtrl.text = defaultPeriodCovered;
    }
    if (defaultDueDate != null) dueDate = defaultDueDate;
  }

  double get consumption {
    final p = previous ?? 0;
    final c = present ?? 0;
    return (c - p).clamp(0, double.infinity);
  }

  Map<String, dynamic> toMap() {
    final isWater =
    particularsCtrl.text.toLowerCase().contains('water');

    return {
      'particulars': particularsCtrl.text,
      'floor': floorCtrl.text,
      'periodCovered': periodCtrl.text,
      'meterNo': meterCtrl.text,
      'previous': previous ?? 0,
      'present': present ?? 0,
      'consumption':
      '${consumption.toStringAsFixed(0)}${isWater ? 'cu.m.' : 'kWh'}',
      'amount': amount ?? 0,
      'dueDate': dueDate,
    };
  }

  void dispose() {
    particularsCtrl.dispose();
    floorCtrl.dispose();
    periodCtrl.dispose();
    meterCtrl.dispose();
  }
}

/* ============================
   ROW CARD
============================ */

class _RowCard extends StatelessWidget {
  final _SoaRow row;

  const _RowCard({required this.row});

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('MMMM d, yyyy');

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextFormField(
              controller: row.particularsCtrl,
              decoration:
              const InputDecoration(labelText: 'Particulars'),
              validator: (v) =>
              v == null || v.isEmpty ? 'Required' : null,
            ),
            TextFormField(
              controller: row.floorCtrl,
              decoration: const InputDecoration(labelText: 'Floor'),
            ),
            TextFormField(
              controller: row.periodCtrl,
              decoration:
              const InputDecoration(labelText: 'Period Covered'),
            ),
            TextFormField(
              controller: row.meterCtrl,
              decoration: const InputDecoration(labelText: 'Meter No.'),
            ),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    decoration:
                    const InputDecoration(labelText: 'Previous'),
                    keyboardType: TextInputType.number,
                    onChanged: (v) =>
                    row.previous = double.tryParse(v),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    decoration:
                    const InputDecoration(labelText: 'Present'),
                    keyboardType: TextInputType.number,
                    onChanged: (v) =>
                    row.present = double.tryParse(v),
                  ),
                ),
              ],
            ),
            TextFormField(
              decoration:
              const InputDecoration(labelText: 'Amount'),
              keyboardType: TextInputType.number,
              onChanged: (v) =>
              row.amount = double.tryParse(v),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Due Date'),
              subtitle: Text(dateFmt.format(row.dueDate)),
              trailing: const Icon(Icons.calendar_today),
            ),
          ],
        ),
      ),
    );
  }
}
