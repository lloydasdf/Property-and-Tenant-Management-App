import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'add_unit_page.dart';
import 'unit_details_page.dart';

class UnitsPage extends StatefulWidget {
  final bool showScaffold;
  const UnitsPage({super.key, this.showScaffold = true});

  @override
  State<UnitsPage> createState() => _UnitsPageState();
}

class _UnitsPageState extends State<UnitsPage> {
  final supabase = Supabase.instance.client;
  List<Map<String, dynamic>> units = [];
  List<Map<String, dynamic>> filteredUnits = [];
  bool isLoading = true;
  String searchQuery = '';

  @override
  void initState() {
    super.initState();
    fetchUnits();
  }

  Future<void> fetchUnits() async {
    try {
      final response = await supabase
          .from('unit_list')
          .select(
            'id, building, unit_number, current_rent_amount, tenant_name',
          )
          .order('building', ascending: true)
          .order('unit_number', ascending: true);

      if (mounted) {
        setState(() {
          units = List<Map<String, dynamic>>.from(response);

          units.sort((a, b) {
            final buildingA = (a['building'] ?? '').toString().toLowerCase();
            final buildingB = (b['building'] ?? '').toString().toLowerCase();

            if (buildingA != buildingB) {
              return buildingA.compareTo(buildingB);
            }

            final numA = int.tryParse((a['unit_number'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
            final numB = int.tryParse((b['unit_number'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
            return numA.compareTo(numB);
          });

          filteredUnits = units;
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error loading units: $e")),
        );
      }
    }
  }

  void filterUnits(String query) {
    final q = query.toLowerCase();
    setState(() {
      searchQuery = query;
      filteredUnits = units.where((unit) {
        final building = (unit['building'] ?? '').toString().toLowerCase();
        final unitNumber = (unit['unit_number'] ?? '').toString().toLowerCase();
        final rent = (unit['current_rent_amount'] ?? '').toString().toLowerCase();
        final tenantName = (unit['tenant_name'] ?? 'Vacant').toString().toLowerCase();
        return building.contains(q) || unitNumber.contains(q) || rent.contains(q) || tenantName.contains(q);
      }).toList();
    });
  }

  Future<void> _openAddUnitPage() async {
    final unitAdded = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddUnitPage()),
    );

    if (unitAdded == true) {
      await fetchUnits();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Determine if we should show the desktop table view
    final isDesktop = MediaQuery.of(context).size.width > 900;
    
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 🔍 Search Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: filterUnits,
                  decoration: InputDecoration(
                    hintText: "Search by building, unit, rent, or tenant...",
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
                    icon: const Icon(Icons.add_home_outlined),
                    onPressed: _openAddUnitPage,
                    tooltip: 'Add Unit',
                  ),
                 IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: fetchUnits,
                    tooltip: 'Refresh',
                  ),
              ]
            ],
          ),
        ),

        // 🏢 Units List
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : filteredUnits.isEmpty
                  ? const Center(child: Text("No units found"))
                  : isDesktop
                      ? _buildDesktopTable()
                      : _buildMobileList(),
        ),
      ],
    );

    if (widget.showScaffold) {
      return Scaffold(
        appBar: AppBar(
          title: const Text("Units List"),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: fetchUnits,
            ),
          ],
        ),
        body: content,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _openAddUnitPage,
          icon: const Icon(Icons.add_home_outlined),
          label: const Text('Add Unit'),
        ),
      );
    } else {
      return content;
    }
  }

  Widget _buildMobileList() {
    return ListView.builder(
      itemCount: filteredUnits.length,
      itemBuilder: (context, index) {
        return _buildUnitCard(filteredUnits[index]);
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
              DataColumn(label: Text('Building / Unit', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Rent', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Tenant', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
            rows: filteredUnits.map((unit) {
               final building = (unit['building'] ?? '').toString().trim();
                final unitNumber = (unit['unit_number']?.toString().trim().isEmpty ?? true)
                    ? null
                    : unit['unit_number'].toString().trim();
                final rent = unit['current_rent_amount'] ?? 0;
                final tenantName = unit['tenant_name'] ?? "Vacant";
                final displayTitle = unitNumber == null ? building : "$building $unitNumber";

              return DataRow(cells: [
                DataCell(
                  Text(displayTitle, style: const TextStyle(fontWeight: FontWeight.w500)),
                  onTap: () => _openUnitDetails(unit),
                ),
                DataCell(Text("₱$rent")),
                DataCell(
                  Text(
                    tenantName, 
                    style: TextStyle(
                      fontWeight: tenantName == "Vacant" ? FontWeight.bold : FontWeight.normal,
                      color: tenantName == "Vacant" ? Theme.of(context).colorScheme.error : null
                    )
                  )
                ),
                DataCell(
                  IconButton(
                    icon: const Icon(Icons.arrow_forward_ios, size: 16),
                    onPressed: () => _openUnitDetails(unit),
                  ),
                ),
              ]);
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildUnitCard(Map<String, dynamic> unit) {
    final building = (unit['building'] ?? '').toString().trim();
    final unitNumber = (unit['unit_number']?.toString().trim().isEmpty ?? true)
        ? null
        : unit['unit_number'].toString().trim();
    final rent = unit['current_rent_amount'] ?? 0;
    final tenantName = unit['tenant_name'] ?? "Vacant";

    final displayTitle = unitNumber == null ? building : "$building $unitNumber";

    return InkWell(
      onTap: () => _openUnitDetails(unit),
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayTitle,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                "Rent: ₱$rent / month",
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 4),
              Text(
                "Tenant: $tenantName",
                style: TextStyle(
                  fontSize: 14,
                  color: tenantName == "Vacant"
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
                  fontWeight: tenantName == "Vacant" ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openUnitDetails(Map<String, dynamic> unit) {
    final building = (unit['building'] ?? '').toString().trim();
    final unitNumber = (unit['unit_number']?.toString().trim().isEmpty ?? true)
        ? null
        : unit['unit_number'].toString().trim();
        
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => UnitDetailsPage(
          unitId: unit['id'],
          building: building,
          unitNumber: unitNumber?.toString() ?? "",
        ),
      ),
    );
  }
}
