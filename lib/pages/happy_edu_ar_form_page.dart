import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/pdf_happyedu_ar_service.dart';
import '../utils/pdf_preview.dart';

class HappyEduArFormPage extends StatefulWidget {
  const HappyEduArFormPage({super.key});

  @override
  State<HappyEduArFormPage> createState() => _HappyEduArFormPageState();
}

class _HappyEduArFormPageState extends State<HappyEduArFormPage> {
  final _formKey = GlobalKey<FormState>();

  final _dateFmt = DateFormat('MMMM d, yyyy');
  final _periodFmt = DateFormat('MMMM yyyy');
  final _fileDateFmt = DateFormat('yyyy-MM-dd');

  bool _printDuplicate = true;

  final TextEditingController _receivedFromController =
  TextEditingController(text: 'HAPPYEDU CORP.');
  DateTime _receiptDate = DateTime.now();

  final TextEditingController _signatoryNameController =
  TextEditingController(text: 'ALEXANDER ERIC R. LEVERIZA');
  final TextEditingController _signatoryTitleController =
  TextEditingController(text: 'Corporate Secretary');

  final List<_CheckRowData> _checks = [
    _CheckRowData(
      defaultPeriod: DateFormat('MMMM yyyy').format(DateTime.now()),
    ),
  ];

  @override
  void dispose() {
    _receivedFromController.dispose();
    _signatoryNameController.dispose();
    _signatoryTitleController.dispose();
    for (final c in _checks) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Happy Edu – Acknowledgement Receipt'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _sectionTitle('Receipt Information'),
            _textField(
              label: 'Received From',
              controller: _receivedFromController,
              required: true,
            ),
            _dateField(
              label: 'Receipt Date',
              value: _receiptDate,
              onPick: (d) => setState(() => _receiptDate = d),
            ),
            const SizedBox(height: 24),
            _sectionTitle('Check Details'),
            ..._buildCheckRows(),
            _addCheckButton(),
            const SizedBox(height: 24),
            _sectionTitle('Signatory'),
            _textField(
              label: 'Name',
              controller: _signatoryNameController,
              required: true,
            ),
            _textField(
              label: 'Title',
              controller: _signatoryTitleController,
              required: true,
            ),
            const SizedBox(height: 32),
            SwitchListTile(
              title: const Text('Print duplicate copy (top & bottom)'),
              value: _printDuplicate,
              onChanged: (v) => setState(() => _printDuplicate = v),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Preview PDF'),
              onPressed: _onGenerate,
            ),
          ],
        ),
      ),
    );
  }

  // ---------- UI HELPERS ----------

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    );
  }

  Widget _textField({
    required String label,
    required TextEditingController controller,
    bool required = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: required
            ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
            : null,
      ),
    );
  }

  Widget _dateField({
    required String label,
    required DateTime value,
    required ValueChanged<DateTime> onPick,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (picked != null) onPick(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label),
          child: Text(_dateFmt.format(value)),
        ),
      ),
    );
  }

  List<Widget> _buildCheckRows() {
    return List.generate(_checks.length, (index) {
      final row = _checks[index];
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              _textField(label: 'Bank / Check No.', controller: row.checkNo),
              _dateField(
                label: 'Check Date',
                value: row.date,
                onPick: (d) => setState(() => row.date = d),
              ),
              _textField(label: 'Period Covered', controller: row.period),
              _textField(label: 'Amount', controller: row.amount),
              if (_checks.length > 1)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      setState(() {
                        row.dispose();
                        _checks.removeAt(index);
                      });
                    },
                    child: const Text('Remove'),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }

  Widget _addCheckButton() {
    return TextButton.icon(
      icon: const Icon(Icons.add),
      label: const Text('Add another check'),
      onPressed: () => setState(
            () => _checks.add(
          _CheckRowData(
            defaultPeriod: _periodFmt.format(DateTime.now()),
          ),
        ),
      ),
    );
  }

  // ---------- ACTION ----------

  Future<void> _onGenerate() async {
    if (!_formKey.currentState!.validate()) return;

    final service = PdfHappyEduArService();

    final checks = _checks.map((c) {
      return {
        'checkNo': c.checkNo.text,
        'date': c.date,
        'period': c.period.text,
        'amount': double.tryParse(c.amount.text) ?? 0,
      };
    }).toList();

    final Uint8List pdfData = await service.generate(
      receivedFrom: _receivedFromController.text,
      receiptDate: _receiptDate,
      checks: checks,
      signatoryName: _signatoryNameController.text,
      signatoryTitle: _signatoryTitleController.text,
      duplicate: _printDuplicate,
    );

    // ---------- DYNAMIC FILENAME (Happy Edu only) ----------
    final rawCheckNo =
    _checks.isNotEmpty ? _checks.first.checkNo.text.trim() : '';

    final safeCheckNo = rawCheckNo.isNotEmpty
        ? rawCheckNo.replaceAll(RegExp(r'\s+'), '_')
        : 'NO_CHECK';

    final fileName =
        'AR_HappyEdu_${_fileDateFmt.format(_receiptDate)}_$safeCheckNo.pdf';

    await previewPdf(
      pdfData,
      fileName: fileName,
    );
  }
}

// ---------- INTERNAL MODEL ----------

class _CheckRowData {
  final TextEditingController checkNo;
  final TextEditingController period;
  final TextEditingController amount;
  DateTime date;

  _CheckRowData({
    String defaultPeriod = '',
    String defaultAmount = '31500',
  })  : checkNo = TextEditingController(),
        period = TextEditingController(text: defaultPeriod),
        amount = TextEditingController(text: defaultAmount),
        date = DateTime.now();

  void dispose() {
    checkNo.dispose();
    period.dispose();
    amount.dispose();
  }
}
