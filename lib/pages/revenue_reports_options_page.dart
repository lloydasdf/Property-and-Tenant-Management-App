import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'monthly_payments_page.dart';
import 'monthly_rent_monitoring_page.dart';
import 'yearly_revenue_page.dart';

class RevenueReportsOptionsPage extends StatefulWidget {
  const RevenueReportsOptionsPage({super.key});

  @override
  State<RevenueReportsOptionsPage> createState() => _RevenueReportsOptionsPageState();
}

class _RevenueReportsOptionsPageState extends State<RevenueReportsOptionsPage> {
  static const String _prefsTabKey = 'revenue_reports_selected_tab';

  int _currentIndex = 0;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _pages = [
      MonthlyRentMonitoringPage(initialMonth: now),
      MonthlyPaymentsPage(initialMonth: now),
      const YearlyRevenuePage(),
    ];
    _loadSelectedTab();
  }

  Future<void> _loadSelectedTab() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTab = prefs.getInt(_prefsTabKey);
      if (!mounted || savedTab == null || savedTab < 0 || savedTab >= _pages.length) return;
      setState(() => _currentIndex = savedTab);
    } catch (_) {
      // fallback to default tab 0
    }
  }

  Future<void> _saveSelectedTab(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefsTabKey, index);
  }

  @override
  Widget build(BuildContext context) {
    final navBarColor = const Color(0xFFE9EAF2);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        systemNavigationBarColor: navBarColor,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarDividerColor: navBarColor,
      ),
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: _pages,
        ),
        bottomNavigationBar: NavigationBar(
        backgroundColor: navBarColor,
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() => _currentIndex = index);
          _saveSelectedTab(index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_work_outlined),
            selectedIcon: Icon(Icons.home_work),
            label: 'Rent Monitoring',
          ),
          NavigationDestination(
            icon: Icon(Icons.payments_outlined),
            selectedIcon: Icon(Icons.payments),
            label: 'Monthly Revenue',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Yearly Revenue',
          ),
        ],
        ),
      ),
    );
  }
}
