import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'add_tenant_page.dart';
import 'tenant_details_page.dart';
import '../services/invoice_generation_service.dart';
import '../widgets/generate_invoices_dialog.dart';

class TenantsPage extends StatefulWidget {
  final bool showScaffold;
  const TenantsPage({super.key, this.showScaffold = true});

  @override
  State<TenantsPage> createState() => _TenantsPageState();
}

class _TenantsPageState extends State<TenantsPage> {
  final supabase = Supabase.instance.client;
  List<Map<String, dynamic>> tenants = [];
  List<Map<String, dynamic>> filteredTenants = [];
  bool isLoading = true;
  String searchQuery = '';
  final Set<String> _expandedTenantIds = <String>{};

  @override
  void initState() {
    super.initState();
    fetchTenants();
  }

  Future<void> fetchTenants() async {
    try {
      final response = await supabase
          .from('tenant_list')
          .select(
            '''
            id,
            name,
            phone,
            email,
            active,
            units
            ''',
          )
          .order('name', ascending: true);

      if (mounted) {
        setState(() {
          tenants = List<Map<String, dynamic>>.from(response);
          filteredTenants = tenants;
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        // Only show snackbar if scaffold is present or we have context
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error loading tenants: $e")),
        );
      }
    }
  }

  void filterTenants(String query) {
    final q = query.toLowerCase();
    setState(() {
      searchQuery = query;
      filteredTenants = tenants.where((tenant) {
        final name = (tenant['name'] ?? '').toString().toLowerCase();
        final phone = (tenant['phone'] ?? '').toString().toLowerCase();
        final email = (tenant['email'] ?? '').toString().toLowerCase();
        return name.contains(q) || phone.contains(q) || email.contains(q);
      }).toList();
    });
  }

  Future<void> _openAddTenantPage() async {
    final tenantAdded = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddTenantPage()),
    );

    if (tenantAdded == true) {
      await fetchTenants();
    }
  }

  Future<void> _generateInvoices() async {
    try {
      final invoiceGenerationService = InvoiceGenerationService(supabase: supabase);
      final allLeasesWithStatus =
          await invoiceGenerationService.getActiveLeasesWithInvoiceStatusForCurrentMonth();

      if (allLeasesWithStatus.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No active leases found.')),
          );
        }
        return;
      }

      final invoicesCreated = await showDialog<int>(
        context: context,
        builder: (context) => GenerateInvoicesDialog(leasesToInvoice: allLeasesWithStatus),
      );

      if (mounted && invoicesCreated != null && invoicesCreated > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Successfully generated $invoicesCreated invoices.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error generating invoices: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Determine if we should show the desktop table view

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Toolbar (Search + Actions)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: filterTenants,
                      decoration: InputDecoration(
                        hintText: "Search tenant name, phone, or email...",
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                        fillColor: Theme.of(context).cardColor,
                        filled: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  if (!widget.showScaffold) ...[
                     // If embedded, show actions here
                     IconButton(
                        icon: const Icon(Icons.person_add),
                        onPressed: _openAddTenantPage,
                        tooltip: 'Add Tenant',
                      ),
                     IconButton(
                        icon: const Icon(Icons.add_card),
                        onPressed: _generateInvoices,
                        tooltip: 'Generate Monthly Invoices',
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh),
                        onPressed: fetchTenants,
                        tooltip: 'Refresh',
                      ),
                  ]
                ],
              ),
            ),

            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filteredTenants.isEmpty
                      ? const Center(child: Text("No tenants found"))
                      : isDesktop
                          ? _buildDesktopLists()
                          : _buildMobileList(),
            ),
          ],
        );

        if (widget.showScaffold) {
          return Scaffold(
            appBar: AppBar(
              title: const Text("Tenants List"),
              centerTitle: true,
              actions: [
                IconButton(
                  icon: const Icon(Icons.add_card),
                  onPressed: _generateInvoices,
                  tooltip: 'Generate Monthly Invoices',
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: fetchTenants,
                ),
              ],
            ),
            body: content,
            floatingActionButton: FloatingActionButton.extended(
              onPressed: _openAddTenantPage,
              icon: const Icon(Icons.person_add),
              label: const Text('Add Tenant'),
            ),
          );
        } else {
          return content;
        }
      },
    );
  }

  Widget _buildMobileList() {
    final activeTenants = filteredTenants
        .where((tenant) => tenant['active'] == true)
        .toList();
    final inactiveTenants = filteredTenants
        .where((tenant) => tenant['active'] != true)
        .toList();

    return ListView(
      children: [
        if (activeTenants.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('No active tenants found')),
          ),
        ...activeTenants.map(_buildTenantCard),
        _buildInactiveSection(
          inactiveTenants,
          children: inactiveTenants.map(_buildTenantCard).toList(),
        ),
      ],
    );
  }

  Widget _buildDesktopLists() {
    final activeTenants = filteredTenants
        .where((tenant) => tenant['active'] == true)
        .toList();
    final inactiveTenants = filteredTenants
        .where((tenant) => tenant['active'] != true)
        .toList();

    return ListView(
      children: [
        if (activeTenants.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('No active tenants found')),
          )
        else
          _buildDesktopTable(activeTenants),
        _buildInactiveSection(
          inactiveTenants,
          children: inactiveTenants.isEmpty
              ? <Widget>[]
              : [_buildDesktopTable(inactiveTenants, margin: EdgeInsets.zero)],
        ),
      ],
    );
  }

  Widget _buildInactiveSection(
    List<Map<String, dynamic>> inactiveTenants, {
    required List<Widget> children,
  }) {
    return Card(
      margin: const EdgeInsets.fromLTRB(10, 10, 10, 80),
      child: ExpansionTile(
        leading: const Icon(Icons.person_off_outlined),
        title: Text('Inactive Tenants (${inactiveTenants.length})'),
        subtitle: const Text('Expand to view inactive tenants'),
        children: inactiveTenants.isEmpty
            ? const [
                Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No inactive tenants found'),
                ),
              ]
            : children,
      ),
    );
  }

  Widget _buildDesktopTable(
    List<Map<String, dynamic>> source, {
    EdgeInsetsGeometry margin = const EdgeInsets.all(10),
  }) {
    return Card(
      margin: margin,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outline.withOpacity(0.2)),
      ),
      child: SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          child: DataTable(
            headingRowColor: MaterialStateProperty.all(Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3)),
            columns: const [
              DataColumn(label: Text('Name', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Contact', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Units', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Rent', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
            rows: source.map((tenant) {
              final tenantName = (tenant['name'] ?? '').toString().trim().isEmpty ? "Unnamed Tenant" : tenant['name'];
              final tenantPhone = (tenant['phone'] ?? '').toString().trim();
              final tenantEmail = (tenant['email'] ?? '').toString().trim();

              final units = tenant['units'] as List<dynamic>? ?? [];
              final unitNumbers = units.map((u) {
                final building = u['building'] ?? "";
                final unitNumber = (u['unit_number'] ?? "").toString().trim();
                return unitNumber.isNotEmpty ? "$building $unitNumber" : building;
              }).join(", ");

              final rents = units.map((u) {
                final rent = u['rent_amount'];
                return rent != null ? "₱$rent" : "";
              }).where((r) => r.isNotEmpty).join(" | ");

              return DataRow(cells: [
                DataCell(
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                        child: Text(tenantName.substring(0, 1).toUpperCase(), style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.primary)),
                      ),
                      const SizedBox(width: 12),
                      Text(tenantName, style: const TextStyle(fontWeight: FontWeight.w500)),
                    ],
                  ),
                  onTap: () => _openTenantDetails(tenant),
                ),
                DataCell(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (tenantPhone.isNotEmpty) Text(tenantPhone, style: const TextStyle(fontSize: 13)),
                      if (tenantEmail.isNotEmpty) Text(tenantEmail, style: TextStyle(fontSize: 12, color: Theme.of(context).textTheme.bodySmall?.color)),
                    ],
                  ),
                ),
                DataCell(Text(unitNumbers.isEmpty ? '-' : unitNumbers)),
                DataCell(Text(rents.isEmpty ? '-' : rents)),
                DataCell(
                  IconButton(
                    icon: const Icon(Icons.arrow_forward_ios, size: 16),
                    onPressed: () => _openTenantDetails(tenant),
                  ),
                ),
              ]);
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildTenantCard(Map<String, dynamic> tenant) {
    final tenantId = tenant['id'].toString();
    final tenantName = (tenant['name'] ?? '').toString().trim().isEmpty ? "Unnamed Tenant" : tenant['name'];
    final tenantPhone = (tenant['phone'] ?? '').toString().trim();
    final tenantEmail = (tenant['email'] ?? '').toString().trim();

    final units = tenant['units'] as List<dynamic>? ?? [];

    final unitNumbers = units.map((u) {
      final building = u['building'] ?? "";
      final unitNumber = (u['unit_number'] ?? "").toString().trim();
      return unitNumber.isNotEmpty ? "$building $unitNumber" : building;
    }).join(", ");

    final rents = units.map((u) {
      final rent = u['rent_amount'];
      return rent != null ? "₱$rent" : "";
    }).where((r) => r.isNotEmpty).join(" | ");
    final isExpanded = _expandedTenantIds.contains(tenantId);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () => _openTenantDetails(tenant),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tenantName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() {
                        if (isExpanded) {
                          _expandedTenantIds.remove(tenantId);
                        } else {
                          _expandedTenantIds.add(tenantId);
                        }
                      });
                    },
                    tooltip: isExpanded ? 'Hide details' : 'Show details',
                    icon: Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded)
            InkWell(
              onTap: () => _openTenantDetails(tenant),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  children: [
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    if (tenantPhone.isNotEmpty)
                      _buildTenantDetailRow(
                        Icons.phone_outlined,
                        'Phone',
                        tenantPhone,
                      ),
                    if (tenantEmail.isNotEmpty)
                      _buildTenantDetailRow(
                        Icons.email_outlined,
                        'Email',
                        tenantEmail,
                      ),
                    _buildTenantDetailRow(
                      Icons.home_work_outlined,
                      'Units',
                      unitNumbers.isEmpty ? 'No assigned units' : unitNumbers,
                    ),
                    _buildTenantDetailRow(
                      Icons.payments_outlined,
                      'Rent',
                      rents.isEmpty ? '-' : rents,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTenantDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          SizedBox(
            width: 52,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Future<void> _openTenantDetails(Map<String, dynamic> tenant) async {
    final tenantName = (tenant['name'] ?? '').toString().trim().isEmpty ? "Unnamed Tenant" : tenant['name'];
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TenantDetailsPage(
          tenantId: tenant['id'],
          tenantName: tenantName,
        ),
      ),
    );
    if (mounted) await fetchTenants();
  }
}
