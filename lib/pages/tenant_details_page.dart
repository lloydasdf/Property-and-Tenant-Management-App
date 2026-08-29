import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../widgets/file_section_widget.dart';
import 'edit_tenant_details_page.dart'; // Import the new edit page
import 'unit_details_page.dart'; // Import the unit details page
import 'lease_details_page.dart';
import 'arrear_details_page.dart'; // Import the arrear details page
import 'add_payment_page.dart'; // Import the add payment page
import 'payment_details_page.dart'; // Import the payment details page
import '../models/arrear_summary.dart'; // Import the new model
import 'property_arrears_page.dart'; // Import the drill-down page

class TenantDetailsPage extends StatefulWidget {
  final String tenantId;
  final String tenantName;

  const TenantDetailsPage({
    super.key,
    required this.tenantId,
    required this.tenantName,
  });

  @override
  State<TenantDetailsPage> createState() => _TenantDetailsPageState();
}

class _TenantDetailsPageState extends State<TenantDetailsPage> {
  final supabase = Supabase.instance.client;
  String _filter = "details";

  Map<String, dynamic>? tenant;
  List<Map<String, dynamic>> units = [];
  List<Map<String, dynamic>> leaseHistory = [];
  List<Map<String, dynamic>> contactPersons = [];
  String? _selectedPaymentUnitId;
  bool isLoading = true;

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    fetchTenantDetails();
  }

  Future<void> fetchTenantDetails() async {
    final response = await supabase
        .from('tenant_details')
        .select('''
          id, name, phone, email, contact_person, active,
          emergency_contact_name, emergency_contact_number, emergency_contact_relationship,
          units, contact_persons
        ''')
        .eq('id', widget.tenantId)
        .maybeSingle();
    final tenantLeases = await supabase
        .from('leases')
        .select('''
          id, unit_id, start_date, end_date, rent_amount, status,
          units(building, unit_number)
        ''')
        .eq('tenant_id', widget.tenantId)
        .order('start_date', ascending: false);

    final leaseIdByUnit = <String, String>{
      for (final lease in tenantLeases)
        if (lease['status'] == 'Active' &&
            lease['unit_id'] != null &&
            lease['id'] != null)
          lease['unit_id'].toString(): lease['id'].toString(),
    };

    if (mounted) {
      setState(() {
        tenant = response;
        units = List<Map<String, dynamic>>.from(
          response?['units'] ?? [],
        ).map((unit) {
          return {
            ...unit,
            'lease_id': leaseIdByUnit[unit['id'].toString()],
          };
        }).toList();
        if (_selectedPaymentUnitId != null &&
            !units.any(
              (unit) => unit['id'].toString() == _selectedPaymentUnitId,
            )) {
          _selectedPaymentUnitId = null;
        }
        if (units.length > 1 && _selectedPaymentUnitId == null) {
          _selectedPaymentUnitId = units.first['id'].toString();
        }
        leaseHistory = List<Map<String, dynamic>>.from(tenantLeases);
        contactPersons = List<Map<String, dynamic>>.from(
          response?['contact_persons'] ?? [],
        );
        isLoading = false;
      });
    }
  }

  Future<void> _deletePayment(String paymentId) async {
    try {
      await supabase.from('payments').delete().eq('id', paymentId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment deleted successfully!')),
        );
        setState(() {}); // Refresh the list
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error deleting payment: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currencyFormatter = NumberFormat.currency(locale: 'en_PH', symbol: '₱');

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.tenantName),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.amber))
          : Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text("Tenant Details"),
                  selected: _filter == "details",
                  onSelected: (_) => setState(() => _filter = "details"),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text("Arrears"),
                  selected: _filter == "arrears",
                  onSelected: (_) => setState(() => _filter = "arrears"),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text("Payment History"),
                  selected: _filter == "payments",
                  onSelected: (_) => setState(() => _filter = "payments"),
                ),
              ],
            ),
          ),
          Expanded(
            child: _filter == "details"
                ? _buildTenantDetails(currencyFormatter)
                : _filter == "arrears"
                ? _buildArrears(currencyFormatter)
                : _buildPayments(currencyFormatter),
          ),
        ],
      ),
      floatingActionButton: _filter == 'payments'
          ? FloatingActionButton(
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => AddPaymentPage(tenantId: widget.tenantId),
            ),
          );
          if (result != null && mounted) {
            setState(() {
              _filter = 'payments';
            });
          }
        },
        child: const Icon(Icons.add),
      )
          : null,
    );
  }

  Widget _buildTenantDetails(NumberFormat currencyFormatter) {
    final primaryName = tenant?['contact_person'];
    final primaryPhone = tenant?['phone'];
    final primaryEmail = tenant?['email'];
    final otherContactPersons = contactPersons
        .where(_contactHasDetails)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _value(tenant?['name']) ?? widget.tenantName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _editTenant,
                        tooltip: 'Edit tenant details',
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ],
                  ),
                  if (_hasAnyValue([
                    primaryName,
                    primaryPhone,
                    primaryEmail,
                  ])) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Contact Person',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    _detailLine('Name', primaryName),
                    _detailLine('Phone', primaryPhone),
                    _detailLine('Email', primaryEmail),
                  ],
                  if (_hasAnyValue([
                    tenant?['emergency_contact_name'],
                    tenant?['emergency_contact_number'],
                    tenant?['emergency_contact_relationship'],
                  ])) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Emergency Contact',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    _detailLine(
                      'Name',
                      tenant?['emergency_contact_name'],
                    ),
                    _detailLine(
                      'Phone',
                      tenant?['emergency_contact_number'],
                    ),
                    _detailLine(
                      'Relationship',
                      tenant?['emergency_contact_relationship'],
                    ),
                  ],
                  if (otherContactPersons.isNotEmpty) ...[
                    const Divider(height: 24),
                    const Text(
                      'Other Contact Persons',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...otherContactPersons.map(_otherContact),
                  ],
                  const Divider(height: 24),
                  FileSectionWidget(
                    category: 'tenant_documents',
                    referenceId: widget.tenantId,
                    isPublic: false,
                    title: 'Tenant Documents',
                    wrapInCard: false,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (tenant?['active'] == false)
            _leaseHistorySection(currencyFormatter)
          else
            _occupiedUnitsSection(currencyFormatter),
        ],
      ),
    );
  }

  String? _value(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty || text == '-' || text.toLowerCase() == 'null') {
      return null;
    }
    return text;
  }

  bool _hasAnyValue(Iterable<dynamic> values) =>
      values.any((value) => _value(value) != null);

  bool _contactHasDetails(Map<String, dynamic> contact) => _hasAnyValue([
    contact['name'],
    contact['position'],
    contact['phone_number'],
    contact['email'],
    contact['notes'],
  ]);

  Widget _detailLine(String label, dynamic value) {
    final text = _value(value);
    return text == null ? const SizedBox.shrink() : Text('$label: $text');
  }

  Widget _otherContact(Map<String, dynamic> contact) {
    final details = <String>[
      if (_value(contact['position']) case final value?) 'Position: $value',
      if (_value(contact['phone_number']) case final value?) 'Phone: $value',
      if (_value(contact['email']) case final value?) 'Email: $value',
      if (_value(contact['notes']) case final value?) 'Notes: $value',
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_value(contact['name']) case final name?)
            Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (details.isNotEmpty) Text(details.join('\n')),
        ],
      ),
    );
  }

  Future<void> _editTenant() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditTenantDetailsPage(
          tenantId: widget.tenantId,
        ),
      ),
    );
    if (mounted) await fetchTenantDetails();
  }

  Widget _occupiedUnitsSection(NumberFormat currencyFormatter) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: const Text(
          'Occupied Units',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        subtitle: units.isEmpty
            ? null
            : Text('${units.length} ${units.length == 1 ? 'unit' : 'units'}'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: units.isEmpty
            ? const [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('No assigned units.'),
                ),
              ]
            : units.map((unit) {
                final building = _value(unit['building']) ?? '';
                final unitNumber = _value(unit['unit_number']) ?? '';
                final unitName = [
                  building,
                  unitNumber,
                ].where((part) => part.isNotEmpty).join(' ');

                final leaseId = _value(unit['lease_id']);

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(unitName),
                            if (_value(unit['rent_amount']) != null)
                              Text(
                                'Current Rent: ${currencyFormatter.format(unit['rent_amount'])}',
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton(
                            onPressed: () => _viewUnit(
                              unit: unit,
                              building: building,
                              unitNumber: unitNumber,
                            ),
                            child: const Text('View Unit'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: leaseId == null
                                ? null
                                : () => _viewLease(leaseId),
                            child: const Text('View Lease'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
      ),
    );
  }

  void _viewUnit({
    required Map<String, dynamic> unit,
    required String building,
    required String unitNumber,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => UnitDetailsPage(
          unitId: unit['id'].toString(),
          building: building,
          unitNumber: unitNumber,
        ),
      ),
    );
  }

  void _viewLease(String leaseId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LeaseDetailsPage(leaseId: leaseId),
      ),
    );
  }

  Widget _leaseHistorySection(NumberFormat currencyFormatter) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: const Text(
          'Lease History',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        subtitle: leaseHistory.isEmpty
            ? null
            : Text(
                '${leaseHistory.length} ${leaseHistory.length == 1 ? 'lease' : 'leases'}',
              ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: leaseHistory.isEmpty
            ? const [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('No lease history found.'),
                ),
              ]
            : leaseHistory.map((lease) {
                final unit = lease['units'] is Map
                    ? Map<String, dynamic>.from(lease['units'] as Map)
                    : <String, dynamic>{};
                final unitName = [
                  _value(unit['building']),
                  _value(unit['unit_number']),
                ].whereType<String>().join(' ');
                final startDate = _formatLeaseDate(lease['start_date']);
                final endDate = _formatLeaseDate(lease['end_date']);
                final period = [
                  startDate,
                  endDate,
                ].whereType<String>().join(' – ');

                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    unitName.isEmpty ? 'Unknown Unit' : unitName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: period.isEmpty ? null : Text(period),
                  trailing: _value(lease['rent_amount']) == null
                      ? const Icon(Icons.chevron_right)
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              currencyFormatter.format(lease['rent_amount']),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                  onTap: () => _viewLease(lease['id'].toString()),
                );
              }).toList(),
      ),
    );
  }

  String? _formatLeaseDate(dynamic value) {
    final date = _value(value);
    if (date == null) return null;
    final parsedDate = DateTime.tryParse(date);
    return parsedDate == null
        ? date
        : DateFormat('MMMM d, yyyy').format(parsedDate);
  }

  Widget _buildArrears(NumberFormat currencyFormatter) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: supabase
          .from('invoice_payment_status')
          .select(
          'invoice_id, tenant_id, tenant_name, building, unit_name, due_date, amount_due, total_paid, balance, category, remarks')
          .eq('tenant_id', widget.tenantId)
          .gt('balance', 0)
          .order('due_date', ascending: true),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Colors.amber));
        }
        if (snapshot.hasError) {
          return Center(
              child: Text("Error: ${snapshot.error}", style: const TextStyle(color: Colors.red)));
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(child: Text("No unpaid invoices"));
        }

        final arrears = snapshot.data!;
        final groupedArrears = _groupArrears(arrears);

        return ListView.builder(
          itemCount: groupedArrears.length,
          itemBuilder: (context, index) {
            final summary = groupedArrears[index];
            return Card(
              margin: const EdgeInsets.all(8),
              child: ListTile(
                title: Text(summary.propertyName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Total Balance: ${currencyFormatter.format(summary.totalBalance)}", style: const TextStyle(color: Color(0xFFAF2626), fontWeight: FontWeight.bold)),
                    Text("Coverage: ${summary.dateRange}"),
                    Text("${summary.invoiceCount} Unpaid Invoices"),
                  ],
                ),
                onTap: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => PropertyArrearsPage(
                        propertyName: summary.propertyName,
                        invoices: summary.invoices,
                      ),
                    ),
                  );
                  if (result == true && mounted) {
                    setState(() {
                      _filter = 'payments';
                    });
                  }
                },
              ),
            );
          },
        );
      },
    );
  }

  List<ArrearSummary> _groupArrears(List<Map<String, dynamic>> arrears) {
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final arrear in arrears) {
      final propertyName = "${arrear['building'] ?? ''}${arrear['unit_name'] != null ? ' ${arrear['unit_name']}' : ''}";
      (grouped[propertyName] ??= []).add(arrear);
    }

    return grouped.entries.map((entry) {
      final propertyName = entry.key;
      final invoices = entry.value;
      final totalBalance = invoices.fold<double>(0, (sum, item) => sum + (item['balance'] ?? 0));
      final invoiceCount = invoices.length;

      invoices.sort((a, b) => (a['due_date'] as String).compareTo(b['due_date']));
      final startDate = DateFormat('MMMM yyyy').format(DateTime.parse(invoices.first['due_date']));
      final endDate = DateFormat('MMMM yyyy').format(DateTime.parse(invoices.last['due_date']));
      final dateRange = startDate == endDate ? startDate : '$startDate to $endDate';

      return ArrearSummary(
        propertyName: propertyName,
        totalBalance: totalBalance,
        invoiceCount: invoiceCount,
        dateRange: dateRange,
        invoices: invoices,
      );
    }).toList();
  }

  Widget _buildPayments(NumberFormat currencyFormatter) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: "Search payments (method, reference, remarks, date)...",
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (units.length > 1) _paymentUnitChoices(),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: supabase
                .from('payments')
                .select('''
                  *, invoice_id(*),
                  leases(unit_id, units(building, unit_number))
                ''')
                .eq('tenant_id', widget.tenantId)
                .order('payment_date', ascending: false),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: Colors.amber));
              }
              if (snapshot.hasError) {
                return Center(
                    child: Text("Error: ${snapshot.error}",
                        style: const TextStyle(color: Colors.red)));
              }
              if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return const Center(child: Text("No payment history."));
              }

              final searchQuery = _searchController.text.toLowerCase();

              final payments = snapshot.data!.where((p) {
                final method = (p['method'] ?? '').toString().toLowerCase();
                final ref = (p['reference_no'] ?? '').toString().toLowerCase();
                final remarks = (p['remarks'] ?? '').toString().toLowerCase();

                final formattedDate = p['payment_date'] != null
                    ? DateFormat('MMMM d, yyyy')
                    .format(DateTime.parse(p['payment_date']))
                    .toLowerCase()
                    : '';

                final matchesSearch = method.contains(searchQuery) ||
                    ref.contains(searchQuery) ||
                    remarks.contains(searchQuery) ||
                    formattedDate.contains(searchQuery);
                final matchesUnit = _selectedPaymentUnitId == null ||
                    _paymentUnitId(p) == _selectedPaymentUnitId;

                return matchesSearch && matchesUnit;
              }).toList();

              if (payments.isEmpty) {
                return const Center(child: Text("No results found."));
              }

              return ListView.builder(
                itemCount: payments.length,
                itemBuilder: (context, index) {
                  final p = payments[index];
                  final formattedDate = p['payment_date'] != null
                      ? DateFormat('MMMM d, yyyy').format(DateTime.parse(p['payment_date']))
                      : '-';

                  return Slidable(
                    key: ValueKey(p['id']),
                    endActionPane: ActionPane(
                      motion: const ScrollMotion(),
                      children: [
                        SlidableAction(
                          onPressed: (context) async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (context) {
                                return AlertDialog(
                                  title: const Text('Delete Payment'),
                                  content: const Text('Are you sure you want to delete this payment?'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context, false),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(context, true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                );
                              },
                            );

                            if (confirm == true) {
                              _deletePayment(p['id']);
                            }
                          },
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          icon: Icons.delete,
                          label: 'Delete',
                        ),
                      ],
                    ),
                    child: Card(
                      margin: const EdgeInsets.all(8),
                      child: ListTile(
                        title: Text(
                          "Amount Paid: ${currencyFormatter.format(p['amount_paid'] ?? 0)}",
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Method: ${p['method'] ?? '-'}"),
                            Text("Reference Code: ${p['reference_no'] ?? '-'}"),
                            Text("Remarks: ${p['remarks'] ?? '-'}"),
                            Text("Payment Date: $formattedDate"),
                          ],
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => PaymentDetailsPage(payment: p),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _paymentUnitChoices() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
      child: Center(
        child: Wrap(
          alignment: WrapAlignment.center,
          runAlignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            ...units.map((unit) {
              final unitId = unit['id'].toString();
              final unitName = [
                _value(unit['building']),
                _value(unit['unit_number']),
              ].whereType<String>().join(' ');

              return ChoiceChip(
                label: Text(unitName.isEmpty ? 'Unnamed Unit' : unitName),
                selected: _selectedPaymentUnitId == unitId,
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  setState(() => _selectedPaymentUnitId = unitId);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  String? _paymentUnitId(Map<String, dynamic> payment) {
    final lease = payment['leases'];
    if (lease is Map && lease['unit_id'] != null) {
      return lease['unit_id'].toString();
    }

    final paymentLeaseId = _value(payment['lease_id']);
    if (paymentLeaseId == null) return null;
    for (final unit in units) {
      if (_value(unit['lease_id']) == paymentLeaseId) {
        return unit['id'].toString();
      }
    }
    return null;
  }
}
