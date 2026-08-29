import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'lease_details_page.dart'; // Import the new LeaseDetailsPage
import '../services/invoice_generation_service.dart';
import '../widgets/generate_invoices_dialog.dart';

enum SortOption {
  tenantAZ,
  tenantAmountHigh,
  tenantAmountLow,
  unitAZ,
  unitAmountHigh,
  unitAmountLow,
}

class LeasesPage extends StatefulWidget {
  final bool showScaffold;
  const LeasesPage({super.key, this.showScaffold = true});

  @override
  State<LeasesPage> createState() => _LeasesPageState();
}

class _LeasesPageState extends State<LeasesPage> with SingleTickerProviderStateMixin {
  final supabase = Supabase.instance.client;
  late TabController _tabController;

  List<Map<String, dynamic>> allLeases = [];
  List<Map<String, dynamic>> filteredLeases = [];
  bool isLoading = true;
  String searchQuery = '';
  SortOption _currentSort = SortOption.tenantAZ; // Default sort

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final dateFmt = DateFormat('MMM d, yyyy');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_applyFiltersAndSort);
    fetchLeases();
  }

  Future<void> fetchLeases() async {
    try {
      final response = await supabase
          .from('leases')
          .select('*, tenants(name), units(building, unit_number, is_demolished)')
          .order('end_date', ascending: true);

      if (mounted) {
        setState(() {
          allLeases = List<Map<String, dynamic>>.from(response);
          _applyFiltersAndSort();
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading leases: $e')),
        );
      }
    }
  }

  void _applyFiltersAndSort() {
    if (!mounted) return;

    final index = _tabController.index;
    List<Map<String, dynamic>> temp;

    // 1. Filter by Tab Status
    // 0: Active, 1: Expiring Soon (< 60 days), 2: Ended
    if (index == 0) {
      temp = allLeases.where((l) => l['status'] == 'Active').toList();
    } else if (index == 1) {
      final now = DateTime.now();
      final sixtyDays = now.add(const Duration(days: 60));
      temp = allLeases.where((l) {
        if (l['status'] != 'Active') return false;
        if (l['end_date'] == null) return false;
        final end = DateTime.parse(l['end_date']);
        return end.isBefore(sixtyDays);
      }).toList();
    } else {
      temp = allLeases.where((l) => l['status'] != 'Active').toList();
    }

    // 2. Filter by Search Query
    if (searchQuery.isNotEmpty) {
      final q = searchQuery.toLowerCase();
      temp = temp.where((l) {
        final tenant = (l['tenants']?['name'] ?? '').toString().toLowerCase();
        final unitB = (l['units']?['building'] ?? '').toString().toLowerCase();
        final unitN = (l['units']?['unit_number'] ?? '').toString().toLowerCase();
        return tenant.contains(q) || unitB.contains(q) || unitN.contains(q);
      }).toList();
    }

    // 3. Sort
    temp.sort((a, b) {
      switch (_currentSort) {
        case SortOption.tenantAZ: {
          final tA = (a['tenants']?['name'] ?? '').toString().toLowerCase();
          final tB = (b['tenants']?['name'] ?? '').toString().toLowerCase();
          final tenantCmp = tA.compareTo(tB);
          if (tenantCmp != 0) return tenantCmp;
          final uA = _getUnitSortString(a);
          final uB = _getUnitSortString(b);
          return uA.compareTo(uB);
        }
        case SortOption.tenantAmountHigh:
        case SortOption.tenantAmountLow: {
          if (_currentSort == SortOption.tenantAmountHigh) {
            final amountCmp = (b['rent_amount'] ?? 0.0).compareTo(a['rent_amount'] ?? 0.0);
            if (amountCmp != 0) return amountCmp;
          } else {
            final amountCmp = (a['rent_amount'] ?? 0.0).compareTo(b['rent_amount'] ?? 0.0);
            if (amountCmp != 0) return amountCmp;
          }
          final tA = (a['tenants']?['name'] ?? '').toString().toLowerCase();
          final tB = (b['tenants']?['name'] ?? '').toString().toLowerCase();
          final tenantCmp = tA.compareTo(tB);
          if (tenantCmp != 0) return tenantCmp;
          final uA = _getUnitSortString(a);
          final uB = _getUnitSortString(b);
          return uA.compareTo(uB);
        }
        case SortOption.unitAZ:
        case SortOption.unitAmountHigh:
        case SortOption.unitAmountLow: {
          if (_currentSort == SortOption.unitAmountHigh) {
            final amountCmp = (b['rent_amount'] ?? 0.0).compareTo(a['rent_amount'] ?? 0.0);
            if (amountCmp != 0) return amountCmp;
          }
          if (_currentSort == SortOption.unitAmountLow) {
            final amountCmp = (a['rent_amount'] ?? 0.0).compareTo(b['rent_amount'] ?? 0.0);
            if (amountCmp != 0) return amountCmp;
          }
          final uA = _getUnitSortString(a);
          final uB = _getUnitSortString(b);
          final unitCmp = uA.compareTo(uB);
          if (unitCmp != 0) return unitCmp;
          final tA = (a['tenants']?['name'] ?? '').toString().toLowerCase();
          final tB = (b['tenants']?['name'] ?? '').toString().toLowerCase();
          final tenantCmp = tA.compareTo(tB);
          if (tenantCmp != 0) return tenantCmp;
          return 0;
        }
      }
    });

    setState(() {
      filteredLeases = temp;
    });
  }


  String _getUnitDisplay(Map<String, dynamic>? unit) {
    final building = (unit?['building'] ?? '').toString();
    final unitNum = (unit?['unit_number'] ?? '').toString();
    final base = unitNum.isEmpty ? building : '$building $unitNum';
    final isDemolished = unit?['is_demolished'] == true;
    return isDemolished ? '$base (Demolished)' : base;
  }

  String _getUnitSortString(Map<String, dynamic> lease) {
    final b = (lease['units']?['building'] ?? '').toString();
    final n = (lease['units']?['unit_number'] ?? '').toString();
    // Simple sort key: Building + Unit Number padded
    return '$b $n'.toLowerCase();
  }

  double get _totalActiveRent {
    return allLeases
        .where((l) => l['status'] == 'Active')
        .fold(0.0, (sum, l) => sum + (l['rent_amount'] as num? ?? 0).toDouble());
  }

  void _onSearch(String val) {
    searchQuery = val;
    _applyFiltersAndSort();
  }

  void _changeSort(SortOption? option) {
    if (option != null) {
      setState(() {
        _currentSort = option;
      });
      _applyFiltersAndSort();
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
    // Using LayoutBuilder inside build body

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;

        final content = Column(
          children: [
            // If embedded (no scaffold), show Tabs and Toolbar here
            if (!widget.showScaffold) ...[
              Container(
                color: Theme.of(context).cardColor,
                child: TabBar(
                  controller: _tabController,
                  labelColor: Theme.of(context).colorScheme.primary,
                  unselectedLabelColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                  indicatorColor: Theme.of(context).colorScheme.primary,
                  tabs: const [
                    Tab(text: 'Active'),
                    Tab(text: 'Expiring Soon'),
                    Tab(text: 'Ended'),
                  ],
                ),
              ),
            ],

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: _onSearch,
                      decoration: InputDecoration(
                        hintText: "Search tenant or unit...",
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
                    IconButton(
                      icon: const Icon(Icons.add_card),
                      onPressed: _generateInvoices,
                      tooltip: 'Generate Monthly Invoices',
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: fetchLeases,
                      tooltip: 'Refresh',
                    ),
                    PopupMenuButton<SortOption>(
                      icon: const Icon(Icons.sort),
                      tooltip: 'Sort Leases',
                      onSelected: _changeSort,
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: SortOption.tenantAZ,
                          child: Text('Tenant (A-Z)'),
                        ),
                        const PopupMenuItem(
                          value: SortOption.tenantAmountHigh,
                          child: Text('Tenant (Amount: High-Low)'),
                        ),
                        const PopupMenuItem(
                          value: SortOption.tenantAmountLow,
                          child: Text('Tenant (Amount: Low-High)'),
                        ),
                        const PopupMenuItem(
                          value: SortOption.unitAZ,
                          child: Text('Unit (A-Z)'),
                        ),
                        const PopupMenuItem(
                          value: SortOption.unitAmountHigh,
                          child: Text('Unit (Amount: High-Low)'),
                        ),
                        const PopupMenuItem(
                          value: SortOption.unitAmountLow,
                          child: Text('Unit (Amount: Low-High)'),
                        ),
                      ],
                    ),
                  ]
                ],
              ),
            ),

            if (_tabController.index == 0)
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                padding: const EdgeInsets.all(12.0),
                child: Text(
                  'Total Monthly Rent (Active): ${currency.format(_totalActiveRent)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
              ),

            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filteredLeases.isEmpty
                  ? const Center(child: Text("No contracts found."))
                  : isDesktop
                  ? _buildDesktopTable()
                  : _buildMobileList(),
            ),
          ],
        );

        if (widget.showScaffold) {
          return Scaffold(
            appBar: AppBar(
              title: const Text("Lease Contracts"),
              centerTitle: true,
              bottom: TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: 'Active'),
                  Tab(text: 'Expiring Soon'),
                  Tab(text: 'Ended'),
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.add_card),
                  onPressed: _generateInvoices,
                  tooltip: 'Generate Monthly Invoices',
                ),
                PopupMenuButton<SortOption>(
                  icon: const Icon(Icons.sort),
                  tooltip: 'Sort Leases',
                  onSelected: _changeSort,
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: SortOption.tenantAZ,
                      child: Text('Tenant (A-Z)'),
                    ),
                    const PopupMenuItem(
                      value: SortOption.tenantAmountHigh,
                      child: Text('Tenant (Amount: High-Low)'),
                    ),
                    const PopupMenuItem(
                      value: SortOption.tenantAmountLow,
                      child: Text('Tenant (Amount: Low-High)'),
                    ),
                    const PopupMenuItem(
                      value: SortOption.unitAZ,
                      child: Text('Unit (A-Z)'),
                    ),
                    const PopupMenuItem(
                      value: SortOption.unitAmountHigh,
                      child: Text('Unit (Amount: High-Low)'),
                    ),
                    const PopupMenuItem(
                      value: SortOption.unitAmountLow,
                      child: Text('Unit (Amount: Low-High)'),
                    ),
                  ],
                ),
              ],
            ),
            body: content,
          );
        } else {
          return content;
        }
      },
    );
  }

  Widget _buildMobileList() {
    return ListView.builder(
      itemCount: filteredLeases.length,
      itemBuilder: (context, index) {
        final lease = filteredLeases[index];
        return _buildLeaseCard(lease);
      },
    );
  }

  Widget _buildDesktopTable() {
    return Card(
      margin: const EdgeInsets.all(10),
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
              DataColumn(label: Text('Tenant', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Unit', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Period', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Rent', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
            rows: filteredLeases.map((lease) {
              final tenantName = lease['tenants']?['name'] ?? 'Unknown';
              final unitDisplay = _getUnitDisplay(lease['units']);

              final startStr = lease['start_date'] != null
                  ? dateFmt.format(DateTime.parse(lease['start_date']))
                  : '-';
              final endStr = lease['end_date'] != null
                  ? dateFmt.format(DateTime.parse(lease['end_date']))
                  : '-';
              final rent = currency.format(lease['rent_amount'] ?? 0);
              final status = lease['status'] ?? 'Unknown';

              Color statusColor = Colors.grey;
              if (status == 'Active') statusColor = Colors.green;
              if (status == 'Ended') statusColor = Colors.red;

              if (status == 'Active' && lease['end_date'] != null) {
                final end = DateTime.parse(lease['end_date']);
                if (end.difference(DateTime.now()).inDays < 60) {
                  statusColor = Colors.orange;
                }
              }

              return DataRow(cells: [
                DataCell(Text(tenantName, style: const TextStyle(fontWeight: FontWeight.w500))),
                DataCell(Text(unitDisplay)),
                DataCell(Text("$startStr — $endStr")),
                DataCell(Text(rent)),
                DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: statusColor),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    )
                ),
                DataCell(
                  IconButton(
                    icon: const Icon(Icons.arrow_forward_ios, size: 16),
                    onPressed: () {
                      if (lease['id'] != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => LeaseDetailsPage(
                              leaseId: lease['id'].toString(),
                            ),
                          ),
                        ).then((_) => fetchLeases());
                      }
                    },
                  ),
                ),
              ]);
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildLeaseCard(Map<String, dynamic> lease) {
    final tenantName = lease['tenants']?['name'] ?? 'Unknown';
    final unitDisplay = _getUnitDisplay(lease['units']);

    final startStr = lease['start_date'] != null
        ? dateFmt.format(DateTime.parse(lease['start_date']))
        : '-';
    final endStr = lease['end_date'] != null
        ? dateFmt.format(DateTime.parse(lease['end_date']))
        : '-';
    final rent = currency.format(lease['rent_amount'] ?? 0);
    final status = lease['status'] ?? 'Unknown';

    Color statusColor = Colors.grey;
    if (status == 'Active') statusColor = Colors.green;
    if (status == 'Ended') statusColor = Colors.red;

    if (status == 'Active' && lease['end_date'] != null) {
      final end = DateTime.parse(lease['end_date']);
      if (end.difference(DateTime.now()).inDays < 60) {
        statusColor = Colors.orange;
      }
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: ListTile(
        title: Text(tenantName, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.apartment, size: 16, color: Colors.grey),
                const SizedBox(width: 4),
                Text(unitDisplay),
              ],
            ),
            const SizedBox(height: 2),
            Text("$startStr — $endStr"),
            Text("Rent: $rent"),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: statusColor),
              ),
              child: Text(
                status,
                style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ],
        ),
        onTap: () {
          if (lease['id'] != null) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => LeaseDetailsPage(
                  leaseId: lease['id'].toString(),
                ),
              ),
            ).then((_) => fetchLeases());
          }
        },
      ),
    );
  }
}
