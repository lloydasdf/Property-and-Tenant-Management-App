import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'add_unit_page.dart';
import 'unit_details_page.dart';

class VacantUnitsPage extends StatefulWidget {
  final bool showScaffold;
  const VacantUnitsPage({super.key, this.showScaffold = true});

  @override
  State<VacantUnitsPage> createState() => _VacantUnitsPageState();
}

class _VacantUnitsPageState extends State<VacantUnitsPage> {
  final supabase = Supabase.instance.client;
  List<Map<String, dynamic>> units = [];
  List<Map<String, dynamic>> filteredUnits = [];
  bool isLoading = true;
  String searchQuery = '';

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);

  @override
  void initState() {
    super.initState();
    fetchVacantUnits();
  }

  Future<void> fetchVacantUnits() async {
    try {
      final activeLeases = await supabase
          .from('leases')
          .select('unit_id')
          .eq('status', 'Active');
      
      final occupiedUnitIds = List<Map<String, dynamic>>.from(activeLeases)
          .map((l) => l['unit_id'])
          .toSet();

      final response = await supabase
          .from('units')
          .select('id, building, unit_number, current_rent_amount, is_demolished')
          .order('building', ascending: true)
          .order('unit_number', ascending: true);

      final allUnits = List<Map<String, dynamic>>.from(response);

      final vacantList = allUnits
          .where(
            (u) =>
                !occupiedUnitIds.contains(u['id']) && (u['is_demolished'] != true),
          )
          .toList();

      if (mounted) {
        setState(() {
          units = vacantList;
          filteredUnits = units;
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error loading vacant units: $e")),
        );
      }
    }
  }

  Future<void> _demolishUnit(Map<String, dynamic> unit) async {
    final building = (unit['building'] ?? '').toString().trim();
    final unitNumber = (unit['unit_number'] ?? '').toString().trim();
    final displayTitle = unitNumber.isEmpty ? building : '$building $unitNumber';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Demolish unit?'),
        content: Text(
          '$displayTitle will be hidden from the Vacant Units page but retained for lease history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Demolish'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await supabase.from('units').update({'is_demolished': true}).eq('id', unit['id']);
      await fetchVacantUnits();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$displayTitle marked as demolished.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error demolishing unit: $e')),
      );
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
        return building.contains(q) || unitNumber.contains(q) || rent.contains(q);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;

        final content = Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                   Expanded(
                    child: TextField(
                      onChanged: filterUnits,
                      decoration: InputDecoration(
                        hintText: "Search by building, unit, or rent...",
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  if (!widget.showScaffold) 
                    IconButton(icon: const Icon(Icons.refresh), onPressed: fetchVacantUnits),
                ],
              ),
            ),
            
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filteredUnits.isEmpty
                      ? const Center(child: Text("No vacant units found! Good job! 🎉"))
                      : isDesktop
                          ? _buildDesktopTable()
                          : _buildMobileList(),
            ),
          ],
        );

        if (widget.showScaffold) {
          return Scaffold(
            appBar: AppBar(
              title: const Text("Vacant Units"),
              centerTitle: true,
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: fetchVacantUnits,
                ),
              ],
            ),
            body: content,
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () async {
                final added = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const AddUnitPage()),
                );
                if (added == true) {
                  fetchVacantUnits();
                }
              },
              icon: const Icon(Icons.add_home_outlined),
              label: const Text('Add Unit'),
            ),
          );
        } else {
          return content;
        }
      },
    );
  }

  Widget _buildMobileList() {
    return ListView.builder(
      itemCount: filteredUnits.length,
      itemBuilder: (context, index) {
        final unit = filteredUnits[index];
        final building = (unit['building'] ?? '').toString().trim();
        final unitNumber = (unit['unit_number']?.toString().trim() ?? '');
        final rent = unit['current_rent_amount'] ?? 0;
        
        final displayTitle = unitNumber.isEmpty ? building : "$building $unitNumber";

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          elevation: 2,
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.green,
              child: Icon(Icons.meeting_room_outlined, color: Colors.white),
            ),
            title: Text(
              displayTitle,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            subtitle: Text("Target Rent: ${currency.format(rent)} / month"),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Demolish unit',
                  onPressed: () => _demolishUnit(unit),
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                ),
                const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
              ],
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => UnitDetailsPage(
                    unitId: unit['id'],
                    building: building,
                    unitNumber: unitNumber,
                  ),
                ),
              );
            },
          ),
        );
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
              DataColumn(label: Text('Unit', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Target Rent', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Action', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
            rows: filteredUnits.map((unit) {
              final building = (unit['building'] ?? '').toString().trim();
              final unitNumber = (unit['unit_number']?.toString().trim() ?? '');
              final rent = unit['current_rent_amount'] ?? 0;
              final displayTitle = unitNumber.isEmpty ? building : "$building $unitNumber";

              return DataRow(cells: [
                DataCell(Text(displayTitle, style: const TextStyle(fontWeight: FontWeight.w500))),
                DataCell(Text(currency.format(rent))),
              DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Demolish unit',
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        onPressed: () => _demolishUnit(unit),
                      ),
                      IconButton(
                        icon: const Icon(Icons.arrow_forward_ios, size: 16),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => UnitDetailsPage(
                                unitId: unit['id'],
                                building: building,
                                unitNumber: unitNumber,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  )),
              ]);
            }).toList(),
          ),
        ),
      ),
    );
  }
}
