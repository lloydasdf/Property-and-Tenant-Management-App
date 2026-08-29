import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'arrear_details_page.dart';
import '../list_design.dart';

class PropertyArrearsPage extends StatefulWidget {
  final String propertyName;
  // FIXED: Made optional so it doesn't break your other existing pages
  final String? tenantName;
  final List<Map<String, dynamic>> invoices;

  const PropertyArrearsPage({
    super.key,
    required this.propertyName,
    this.tenantName, // Removed 'required' keyword
    required this.invoices,
  });

  @override
  State<PropertyArrearsPage> createState() => _PropertyArrearsPageState();
}

class _PropertyArrearsPageState extends State<PropertyArrearsPage> {
  late List<Map<String, dynamic>> _invoices;
  final _currencyFormatter = NumberFormat.currency(locale: 'en_PH', symbol: '₱');

  // Filter State
  String _categoryFilter = 'All';

  @override
  void initState() {
    super.initState();
    // Create a local modifyable copy of the invoices list
    _invoices = List<Map<String, dynamic>>.from(widget.invoices);
  }

  List<Map<String, dynamic>> get _filteredInvoices {
    // 1. Filter
    var list = _invoices.where((inv) {
      if (_categoryFilter == 'All') return true;
      final category = (inv['category'] ?? 'Other').toString();

      if (_categoryFilter == 'Rent') {
        return category == 'Rent';
      } else if (_categoryFilter == 'Utilities') {
        return ['Water', 'Electricity', 'Utilities'].contains(category);
      } else if (_categoryFilter == 'Other') {
        return !['Rent', 'Water', 'Electricity', 'Utilities'].contains(category);
      }
      return true;
    }).toList();
    return list;
  }

  // Widget to build filter chips
  Widget _buildFilterChip(String label) {
    final isSelected = _categoryFilter == label;
    final colors = ListDesign.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          if (selected) setState(() => _categoryFilter = label);
        },
        selectedColor: colors.accentWash,
        labelStyle: TextStyle(
          color: isSelected ? colorScheme.primary : colorScheme.onSurface,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayList = _filteredInvoices;
    final colors = ListDesign.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(widget.propertyName),
        backgroundColor: colors.card,
        foregroundColor: colorScheme.onSurface,
        elevation: 0.5,
      ),
      body: Column(
        children: [
          // --- FILTER & SORT SECTION ---
          Container(
            color: colors.card,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                // Category Chips
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('All'),
                        _buildFilterChip('Rent'),
                        _buildFilterChip('Utilities'),
                        _buildFilterChip('Other'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          const Divider(height: 1),

          // --- CONTENT SECTION ---
          Expanded(
            child: _invoices.isEmpty
                ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline, size: 64, color: Colors.green),
                  SizedBox(height: 16),
                  Text("No arrears pending!", style: TextStyle(fontSize: 16, color: Colors.grey)),
                ],
              ),
            )
                : displayList.isEmpty
                ? const Center(
              child: Text("No items match your filter.", style: TextStyle(color: Colors.grey)),
            )
                : ListView.builder(
              padding: const EdgeInsets.only(top: 12, bottom: 24),
              itemCount: displayList.length,
              itemBuilder: (context, index) {
                final invoice = displayList[index];

                // Data extraction
                final invoiceId = invoice['invoice_id'].toString();
                final dateString = invoice['due_date'];
                final dueDate = dateString != null
                    ? DateFormat('MMM d, yyyy').format(DateTime.parse(dateString))
                    : 'No Date';
                final balance = (invoice['balance'] as num?)?.toDouble() ?? 0.0;
                final category = invoice['category'] ?? 'General';

                return Card(
                    elevation: 0,
                    color: colors.card,
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colors.cardBorder, width: 1),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ArrearDetailsPage(arrear: invoice),
                          ),
                        );

                        if (result == true && mounted) {
                          final mainIndex = _invoices.indexWhere((i) => i['invoice_id'].toString() == invoiceId);
                          if (mainIndex != -1) {
                            setState(() {
                              _invoices.removeAt(mainIndex);
                              if (_invoices.isEmpty) {
                                Navigator.pop(context, true);
                              }
                            });
                          }
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  // Left Side: Date and Category
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.calendar_today_outlined, size: 14, color: Colors.grey),
                                          const SizedBox(width: 6),
                                          Text(
                                            "Due: $dueDate",
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 15,
                                              color: colorScheme.onSurface,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: colors.accentWash,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          category.toUpperCase(),
                                          style: TextStyle(
                                            color: colorScheme.primary,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),

                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        _currencyFormatter.format(balance),
                                        style: const TextStyle(
                                          color: Color(0xFFAF2626),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                        ),
                                      ),
                                      const Text(
                                        "Balance",
                                        style: TextStyle(
                                          color: Colors.grey,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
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
}
