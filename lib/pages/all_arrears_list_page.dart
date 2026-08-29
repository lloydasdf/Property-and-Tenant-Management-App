import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'property_arrears_page.dart';

enum SortOption { tenantAZ, tenantAmountHigh, tenantAmountLow, unitAZ, unitAmountHigh, unitAmountLow }

class AllArrearsListPage extends StatefulWidget {
  final String initialFilter;
  const AllArrearsListPage({super.key, this.initialFilter = 'Rent'});

  @override
  State<AllArrearsListPage> createState() => _AllArrearsListPageState();
}

class _AllArrearsListPageState extends State<AllArrearsListPage> {
  final supabase = Supabase.instance.client;
  bool isLoading = true;

  // Store raw data to allow client-side filtering without re-fetching
  List<dynamic> _rawResponse = [];
  Map<String, String> _unitNumberByUnitId = {};

  // This list will hold the consolidated tenant data
  List<Map<String, dynamic>> consolidatedList = [];
  double totalArrearsOverall = 0.0;
  int totalInvoicesCount = 0;

  // Filter State
  late String _selectedFilter; // Options: 'All', 'Rent', 'Utilities'
  final TextEditingController _searchController = TextEditingController();

  // Sort State
  SortOption _selectedSort = SortOption.tenantAZ;

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final dateFmt = DateFormat('MMM yyyy');

  // Eye-comfort colors
  final Color softRed = const Color(0xFFAF2626);
  final Color bgRed = const Color(0xFFFFEBEE);
  final Color scaffoldBg = const Color(0xFFF5F5F5);
  final Color white = Colors.white;

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.initialFilter;
    fetchRawArrears();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> fetchRawArrears() async {
    setState(() => isLoading = true);
    try {
      // Fetch all active leases with outstanding balance
      final response = await supabase
          .from('invoice_payment_status')
          .select('*')
          .gt('balance', 0)
          .eq('lease_status', 'Active')
          .order('due_date', ascending: true);

      final unitIds = response
          .map((row) => row['unit_id'])
          .where((id) => id != null)
          .map((id) => id.toString())
          .toSet()
          .toList();

      final Map<String, String> fetchedUnitNumbers = {};
      if (unitIds.isNotEmpty) {
        final unitsRes = await supabase
            .from('units')
            .select('id, unit_number')
            .inFilter('id', unitIds);

        for (final unit in unitsRes) {
          final unitId = (unit['id'] ?? '').toString();
          final unitNumber = (unit['unit_number'] ?? '').toString().trim();
          if (unitId.isNotEmpty && unitNumber.isNotEmpty) {
            fetchedUnitNumbers[unitId] = unitNumber;
          }
        }
      }

      if (mounted) {
        _rawResponse = response;
        _unitNumberByUnitId = fetchedUnitNumbers;
        _processData(); // Run the initial processing
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading arrears: $e')),
        );
      }
    }
  }

  void _processData() {
    final searchQuery = _searchController.text.toLowerCase().trim();

    // 1. Filter the raw data based on selection AND search
    final filteredData = _rawResponse.where((r) {
      // Search Logic
      if (searchQuery.isNotEmpty) {
        final tName = (r['tenant_name'] ?? '').toString().toLowerCase();
        final building = (r['building'] ?? '').toString().toLowerCase();
        final unitName = (r['unit_name'] ?? '').toString().toLowerCase();
        final unitId = (r['unit_id'] ?? '').toString();
        final unitNumber = ((r['unit_number'] ?? '').toString().trim().isNotEmpty)
            ? (r['unit_number'] ?? '').toString().toLowerCase()
            : (_unitNumberByUnitId[unitId] ?? '').toLowerCase();
        final dueDate = DateTime.tryParse((r['due_date'] ?? '').toString());
        final dueDateFormatted = dueDate == null ? '' : DateFormat('MMM d, yyyy').format(dueDate).toLowerCase();
        final dueDateRaw = (r['due_date'] ?? '').toString().toLowerCase();
        final balance = (r['balance'] ?? 0) as num;
        final amountDue = (r['amount_due'] ?? 0) as num;
        final balanceStr = balance.toString().toLowerCase();
        final amountDueStr = amountDue.toString().toLowerCase();
        final balanceCurrency = currency.format(balance).toLowerCase();
        final amountDueCurrency = currency.format(amountDue).toLowerCase();

        if (!tName.contains(searchQuery) &&
            !building.contains(searchQuery) &&
            !unitName.contains(searchQuery) &&
            !unitNumber.contains(searchQuery) &&
            !dueDateFormatted.contains(searchQuery) &&
            !dueDateRaw.contains(searchQuery) &&
            !balanceStr.contains(searchQuery) &&
            !amountDueStr.contains(searchQuery) &&
            !balanceCurrency.contains(searchQuery) &&
            !amountDueCurrency.contains(searchQuery)) {
          return false;
        }
      }

      // Category Logic
      if (_selectedFilter == 'All') return true;

      final rawCategory = r['category'];
      final category = (rawCategory ?? '').toString().toLowerCase();
      final description = (r['description'] ?? '').toString().toLowerCase();

      // Revised Logic: If category is null or empty, treat as Rent.
      // Otherwise, check if 'rent' is in category or description.
      bool isRent = (rawCategory == null || category.trim().isEmpty)
          ? true
          : (category.contains('rent') || description.contains('rent'));

      if (_selectedFilter == 'Rent') {
        return isRent;
      } else if (_selectedFilter == 'Utilities') {
        // "Anything except rent should be counted in utilities"
        return !isRent;
      }
      return true;
    }).toList();

    // 2. Calculate Totals
    double sumOverall = 0.0;
    int countOverall = 0;

    // 3. Group by Tenant Name
    final Map<String, Map<String, dynamic>> groupedData = {};

    for (var r in filteredData) {
      final balance = (r['balance'] ?? 0.0) as num;
      sumOverall += balance;
      countOverall++;

      final tenantName = r['tenant_name'] ?? 'Unknown';
      final building = (r['building'] ?? '').toString().trim();
      final unitId = (r['unit_id'] ?? '').toString();
      final unitNumberFromRow = (r['unit_number'] ?? '').toString().trim();
      final unitNumberFromUnits = unitId.isEmpty ? '' : (_unitNumberByUnitId[unitId] ?? '');
      final unitNumber = unitNumberFromRow.isNotEmpty ? unitNumberFromRow : unitNumberFromUnits;
      final fallbackUnitName = (r['unit_name'] ?? '').toString().trim();
      final unitName = [building, unitNumber]
          .where((part) => part.isNotEmpty)
          .join(' ')
          .trim();
      final displayUnitName = unitName.isNotEmpty
          ? unitName
          : (fallbackUnitName.isNotEmpty ? fallbackUnitName : building);
      final dateStr = r['due_date'];
      DateTime? dueDate;
      if (dateStr != null) {
        dueDate = DateTime.parse(dateStr);
      }

      if (!groupedData.containsKey(tenantName)) {
        groupedData[tenantName] = {
          'tenant_name': tenantName,
          'units': <String>{},
          'total_balance': 0.0,
          'dates': <DateTime>[],
          'invoice_count': 0,
          'invoices': <Map<String, dynamic>>[], // Store individual invoices for drill-down
        };
      }

      groupedData[tenantName]!['total_balance'] += balance;
      groupedData[tenantName]!['invoice_count'] += 1;
      groupedData[tenantName]!['invoices'].add(r);

      if (displayUnitName.isNotEmpty) {
        groupedData[tenantName]!['units'].add(displayUnitName);
      }
      if (dueDate != null) {
        groupedData[tenantName]!['dates'].add(dueDate);
      }
    }

    // 4. Convert Grouped Map to List and Format Coverage
    final List<Map<String, dynamic>> processedList = groupedData.values.map((data) {
      final dates = data['dates'] as List<DateTime>;
      dates.sort();

      String coverage = '-';
      if (dates.isNotEmpty) {
        final first = dates.first;
        final last = dates.last;

        if (dates.length == 1) {
          coverage = dateFmt.format(first);
        } else {
          if (first.year == last.year && first.month == last.month) {
            coverage = dateFmt.format(first);
          } else {
            coverage = "${dateFmt.format(first)} - ${dateFmt.format(last)}";
          }
        }
      }

      final units = data['units'] as Set<String>;
      String unitDisplay = units.join(', ');
      if (unitDisplay.isEmpty) unitDisplay = 'No Unit';

      return {
        'tenant_name': data['tenant_name'],
        'unit_display': unitDisplay,
        'total_balance': data['total_balance'],
        'coverage': coverage,
        'invoice_count': data['invoice_count'],
        'earliest_date': dates.isNotEmpty ? dates.first : DateTime.now(),
        'invoices': data['invoices'],
      };
    }).toList();

    // 5. Sort
    switch (_selectedSort) {
      case SortOption.tenantAZ:
        processedList.sort((a, b) {
          final tenantCmp = (a['tenant_name'] as String).toLowerCase().compareTo((b['tenant_name'] as String).toLowerCase());
          if (tenantCmp != 0) return tenantCmp;
          return (a['unit_display'] as String).toLowerCase().compareTo((b['unit_display'] as String).toLowerCase());
        });
        break;
      case SortOption.tenantAmountHigh:
      case SortOption.tenantAmountLow:
        processedList.sort((a, b) {
          if (_selectedSort == SortOption.tenantAmountHigh) {
            final amountCmp = (b['total_balance'] as double).compareTo(a['total_balance'] as double);
            if (amountCmp != 0) return amountCmp;
          } else {
            final amountCmp = (a['total_balance'] as double).compareTo(b['total_balance'] as double);
            if (amountCmp != 0) return amountCmp;
          }
          final tenantCmp = (a['tenant_name'] as String).toLowerCase().compareTo((b['tenant_name'] as String).toLowerCase());
          if (tenantCmp != 0) return tenantCmp;
          return (a['unit_display'] as String).toLowerCase().compareTo((b['unit_display'] as String).toLowerCase());
        });
        break;
      case SortOption.unitAZ:
      case SortOption.unitAmountHigh:
      case SortOption.unitAmountLow:
        processedList.sort((a, b) {
          if (_selectedSort == SortOption.unitAmountHigh) {
            final amountCmp = (b['total_balance'] as double).compareTo(a['total_balance'] as double);
            if (amountCmp != 0) return amountCmp;
          }
          if (_selectedSort == SortOption.unitAmountLow) {
            final amountCmp = (a['total_balance'] as double).compareTo(b['total_balance'] as double);
            if (amountCmp != 0) return amountCmp;
          }
          final unitCmp = (a['unit_display'] as String).toLowerCase().compareTo((b['unit_display'] as String).toLowerCase());
          if (unitCmp != 0) return unitCmp;
          final tenantCmp = (a['tenant_name'] as String).toLowerCase().compareTo((b['tenant_name'] as String).toLowerCase());
          if (tenantCmp != 0) return tenantCmp;
          return 0;
        });
        break;
    }

    setState(() {
      consolidatedList = processedList;
      totalArrearsOverall = sumOverall;
      totalInvoicesCount = countOverall;
      isLoading = false;
    });
  }

  void _onFilterChanged(String newFilter) {
    setState(() {
      _selectedFilter = newFilter;
      isLoading = true;
    });
    Future.delayed(const Duration(milliseconds: 50), () => _processData());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: scaffoldBg,
      // Seamless AppBar
      appBar: AppBar(
        title: const Text("All Active Arrears", style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18)),
        centerTitle: true,
        backgroundColor: white,
        foregroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: const [],
      ),
      body: Column(
        children: [
          // 1. Merged Header Section (White Block)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(bottom: 24, top: 8),
            decoration: BoxDecoration(
              color: white,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                )
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  currency.format(totalArrearsOverall),
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: softRed,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Total Outstanding (${_selectedFilter})",
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          // 2. Search + Filters + Sort (single row)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: "Search",
                        hintStyle: TextStyle(color: Colors.grey[500], fontSize: 12),
                        prefixIcon: Icon(Icons.search, size: 16, color: Colors.grey[500]),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.only(bottom: 10),
                      ),
                      style: const TextStyle(fontSize: 12),
                      onChanged: (_) => _processData(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildFilterChip('All'),
                const SizedBox(width: 6),
                _buildFilterChip('Rent'),
                const SizedBox(width: 6),
                _buildFilterChip('Utilities'),
                PopupMenuButton<SortOption>(
                  icon: const Icon(Icons.sort),
                  tooltip: 'Sort By',
                  onSelected: (SortOption result) {
                    setState(() {
                      _selectedSort = result;
                    });
                    _processData();
                  },
                  color: white,
                  surfaceTintColor: white,
                  itemBuilder: (BuildContext context) => <PopupMenuEntry<SortOption>>[
                    const PopupMenuItem<SortOption>(
                      value: SortOption.tenantAZ,
                      child: Text('Tenant (A-Z)'),
                    ),
                    const PopupMenuItem<SortOption>(
                      value: SortOption.tenantAmountHigh,
                      child: Text('Tenant (Amount: High-Low)'),
                    ),
                    const PopupMenuItem<SortOption>(
                      value: SortOption.tenantAmountLow,
                      child: Text('Tenant (Amount: Low-High)'),
                    ),
                    const PopupMenuItem<SortOption>(
                      value: SortOption.unitAZ,
                      child: Text('Unit (A-Z)'),
                    ),
                    const PopupMenuItem<SortOption>(
                      value: SortOption.unitAmountHigh,
                      child: Text('Unit (Amount: High-Low)'),
                    ),
                    const PopupMenuItem<SortOption>(
                      value: SortOption.unitAmountLow,
                      child: Text('Unit (Amount: Low-High)'),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 3. List
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : consolidatedList.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline,
                      size: 64, color: Colors.green.shade200),
                  const SizedBox(height: 16),
                  Text(
                    "No active arrears found",
                    style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 16),
                  ),
                ],
              ),
            )
                : ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: consolidatedList.length,
              itemBuilder: (context, index) {
                final item = consolidatedList[index];
                final tenantName = item['tenant_name'];
                final unitDisplay = item['unit_display'];
                final coverage = item['coverage'];
                final balance = item['total_balance'] as double;
                final count = item['invoice_count'] as int;
                final invoices = item['invoices'] as List<Map<String, dynamic>>;
                final bool isUnitSorted = _selectedSort == SortOption.unitAZ ||
                    _selectedSort == SortOption.unitAmountHigh ||
                    _selectedSort == SortOption.unitAmountLow;
                final primaryTitle = isUnitSorted ? unitDisplay : tenantName;
                final secondaryTitle = isUnitSorted ? tenantName : unitDisplay;

                return Container(
                  margin: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(
                    color: white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.02),
                        spreadRadius: 0,
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        // Navigate to PropertyArrearsPage
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => PropertyArrearsPage(
                              propertyName: tenantName,
                              invoices: invoices,
                            ),
                          ),
                        );
                        // Refresh data when returning, in case payments were made
                        fetchRawArrears();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Warning Icon
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: bgRed,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(Icons.priority_high,
                                      color: softRed,
                                      size: 18),
                                ),
                                const SizedBox(width: 12),

                                // Main Content
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Row 1: Tenant Name + Amount
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              primaryTitle,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 15,
                                                  color: Colors.black87),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            currency.format(balance),
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15,
                                              color: softRed,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),

                                      // Row 2: Tenant / Unit
                                      Row(
                                        children: [
                                          Icon(Icons.home_work_outlined,
                                              size: 13,
                                              color: Colors.grey[500]),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              secondaryTitle,
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  color: Colors.grey[700]),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),

                                      // Row 3: Coverage + Count
                                      Row(
                                        children: [
                                          Icon(Icons.calendar_today,
                                              size: 13,
                                              color: Colors.grey[500]),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              coverage,
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  color: Colors.grey[700]),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Text(
                                            "$count invoice${count > 1 ? 's' : ''}",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey[500],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label) {
    final isSelected = _selectedFilter == label;

    return InkWell(
      onTap: () {
        if (_selectedFilter != label) {
          _onFilterChanged(label);
        }
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? softRed.withOpacity(0.1) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? softRed : Colors.grey.shade300,
            width: 1, // Thinner border
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? softRed : Colors.grey[600],
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}
