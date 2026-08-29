import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'all_arrears_list_page.dart';
import 'arrear_details_page.dart';

enum SortOption { tenantAZ, tenantAmountHigh, tenantAmountLow, unitAZ, unitAmountHigh, unitAmountLow }

class MonthlyReceivablesPage extends StatefulWidget {
  final DateTime initialMonth;

  const MonthlyReceivablesPage({super.key, required this.initialMonth});

  @override
  State<MonthlyReceivablesPage> createState() => _MonthlyReceivablesPageState();
}

class _MonthlyReceivablesPageState extends State<MonthlyReceivablesPage> {
  final supabase = Supabase.instance.client;
  late DateTime currentMonth;
  bool isLoading = true;

  // Data storage
  List<dynamic> _rawMonthResponse = []; // Store raw fetch for client-side filtering
  Map<String, String> _unitNumberByUnitId = {};
  List<Map<String, dynamic>> receivables = [];
  double totalOutstandingMonth = 0.0;
  double totalOutstandingOverall = 0.0;

  // Filter State
  String _selectedFilter = 'Rent'; // Default to Rent
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Sort State
  SortOption _selectedSort = SortOption.tenantAZ;

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final dateFmt = DateFormat('MMM d, yyyy');
  final monthTitleFmt = DateFormat('MMMM yyyy');

  // Eye-comfort colors
  final Color softRed = const Color(0xFFAF2626); // Specific requested red
  final Color bgRed = const Color(0xFFFFEBEE); // Very light red for backgrounds
  final Color scaffoldBg = const Color(0xFFF5F5F5); // Comfortable light grey background
  final Color white = Colors.white;

  @override
  void initState() {
    super.initState();
    currentMonth = widget.initialMonth;
    fetchReceivables();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> fetchReceivables() async {
    setState(() => isLoading = true);
    try {
      final startOfMonth = DateTime(currentMonth.year, currentMonth.month, 1);
      final startOfNextMonth = DateTime(currentMonth.year, currentMonth.month + 1, 1);

      final startStr = DateFormat('yyyy-MM-dd').format(startOfMonth);
      final endStr = DateFormat('yyyy-MM-dd').format(startOfNextMonth);

      // 1. Fetch Month Data
      final responseMonth = await supabase
          .from('invoice_payment_status')
          .select('*')
          .gt('balance', 0)
          .eq('lease_status', 'Active')
          .gte('due_date', startStr)
          .lt('due_date', endStr)
          .order('due_date', ascending: true);

      final unitIds = responseMonth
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

      // 2. Fetch Overall Total
      final responseOverall = await supabase
          .from('invoice_payment_status')
          .select('balance')
          .gt('balance', 0)
          .eq('lease_status', 'Active');

      double sumOverall = 0.0;
      for (var r in responseOverall) {
        sumOverall += (r['balance'] ?? 0.0) as num;
      }

      if (mounted) {
        _rawMonthResponse = responseMonth;
        _unitNumberByUnitId = fetchedUnitNumbers;
        totalOutstandingOverall = sumOverall;
        _processData(); // Filter and update local state
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading receivables: $e')),
        );
      }
    }
  }

  void _processData() {
    // Filter logic
    final filtered = _rawMonthResponse.where((r) {
      if (_selectedFilter == 'All') return true;

      final category = (r['category'] ?? '').toString().trim().toLowerCase();
      const utilityCategories = {'utilities', 'water', 'electricity'};
      const otherCategories = {'other', 'repairs'};

      final bool isRent = category.isEmpty || category == 'rent';
      final bool isUtilities = utilityCategories.contains(category);
      final bool isOthers = otherCategories.contains(category) || (!isRent && !isUtilities);

      if (_selectedFilter == 'Rent') {
        return isRent;
      } else if (_selectedFilter == 'Utilities') {
        return isUtilities;
      } else if (_selectedFilter == 'Others') {
        return isOthers;
      }
      return true;
    }).where((r) {
      if (_searchQuery.trim().isEmpty) return true;

      final query = _searchQuery.toLowerCase().trim();
      final tenantName = (r['tenant_name'] ?? '').toString().toLowerCase();
      final building = (r['building'] ?? '').toString().toLowerCase();

      final unitId = (r['unit_id'] ?? '').toString();
      final unitNumberFromRow = (r['unit_number'] ?? '').toString().trim();
      final unitNumberFromUnits = unitId.isEmpty ? '' : (_unitNumberByUnitId[unitId] ?? '');
      final unitNumber = unitNumberFromRow.isNotEmpty ? unitNumberFromRow : unitNumberFromUnits;

      final dueDate = DateTime.tryParse((r['due_date'] ?? '').toString());
      final dueDateFormatted = dueDate == null ? '' : dateFmt.format(dueDate).toLowerCase();
      final dueDateRaw = (r['due_date'] ?? '').toString().toLowerCase();

      final balance = (r['balance'] ?? 0.0) as num;
      final amountDue = (r['amount_due'] ?? 0.0) as num;
      final balanceDisplay = currency.format(balance).toLowerCase();
      final amountDueDisplay = currency.format(amountDue).toLowerCase();
      final balancePlain = balance.toString().toLowerCase();
      final amountDuePlain = amountDue.toString().toLowerCase();

      return tenantName.contains(query) ||
          building.contains(query) ||
          unitNumber.toLowerCase().contains(query) ||
          dueDateFormatted.contains(query) ||
          dueDateRaw.contains(query) ||
          balanceDisplay.contains(query) ||
          amountDueDisplay.contains(query) ||
          balancePlain.contains(query) ||
          amountDuePlain.contains(query);
    }).toList();

    // Sort Logic
    switch (_selectedSort) {
      case SortOption.tenantAZ:
        filtered.sort((a, b) {
          final aTenant = (a['tenant_name'] ?? '').toString().toLowerCase();
          final bTenant = (b['tenant_name'] ?? '').toString().toLowerCase();
          final tenantCmp = aTenant.compareTo(bTenant);
          if (tenantCmp != 0) return tenantCmp;
          final aBuilding = (a['building'] ?? '').toString().toLowerCase();
          final bBuilding = (b['building'] ?? '').toString().toLowerCase();
          final buildingCmp = aBuilding.compareTo(bBuilding);
          if (buildingCmp != 0) return buildingCmp;
          final aUnitId = (a['unit_id'] ?? '').toString();
          final bUnitId = (b['unit_id'] ?? '').toString();
          final aUnitFromRow = (a['unit_number'] ?? '').toString().trim();
          final bUnitFromRow = (b['unit_number'] ?? '').toString().trim();
          final aUnitFromUnits = aUnitId.isEmpty ? '' : (_unitNumberByUnitId[aUnitId] ?? '');
          final bUnitFromUnits = bUnitId.isEmpty ? '' : (_unitNumberByUnitId[bUnitId] ?? '');
          final aUnit = (aUnitFromRow.isNotEmpty ? aUnitFromRow : aUnitFromUnits).toLowerCase();
          final bUnit = (bUnitFromRow.isNotEmpty ? bUnitFromRow : bUnitFromUnits).toLowerCase();
          return aUnit.compareTo(bUnit);
        });
        break;
      case SortOption.tenantAmountHigh:
      case SortOption.tenantAmountLow:
        filtered.sort((a, b) {
          if (_selectedSort == SortOption.tenantAmountHigh) {
            final amountCmp = ((b['balance'] ?? 0) as num).compareTo((a['balance'] ?? 0) as num);
            if (amountCmp != 0) return amountCmp;
          } else {
            final amountCmp = ((a['balance'] ?? 0) as num).compareTo((b['balance'] ?? 0) as num);
            if (amountCmp != 0) return amountCmp;
          }
          final aTenant = (a['tenant_name'] ?? '').toString().toLowerCase();
          final bTenant = (b['tenant_name'] ?? '').toString().toLowerCase();
          final tenantCmp = aTenant.compareTo(bTenant);
          if (tenantCmp != 0) return tenantCmp;
          final aBuilding = (a['building'] ?? '').toString().toLowerCase();
          final bBuilding = (b['building'] ?? '').toString().toLowerCase();
          final buildingCmp = aBuilding.compareTo(bBuilding);
          if (buildingCmp != 0) return buildingCmp;
          final aUnitId = (a['unit_id'] ?? '').toString();
          final bUnitId = (b['unit_id'] ?? '').toString();
          final aUnitFromRow = (a['unit_number'] ?? '').toString().trim();
          final bUnitFromRow = (b['unit_number'] ?? '').toString().trim();
          final aUnitFromUnits = aUnitId.isEmpty ? '' : (_unitNumberByUnitId[aUnitId] ?? '');
          final bUnitFromUnits = bUnitId.isEmpty ? '' : (_unitNumberByUnitId[bUnitId] ?? '');
          final aUnit = (aUnitFromRow.isNotEmpty ? aUnitFromRow : aUnitFromUnits).toLowerCase();
          final bUnit = (bUnitFromRow.isNotEmpty ? bUnitFromRow : bUnitFromUnits).toLowerCase();
          return aUnit.compareTo(bUnit);
        });
        break;
      case SortOption.unitAZ:
      case SortOption.unitAmountHigh:
      case SortOption.unitAmountLow:
        filtered.sort((a, b) {
          if (_selectedSort == SortOption.unitAmountHigh) {
            final amountCmp = ((b['balance'] ?? 0) as num).compareTo((a['balance'] ?? 0) as num);
            if (amountCmp != 0) return amountCmp;
          }
          if (_selectedSort == SortOption.unitAmountLow) {
            final amountCmp = ((a['balance'] ?? 0) as num).compareTo((b['balance'] ?? 0) as num);
            if (amountCmp != 0) return amountCmp;
          }
          final aBuilding = (a['building'] ?? '').toString().toLowerCase();
          final bBuilding = (b['building'] ?? '').toString().toLowerCase();
          final buildingCmp = aBuilding.compareTo(bBuilding);
          if (buildingCmp != 0) return buildingCmp;

          final aUnitId = (a['unit_id'] ?? '').toString();
          final bUnitId = (b['unit_id'] ?? '').toString();
          final aUnitFromRow = (a['unit_number'] ?? '').toString().trim();
          final bUnitFromRow = (b['unit_number'] ?? '').toString().trim();
          final aUnitFromUnits = aUnitId.isEmpty ? '' : (_unitNumberByUnitId[aUnitId] ?? '');
          final bUnitFromUnits = bUnitId.isEmpty ? '' : (_unitNumberByUnitId[bUnitId] ?? '');
          final aUnit = (aUnitFromRow.isNotEmpty ? aUnitFromRow : aUnitFromUnits).toLowerCase();
          final bUnit = (bUnitFromRow.isNotEmpty ? bUnitFromRow : bUnitFromUnits).toLowerCase();
          final unitCmp = aUnit.compareTo(bUnit);
          if (unitCmp != 0) return unitCmp;
          final aTenant = (a['tenant_name'] ?? '').toString().toLowerCase();
          final bTenant = (b['tenant_name'] ?? '').toString().toLowerCase();
          final tenantCmp = aTenant.compareTo(bTenant);
          if (tenantCmp != 0) return tenantCmp;
          return 0;
        });
        break;
    }

    double sumMonth = 0.0;
    for (var r in filtered) {
      sumMonth += (r['balance'] ?? 0.0) as num;
    }

    setState(() {
      receivables = List<Map<String, dynamic>>.from(filtered);
      totalOutstandingMonth = sumMonth;
      isLoading = false;
    });
  }

  void _onFilterChanged(String newFilter) {
    setState(() {
      _selectedFilter = newFilter;
    });
    _processData();
  }

  void _changeMonth(int monthsToAdd) {
    setState(() {
      currentMonth = DateTime(currentMonth.year, currentMonth.month + monthsToAdd, 1);
    });
    fetchReceivables();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: scaffoldBg,
      // Seamless AppBar
      appBar: AppBar(
        title: Text(
          "Receivables: ${monthTitleFmt.format(currentMonth)}",
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: white, // Matches header container
        foregroundColor: Colors.black, // Dark text/icons
        actions: const [],
      ),
      body: Column(
        children: [
          // 1. Merged Header Section (White Block)
          Container(
            width: double.infinity,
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
                // Month Navigation & Total Amount
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: Icon(Icons.chevron_left, color: Colors.grey[600]),
                        onPressed: () => _changeMonth(-1),
                      ),
                      Column(
                        children: [
                          Text(
                            currency.format(totalOutstandingMonth),
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: softRed,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Total Due (${_selectedFilter})",
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: Icon(Icons.chevron_right, color: Colors.grey[600]),
                        onPressed: () => _changeMonth(1),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 4),

                // View All Arrears Button (Thinner Pill Style)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20.0),
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AllArrearsListPage(initialFilter: _selectedFilter),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(30),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: bgRed,
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: softRed.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.calendar_month_outlined, size: 14, color: softRed),
                          const SizedBox(width: 8),
                          Text(
                            "View All Time Arrears",
                            style: TextStyle(
                              color: softRed,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right, size: 14, color: softRed.withOpacity(0.6)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Search + Filters + Sort (single row)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) {
                        setState(() {
                          _searchQuery = value;
                        });
                        _processData();
                      },
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        prefixIcon: Icon(Icons.search, size: 16, color: Colors.grey[600]),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: softRed.withOpacity(0.6)),
                        ),
                      ),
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
                : receivables.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline, size: 64, color: Colors.green.shade200),
                  const SizedBox(height: 16),
                  Text(
                    "No outstanding ${_selectedFilter.toLowerCase()} for this month",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[600], fontSize: 16),
                  ),
                ],
              ),
            )
                : ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: receivables.length,
              itemBuilder: (context, index) {
                final r = receivables[index];
                final tenantName = r['tenant_name'] ?? 'Unknown';
                final building = (r['building'] ?? '').toString().trim();
                final unitId = (r['unit_id'] ?? '').toString();
                final unitNumberFromRow = (r['unit_number'] ?? '').toString().trim();
                final unitNumberFromUnits = unitId.isEmpty ? '' : (_unitNumberByUnitId[unitId] ?? '');
                final unitNumber = unitNumberFromRow.isNotEmpty ? unitNumberFromRow : unitNumberFromUnits;
                final unitName = [building, unitNumber]
                    .where((part) => part.isNotEmpty)
                    .join(' ');
                final displayUnitName = unitName.isEmpty
                    ? (r['unit_name'] ?? '-').toString()
                    : unitName;
                final dateStr = r['due_date'] != null
                    ? dateFmt.format(DateTime.parse(r['due_date']))
                    : '-';
                final balance = (r['balance'] ?? 0.0) as num;
                final total = (r['amount_due'] ?? 0.0) as num;
                final category = r['category'] ?? 'General';
                final bool isUnitSorted = _selectedSort == SortOption.unitAZ ||
                    _selectedSort == SortOption.unitAmountHigh ||
                    _selectedSort == SortOption.unitAmountLow;
                final primaryTitle = isUnitSorted ? displayUnitName : tenantName;
                final secondaryTitle = isUnitSorted ? tenantName : displayUnitName;

                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: bgRed,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.priority_high, color: softRed, size: 18),
                    ),
                    title: Text(
                      primaryTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: Colors.black87,
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            secondaryTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Text(
                                dateStr,
                                style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                              ),
                              const SizedBox(width: 6),
                              Text("•", style: TextStyle(color: Colors.grey[400])),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  category,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          currency.format(balance),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: softRed,
                          ),
                        ),
                        if (balance < total)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              "of ${currency.format(total)}",
                              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                            ),
                          ),
                      ],
                    ),
                    onTap: () async {
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ArrearDetailsPage(arrear: r),
                        ),
                      );

                      if (result == true && mounted) {
                        fetchReceivables();
                      }
                    },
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
