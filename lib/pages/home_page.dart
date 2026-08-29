import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Required for SystemUiOverlayStyle
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:async';

import 'tenants_page.dart';
import 'units_page.dart';
// Hide MonthlyPaymentsPage from reports_page import to prevent conflicts if any exist
import 'reports_page.dart' hide MonthlyPaymentsPage;
import 'add_tenant_page.dart';
import 'add_unit_page.dart';
import 'leases_page.dart';
import 'settings_page.dart';
import 'invoices_page.dart';
import 'vacant_units_page.dart';
import 'revenue_reports_options_page.dart';
import 'monthly_receivables_page.dart';
import 'add_lease_page.dart';
import 'tasks_page.dart';
import 'expenses_page.dart';
import 'add_expense_page.dart';
import 'pdf_services_page.dart';

enum DashboardPage { dashboard, tenants, units, invoices, reports, expenses, tasks, settings, leases }

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  DashboardPage _currentPage = DashboardPage.dashboard;

  // Metrics
  int totalTenants = 0;
  int totalUnits = 0;
  int vacantUnits = 0;
  double totalReceivables = 0.0; // This serves as "Receivables - All"
  double receivablesThisMonth = 0.0; // New metric for "Receivables - Month"
  double targetMonthlyRent = 0.0;

  // Revenue Metrics
  double revenueThisMonth = 0.0;
  double revenueYTD = 0.0;
  double expensesThisMonth = 0.0;
  double expensesYTD = 0.0;

  // Task Metrics
  int pendingTasksCount = 0;

  // Chart Data
  List<double> monthlyRevenue = List.filled(12, 0.0);
  List<double> monthlyExpenses = List.filled(12, 0.0);
  List<String> monthLabels = List.filled(12, '');

  // Chart Interaction State
  int _touchedIndex = -1;

  // Visibility States
  bool _isRevenueVisible = true;
  bool _isReceivablesVisible = true;
  bool _isTargetRentVisible = true;

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final currencyCompact = NumberFormat.compactCurrency(locale: 'en_PH', symbol: '₱', decimalDigits: 1);

  @override
  void initState() {
    super.initState();
    fetchDashboardData();
  }

  @override
  void dispose() {
    super.dispose();
  }

  // Helper to determine if a payment is for Rent based on invoice category
  bool _isRentPayment(Map<String, dynamic> payment) {
    // Safe access to nested invoice object
    final invoice = payment['invoices'];

    // If no invoice is linked, we assume it's a direct rent payment (default behavior)
    if (invoice == null) return true;

    final category = (invoice['category'] ?? '').toString().toLowerCase();

    // Check for utility keywords to exclude
    bool isUtility = category.contains('utility') ||
        category.contains('electric') ||
        category.contains('water') ||
        category.contains('internet');

    return !isUtility;
  }

  Future<void> fetchDashboardData() async {
    try {
      setState(() => isLoading = true);

      final tenantsCount = await supabase
          .from('tenants')
          .count()
          .eq('active', true);
      final unitsRes = await supabase.from('units').select('id, is_demolished');
      final allUnits = List<Map<String, dynamic>>.from(unitsRes);
      final activeUnits = allUnits
          .where((u) => u['is_demolished'] != true)
          .toList();
      final activeUnitIds = activeUnits.map((u) => u['id']).toSet();
      final unitsCount = activeUnits.length;

      final activeLeaseUnitsRes = await supabase
          .from('leases')
          .select('unit_id')
          .eq('status', 'Active');
      final activeLeasedUnitIds = List<Map<String, dynamic>>.from(activeLeaseUnitsRes)
          .map((l) => l['unit_id'])
          .where((id) => id != null && activeUnitIds.contains(id))
          .toSet();

      final calculatedVacant = unitsCount - activeLeasedUnitIds.length;

      final activeLeasesRes = await supabase.from('leases').select('rent_amount').eq('status', 'Active');
      double targetRentSum = 0.0;
      for(var l in activeLeasesRes) targetRentSum += (l['rent_amount'] ?? 0.0) as num;

      // Receivables - All (Active Leases) - RENT ONLY
      // We fetch category to filter in memory
      final activeRecRes = await supabase.from('invoice_payment_status')
          .select('balance, category')
          .gt('balance', 0)
          .eq('lease_status', 'Active');

      double activeRecSum = 0.0;
      for (var r in activeRecRes) {
        final category = r['category'];
        // Filter: Include if category is null OR category is "Rent" (case insensitive)
        bool isRent = category == null ||
            category.toString().trim().isEmpty ||
            category.toString().trim().toLowerCase() == 'rent';

        if (isRent) {
          activeRecSum += (r['balance'] ?? 0.0) as num;
        }
      }

      // Dates Setup
      final now = DateTime.now();
      final startOfMonth = DateTime(now.year, now.month, 1);
      final startNextMonth = DateTime(now.year, now.month + 1, 1);
      final startOfYear = DateTime(now.year, 1, 1);

      final startMonthStr = DateFormat('yyyy-MM-dd').format(startOfMonth);
      final endMonthStr = DateFormat('yyyy-MM-dd').format(startNextMonth);
      final startYearStr = DateFormat('yyyy-MM-dd').format(startOfYear);

      // Receivables - Month (Due this month) - RENT ONLY
      double recMonthSum = 0.0;
      try {
        final recMonthRes = await supabase.from('invoice_payment_status')
            .select('balance, category')
            .gt('balance', 0)
            .gte('due_date', startMonthStr)
            .lt('due_date', endMonthStr);

        for (var r in recMonthRes) {
          final category = r['category'];
          // Filter: Include if category is null OR category is "Rent" (case insensitive)
          bool isRent = category == null ||
              category.toString().trim().isEmpty ||
              category.toString().trim().toLowerCase() == 'rent';

          if (isRent) {
            recMonthSum += (r['balance'] ?? 0.0) as num;
          }
        }
      } catch (e) {
        debugPrint("Note: Could not filter receivables by month: $e");
      }

      final tasksCount = await supabase.from('tasks').count().eq('completed', false);

      // --- REVENUE CALCULATION (Filtered for Rent Only) ---

      // 1. Revenue This Month
      final revenueMonthRes = await supabase
          .from('payments')
          .select('amount_paid, invoices(category)') // Fetch category to filter
          .gte('payment_date', startMonthStr)
          .lt('payment_date', endMonthStr);

      double revMonthSum = 0.0;
      for (var p in revenueMonthRes) {
        if (_isRentPayment(p)) {
          revMonthSum += (p['amount_paid'] ?? 0.0) as num;
        }
      }

      // 2. Revenue YTD
      final revenueYearRes = await supabase
          .from('payments')
          .select('amount_paid, invoices(category)') // Fetch category to filter
          .gte('payment_date', startYearStr)
          .lt('payment_date', endMonthStr);

      double revYearSum = 0.0;
      for (var p in revenueYearRes) {
        if (_isRentPayment(p)) {
          revYearSum += (p['amount_paid'] ?? 0.0) as num;
        }
      }

      final expensesMonthRes = await supabase.from('expenses').select('amount').gte('date', startMonthStr).lt('date', endMonthStr);
      double expMonthSum = 0.0;
      for (var e in expensesMonthRes) expMonthSum += (e['amount'] ?? 0.0) as num;

      final expensesYearRes = await supabase.from('expenses').select('amount').gte('date', startYearStr).lt('date', endMonthStr);
      double expYearSum = 0.0;
      for (var e in expensesYearRes) expYearSum += (e['amount'] ?? 0.0) as num;

      // Chart Data Logic
      final startOfWindow = DateTime(now.year, now.month - 11, 1);
      final startWindowStr = DateFormat('yyyy-MM-dd').format(startOfWindow);

      // 3. Revenue History (Filtered for Rent Only)
      final paymentsHistoryRes = await supabase
          .from('payments')
          .select('amount_paid, payment_date, invoices(category)') // Fetch category
          .gte('payment_date', startWindowStr)
          .order('payment_date', ascending: true);

      final expensesHistoryRes = await supabase.from('expenses').select('amount, date').gte('date', startWindowStr).order('date', ascending: true);

      List<double> revHistory = List.filled(12, 0.0);
      List<double> expHistory = List.filled(12, 0.0);
      List<String> labels = [];

      for (int i = 0; i < 12; i++) {
        final d = DateTime(now.year, now.month - 11 + i, 1);
        labels.add(DateFormat('MMM').format(d));
      }

      for (var p in paymentsHistoryRes) {
        // Apply Rent filter to chart data as well
        if (!_isRentPayment(p)) continue;

        final amount = (p['amount_paid'] ?? 0.0) as num;
        final dateStr = p['payment_date'] as String?;
        if (dateStr != null) {
          final pDate = DateTime.parse(dateStr);
          int index = (pDate.year - startOfWindow.year) * 12 + (pDate.month - startOfWindow.month);
          if (index >= 0 && index < 12) revHistory[index] += amount.toDouble();
        }
      }

      for (var e in expensesHistoryRes) {
        final amount = (e['amount'] ?? 0.0) as num;
        final dateStr = e['date'] as String?;
        if (dateStr != null) {
          final eDate = DateTime.parse(dateStr);
          int index = (eDate.year - startOfWindow.year) * 12 + (eDate.month - startOfWindow.month);
          if (index >= 0 && index < 12) expHistory[index] += amount.toDouble();
        }
      }

      if (!mounted) return;
      setState(() {
        totalTenants = tenantsCount;
        totalUnits = unitsCount;
        vacantUnits = calculatedVacant < 0 ? 0 : calculatedVacant;
        totalReceivables = activeRecSum; // Assign All
        receivablesThisMonth = recMonthSum; // Assign Month
        targetMonthlyRent = targetRentSum;

        revenueThisMonth = revMonthSum;
        revenueYTD = revYearSum;
        expensesThisMonth = expMonthSum;
        expensesYTD = expYearSum;

        monthlyRevenue = revHistory;
        monthlyExpenses = expHistory;
        monthLabels = labels;
        pendingTasksCount = tasksCount;
        isLoading = false;
      });

    } catch (e) {
      debugPrint('Dashboard fetch error: $e');
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _showVacantUnitPicker(BuildContext context) async {
    // ... existing implementation ...
    try {
      final activeLeases = await supabase.from('leases').select('unit_id').eq('status', 'Active');
      final occupiedIds = List<Map<String, dynamic>>.from(activeLeases).map((l) => l['unit_id']).toSet();
      final unitsRes = await supabase
          .from('units')
          .select('id, building, unit_number, current_rent_amount, is_demolished')
          .order('building');
      final vacantUnits = List<Map<String, dynamic>>.from(unitsRes)
          .where((u) => !occupiedIds.contains(u['id']) && u['is_demolished'] != true)
          .toList();

      if (!mounted) return;
      if (vacantUnits.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("No vacant units available!")));
        return;
      }
      showModalBottomSheet(
        context: context,
        builder: (ctx) => Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Select a Unit to Lease", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: vacantUnits.length,
                  itemBuilder: (ctx, i) {
                    final u = vacantUnits[i];
                    final name = "${u['building']} ${u['unit_number'] ?? ''}";
                    final rent = u['current_rent_amount'] ?? 0.0;
                    return ListTile(
                      leading: const Icon(Icons.meeting_room_outlined, color: Colors.green),
                      title: Text(name),
                      subtitle: Text("Rent: ₱$rent"),
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.push(context, MaterialPageRoute(builder: (_) => AddLeasePage(unitId: u['id'].toString(), unitName: name, defaultRent: (rent as num).toDouble()))).then((_) => fetchDashboardData());
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error loading units: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 900;

    // --- NEW LAYOUT WIDGETS ---

    Widget buildHeaderStats() {
      // 1. Top Row: Receivables & Revenue
      return Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left Card: Revenue (Month) - Blue
              Expanded(
                child: _buildStaticRevenueCard(),
              ),
              const SizedBox(width: 12),
              // Right Card: Receivables (All) - Orange
              Expanded(
                child: _buildStaticReceivablesCard(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 2. Middle Row: Target Rent - Green Bar
          _buildTargetRentBar(),
          const SizedBox(height: 12),
          // 3. Bottom Grid: Tenants, Units, Vacant, Tasks
          GridView.count(
            crossAxisCount: isDesktop ? 4 : 2, // 2 columns on mobile, 4 on desktop
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 3.0,
            children: [
              _buildCompactStatCard(
                label: "Tenants",
                value: "$totalTenants",
                icon: Icons.groups,
                iconColor: Colors.blue[700]!,
                valueColor: Colors.blue[900]!,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TenantsPage())),
              ),
              _buildCompactStatCard(
                label: "Units",
                value: "$totalUnits",
                icon: Icons.house, // House icon
                iconColor: Colors.blue[700]!,
                valueColor: Colors.teal[800]!,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UnitsPage())),
              ),
              _buildCompactStatCard(
                label: "Vacant",
                value: "$vacantUnits",
                icon: Icons.meeting_room_outlined, // Open door icon
                iconColor: Colors.orange[800]!,
                valueColor: Colors.black87,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VacantUnitsPage())),
              ),
              _buildCompactStatCard(
                label: "Tasks",
                value: "$pendingTasksCount",
                icon: Icons.checklist, // Checked bullet icon
                iconColor: Colors.green[700]!,
                valueColor: Colors.red[700]!,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TasksPage())),
              ),
            ],
          )
        ],
      );
    }

    Widget buildDashboardContent() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 70), // Increased top spacing significantly
          buildHeaderStats(),
          const SizedBox(height: 12),
          _buildRevenueChart(isDesktop),
          const SizedBox(height: 20), // Decreased bottom spacing
        ],
      );
    }

    Widget buildDesktopContent() {
      Widget content;
      String title;
      switch (_currentPage) {
        case DashboardPage.dashboard: title = "Dashboard"; content = buildDashboardContent(); break;
        case DashboardPage.tenants: title = "Tenants List"; content = const SizedBox(height: 600, child: TenantsPage(showScaffold: false)); break;
        case DashboardPage.units: title = "Units List"; content = const SizedBox(height: 600, child: UnitsPage(showScaffold: false)); break;
        case DashboardPage.invoices: title = "Invoices"; content = const SizedBox(height: 600, child: InvoicesPage(showScaffold: false)); break;
        case DashboardPage.reports: title = "Reports"; content = const SizedBox(height: 600, child: ReportsPage(showScaffold: false)); break;
        case DashboardPage.expenses: title = "Expenses"; content = const SizedBox(height: 600, child: ExpensesPage(showScaffold: false)); break;
        case DashboardPage.tasks: title = "Tasks"; content = const SizedBox(height: 600, child: TasksPage(showScaffold: false)); break;
        case DashboardPage.leases: title = "Leases"; content = const SizedBox(height: 600, child: LeasesPage(showScaffold: false)); break;
        case DashboardPage.settings: title = "Settings"; content = const SizedBox(height: 600, child: SettingsPage(showScaffold: false)); break;
      }

      return SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_currentPage != DashboardPage.dashboard) ...[
              Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
            ] else ... [
              Text("Dashboard", style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold, color: const Color(0xFF1E3A8A))),
            ],
            content,
          ],
        ),
      );
    }

    // New specific App Bar color to match image
    // Background color same as Scaffold background
    final backgroundColor = Color(0xFFF1F1F1);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        // Status bar color for Android
        statusBarColor: Colors.transparent, // Let the background color show
        // Status bar brightness (for iOS)
        statusBarBrightness: Brightness.light,
        // Status bar icon brightness (for Android) - Dark icons for light background
        statusBarIconBrightness: Brightness.dark,
        // Navigation bar color (Bottom bar)
        systemNavigationBarColor: backgroundColor, // Match the background
        // Navigation bar icon brightness
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: backgroundColor,
        // Removed AppBar for mobile to achieve the "same background color" and clean look
        appBar: isDesktop ? null : null,
        drawer: isDesktop ? null : Drawer(child: _buildDrawerContent(context, isDrawer: true, isDesktop: false)),
        body: isLoading
            ? const Center(child: CircularProgressIndicator())
            : isDesktop
            ? Row(
          children: [
            SizedBox(width: 250, child: _buildDrawerContent(context, isDrawer: false, isDesktop: true)),
            const VerticalDivider(width: 1),
            Expanded(child: buildDesktopContent()),
          ],
        )
            : SafeArea(
          child: RefreshIndicator(
            onRefresh: fetchDashboardData,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center, // Vertically center the content
                      children: [
                        buildDashboardContent(),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // --- NEW WIDGET HELPERS ---

  Widget _buildColoredCard({
    required String title,
    required String value,
    required Color startColor,
    required Color endColor,
    required bool isVisible,
    required VoidCallback onToggle,
    VoidCallback? onTap,
  }) {
    return Container(
      height: 100,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [startColor, endColor],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: startColor.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start, // Align to top for multiline
                  children: [
                    Expanded( // Add Expanded to allow text wrapping
                      child: Text(
                        title,
                        style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                        maxLines: 2, // Allow up to 2 lines
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    GestureDetector(
                      onTap: onToggle,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4.0, top: 0.0),
                        child: Icon(
                          isVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          color: Colors.white70,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  isVisible ? value : '₱ ••••••',
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // STATIC REVENUE CARD (MONTH)
  Widget _buildStaticRevenueCard() {
    return _buildColoredCard(
      title: "Revenue - Rent Only\n(Current Month)", // Added newline
      value: currencyCompact.format(revenueThisMonth),
      startColor: const Color(0xFF1E3A8A), // Dark Blue
      endColor: const Color(0xFF2563EB),   // Lighter Blue
      isVisible: _isRevenueVisible,
      onToggle: () => setState(() => _isRevenueVisible = !_isRevenueVisible),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RevenueReportsOptionsPage())),
    );
  }

  // STATIC RECEIVABLES CARD (ALL)
  Widget _buildStaticReceivablesCard() {
    return _buildColoredCard(
      title: "Receivables - Rent Only\n(All)", // Updated Title for clarity
      value: currencyCompact.format(totalReceivables),
      startColor: const Color(0xFFC2410C), // Darker Orange/Red 700
      endColor: const Color(0xFFEA580C),   // Orange 600
      isVisible: _isReceivablesVisible,
      onToggle: () => setState(() => _isReceivablesVisible = !_isReceivablesVisible),
      // CHANGED: Now navigates to MonthlyReceivablesPage instead of ReportsPage
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => MonthlyReceivablesPage(initialMonth: DateTime.now())),
      ),
    );
  }

  Widget _buildTargetRentBar() {
    return Container(
      height: 45,
      decoration: BoxDecoration(
        color: const Color(0xFF15803D), // Green 700
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(color: Colors.green.withOpacity(0.3), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LeasesPage())),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                // Left Side: View Leases
                const Text(
                  "View Leases",
                  style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                ),

                const Spacer(),

                // Right Side: Label + Value
                const Text(
                  "Total Active Lease: ",
                  style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
                ),
                GestureDetector(
                  onTap: () => setState(() => _isTargetRentVisible = !_isTargetRentVisible),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6.0),
                    child: Icon(
                      _isTargetRentVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: Colors.white70,
                      size: 16,
                    ),
                  ),
                ),
                Text(
                  _isTargetRentVisible ? currency.format(targetMonthlyRent) : '₱ ••••••',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactStatCard({
    required String label,
    required String value,
    required IconData icon,
    required Color iconColor,
    required Color valueColor,
    VoidCallback? onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: iconColor.withOpacity(0.1), // Very light bg for icon
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: iconColor, size: 18),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(color: Colors.grey[700], fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Text(
                  value,
                  style: TextStyle(color: valueColor, fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- REUSED / EXISTING WIDGETS ---

  Widget _buildRevenueChart([bool isDesktop = false]) {
    double maxValue = monthlyRevenue.reduce((a, b) => a > b ? a : b);
    double maxY = maxValue == 0 ? 10000 : maxValue * 1.2;
    // Make bars slightly wider for better visibility
    double barWidth = isDesktop ? 24 : 16;

    // Use Container with BoxDecoration to match the "Units" and "Tenants" cards style exactly
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10), // Matched to grid cards (10)
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // UPDATED: Header with Title only (removed button)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Monthly Income",
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Revenue trends over the last year",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey[500],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),

            // The Chart
            AspectRatio(
              aspectRatio: isDesktop ? 2.5 : 1.5, // Taller on mobile
              child: BarChart(
                BarChartData(
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      tooltipRoundedRadius: 8,
                      tooltipPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      tooltipMargin: 8,
                      tooltipBgColor: const Color(0xFF1E3A8A), // Dark blue background
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final amount = currencyCompact.format(rod.toY);
                        return BarTooltipItem(
                          '$amount\n',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                          children: [
                            TextSpan(
                              text: monthLabels[group.x.toInt()],
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                                fontWeight: FontWeight.normal,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    touchCallback: (FlTouchEvent event, barTouchResponse) {
                      setState(() {
                        if (!event.isInterestedForInteractions ||
                            barTouchResponse == null ||
                            barTouchResponse.spot == null) {
                          _touchedIndex = -1;
                          return;
                        }
                        _touchedIndex = barTouchResponse.spot!.touchedBarGroupIndex;
                      });
                    },
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: maxY / 4,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: Colors.grey[200],
                      strokeWidth: 1,
                      dashArray: [5, 5], // Dashed lines
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (double value, TitleMeta meta) {
                          int index = value.toInt();
                          if (index >= 0 && index < monthLabels.length) {
                            final isSelected = index == _touchedIndex;
                            return SideTitleWidget(
                              axisSide: meta.axisSide,
                              space: 8,
                              child: Text(
                                monthLabels[index],
                                style: TextStyle(
                                  color: isSelected ? const Color(0xFF1E88E5) : Colors.grey[400],
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.bold,
                                  fontSize: 10,
                                ),
                              ),
                            );
                          }
                          return const SizedBox();
                        },
                        reservedSize: 30,
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        getTitlesWidget: (value, meta) {
                          if (value == 0) return const SizedBox.shrink();
                          return Text(
                            NumberFormat.compact().format(value),
                            style: TextStyle(
                              color: Colors.grey[400],
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: List.generate(12, (index) {
                    final isSelected = index == _touchedIndex;
                    return BarChartGroupData(
                      x: index,
                      barRods: [
                        BarChartRodData(
                          toY: monthlyRevenue[index],
                          gradient: isSelected
                              ? const LinearGradient(
                            colors: [Color(0xFFEA580C), Color(0xFFFED7AA)], // Orange gradient when selected
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                          )
                              : const LinearGradient(
                            colors: [Color(0xFF1E3A8A), Color(0xFF60A5FA)], // Blue gradient normally
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                          ),
                          width: isSelected ? barWidth + 4 : barWidth, // Grow slightly when selected
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                          backDrawRodData: BackgroundBarChartRodData(
                            show: true,
                            toY: maxY, // Full height background
                            color: Colors.grey[100], // Very subtle background track
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({required String label, required IconData icon, required VoidCallback onTap}) {
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildDrawerContent(BuildContext context, {bool isDrawer = true, bool isDesktop = false}) {
    // ... existing drawer code ...
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        UserAccountsDrawerHeader(
          accountName: const Text("Leverizaland Inc.", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22)),
          accountEmail: const SizedBox.shrink(),
          currentAccountPicture: CircleAvatar(backgroundColor: Colors.white, child: Text("L", style: TextStyle(fontSize: 24, color: Theme.of(context).colorScheme.primary))),
          decoration: BoxDecoration(
            color: const Color(0xFF1E88E5), // Match app bar
            image: DecorationImage(
              image: const NetworkImage("https://images.unsplash.com/photo-1486406146926-c627a92ad1ab?ixlib=rb-4.0.3&auto=format&fit=crop&w=1170&q=80"),
              fit: BoxFit.cover,
              opacity: Theme.of(context).brightness == Brightness.dark ? 0.1 : 0.3,
            ),
          ),
        ),
        ListTile(leading: const Icon(Icons.dashboard), title: const Text('Dashboard'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.dashboard); else if(isDrawer) Navigator.pop(context); }, selected: _currentPage == DashboardPage.dashboard && isDesktop),
        ListTile(leading: const Icon(Icons.people), title: const Text('Tenants'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.tenants); else { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const TenantsPage())); } }, selected: _currentPage == DashboardPage.tenants && isDesktop),
        ListTile(leading: const Icon(Icons.apartment), title: const Text('Units'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.units); else { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const UnitsPage())); } }, selected: _currentPage == DashboardPage.units && isDesktop),
        ListTile(leading: const Icon(Icons.receipt_long), title: const Text('Invoices'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.invoices); else { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const InvoicesPage())); } }, selected: _currentPage == DashboardPage.invoices && isDesktop),
        ListTile(leading: const Icon(Icons.description), title: const Text('Lease Contracts'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.leases); else { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const LeasesPage())); } }, selected: _currentPage == DashboardPage.leases && isDesktop),
        ListTile(leading: const Icon(Icons.bar_chart), title: const Text('Reports'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.reports); else { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsPage())); } }, selected: _currentPage == DashboardPage.reports && isDesktop),
        ListTile(leading: const Icon(Icons.picture_as_pdf), title: const Text('PDF Services'), onTap: () { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const PdfServicesPage())); }),
        ListTile(leading: const Icon(Icons.attach_money), title: const Text('Expenses'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.expenses); else { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesPage())); } }, selected: _currentPage == DashboardPage.expenses && isDesktop),
        ListTile(leading: const Icon(Icons.view_kanban), title: const Text('Task Board'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.tasks); else { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const TasksPage())); } }, selected: _currentPage == DashboardPage.tasks && isDesktop),
        const Divider(),
        ListTile(leading: const Icon(Icons.settings), title: const Text('Settings'), onTap: () { if(isDesktop) setState(() => _currentPage = DashboardPage.settings); else { if(isDrawer) Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage())); } }, selected: _currentPage == DashboardPage.settings && isDesktop),
      ],
    );
  }
}
