import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum LeaseSortOption { tenantNameAZ, tenantNameZA, dueDateEarliest, dueDateLatest }

class GenerateInvoicesDialog extends StatefulWidget {
  final List<Map<String, dynamic>> leasesToInvoice;

  const GenerateInvoicesDialog({super.key, required this.leasesToInvoice});

  @override
  State<GenerateInvoicesDialog> createState() => _GenerateInvoicesDialogState();
}

class _GenerateInvoicesDialogState extends State<GenerateInvoicesDialog> {
  final supabase = Supabase.instance.client;
  late Set<dynamic> _selectedLeaseIds;
  bool _isGenerating = false;
  LeaseSortOption _sortOption = LeaseSortOption.tenantNameAZ;

  @override
  void initState() {
    super.initState();
    _selectedLeaseIds = widget.leasesToInvoice
        .where((lease) => !(lease['has_invoice'] as bool))
        .map((lease) => lease['id'])
        .toSet();
  }

  List<Map<String, dynamic>> get _sortedLeases {
    final leases = List<Map<String, dynamic>>.from(widget.leasesToInvoice);
    leases.sort((a, b) {
      switch (_sortOption) {
        case LeaseSortOption.tenantNameAZ:
          return _tenantName(a).compareTo(_tenantName(b));
        case LeaseSortOption.tenantNameZA:
          return _tenantName(b).compareTo(_tenantName(a));
        case LeaseSortOption.dueDateEarliest:
          return _leaseDueDate(a).compareTo(_leaseDueDate(b));
        case LeaseSortOption.dueDateLatest:
          return _leaseDueDate(b).compareTo(_leaseDueDate(a));
      }
    });
    return leases;
  }

  String _tenantName(Map<String, dynamic> lease) {
    return (lease['tenants']?['name'] ?? 'Unknown Tenant').toString().toLowerCase();
  }

  DateTime _leaseDueDate(Map<String, dynamic> lease) {
    final raw = lease['invoice_due_date']?.toString();
    return DateTime.tryParse(raw ?? '') ?? DateTime(2100);
  }

  Future<void> _confirmAndGenerate() async {
    setState(() => _isGenerating = true);

    try {
      final selectedLeases = widget.leasesToInvoice
          .where((lease) => _selectedLeaseIds.contains(lease['id']))
          .toList();

      if (selectedLeases.isEmpty) {
        if (mounted) Navigator.pop(context, 0);
        return;
      }

      final now = DateTime.now();

      final newInvoices = selectedLeases
          .map((lease) => {
                'lease_id': lease['id'],
                'amount_due': lease['rent_amount'],
                'due_date': lease['invoice_due_date'] ?? DateTime(now.year, now.month, 1).toIso8601String(),
                'remarks': 'Monthly Rent for ${DateFormat('MMMM yyyy').format(now)}',
                'category': 'Rent',
              })
          .toList();

      await supabase.from('invoices').insert(newInvoices);

      if (mounted) {
        Navigator.pop(context, newInvoices.length);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error generating invoices: $e")),
        );
        Navigator.pop(context, 0);
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currencyFormatter = NumberFormat.currency(locale: 'en_PH', symbol: '₱');
    final dueDateFormatter = DateFormat('MMM d, yyyy');

    return AlertDialog(
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Generate Monthly Invoices'),
          Text(
            '(${_selectedLeaseIds.length})',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.normal,
              color: Colors.blueGrey,
            ),
          ),
        ],
      ),
      content: _isGenerating
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Text('Sort by: '),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButton<LeaseSortOption>(
                          value: _sortOption,
                          isExpanded: true,
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _sortOption = value);
                            }
                          },
                          items: const [
                            DropdownMenuItem(
                              value: LeaseSortOption.tenantNameAZ,
                              child: Text('Tenant Name (A-Z)'),
                            ),
                            DropdownMenuItem(
                              value: LeaseSortOption.tenantNameZA,
                              child: Text('Tenant Name (Z-A)'),
                            ),
                            DropdownMenuItem(
                              value: LeaseSortOption.dueDateEarliest,
                              child: Text('Due Date (Earliest)'),
                            ),
                            DropdownMenuItem(
                              value: LeaseSortOption.dueDateLatest,
                              child: Text('Due Date (Latest)'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._sortedLeases.map((lease) {
                    final leaseId = lease['id'];
                    final tenantName = lease['tenants']?['name'] ?? 'Unknown Tenant';
                    final building = (lease['units']?['building'] ?? '').toString();
                    final unitNumber = (lease['units']?['unit_number'] ?? '').toString();
                    final unitDisplay = unitNumber.isEmpty ? building : '$building $unitNumber';
                    final rentAmount = lease['rent_amount'] ?? 0;
                    final hasInvoice = lease['has_invoice'] as bool;
                    final dueDate = DateTime.tryParse((lease['invoice_due_date'] ?? '').toString());
                    final dueDateText = dueDate != null ? dueDateFormatter.format(dueDate) : 'No due date';

                    return CheckboxListTile(
                      title: Text(tenantName),
                      subtitle: Text(
                        'Unit: ${unitDisplay.isEmpty ? 'N/A' : unitDisplay}\n'
                        'Due: $dueDateText\n'
                        'Rent: ${currencyFormatter.format(rentAmount)}',
                      ),
                      value: _selectedLeaseIds.contains(leaseId),
                      isThreeLine: true,
                      onChanged: hasInvoice
                          ? null
                          : (bool? selected) {
                              setState(() {
                                if (selected == true) {
                                  _selectedLeaseIds.add(leaseId);
                                } else {
                                  _selectedLeaseIds.remove(leaseId);
                                }
                              });
                            },
                    );
                  }),
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, 0),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isGenerating ? null : _confirmAndGenerate,
          child: _isGenerating ? const Text('Generating...') : const Text('Confirm'),
        ),
      ],
    );
  }
}
