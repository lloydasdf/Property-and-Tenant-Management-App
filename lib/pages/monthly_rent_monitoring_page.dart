import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'monthly_payments_page.dart';
import 'payment_details_page.dart';
import '../list_design.dart';

class MonthlyRentMonitoringPage extends StatefulWidget {
  final DateTime initialMonth;

  const MonthlyRentMonitoringPage({super.key, required this.initialMonth});

  @override
  State<MonthlyRentMonitoringPage> createState() => _MonthlyRentMonitoringPageState();
}

class _MonthlyRentMonitoringPageState extends State<MonthlyRentMonitoringPage> {
  static const String _prefsFilterKey = 'monthly_monitoring_filter';
  static const String _prefsSortKey = 'monthly_monitoring_sort';
  static const String _prefsYearKey = 'monthly_monitoring_year';
  static const String _prefsMonthKey = 'monthly_monitoring_month';

  final supabase = Supabase.instance.client;
  late DateTime currentMonth;
  bool isLoading = true;

  List<Map<String, dynamic>> allPayments = [];
  List<Map<String, dynamic>> filteredPayments = [];
  double totalCollected = 0.0;

  String _searchQuery = '';
  late PaymentCategoryFilter _categoryFilter;
  PaymentSortOption _sortOption = PaymentSortOption.tenantNewest;

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final dateFmt = DateFormat('MMM d, yyyy');
  final monthTitleFmt = DateFormat('MMMM yyyy');

  @override
  void initState() {
    super.initState();
    currentMonth = widget.initialMonth;
    _categoryFilter = PaymentCategoryFilter.rentOnly;
    _loadSettingsAndFetch();
  }

  Future<void> _loadSettingsAndFetch() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedFilter = prefs.getInt(_prefsFilterKey);
      final savedSort = prefs.getInt(_prefsSortKey);
      final savedYear = prefs.getInt(_prefsYearKey);
      final savedMonth = prefs.getInt(_prefsMonthKey);

      if (!mounted) return;

      setState(() {
        if (savedFilter != null && savedFilter >= 0 && savedFilter < PaymentCategoryFilter.values.length) {
          _categoryFilter = PaymentCategoryFilter.values[savedFilter];
        }
        if (savedSort != null && savedSort >= 0 && savedSort < PaymentSortOption.values.length) {
          _sortOption = PaymentSortOption.values[savedSort];
        }
        if (savedYear != null && savedMonth != null && savedMonth >= 1 && savedMonth <= 12) {
          currentMonth = DateTime(savedYear, savedMonth, 1);
        }
      });
    } catch (_) {
      // fallback to defaults
    }

    fetchPayments();
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefsFilterKey, _categoryFilter.index);
    await prefs.setInt(_prefsSortKey, _sortOption.index);
    await prefs.setInt(_prefsYearKey, currentMonth.year);
    await prefs.setInt(_prefsMonthKey, currentMonth.month);
  }

  Future<void> fetchPayments() async {
    setState(() => isLoading = true);
    try {
      final startOfMonth = DateTime(currentMonth.year, currentMonth.month, 1);
      final startOfNextMonth = DateTime(currentMonth.year, currentMonth.month + 1, 1);
      final startStr = DateFormat('yyyy-MM-dd').format(startOfMonth);
      final endStr = DateFormat('yyyy-MM-dd').format(startOfNextMonth);

      final response = await supabase
          .from('payments')
          .select('*, tenants(name, created_at), invoices(category, leases(units(unit_number, building, created_at)))')
          .not('coverage_start_date', 'is', null)
          .gte('coverage_start_date', startStr)
          .lt('coverage_start_date', endStr)
          .order('coverage_start_date', ascending: false);

      if (mounted) {
        setState(() {
          allPayments = List<Map<String, dynamic>>.from(response);
          isLoading = false;
        });
        _applyFiltersAndSort();
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading coverage data: $e')),
        );
      }
    }
  }

  void _applyFiltersAndSort() {
    List<Map<String, dynamic>> temp = List.from(allPayments);

    temp = temp.where((p) {
      final category = (p['invoices']?['category'] ?? '').toString().trim().toLowerCase();
      const utilityCategories = {'utilities', 'water', 'electricity'};
      final bool isUtility = utilityCategories.contains(category);

      switch (_categoryFilter) {
        case PaymentCategoryFilter.rentOnly:
          return !isUtility;
        case PaymentCategoryFilter.utilitiesOnly:
          return isUtility;
        case PaymentCategoryFilter.all:
          return true;
      }
    }).toList();

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      temp = temp.where((p) {
        final tenantName = (p['tenants']?['name'] ?? '').toString().toLowerCase();
        final unitData = p['invoices']?['leases']?['units'];
        final building = (unitData?['building'] ?? '').toString().toLowerCase();
        final unitNumber = (unitData?['unit_number'] ?? '').toString().toLowerCase();

        final amountNum = (p['amount_paid'] ?? 0) as num;
        final amountRaw = amountNum.toString().toLowerCase();
        final amountFormatted = currency.format(amountNum).toLowerCase();

        final paymentDateRaw = (p['payment_date'] ?? '').toString().toLowerCase();
        final paymentDateParsed = DateTime.tryParse(paymentDateRaw);
        final paymentDateFormatted = paymentDateParsed == null ? '' : dateFmt.format(paymentDateParsed).toLowerCase();

        final coverageDateRaw = (p['coverage_start_date'] ?? '').toString().toLowerCase();
        final coverageDateParsed = DateTime.tryParse(coverageDateRaw);
        final coverageDateFormatted = coverageDateParsed == null ? '' : dateFmt.format(coverageDateParsed).toLowerCase();

        return tenantName.contains(q) ||
            building.contains(q) ||
            unitNumber.contains(q) ||
            amountRaw.contains(q) ||
            amountFormatted.contains(q) ||
            paymentDateRaw.contains(q) ||
            paymentDateFormatted.contains(q) ||
            coverageDateRaw.contains(q) ||
            coverageDateFormatted.contains(q);
      }).toList();
    }

    temp.sort((a, b) => comparePaymentsBySortOption(a, b, _sortOption));

    double sum = 0.0;
    for (var p in temp) {
      sum += (p['amount_paid'] ?? 0.0) as num;
    }

    setState(() {
      filteredPayments = temp;
      totalCollected = sum;
    });
  }

  void _changeMonth(int monthsToAdd) {
    setState(() {
      currentMonth = DateTime(currentMonth.year, currentMonth.month + monthsToAdd, 1);
    });
    _saveSettings();
    fetchPayments();
  }

  String _getFilterLabel() {
    switch (_categoryFilter) {
      case PaymentCategoryFilter.rentOnly:
        return 'Total Rent by Coverage';
      case PaymentCategoryFilter.utilitiesOnly:
        return 'Total Utilities by Coverage';
      case PaymentCategoryFilter.all:
        return 'Total by Coverage (All)';
    }
  }

  @override
  Widget build(BuildContext context) {
    final listDesign = ListDesign.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final backgroundColor = listDesign.background;
    final tileColor = listDesign.card;
    final primaryColor = colorScheme.primary;
    final textColor = colorScheme.onSurface;
    final subTextColor = listDesign.mutedText;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: Text(
          'Rent Monitoring: ${monthTitleFmt.format(currentMonth)}',
          style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: tileColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: textColor),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            decoration: BoxDecoration(
              color: tileColor,
              border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(icon: Icon(Icons.chevron_left, color: subTextColor), onPressed: () => _changeMonth(-1)),
                Column(
                  children: [
                    Text(currency.format(totalCollected), style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: primaryColor)),
                    const SizedBox(height: 4),
                    Text(_getFilterLabel(), style: TextStyle(color: subTextColor, fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
                IconButton(icon: Icon(Icons.chevron_right, color: subTextColor), onPressed: () => _changeMonth(1)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    style: TextStyle(color: textColor),
                    onChanged: (value) {
                      setState(() => _searchQuery = value);
                      _applyFiltersAndSort();
                    },
                    decoration: InputDecoration(
                      hintText: 'Search tenant, building, unit, amount, date...',
                      hintStyle: TextStyle(color: Colors.grey.shade400),
                      prefixIcon: const Icon(Icons.search, color: Colors.grey),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      filled: true,
                      fillColor: tileColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<PaymentCategoryFilter>(
                  icon: Icon(Icons.filter_list_alt, color: primaryColor),
                  tooltip: 'Filter Categories',
                  color: tileColor,
                  surfaceTintColor: Colors.transparent,
                  initialValue: _categoryFilter,
                  onSelected: (filter) {
                    setState(() => _categoryFilter = filter);
                    _applyFiltersAndSort();
                    _saveSettings();
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: PaymentCategoryFilter.rentOnly,
                      child: Row(children: [Icon(Icons.home_work_outlined, size: 20, color: _categoryFilter == PaymentCategoryFilter.rentOnly ? primaryColor : Colors.grey), const SizedBox(width: 12), Text('Rent Only')]),
                    ),
                    PopupMenuItem(
                      value: PaymentCategoryFilter.utilitiesOnly,
                      child: Row(children: [Icon(Icons.bolt, size: 20, color: _categoryFilter == PaymentCategoryFilter.utilitiesOnly ? primaryColor : Colors.grey), const SizedBox(width: 12), Text('Utilities Only')]),
                    ),
                    PopupMenuItem(
                      value: PaymentCategoryFilter.all,
                      child: Row(children: [Icon(Icons.list_alt, size: 20, color: _categoryFilter == PaymentCategoryFilter.all ? primaryColor : Colors.grey), const SizedBox(width: 12), Text('All Payments')]),
                    ),
                  ],
                ),
                PopupMenuButton<PaymentSortOption>(
                  icon: Icon(Icons.sort, color: textColor),
                  color: tileColor,
                  surfaceTintColor: Colors.transparent,
                  onSelected: (option) {
                    setState(() => _sortOption = option);
                    _applyFiltersAndSort();
                    _saveSettings();
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(value: PaymentSortOption.tenantAZ, child: Text('Tenant (A-Z)')),
                    PopupMenuItem(value: PaymentSortOption.tenantNewest, child: Text('Tenant (Newest First)')),
                    PopupMenuItem(value: PaymentSortOption.tenantOldest, child: Text('Tenant (Oldest First)')),
                    PopupMenuItem(value: PaymentSortOption.unitAZ, child: Text('Unit (A-Z)')),
                    PopupMenuItem(value: PaymentSortOption.unitNewest, child: Text('Unit (Newest First)')),
                    PopupMenuItem(value: PaymentSortOption.unitOldest, child: Text('Unit (Oldest First)')),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : filteredPayments.isEmpty
                    ? Center(
                        child: Text('No payments found.', style: TextStyle(color: subTextColor)),
                      )
                    : ListView.builder(
                        itemCount: filteredPayments.length,
                        itemBuilder: (context, index) {
                          final p = filteredPayments[index];
                          final amount = currency.format(p['amount_paid']);
                          final dateStr = p['payment_date'] != null ? dateFmt.format(DateTime.parse(p['payment_date'])) : '-';

                          final tenantName = p['tenants']?['name'] ?? 'Unknown Tenant';
                          final unitData = p['invoices']?['leases']?['units'];
                          final unitNumber = unitData?['unit_number'];
                          final building = unitData?['building'];
                          final unitName = [building, unitNumber]
                              .where((value) => value != null && value.toString().trim().isNotEmpty)
                              .map((value) => value.toString().trim())
                              .join(' ');

                          final bool isUnitSorted = isUnitSortOption(_sortOption);
                          final unitLabel = unitName.isNotEmpty ? unitName : 'No Unit';

                          return Card(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            elevation: 0,
                            color: tileColor,
                            surfaceTintColor: Colors.transparent,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: primaryColor.withOpacity(0.1),
                                child: Icon(Icons.receipt_long, color: primaryColor, size: 20),
                              ),
                              title: Text(
                                isUnitSorted ? unitLabel : tenantName,
                                style: TextStyle(fontWeight: FontWeight.w600, color: textColor),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(isUnitSorted ? tenantName : unitLabel, style: TextStyle(color: subTextColor)),
                                  Text(dateStr, style: TextStyle(color: subTextColor)),
                                ],
                              ),
                              trailing: Text(amount, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textColor)),
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PaymentDetailsPage(payment: p))),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
