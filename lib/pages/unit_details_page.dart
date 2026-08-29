import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

import '../widgets/file_section_widget.dart';
import 'tenant_details_page.dart';
import 'lease_details_page.dart';
import 'add_lease_page.dart';
import 'edit_unit_page.dart';

class UnitDetailsPage extends StatefulWidget {
  final String unitId;
  final String building;
  final String unitNumber;

  const UnitDetailsPage({
    super.key,
    required this.unitId,
    required this.building,
    required this.unitNumber,
  });

  @override
  State<UnitDetailsPage> createState() => _UnitDetailsPageState();
}

class _UnitDetailsPageState extends State<UnitDetailsPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  Map<String, dynamic>? unit;
  Map<String, dynamic>? activeLease;
  List<Map<String, dynamic>> pastLeases = [];

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final dateFmt = DateFormat('MMMM d, yyyy');

  @override
  void initState() {
    super.initState();
    fetchUnitDetails();
  }

  double toDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  Future<void> fetchUnitDetails() async {
    try {
      final unitRes = await supabase
          .from('units')
          .select('''
            id, building, unit_number, current_rent_amount,
            water_meter_no, electric_meter_no, water_account_no, electric_account_no
          ''')
          .eq('id', widget.unitId)
          .single();

      final activeLeaseRes = await supabase
          .from('leases')
          .select('''
            id, tenant_id, tenant_name, start_date, end_date, due_date, status,
            rent_amount, security_deposit, advance_rent, advance_effectivity,
            escalation_rate, escalation_period_years
          ''')
          .eq('unit_id', widget.unitId)
          .eq('status', 'Active')
          .maybeSingle();

      final pastRes = await supabase
          .from('leases')
          .select('id, tenant_name, start_date, end_date, rent_amount')
          .eq('unit_id', widget.unitId)
          .eq('status', 'Ended')
          .order('end_date', ascending: false);

      if (!mounted) return;
      setState(() {
        unit = Map<String, dynamic>.from(unitRes);
        activeLease = activeLeaseRes == null ? null : Map<String, dynamic>.from(activeLeaseRes);
        pastLeases = List<Map<String, dynamic>>.from(pastRes as List);
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading details: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final building = (unit?['building'] ?? widget.building).toString();
    final unitNumber = (unit?['unit_number'] ?? widget.unitNumber).toString();
    final titleUnit = unitNumber.trim().isEmpty
        ? building
        : '$building $unitNumber';

    return Scaffold(
      appBar: AppBar(
        title: Text(titleUnit),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : unit == null
          ? const Center(child: Text('Unit not found'))
          : SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OverviewCard(
              unit: unit!,
              unitName: titleUnit,
              currency: currency,
              occupied: activeLease != null,
              dateFmt: dateFmt,
              onEdit: () async {
                final updated = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (context) => EditUnitPage(unit: unit!),
                  ),
                );
                if (updated == true) await fetchUnitDetails();
              },
            ),
            const SizedBox(height: 12),
            ActiveLeaseCard(
              lease: activeLease,
              currency: currency,
              dateFmt: dateFmt,
              unitCurrentRent: toDouble(unit?['current_rent_amount']),
              unitId: widget.unitId,
              unitName: titleUnit,
              onRefresh: fetchUnitDetails,
            ),
            const SizedBox(height: 12),
            PastLeasesSection(
              pastLeases: pastLeases,
              currency: currency,
              dateFmt: dateFmt,
              toDouble: toDouble,
            ),
          ],
        ),
      ),
    );
  }
}

// ====== Overview Card ======
class OverviewCard extends StatelessWidget {
  final Map<String, dynamic> unit;
  final String unitName;
  final NumberFormat currency;
  final DateFormat dateFmt;
  final bool occupied;
  final VoidCallback onEdit;

  const OverviewCard({
    super.key,
    required this.unit,
    required this.unitName,
    required this.currency,
    required this.occupied,
    required this.dateFmt,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    unitName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onEdit,
                  tooltip: 'Edit unit details',
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Rent: ${currency.format(unit['current_rent_amount'] ?? 0)} / month'),
            Text('Status: ${occupied ? 'Occupied' : 'Vacant'}'),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Water Utility', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blue)),
                      Text('Account: ${unit['water_account_no'] ?? '-'}'),
                      Text('Meter: ${unit['water_meter_no'] ?? '-'}'),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Electric Utility', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.orange)),
                      Text('Account: ${unit['electric_account_no'] ?? '-'}'),
                      Text('Meter: ${unit['electric_meter_no'] ?? '-'}'),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            FileSectionWidget(
              category: 'unit_documents',
              referenceId: unit['id'].toString(),
              isPublic: false,
              title: 'Unit Documents',
              wrapInCard: false,
            ),
          ],
        ),
      ),
    );
  }
}

// ====== Active Lease Card ======
class ActiveLeaseCard extends StatelessWidget {
  final Map<String, dynamic>? lease;
  final NumberFormat currency;
  final DateFormat dateFmt;
  final double unitCurrentRent;
  final String unitId;
  final String unitName;
  final VoidCallback onRefresh;

  const ActiveLeaseCard({
    super.key,
    required this.lease,
    required this.currency,
    required this.dateFmt,
    required this.unitCurrentRent,
    required this.unitId,
    required this.unitName,
    required this.onRefresh,
  });

  double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  @override
  Widget build(BuildContext context) {
    if (lease == null) {
      return Card(
        color: Colors.grey[100],
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: Column(
              children: [
                const Icon(Icons.info_outline, color: Colors.grey, size: 32),
                const SizedBox(height: 8),
                const Text('No active lease for this unit.', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                const SizedBox(height: 6),
                ElevatedButton.icon(
                  onPressed: () async {
                    final created = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => AddLeasePage(
                          unitId: unitId,
                          unitName: unitName,
                          defaultRent: unitCurrentRent,
                        ),
                      ),
                    );
                    if (created == true) onRefresh();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Add Lease'),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Create a lease to mark this unit as occupied.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final tenantName = lease!['tenant_name'] ?? 'Unknown Tenant';
    final startStr = lease!['start_date'] != null ? dateFmt.format(DateTime.parse(lease!['start_date'])) : '-';
    final endStr = lease!['end_date'] != null ? dateFmt.format(DateTime.parse(lease!['end_date'])) : '-';

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: const Text(
          'Active Lease',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          tenantName,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.indigo),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Period: $startStr - $endStr'),
                Text('Rent: ${currency.format(_d(lease!['rent_amount']))}'),
                const Divider(height: 24),

                // --- NAVIGATION BUTTONS ---
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => TenantDetailsPage(
                                tenantId: lease!['tenant_id'].toString(),
                                tenantName: tenantName,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.person, size: 18),
                        label: const Text("Tenant Profile"),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => LeaseDetailsPage(
                                leaseId: lease!['id'].toString(),
                                initialChip: 'arrears',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.receipt_long, size: 18),
                        label: const Text("Finance/Lease"),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ====== Past Leases Section ======
class PastLeasesSection extends StatelessWidget {
  final List<Map<String, dynamic>> pastLeases;
  final NumberFormat currency;
  final DateFormat dateFmt;
  final double Function(dynamic) toDouble;

  const PastLeasesSection({
    super.key,
    required this.pastLeases,
    required this.currency,
    required this.dateFmt,
    required this.toDouble,
  });

  @override
  Widget build(BuildContext context) {
    if (pastLeases.isEmpty) return const SizedBox.shrink();

    return ExpansionTile(
      title: const Text('Lease History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      tilePadding: EdgeInsets.zero,
      children: pastLeases.map((l) {
        final startStr = l['start_date'] != null ? dateFmt.format(DateTime.parse(l['start_date'])) : '-';
        final endStr = l['end_date'] != null ? dateFmt.format(DateTime.parse(l['end_date'])) : '-';
        return ListTile(
          title: Text(l['tenant_name'] ?? 'Unknown Tenant'),
          subtitle: Text('$startStr - $endStr'),
          trailing: Text(currency.format(toDouble(l['rent_amount']))),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => LeaseDetailsPage(
                  leaseId: l['id'].toString(),
                ),
              ),
            );
          },
        );
      }).toList(),
    );
  }
}
