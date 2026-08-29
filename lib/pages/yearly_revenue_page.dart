import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'monthly_payments_page.dart';

class YearlyRevenuePage extends StatefulWidget {
  final PaymentCategoryFilter initialFilter;

  const YearlyRevenuePage({
    super.key,
    this.initialFilter = PaymentCategoryFilter.rentOnly,
  });

  @override
  State<YearlyRevenuePage> createState() => _YearlyRevenuePageState();
}

class _YearlyRevenuePageState extends State<YearlyRevenuePage> {
  final supabase = Supabase.instance.client;

  // State
  int currentYear = DateTime.now().year;
  bool isLoading = true;

  // Data: List of 12 months, each containing total revenue
  List<Map<String, dynamic>> monthlyData = [];
  double totalYearlyRevenue = 0.0;

  // Filter State
  late PaymentCategoryFilter _categoryFilter;

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final monthFmt = DateFormat('MMMM');

  // Colors adapted from your other pages
  final Color primaryColor = const Color(0xFF306993);
  final Color backgroundColor = const Color(0xFFF1F1F1);
  final Color tileColor = Colors.white;
  final Color textColor = Colors.black87;
  final Color subTextColor = Colors.grey.shade600;

  @override
  void initState() {
    super.initState();
    _categoryFilter = widget.initialFilter; // Initialize with passed filter
    fetchYearlyData();
  }

  Future<void> fetchYearlyData() async {
    setState(() => isLoading = true);
    try {
      final startOfYear = DateTime(currentYear, 1, 1);
      final startOfNextYear = DateTime(currentYear + 1, 1, 1);

      final startStr = DateFormat('yyyy-MM-dd').format(startOfYear);
      final endStr = DateFormat('yyyy-MM-dd').format(startOfNextYear);

      // Fetch all payments for the year with invoice categories
      final response = await supabase
          .from('payments')
          .select('amount_paid, payment_date, invoices(category)')
          .gte('payment_date', startStr)
          .lt('payment_date', endStr);

      // Initialize buckets for 12 months
      List<double> monthTotals = List.filled(12, 0.0);
      double yearTotal = 0.0;

      for (var p in response) {
        // 1. Filter Logic (Same as Monthly Page)
        final invoice = p['invoices'];
        final category = (invoice?['category'] ?? '').toString().toLowerCase();

        bool isUtility = category.contains('utility') ||
            category.contains('electric') ||
            category.contains('water') ||
            category.contains('internet');

        bool keep = false;
        switch (_categoryFilter) {
          case PaymentCategoryFilter.rentOnly:
            keep = !isUtility;
            break;
          case PaymentCategoryFilter.utilitiesOnly:
            keep = isUtility;
            break;
          case PaymentCategoryFilter.all:
            keep = true;
            break;
        }

        if (!keep) continue;

        // 2. Aggregate Data
        final dateStr = p['payment_date'] as String?;
        final amount = (p['amount_paid'] ?? 0.0) as num;

        if (dateStr != null) {
          final date = DateTime.parse(dateStr);
          // Ensure the payment belongs to the current visualized year (sanity check)
          if (date.year == currentYear) {
            int monthIndex = date.month - 1; // 0 for Jan, 11 for Dec
            monthTotals[monthIndex] += amount.toDouble();
            yearTotal += amount.toDouble();
          }
        }
      }

      // 3. Prepare List Data for UI
      List<Map<String, dynamic>> finalMonthlyList = [];
      final now = DateTime.now();

      for (int i = 0; i < 12; i++) {
        DateTime monthDate = DateTime(currentYear, i + 1, 1);

        // Determine status (Past, Current, Future) for styling
        String status = 'past';
        if (currentYear == now.year && (i + 1) == now.month) status = 'current';
        if (currentYear > now.year || (currentYear == now.year && (i + 1) > now.month)) status = 'future';

        finalMonthlyList.add({
          'monthDate': monthDate,
          'total': monthTotals[i],
          'status': status,
        });
      }

      if (mounted) {
        setState(() {
          monthlyData = finalMonthlyList;
          totalYearlyRevenue = yearTotal;
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading yearly data: $e')),
        );
      }
    }
  }

  void _changeYear(int yearsToAdd) {
    setState(() {
      currentYear += yearsToAdd;
    });
    fetchYearlyData();
  }

  String _getFilterLabel() {
    switch (_categoryFilter) {
      case PaymentCategoryFilter.rentOnly:
        return "Rent Revenue";
      case PaymentCategoryFilter.utilitiesOnly:
        return "Utilities Revenue";
      case PaymentCategoryFilter.all:
        return "Total Revenue";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: Text("Yearly Overview: $currentYear", style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: tileColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: textColor),
        actions: [
          // Reuse the filter menu from monthly page
          PopupMenuButton<PaymentCategoryFilter>(
            icon: Icon(Icons.filter_list_alt, color: primaryColor),
            tooltip: 'Filter Categories',
            color: tileColor,
            surfaceTintColor: Colors.transparent,
            initialValue: _categoryFilter,
            onSelected: (filter) {
              setState(() => _categoryFilter = filter);
              fetchYearlyData();

              ScaffoldMessenger.of(context).clearSnackBars();
              String msg = '';
              if (filter == PaymentCategoryFilter.rentOnly) msg = "Showing Rent Revenue";
              if (filter == PaymentCategoryFilter.utilitiesOnly) msg = "Showing Utilities Revenue";
              if (filter == PaymentCategoryFilter.all) msg = "Showing All Revenue";
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 1)));
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: PaymentCategoryFilter.rentOnly,
                child: Row(children: [Icon(Icons.home_work_outlined, color: _categoryFilter == PaymentCategoryFilter.rentOnly ? primaryColor : Colors.grey), const SizedBox(width: 8), Text('Rent Only')]),
              ),
              PopupMenuItem(
                value: PaymentCategoryFilter.utilitiesOnly,
                child: Row(children: [Icon(Icons.bolt, color: _categoryFilter == PaymentCategoryFilter.utilitiesOnly ? primaryColor : Colors.grey), const SizedBox(width: 8), Text('Utilities Only')]),
              ),
              PopupMenuItem(
                value: PaymentCategoryFilter.all,
                child: Row(children: [Icon(Icons.list_alt, color: _categoryFilter == PaymentCategoryFilter.all ? primaryColor : Colors.grey), const SizedBox(width: 8), Text('All Revenue')]),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Summary Header (Style matched to MonthlyReceivablesPage reference)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              color: tileColor,
              border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: Icon(Icons.chevron_left, color: subTextColor),
                  onPressed: () => _changeYear(-1),
                ),
                Column(
                  children: [
                    Text(
                      "TOTAL COLLECTED IN $currentYear",
                      style: TextStyle(
                        color: subTextColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      currency.format(totalYearlyRevenue),
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: textColor, // Reference uses theme onSurface
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: primaryColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _getFilterLabel(),
                        style: TextStyle(
                            fontSize: 12,
                            color: primaryColor,
                            fontWeight: FontWeight.w600
                        ),
                      ),
                    )
                  ],
                ),
                IconButton(
                  icon: Icon(Icons.chevron_right, color: subTextColor),
                  onPressed: () => _changeYear(1),
                ),
              ],
            ),
          ),

          // 2. Monthly List
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
              padding: const EdgeInsets.only(top: 12, bottom: 20),
              itemCount: monthlyData.length,
              itemBuilder: (context, index) {
                final item = monthlyData[index];
                final date = item['monthDate'] as DateTime;
                final total = (item['total'] as num).toDouble();
                final status = item['status'] as String;

                // Visual styling based on status (current month, past, future)
                final isCurrent = status == 'current';
                final isFuture = status == 'future';

                // Opacity for future months
                final opacity = isFuture ? 0.5 : 1.0;

                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: tileColor,
                    borderRadius: BorderRadius.circular(12),
                    border: isCurrent ? Border.all(color: primaryColor, width: 1.5) : null, // Highlight current month
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        spreadRadius: 1,
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? primaryColor
                            : isFuture ? Colors.grey.shade200 : primaryColor.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                          Icons.calendar_month,
                          color: isCurrent
                              ? Colors.white
                              : isFuture ? Colors.grey : primaryColor,
                          size: 18
                      ),
                    ),
                    title: Opacity(
                      opacity: opacity,
                      child: Text(
                        monthFmt.format(date),
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: textColor
                        ),
                      ),
                    ),
                    subtitle: isCurrent
                        ? Padding(
                      padding: const EdgeInsets.only(top: 2.0),
                      child: Text("Current Month", style: TextStyle(color: primaryColor, fontSize: 12, fontWeight: FontWeight.bold)),
                    )
                        : null,
                    trailing: Opacity(
                      opacity: opacity,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            currency.format(total),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: total > 0 ? textColor : Colors.grey.shade400,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(Icons.chevron_right, size: 20, color: Colors.grey.shade400),
                        ],
                      ),
                    ),
                    onTap: () {
                      // Navigate to the Monthly Payments Page for details
                      // Pass the current filter back to the monthly page
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MonthlyPaymentsPage(
                            initialMonth: date,
                            initialFilter: _categoryFilter, // Persist filter on drill-down
                          ),
                        ),
                      ).then((_) {
                        // Refresh when coming back in case data changed
                        fetchYearlyData();
                      });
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
}