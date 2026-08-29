import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../widgets/property_card.dart';
import 'unit_details_page.dart';
import '../services/pdf_service.dart';

enum SortOption {
  unitAZ,
  balanceHighLow,
  balanceLowHigh,
}

class ReportsPage extends StatefulWidget {
  final bool showScaffold;

  const ReportsPage({
    super.key,
    this.showScaffold = true,
  });

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final supabase = Supabase.instance.client;
  final pdfService = PdfService();

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final dateFmt = DateFormat('MMMM d, yyyy');

  bool isLoadingArrears = true;
  List<Map<String, dynamic>> arrearsPerUnit = [];
  String arrearsSearch = '';
  List<Map<String, dynamic>> filteredArrears = [];
  double totalArrearsSum = 0.0;

  SortOption _currentSort = SortOption.balanceHighLow;
  bool isGeneratingPdf = false;

  @override
  void initState() {
    super.initState();
    _loadArrearsTab();
  }

  String displayName(String building, String? unitNumber) {
    final u = (unitNumber ?? '').trim();
    return u.isEmpty ? building : '$building $u';
  }

  String monthYear(DateTime d) => DateFormat('MMMM yyyy').format(d);

  double toDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  Future<Map<String, dynamic>?> _selectCorporation() async {
    bool showBankDetails = true;

    return await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        return Theme(
          data: ThemeData.light(),
          child: StatefulBuilder(
              builder: (context, setState) {
                return SimpleDialog(
                  title: const Text('Select Biller / Entity'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
                      child: Row(
                        children: [
                          Checkbox(
                            value: showBankDetails,
                            onChanged: (val) => setState(() => showBankDetails = val ?? true),
                          ),
                          const Text("Show Bank Details?"),
                        ],
                      ),
                    ),
                    const Divider(),
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, {
                        'name': 'LEVERIZALAND INC.',
                        'address': 'Property Management Department\nEmail: leverizalandinc@gmail.com',
                        'bank': 'Bank: Eastwest Bank | Account No: 200003483362 | Account Name: Leverizaland Incorporated',
                        'showBank': showBankDetails,
                      }),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12.0),
                        child: Text('Leverizaland Inc.'),
                      ),
                    ),
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, {
                        'name': 'SOUTHLAND PRIME PROPERTIES & DEVT CORP.',
                        'address': 'Property Management Department\nEmail: southlandcorp@gmail.com',
                        'bank': 'Bank: Metrobank | Account No: 447-7-44751012-6 | Account Name: SOUTHLAND PRIME PROPERTIES & DEVT CORP.',
                        'showBank': showBankDetails,
                      }),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12.0),
                        child: Text('Southland Prime Properties'),
                      ),
                    ),
                  ],
                );
              }
          ),
        );
      },
    );
  }

  Future<void> _generateSOA(String unitId, String building, String unitNumber, String tenantName) async {
    final corpInfo = await _selectCorporation();
    if (corpInfo == null) return;

    setState(() => isGeneratingPdf = true);
    try {
      final lease = await supabase.from('leases')
          .select('tenant_id')
          .eq('unit_id', unitId)
          .eq('status', 'Active')
          .maybeSingle();

      if (lease == null) throw Exception("No active lease found for unit.");

      final tenantId = lease['tenant_id'];
      final unitName = "$building $unitNumber";

      final response = await supabase
          .from('invoice_payment_status')
          .select('*')
          .eq('tenant_id', tenantId)
          .gt('balance', 0)
          .order('due_date', ascending: true);

      final invoices = List<Map<String, dynamic>>.from(response);

      double totalDue = 0.0;
      for (var inv in invoices) {
        totalDue += (inv['balance'] ?? 0.0) as num;
      }

      final pdfData = await pdfService.generateStatementOfAccount(
        tenantName: tenantName,
        unitName: unitName,
        unpaidInvoices: invoices,
        totalDue: totalDue,
        companyName: corpInfo['name'],
        companyAddress: corpInfo['address'],
        bankDetails: corpInfo['bank'],
        showBankDetails: corpInfo['showBank'],
      );

      await pdfService.printOrSharePdf(pdfData, 'SOA_${tenantName}_${DateTime.now().millisecondsSinceEpoch}.pdf');

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error generating PDF: $e')));
    } finally {
      if (mounted) setState(() => isGeneratingPdf = false);
    }
  }

  Future<void> _loadArrearsTab() async {
    setState(() => isLoadingArrears = true);
    try {
      final ipsRes = await supabase
          .from('invoice_payment_status')
          .select('tenant_id, tenant_name, unit_id, building, unit_name, due_date, amount_due, total_paid, balance, lease_status')
          .gt('balance', 0)
          .eq('lease_status', 'Active')
          .order('due_date', ascending: true);

      final ips = List<Map<String, dynamic>>.from(ipsRes);

      if (ips.isEmpty) {
        setState(() {
          arrearsPerUnit = [];
          filteredArrears = [];
          totalArrearsSum = 0.0;
          isLoadingArrears = false;
        });
        return;
      }

      final unitsRes = await supabase
          .from('units')
          .select('id, building, unit_number, current_rent_amount');

      final units = List<Map<String, dynamic>>.from(unitsRes);
      final Map<String, Map<String, dynamic>> unitById = {
        for (final u in units) (u['id']).toString(): u,
      };

      final leasesRes = await supabase
          .from('leases')
          .select('id, unit_id, status, rent_amount')
          .eq('status', 'Active');

      final leases = List<Map<String, dynamic>>.from(leasesRes);
      final Map<String, double> rentByUnitId = {};
      for (final l in leases) {
        final uid = (l['unit_id']).toString();
        final ra = toDouble(l['rent_amount']);
        if (ra > 0) rentByUnitId[uid] = ra;
      }

      final Map<String, List<Map<String, dynamic>>> byUnit = {};
      for (final row in ips) {
        final uid = (row['unit_id']).toString();
        (byUnit[uid] ??= []).add(row);
      }

      double globalSum = 0.0;

      final List<Map<String, dynamic>> rolled = [];
      for (final entry in byUnit.entries) {
        final unitId = entry.key;
        final rows = entry.value..sort((a, b) {
          final da = a['due_date'] != null ? DateTime.parse(a['due_date']) : DateTime(1900);
          final db = b['due_date'] != null ? DateTime.parse(b['due_date']) : DateTime(1900);
          return da.compareTo(db);
        });

        final building = (rows.first['building'] ?? '').toString();
        final unitName = (rows.first['unit_name'] ?? '').toString();
        final tenantName = (rows.first['tenant_name'] ?? '').toString();

        double totalBal = 0;
        DateTime? firstDue;
        DateTime? lastDue;
        for (final r in rows) {
          totalBal += toDouble(r['balance']);
          if (r['due_date'] != null) {
            final d = DateTime.parse(r['due_date']);
            firstDue ??= d;
            lastDue = d;
          }
        }
        globalSum += totalBal;

        String coverageText = '-';
        if (firstDue != null && lastDue != null) {
          if (firstDue.year == lastDue.year && firstDue.month == lastDue.month) {
            coverageText = monthYear(firstDue);
          } else {
            coverageText = '${monthYear(firstDue)} to ${monthYear(lastDue)}';
          }
        }

        double rent = 0.0;
        if (rentByUnitId.containsKey(unitId)) {
          rent = rentByUnitId[unitId]!;
        } else {
          final u = unitById[unitId];
          if (u != null) rent = toDouble(u['current_rent_amount']);
        }

        rolled.add({
          'unit_id': unitId,
          'building': building,
          'unit_name': unitName,
          'tenant_name': tenantName,
          'rent_amount': rent,
          'total_balance': totalBal,
          'coverage': coverageText,
        });
      }

      setState(() {
        arrearsPerUnit = rolled;
        totalArrearsSum = globalSum;
        isLoadingArrears = false;
      });
      _applyFilterAndSort();
    } catch (e) {
      setState(() => isLoadingArrears = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading arrears: $e')));
    }
  }

  void _applyFilterAndSort() {
    final q = arrearsSearch.toLowerCase();

    List<Map<String, dynamic>> temp = arrearsPerUnit.where((row) {
      if (q.isEmpty) return true;
      final building = (row['building'] ?? '').toString().toLowerCase();
      final unitName = (row['unit_name'] ?? '').toString().toLowerCase();
      final tenant = (row['tenant_name'] ?? '').toString().toLowerCase();
      final rent = (row['rent_amount'] ?? '').toString().toLowerCase();
      final bal = (row['total_balance'] ?? '').toString().toLowerCase();
      final cov = (row['coverage'] ?? '').toString().toLowerCase();
      return building.contains(q) ||
          unitName.contains(q) ||
          tenant.contains(q) ||
          rent.contains(q) ||
          bal.contains(q) ||
          cov.contains(q);
    }).toList();

    temp.sort((a, b) {
      switch (_currentSort) {
        case SortOption.balanceHighLow:
          final balA = toDouble(a['total_balance']);
          final balB = toDouble(b['total_balance']);
          return balB.compareTo(balA);
        case SortOption.balanceLowHigh:
          final balA = toDouble(a['total_balance']);
          final balB = toDouble(b['total_balance']);
          return balA.compareTo(balB);
        case SortOption.unitAZ:
        default:
          final bA = (a['building'] ?? '').toString();
          final bB = (b['building'] ?? '').toString();
          final cmp = bA.compareTo(bB);
          if (cmp != 0) return cmp;
          return (a['unit_name'] ?? '').toString().compareTo((b['unit_name'] ?? '').toString());
      }
    });

    double filteredSum = 0.0;
    for(var row in temp) {
      filteredSum += toDouble(row['total_balance']);
    }

    setState(() {
      filteredArrears = temp;
      if (arrearsSearch.isNotEmpty) {
        totalArrearsSum = filteredSum;
      } else {
        totalArrearsSum = temp.fold(0.0, (prev, e) => prev + toDouble(e['total_balance']));
      }
    });
  }

  void _onSearchChanged(String q) {
    arrearsSearch = q;
    _applyFilterAndSort();
  }

  void _onSortChanged(SortOption option) {
    setState(() {
      _currentSort = option;
    });
    _applyFilterAndSort();
  }

  @override
  Widget build(BuildContext context) {
    const backgroundColor = Color(0xFFF2F4F7);
    const cardColor = Colors.white;
    const textColor = Color(0xFF1D1D1D);

    return Theme(
      data: ThemeData.light().copyWith(
        scaffoldBackgroundColor: backgroundColor,
        cardColor: cardColor,
        appBarTheme: const AppBarTheme(
          backgroundColor: backgroundColor,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: textColor,
          centerTitle: true,
          iconTheme: IconThemeData(color: Colors.black54),
        ),
        iconTheme: const IconThemeData(color: Colors.black54),
        textTheme: Typography.material2021().black,
        useMaterial3: true,
      ),
      child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 900;

            final content = isGeneratingPdf
                ? const Center(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text("Generating Statement...", style: TextStyle(color: textColor)),
              ],
            ))
                : _buildArrearsContent(isDesktop, cardColor);

            if (widget.showScaffold) {
              return Scaffold(
                appBar: AppBar(
                  title: const Text('Reports', style: TextStyle(fontWeight: FontWeight.w600)),
                  actions: [
                    PopupMenuButton<SortOption>(
                      icon: const Icon(Icons.sort),
                      tooltip: 'Sort by',
                      onSelected: _onSortChanged,
                      color: Colors.white,
                      itemBuilder: (BuildContext context) => <PopupMenuEntry<SortOption>>[
                        const PopupMenuItem<SortOption>(
                          value: SortOption.balanceHighLow,
                          child: Row(children: [Icon(Icons.arrow_downward, color: Colors.red), SizedBox(width: 8), Text('High to Low')]),
                        ),
                        const PopupMenuItem<SortOption>(
                          value: SortOption.balanceLowHigh,
                          child: Row(children: [Icon(Icons.arrow_upward, color: Colors.green), SizedBox(width: 8), Text('Low to High')]),
                        ),
                        const PopupMenuItem<SortOption>(
                          value: SortOption.unitAZ,
                          child: Row(children: [Icon(Icons.sort_by_alpha), SizedBox(width: 8), Text('Unit Name (A-Z)')]),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: _loadArrearsTab,
                    )
                  ],
                ),
                body: content,
              );
            } else {
              return Container(color: backgroundColor, child: content);
            }
          }
      ),
    );
  }

  Widget _buildArrearsContent(bool isDesktop, Color cardColor) {
    if (isLoadingArrears) return const Center(child: CircularProgressIndicator());
    if (arrearsPerUnit.isEmpty) return const Center(child: Text('No arrears 🎉'));

    final list = isDesktop
        ? _buildArrearsTable(cardColor)
        : ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
      itemCount: filteredArrears.length,
      separatorBuilder: (ctx, i) => const SizedBox(height: 16),
      itemBuilder: (context, i) {
        final row = filteredArrears[i];
        final unitId = (row['unit_id']).toString();
        final building = (row['building'] ?? '').toString();
        final unitName = (row['unit_name'] ?? '').toString();
        final title = displayName(building, unitName);
        final tenantName = (row['tenant_name'] ?? '').toString();
        final rentText = currency.format(toDouble(row['rent_amount']));
        final balText = currency.format(toDouble(row['total_balance']));
        final coverage = (row['coverage'] ?? '').toString();

        return Container(
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              )
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Slidable(
              key: ValueKey(unitId),
              startActionPane: ActionPane(
                motion: const ScrollMotion(),
                children: [
                  SlidableAction(
                    onPressed: (context) => _generateSOA(unitId, building, unitName, tenantName),
                    backgroundColor: Colors.indigo,
                    foregroundColor: Colors.white,
                    icon: Icons.picture_as_pdf,
                    label: 'SOA',
                  ),
                ],
              ),
              child: PropertyCard(
                title: title,
                tenantName: tenantName,
                rentText: rentText,
                balanceText: balText,
                coverageText: coverage,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => UnitDetailsPage(
                        unitId: unitId,
                        building: building,
                        unitNumber: unitName,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );

    return RefreshIndicator(
      onRefresh: _loadArrearsTab,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.account_balance_wallet_outlined, color: Colors.redAccent, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        "TOTAL OUTSTANDING",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                          color: Colors.black.withOpacity(0.6),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    currency.format(totalArrearsSum),
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1D1D1D),
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                ],
              ),
              child: TextField(
                onChanged: _onSearchChanged,
                style: const TextStyle(color: Colors.black87),
                decoration: InputDecoration(
                  hintText: 'Search arrears...',
                  hintStyle: const TextStyle(color: Colors.black38),
                  prefixIcon: const Icon(Icons.search, color: Colors.black45),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                ),
              ),
            ),
          ),

          Expanded(child: list),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildArrearsTable(Color cardColor) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      elevation: 0,
      color: cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.black.withOpacity(0.05)),
      ),
      child: SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          child: DataTable(
            headingRowColor: MaterialStateProperty.all(Colors.grey.withOpacity(0.05)),
            columns: const [
              DataColumn(label: Text("Unit", style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text("Tenant", style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text("Balance", style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text("Coverage", style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text("Actions", style: TextStyle(fontWeight: FontWeight.bold))),
            ],
            rows: filteredArrears.map((row) {
              final unitId = (row['unit_id']).toString();
              final building = (row['building'] ?? '').toString();
              final unitName = (row['unit_name'] ?? '').toString();
              final title = displayName(building, unitName);
              final tenantName = (row['tenant_name'] ?? '').toString();
              final balText = currency.format(toDouble(row['total_balance']));
              final coverage = (row['coverage'] ?? '').toString();

              return DataRow(cells: [
                DataCell(Text(title, style: const TextStyle(fontWeight: FontWeight.w500))),
                DataCell(Text(tenantName)),
                DataCell(Text(balText, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold))),
                DataCell(Text(coverage)),
                DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.picture_as_pdf, color: Colors.indigo),
                          tooltip: 'Generate SOA',
                          onPressed: () => _generateSOA(unitId, building, unitName, tenantName),
                        ),
                        IconButton(
                          icon: const Icon(Icons.arrow_forward_ios, size: 16),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => UnitDetailsPage(
                                  unitId: unitId,
                                  building: building,
                                  unitNumber: unitName,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    )
                )
              ]);
            }).toList(),
          ),
        ),
      ),
    );
  }
}