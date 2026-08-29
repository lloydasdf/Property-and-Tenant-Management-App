import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/file_section_widget.dart';
import 'edit_lease_page.dart';
import 'edit_contact_page.dart';
import 'edit_tenant_details_page.dart';
import 'payment_details_page.dart';
import 'arrear_details_page.dart';
import 'add_invoice_page.dart';
import '../services/pdf_service.dart';

class LeaseDetailsPage extends StatefulWidget {
  final String leaseId;
  final String? initialChip;

  const LeaseDetailsPage({
    super.key,
    required this.leaseId,
    this.initialChip,
  });

  @override
  State<LeaseDetailsPage> createState() => _LeaseDetailsPageState();
}

class _LeaseDetailsPageState extends State<LeaseDetailsPage> {
  final supabase = Supabase.instance.client;
  final pdfService = PdfService();

  bool isLoading = true;
  bool isGeneratingPdf = false;

  Map<String, dynamic>? lease;
  Map<String, dynamic>? tenant;
  Map<String, dynamic>? unit;
  List<Map<String, dynamic>> contactPersons = [];

  String _chip = 'lease';

  // Payment Filters - Synced with UnitDetailsPage logic
  String _paymentHistoryFilter = 'Rent';
  final TextEditingController _paymentsSearchController = TextEditingController();

  // Arrears Data & State
  List<Map<String, dynamic>> _arrearsList = [];
  bool _isLoadingArrears = false;
  String _arrearsFilter = 'All'; // Changed default to 'All' to match Property Page features better
  final TextEditingController _arrearsSearchController = TextEditingController();

  // Arrears Sorting
  String _arrearsSortOption = 'Date: Oldest First';

  // Arrears Selection
  final Set<String> _selectedArrearsIds = {};
  bool get _isArrearsSelectionMode => _selectedArrearsIds.isNotEmpty;

  final currency = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  final dateFmt = DateFormat('MMMM d, yyyy');

  static const String _defaultSignatory = 'Alexander Eric R. Leveriza';
  static const String _leverizalandBillerAddress =
      'B5 L5 Marilag Subd. Zone 1, Dasmariñas City, Cavite';
  static const String _defaultBillerAddress =
      'Amuntay Extension Road, Brgy. Zone 3, Dasmariñas City, Cavite.';
  static const String _prefsSignatoryOptionKey = 'soa_signatory_option';
  static const String _prefsCustomSignatoryKey = 'soa_signatory_custom';
  static const String _prefsIncludeAssignatoryKey = 'soa_include_assignatory';
  static const String _prefsIncludeESignKey = 'soa_include_esign';

  String _selectedSignatoryOption = _defaultSignatory;
  String _customSignatoryName = '';
  bool _includeAssignatory = true;
  bool _includeESign = false;
  File? _signatureFile;

  @override
  void initState() {
    super.initState();
    _chip = widget.initialChip ?? 'lease';
    _loadSOAPrintConfig();
    _loadSignature();
    fetchLeaseDetails();
    _fetchArrears();
  }

  Future<void> _loadSOAPrintConfig() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    setState(() {
      _selectedSignatoryOption =
          prefs.getString(_prefsSignatoryOptionKey) ?? _defaultSignatory;
      _customSignatoryName = prefs.getString(_prefsCustomSignatoryKey) ?? '';
      _includeAssignatory = prefs.getBool(_prefsIncludeAssignatoryKey) ?? true;
      _includeESign = prefs.getBool(_prefsIncludeESignKey) ?? false;
    });
  }

  Future<void> _saveSOAPrintConfig({
    required String signatoryOption,
    required String customSignatory,
    required bool includeAssignatory,
    required bool includeESign,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsSignatoryOptionKey, signatoryOption);
    await prefs.setString(_prefsCustomSignatoryKey, customSignatory);
    await prefs.setBool(_prefsIncludeAssignatoryKey, includeAssignatory);
    await prefs.setBool(_prefsIncludeESignKey, includeESign);
  }

  Future<void> _loadSignature() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/user_signature.png');
    if (await file.exists() && mounted) {
      setState(() {
        _signatureFile = file;
      });
    }
  }

  Future<void> _pickSignature(StateSetter dialogSetState) async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);

    if (image != null) {
      final dir = await getApplicationDocumentsDirectory();
      final newFile = await File(image.path).copy('${dir.path}/user_signature.png');
      if (!mounted) return;

      setState(() {
        _signatureFile = newFile;
      });

      dialogSetState(() {
        _signatureFile = newFile;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('E-signature saved for future SOA printing.')),
      );
    }
  }

  Future<void> fetchLeaseDetails() async {
    try {
      final leaseRes = await supabase
          .from('leases')
          .select('*, units(*), tenants(*)')
          .eq('id', widget.leaseId)
          .single();

      final tenantId = leaseRes['tenant_id'];
      final unitData = leaseRes['units'];
      final tenantData = leaseRes['tenants'];

      List<Map<String, dynamic>> contactsRes = [];

      if (tenantId != null) {
        final c = await supabase
            .from('contact_persons')
            .select('id, name, position, email, phone_number, notes, is_primary')
            .eq('tenant_id', tenantId);
        contactsRes = List<Map<String, dynamic>>.from(c as List);
      }

      if (!mounted) return;

      setState(() {
        lease = Map<String, dynamic>.from(leaseRes);
        unit = unitData != null ? Map<String, dynamic>.from(unitData) : null;
        tenant = tenantData != null ? Map<String, dynamic>.from(tenantData) : null;
        contactPersons = contactsRes;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading lease details: $e')));
    }
  }

  // --- ARREARS LOGIC START ---

  Future<void> _fetchArrears() async {
    setState(() => _isLoadingArrears = true);
    try {
      final response = await supabase
          .from('invoice_payment_status')
          .select('*')
          .eq('lease_id', widget.leaseId)
          .gt('balance', 0); // Order is handled locally

      if (mounted) {
        setState(() {
          _arrearsList = List<Map<String, dynamic>>.from(response);
          _isLoadingArrears = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingArrears = false);
    }
  }

  int _getCategoryPriority(String? category) {
    final cat = (category ?? 'Other').toString();
    if (cat == 'Rent') return 0;
    if (cat == 'Electricity') return 1;
    if (cat == 'Water') return 2;
    if (cat == 'Repair') return 3;
    return 4;
  }

  List<Map<String, dynamic>> get _filteredAndSortedArrears {
    // 1. Filter
    var list = _arrearsList.where((invoice) {
      final searchQuery = _arrearsSearchController.text.toLowerCase();
      final remarks = (invoice['remarks'] ?? '').toString().toLowerCase();
      final amount = (invoice['balance'] ?? '').toString();

      bool matchesSearch = true;
      if (searchQuery.isNotEmpty) {
        matchesSearch = remarks.contains(searchQuery) || amount.contains(searchQuery);
      }
      if (!matchesSearch) return false;

      final category = (invoice['category'] ?? 'Other').toString();
      if (_arrearsFilter == 'Rent' && category != 'Rent') return false;
      if (_arrearsFilter == 'Utilities' && !['Water', 'Electricity', 'Utilities'].contains(category)) return false;
      if (_arrearsFilter == 'Other' && ['Rent', 'Water', 'Electricity', 'Utilities'].contains(category)) return false;

      return true;
    }).toList();

    // 2. Sort
    if (_arrearsSortOption == 'Custom') return list;

    list.sort((a, b) {
      switch (_arrearsSortOption) {
        case 'Date: Oldest First':
          final dA = DateTime.tryParse(a['due_date']?.toString() ?? '') ?? DateTime(2100);
          final dB = DateTime.tryParse(b['due_date']?.toString() ?? '') ?? DateTime(2100);
          return dA.compareTo(dB);
        case 'Date: Newest First':
          final dA = DateTime.tryParse(a['due_date']?.toString() ?? '') ?? DateTime(1900);
          final dB = DateTime.tryParse(b['due_date']?.toString() ?? '') ?? DateTime(1900);
          return dB.compareTo(dA);
        case 'Amount: Highest First':
          final balA = (a['balance'] as num?)?.toDouble() ?? 0.0;
          final balB = (b['balance'] as num?)?.toDouble() ?? 0.0;
          return balB.compareTo(balA);
        case 'Amount: Lowest First':
          final balA = (a['balance'] as num?)?.toDouble() ?? 0.0;
          final balB = (b['balance'] as num?)?.toDouble() ?? 0.0;
          return balA.compareTo(balB);
        case 'Category':
          final pA = _getCategoryPriority(a['category']);
          final pB = _getCategoryPriority(b['category']);
          return pA.compareTo(pB);
        case 'Unit (A-Z)':
          final aUnit = "${a['building'] ?? ''} ${a['unit_name'] ?? ''}".toLowerCase().trim();
          final bUnit = "${b['building'] ?? ''} ${b['unit_name'] ?? ''}".toLowerCase().trim();
          return aUnit.compareTo(bUnit);
        default:
          return 0;
      }
    });

    return list;
  }

  void _onReorderArrears(int oldIndex, int newIndex) {
    setState(() {
      if (oldIndex < newIndex) newIndex -= 1;
      final currentList = _filteredAndSortedArrears;
      final item = currentList.removeAt(oldIndex);
      currentList.insert(newIndex, item);

      // Update main list order (only safe when viewing All)
      if (_arrearsFilter == 'All' && _arrearsSearchController.text.isEmpty) {
        _arrearsList = List.from(currentList);
      }
      _arrearsSortOption = 'Custom';
    });
  }

  void _toggleArrearSelection(String id) {
    setState(() {
      if (_selectedArrearsIds.contains(id)) {
        _selectedArrearsIds.remove(id);
      } else {
        _selectedArrearsIds.add(id);
      }
    });
  }

  void _selectAllArrears() {
    setState(() {
      final currentListIds = _filteredAndSortedArrears.map((e) => e['invoice_id'].toString()).toList();
      _selectedArrearsIds.addAll(currentListIds);
    });
  }

  void _clearArrearSelection() {
    setState(() {
      _selectedArrearsIds.clear();
    });
  }

  Future<bool> _confirmAndDeleteArrear(String invoiceId, double balance) async {
    final targetAmount = balance.truncate().toString();
    final textController = TextEditingController();

    return await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        bool isDeleting = false;
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Confirm Deletion'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Are you sure you want to delete this invoice?'),
                  const SizedBox(height: 12),
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(color: Colors.black, fontSize: 14),
                      children: [
                        const TextSpan(text: 'Type '),
                        TextSpan(
                          text: targetAmount,
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
                        ),
                        const TextSpan(text: ' to confirm.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: textController,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      hintText: targetAmount,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    enabled: !isDeleting,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting ? null : () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isDeleting
                      ? null
                      : () async {
                          if (textController.text.trim() != targetAmount) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Incorrect amount entered.')),
                            );
                            return;
                          }

                          setState(() => isDeleting = true);

                          try {
                            await supabase.from('invoices').delete().eq('id', invoiceId);
                            if (context.mounted) {
                              Navigator.pop(context, true);
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Error deleting arrear: $e')),
                              );
                              Navigator.pop(context, false);
                            }
                          }
                        },
                  child: isDeleting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Delete'),
                ),
              ],
            );
          },
        );
      },
    ) ??
        false;
  }

  // --- ARREARS LOGIC END ---

  Future<Map<String, dynamic>?> _selectCorporation() async {
    bool showBankDetails = true;

    return await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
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
                      'address': _leverizalandBillerAddress,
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
                      'address': '',
                      'bank': 'Bank: Metrobank | Account No: 447-7-44751012-6 | Account Name: SOUTHLAND PRIME PROPERTIES & DEVT CORP.',
                      'showBank': showBankDetails,
                    }),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12.0),
                      child: Text('Southland Prime Properties'),
                    ),
                  ),
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, {
                      'name': 'ALEXANDER ERIC LEVERIZA COMMERCIAL LOT RENTAL',
                      'address': _defaultBillerAddress,
                      'bank': 'Bank: Metrobank | Account No: 235-7-23556984-8 | Account Name: ALEXANDER ERIC LEVERIZA COMMERCIAL LOT RENTAL',
                      'showBank': showBankDetails,
                    }),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12.0),
                      child: Text('Alexander Eric Leveriza Commercial Lot Rental'),
                    ),
                  ),
                ],
              );
            }
        );
      },
    );
  }

  Future<Map<String, dynamic>?> _showSignatoryDialog() async {
    String selectedOption = _selectedSignatoryOption;
    String customName = _customSignatoryName;
    bool includeAssignatory = _includeAssignatory;
    bool includeESign = _includeESign;
    final customNameController = TextEditingController(text: customName);

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, dialogSetState) {
            return AlertDialog(
              title: const Text('Signatory & E-Sign Configuration'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Assignatory'),
                      subtitle: Text(includeAssignatory ? 'ON' : 'OFF'),
                      value: includeAssignatory,
                      onChanged: (value) => dialogSetState(() => includeAssignatory = value),
                    ),
                    if (includeAssignatory) ...[
                      const Text('Assignatory options:'),
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(_defaultSignatory),
                        value: _defaultSignatory,
                        groupValue: selectedOption,
                        onChanged: (val) {
                          if (val == null) return;
                          dialogSetState(() => selectedOption = val);
                        },
                      ),
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Custom'),
                        value: 'custom',
                        groupValue: selectedOption,
                        onChanged: (val) {
                          if (val == null) return;
                          dialogSetState(() => selectedOption = val);
                        },
                      ),
                      if (selectedOption == 'custom') ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: customNameController,
                          decoration: const InputDecoration(
                            labelText: 'Custom signatory name',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) => customName = value,
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('E-sign'),
                      subtitle: Text(includeESign ? 'ON' : 'OFF'),
                      value: includeESign,
                      onChanged: (value) => dialogSetState(() => includeESign = value),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickSignature(dialogSetState),
                            icon: const Icon(Icons.draw),
                            label: const Text('Set E-signature'),
                          ),
                        ),
                      ],
                    ),
                    if (_signatureFile != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Signature file ready',
                          style: TextStyle(color: Colors.green.shade700, fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final trimmedCustom = customNameController.text.trim();
                    if (includeAssignatory && selectedOption == 'custom' && trimmedCustom.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter custom signatory name.')),
                      );
                      return;
                    }

                    if (includeESign && _signatureFile == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please set an e-signature image first.')),
                      );
                      return;
                    }

                    await _saveSOAPrintConfig(
                      signatoryOption: selectedOption,
                      customSignatory: trimmedCustom,
                      includeAssignatory: includeAssignatory,
                      includeESign: includeESign,
                    );

                    if (!mounted) return;
                    setState(() {
                      _selectedSignatoryOption = selectedOption;
                      _customSignatoryName = trimmedCustom;
                      _includeAssignatory = includeAssignatory;
                      _includeESign = includeESign;
                    });

                    Navigator.pop(ctx, {
                      'includeAssignatory': includeAssignatory,
                      'signatoryName': selectedOption == 'custom'
                          ? trimmedCustom
                          : _defaultSignatory,
                      'signatoryPosition': selectedOption == _defaultSignatory ? 'Lessor' : '',
                      'includeESign': includeESign,
                    });
                  },
                  child: const Text('Continue'),
                ),
              ],
            );
          },
        );
      },
    );

    customNameController.dispose();
    return result;
  }


  double _amountToDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '').trim()) ?? 0.0;
  }

  Future<Map<String, dynamic>?> _showSOADetailsDialog({
    required Map<String, dynamic> corpInfo,
    required String tenantName,
    required String unitName,
    required List<Map<String, dynamic>> invoices,
  }) async {
    final companyNameController = TextEditingController(text: (corpInfo['name'] ?? '').toString());
    final companyAddressController = TextEditingController(text: (corpInfo['address'] ?? '').toString());
    final bankDetailsController = TextEditingController(text: (corpInfo['bank'] ?? '').toString());
    final billToController = TextEditingController(text: tenantName);
    final unitController = TextEditingController(text: unitName);
    bool showBankDetails = corpInfo['showBank'] == true;
    DateTime statementDate = DateTime.now();
    final statementDateController = TextEditingController(text: dateFmt.format(statementDate));

    final rows = invoices.map((inv) {
      final dueDateValue = inv['due_date'];
      DateTime? dueDate;
      if (dueDateValue != null && dueDateValue.toString().trim().isNotEmpty) {
        dueDate = DateTime.tryParse(dueDateValue.toString());
      }
      return <String, dynamic>{
        'dueDate': dueDate,
        'dateController': TextEditingController(
          text: dueDate == null ? '' : dateFmt.format(dueDate),
        ),
        'descriptionController': TextEditingController(
          text: (inv['category'] ?? inv['description'] ?? 'Other').toString(),
        ),
        'amountController': TextEditingController(
          text: _amountToDouble(inv['balance'] ?? inv['amount_due']).toStringAsFixed(2),
        ),
      };
    }).toList();

    void addRow(void Function(void Function()) dialogSetState) {
      dialogSetState(() {
        rows.add(<String, dynamic>{
          'dueDate': DateTime.now(),
          'dateController': TextEditingController(text: dateFmt.format(DateTime.now())),
          'descriptionController': TextEditingController(),
          'amountController': TextEditingController(text: '0.00'),
        });
      });
    }

    Future<void> pickDate({
      required BuildContext pickerContext,
      required DateTime initialDate,
      required ValueChanged<DateTime> onPicked,
    }) async {
      final picked = await showDatePicker(
        context: pickerContext,
        initialDate: initialDate,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (picked != null) onPicked(picked);
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, dialogSetState) {
            return AlertDialog(
              title: const Text('Edit Statement of Account Details'),
              content: SizedBox(
                width: 760,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Review and edit the SOA details before generating the PDF.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: companyNameController,
                        decoration: const InputDecoration(
                          labelText: 'Biller name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: companyAddressController,
                        minLines: 2,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Biller address / header details',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Show bank details'),
                        value: showBankDetails,
                        onChanged: (value) => dialogSetState(() => showBankDetails = value),
                      ),
                      if (showBankDetails) ...[
                        TextField(
                          controller: bankDetailsController,
                          minLines: 2,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Bank details',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: billToController,
                              decoration: const InputDecoration(
                                labelText: 'Bill to name',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: unitController,
                              decoration: const InputDecoration(
                                labelText: 'Unit',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: statementDateController,
                        decoration: InputDecoration(
                          labelText: 'Statement date',
                          helperText: 'Type any date format, or use the picker.',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            tooltip: 'Choose statement date',
                            icon: const Icon(Icons.calendar_today),
                            onPressed: () => pickDate(
                              pickerContext: ctx,
                              initialDate: statementDate,
                              onPicked: (picked) => dialogSetState(() {
                                statementDate = picked;
                                statementDateController.text = dateFmt.format(picked);
                              }),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'SOA line items',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => addRow(dialogSetState),
                            icon: const Icon(Icons.add),
                            label: const Text('Add line'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...rows.asMap().entries.map((entry) {
                        final index = entry.key;
                        final row = entry.value;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: row['dateController'] as TextEditingController,
                                        decoration: InputDecoration(
                                          labelText: 'Due date',
                                          helperText: 'Type any date format, or use the picker.',
                                          border: const OutlineInputBorder(),
                                          suffixIcon: IconButton(
                                            tooltip: 'Choose due date',
                                            icon: const Icon(Icons.calendar_today),
                                            onPressed: () => pickDate(
                                              pickerContext: ctx,
                                              initialDate: (row['dueDate'] as DateTime?) ?? DateTime.now(),
                                              onPicked: (picked) => dialogSetState(() {
                                                row['dueDate'] = picked;
                                                (row['dateController'] as TextEditingController).text = dateFmt.format(picked);
                                              }),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    IconButton(
                                      tooltip: 'Remove line',
                                      onPressed: rows.length == 1
                                          ? null
                                          : () => dialogSetState(() {
                                                (row['dateController'] as TextEditingController).dispose();
                                                (row['descriptionController'] as TextEditingController).dispose();
                                                (row['amountController'] as TextEditingController).dispose();
                                                rows.removeAt(index);
                                              }),
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: row['descriptionController'] as TextEditingController,
                                  decoration: const InputDecoration(
                                    labelText: 'Description',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: row['amountController'] as TextEditingController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'Amount due',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final billToName = billToController.text.trim();
                    final editedUnitName = unitController.text.trim();
                    final companyName = companyNameController.text.trim();
                    if (billToName.isEmpty || editedUnitName.isEmpty || companyName.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Biller name, bill to name, and unit are required.')),
                      );
                      return;
                    }

                    final editedInvoices = <Map<String, dynamic>>[];
                    double editedTotalDue = 0.0;
                    for (final row in rows) {
                      final description = (row['descriptionController'] as TextEditingController).text.trim();
                      final amountText = (row['amountController'] as TextEditingController).text;
                      final amount = double.tryParse(amountText.replaceAll(',', '').trim());
                      if (description.isEmpty || amount == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Each line needs a description and a valid amount.')),
                        );
                        return;
                      }

                      final dueDate = row['dueDate'] as DateTime?;
                      editedTotalDue += amount;
                      editedInvoices.add({
                        'due_date': dueDate?.toIso8601String(),
                        'due_date_text': (row['dateController'] as TextEditingController).text.trim(),
                        'category': description,
                        'balance': amount,
                      });
                    }

                    Navigator.pop(ctx, {
                      'companyName': companyName,
                      'companyAddress': companyAddressController.text.trim(),
                      'bankDetails': bankDetailsController.text.trim(),
                      'showBankDetails': showBankDetails,
                      'tenantName': billToName,
                      'unitName': editedUnitName,
                      'statementDateText': statementDateController.text.trim(),
                      'invoices': editedInvoices,
                      'totalDue': editedTotalDue,
                    });
                  },
                  child: const Text('Generate PDF'),
                ),
              ],
            );
          },
        );
      },
    );

    companyNameController.dispose();
    companyAddressController.dispose();
    bankDetailsController.dispose();
    statementDateController.dispose();
    billToController.dispose();
    unitController.dispose();
    for (final row in rows) {
      (row['dateController'] as TextEditingController).dispose();
      (row['descriptionController'] as TextEditingController).dispose();
      (row['amountController'] as TextEditingController).dispose();
    }

    return result;
  }

  Future<void> _generateSOA() async {
    if (tenant == null || lease == null) return;

    List<Map<String, dynamic>> invoicesToPrint;

    if (_isArrearsSelectionMode) {
      invoicesToPrint = _filteredAndSortedArrears
          .where((inv) => _selectedArrearsIds.contains(inv['invoice_id'].toString()))
          .toList();
    } else {
      invoicesToPrint = _filteredAndSortedArrears;
    }

    if (invoicesToPrint.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No arrears available/selected to print.')));
      return;
    }

    final corpInfo = await _selectCorporation();
    if (corpInfo == null) return;

    final signatoryConfig = await _showSignatoryDialog();
    if (signatoryConfig == null) return;

    final defaultTenantName = (tenant!['name'] ?? 'Tenant').toString();
    String defaultUnitName = "Unknown Unit";
    if (unit != null) {
      defaultUnitName = "${unit!['building']} ${unit!['unit_number']}";
    }

    final soaDetails = await _showSOADetailsDialog(
      corpInfo: corpInfo,
      tenantName: defaultTenantName,
      unitName: defaultUnitName,
      invoices: invoicesToPrint,
    );
    if (soaDetails == null) return;

    Uint8List? signatureBytes;
    final bool includeAssignatory = signatoryConfig['includeAssignatory'] == true;
    final bool includeESign = includeAssignatory && signatoryConfig['includeESign'] == true;
    if (includeESign && _signatureFile != null && await _signatureFile!.exists()) {
      signatureBytes = await _signatureFile!.readAsBytes();
    }

    setState(() => isGeneratingPdf = true);
    try {
      final tenantName = soaDetails['tenantName'] as String;

      final pdfData = await pdfService.generateStatementOfAccount(
        tenantName: tenantName,
        unitName: soaDetails['unitName'] as String,
        unpaidInvoices: List<Map<String, dynamic>>.from(soaDetails['invoices'] as List),
        totalDue: soaDetails['totalDue'] as double,
        companyName: soaDetails['companyName'] as String,
        companyAddress: soaDetails['companyAddress'] as String,
        bankDetails: soaDetails['bankDetails'] as String,
        showBankDetails: soaDetails['showBankDetails'] == true,
        includeAssignatory: includeAssignatory,
        signatoryName: signatoryConfig['signatoryName'],
        signatoryPosition: signatoryConfig['signatoryPosition'],
        includeESign: includeESign,
        signatureImageBytes: signatureBytes,
        statementDateText: soaDetails['statementDateText'] as String,
      );

      await pdfService.printOrSharePdf(pdfData, 'SOA_${tenantName}_${DateTime.now().millisecondsSinceEpoch}.pdf');

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error generating PDF: $e')));
    } finally {
      if (mounted) setState(() => isGeneratingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String title = "Lease Details";
    if (tenant != null) {
      title = tenant!['name'] ?? "Lease Details";
    }

    // Custom AppBar logic for Arrears Selection Mode
    final bool showSelectionBar = _chip == 'arrears' && _isArrearsSelectionMode;

    return Scaffold(
      appBar: showSelectionBar
          ? AppBar(
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _clearArrearSelection,
        ),
        title: Text('${_selectedArrearsIds.length} Selected'),
        actions: [
          IconButton(
            tooltip: "Select All",
            icon: const Icon(Icons.select_all),
            onPressed: _selectAllArrears,
          ),
          IconButton(
            tooltip: "Generate SOA for Selected",
            icon: const Icon(Icons.print),
            onPressed: isGeneratingPdf ? null : _generateSOA,
          ),
        ],
      )
          : AppBar(
        title: Text(title),
        centerTitle: true,
        actions: [
          if (_chip == 'arrears' && _filteredAndSortedArrears.isNotEmpty)
            IconButton(
              tooltip: "Generate SOA (Current View)",
              icon: isGeneratingPdf
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                  : const Icon(Icons.print),
              onPressed: isGeneratingPdf ? null : _generateSOA,
            ),
        ],
      ),
      floatingActionButton: _chip == 'arrears' && tenant != null
          ? FloatingActionButton.extended(
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => AddInvoicePage(
                tenantId: tenant!['id'].toString(),
                tenantName: tenant!['name']?.toString() ?? 'Tenant',
                leaseId: widget.leaseId,
              ),
            ),
          );

          if (result == true && mounted) {
            await _fetchArrears();
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Invoice'),
      )
          : null,
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : lease == null
          ? const Center(child: Text('Lease not found'))
          : Column(
        children: [
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('Lease Info'),
                  selected: _chip == 'lease',
                  onSelected: (_) {
                    setState(() => _chip = 'lease');
                    _clearArrearSelection();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Tenant'),
                  selected: _chip == 'tenant',
                  onSelected: (_) {
                    setState(() => _chip = 'tenant');
                    _clearArrearSelection();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Arrears'),
                  selected: _chip == 'arrears',
                  onSelected: (_) => setState(() => _chip = 'arrears'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Payment History'),
                  selected: _chip == 'payments',
                  onSelected: (_) {
                    setState(() => _chip = 'payments');
                    _clearArrearSelection();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _buildActiveTab(),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTab() {
    switch (_chip) {
      case 'lease':
        return _buildLeaseInfoTab();
      case 'tenant':
        return _buildTenantDetailsTab();
      case 'arrears':
        return _buildArrearsTab();
      case 'payments':
        return _buildPaymentsTab();
      default:
        return _buildLeaseInfoTab();
    }
  }

  Widget _buildLeaseInfoTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (unit != null)
            Card(
              elevation: 1,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: const Icon(Icons.apartment, size: 32, color: Colors.indigo),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        "${unit!['building']} ${unit!['unit_number']}",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (unit!['is_demolished'] == true)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.redAccent),
                        ),
                        child: const Text(
                          'Demolished',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
                subtitle: const Text("Unit associated with this lease"),
              ),
            ),

          LeaseDataCard(
            lease: lease!,
            contacts: contactPersons,
            currency: currency,
            dateFmt: dateFmt,
            onRefresh: fetchLeaseDetails,
          ),

          const SizedBox(height: 12),

          FileSectionWidget(
            category: 'lease_documents',
            referenceId: lease!['id'].toString(),
            isPublic: false,
            title: 'Lease Documents',
          ),
        ],
      ),
    );
  }

  Widget _buildTenantDetailsTab() {
    if (tenant == null) {
      return const Center(child: Text('No tenant details linked to this lease.'));
    }

    Map<String, dynamic>? primaryContact;
    if (contactPersons.isNotEmpty) {
      try {
        primaryContact = contactPersons.firstWhere(
              (c) => c['is_primary'] == true,
          orElse: () => contactPersons.first,
        );
      } catch (_) {
        primaryContact = contactPersons.first;
      }
    }

    final primaryName = primaryContact?['name'] ?? tenant?['contact_person'] ?? '-';
    final primaryPhone = primaryContact?['phone_number'] ?? tenant?['phone'] ?? '-';
    final primaryEmail = primaryContact?['email'] ?? tenant?['email'] ?? '-';
    final primaryPosition = primaryContact?['position'];
    final tenantId = tenant!['id'];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                if (tenantId == null) return;
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => EditTenantDetailsPage(tenantId: tenantId.toString()),
                  ),
                );
                if (result == true && mounted) {
                  fetchLeaseDetails();
                }
              },
              icon: const Icon(Icons.edit),
              label: const Text("Edit Tenant Info"),
            ),
          ),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Tenant Name: ${tenant!['name']}", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const Divider(),
                  Text("Contact Person: $primaryName"),
                  if (primaryPosition != null && primaryPosition.toString().trim().isNotEmpty)
                    Text("Position: $primaryPosition"),
                  Text("Phone: $primaryPhone"),
                  Text("Email: $primaryEmail"),
                  const SizedBox(height: 8),
                  const Text("Emergency Contact:", style: TextStyle(fontWeight: FontWeight.w600)),
                  Text("Name: ${tenant?['emergency_contact_name'] ?? '-'}"),
                  Text("Number: ${tenant?['emergency_contact_number'] ?? '-'}"),
                  Text("Relationship: ${tenant?['emergency_contact_relationship'] ?? '-'}"),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),
          const Text("All Contact Persons:", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),

          if (contactPersons.isEmpty)
            const Text("No additional contact persons.")
          else
            ...contactPersons.map((c) {
              final position = (c['position'] ?? '').toString().trim();
              final phone = (c['phone_number'] ?? '').toString().trim();
              final email = (c['email'] ?? '').toString().trim();
              final isPrimary = c['is_primary'] == true;

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: isPrimary ? const Icon(Icons.star, color: Colors.amber) : const Icon(Icons.person_outline),
                  title: Text(c['name'] ?? 'N/A'),
                  subtitle: Text("${position.isNotEmpty ? '$position\n' : ''}$phone • $email"),
                ),
              );
            }),

          const SizedBox(height: 16),
          FileSectionWidget(
            category: 'tenant_documents',
            referenceId: tenantId.toString(),
            isPublic: false,
            title: 'Tenant Documents',
          ),
        ],
      ),
    );
  }

  // --- ARREARS TAB (Updated) ---

  Widget _buildArrearsFilterChip(String label) {
    final isSelected = _arrearsFilter == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          if (selected) setState(() => _arrearsFilter = label);
        },
        selectedColor: Colors.indigo.withOpacity(0.2),
        labelStyle: TextStyle(
          color: isSelected ? Colors.indigo : Colors.black87,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }

  Widget _buildArrearsTab() {
    if (_isLoadingArrears) {
      return const Center(child: CircularProgressIndicator());
    }

    final displayList = _filteredAndSortedArrears;
    // Only allow drag reordering if we are in "All" mode and not searching/filtering
    final canReorder = _arrearsFilter == 'All' && _arrearsSearchController.text.isEmpty && !_isArrearsSelectionMode;

    return Column(
      children: [
        // Search
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: TextField(
            controller: _arrearsSearchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: "Search arrears...",
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),

        // Filter & Sort Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildArrearsFilterChip('All'),
                      _buildArrearsFilterChip('Rent'),
                      _buildArrearsFilterChip('Utilities'),
                      _buildArrearsFilterChip('Other'),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                icon: const Icon(Icons.sort, color: Colors.indigo),
                tooltip: 'Sort By',
                initialValue: _arrearsSortOption,
                onSelected: (val) => setState(() => _arrearsSortOption = val),
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'Date: Oldest First', child: Text('Date: Oldest First')),
                  const PopupMenuItem(value: 'Date: Newest First', child: Text('Date: Newest First')),
                  const PopupMenuItem(value: 'Amount: Highest First', child: Text('Amount: Highest First')),
                  const PopupMenuItem(value: 'Amount: Lowest First', child: Text('Amount: Lowest First')),
                  const PopupMenuItem(value: 'Unit (A-Z)', child: Text('Unit (A-Z)')),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'Category', child: Text('Category')),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'Custom', child: Text('Custom Order')),
                ],
              ),
            ],
          ),
        ),
        const Divider(),

        // List
        Expanded(
          child: displayList.isEmpty
              ? const Center(child: Text("No matching arrears found."))
              : ReorderableListView.builder(
            padding: const EdgeInsets.only(bottom: 20),
            buildDefaultDragHandles: false,
            onReorder: canReorder ? _onReorderArrears : (o, n) {},
            proxyDecorator: (child, index, animation) {
              return Material(
                elevation: 8,
                color: Colors.transparent,
                shadowColor: Colors.black45,
                borderRadius: BorderRadius.circular(12),
                child: child,
              );
            },
            itemCount: displayList.length,
            itemBuilder: (context, index) {
              final invoice = displayList[index];
              final invoiceId = invoice['invoice_id'].toString();
              final dueDate = invoice['due_date'] != null
                  ? DateFormat('MMM d, yyyy').format(DateTime.parse(invoice['due_date']))
                  : '-';

              final category = invoice['category']?.toString() ?? 'Other';
              final icon = _getCategoryIcon(category);
              final color = _getCategoryColor(category);
              final bool isUnitSort = _arrearsSortOption == 'Unit (A-Z)';
              final unitLabelFromState = "${unit?['building'] ?? ''} ${unit?['unit_number'] ?? ''}".trim();
              final unitLabelFromInvoice = "${invoice['building'] ?? ''} ${invoice['unit_name'] ?? ''}".trim();
              final unitLabel = unitLabelFromState.isNotEmpty
                  ? unitLabelFromState
                  : (unitLabelFromInvoice.isNotEmpty ? unitLabelFromInvoice : 'Unknown Unit');
              final tenantName = tenant?['name']?.toString() ?? 'Tenant';

              final isSelected = _selectedArrearsIds.contains(invoiceId);

              return Dismissible(
                key: Key(invoiceId),
                direction: _isArrearsSelectionMode ? DismissDirection.none : DismissDirection.endToStart,
                confirmDismiss: _isArrearsSelectionMode
                    ? (_) async => false
                    : (_) async {
                        final balance = (invoice['balance'] as num?)?.toDouble() ?? 0.0;
                        return _confirmAndDeleteArrear(invoiceId, balance);
                      },
                onDismissed: (_) {
                  setState(() {
                    _arrearsList.removeWhere((i) => i['invoice_id'].toString() == invoiceId);
                    _selectedArrearsIds.remove(invoiceId);
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Arrear deleted successfully.')),
                  );
                },
                background: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.red[400],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  child: const Icon(Icons.delete_forever, color: Colors.white, size: 28),
                ),
                child: Card(
                  elevation: isSelected ? 4 : 1,
                  color: isSelected ? Colors.indigo.shade50 : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: isSelected ? Colors.indigo : Colors.transparent, width: isSelected ? 2 : 0),
                  ),
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: ListTile(
                    onTap: () async {
                      if (_isArrearsSelectionMode) {
                        _toggleArrearSelection(invoiceId);
                      } else {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ArrearDetailsPage(arrear: invoice),
                          ),
                        );
                        if (result == true && mounted) {
                          _fetchArrears();
                        }
                      }
                    },
                    onLongPress: () {
                      _toggleArrearSelection(invoiceId);
                    },
                    leading: _isArrearsSelectionMode
                        ? Icon(isSelected ? Icons.check_circle : Icons.radio_button_unchecked, color: isSelected ? Colors.indigo : Colors.grey)
                        : CircleAvatar(
                            backgroundColor: color.withOpacity(0.1),
                            child: Icon(icon, color: color),
                          ),
                    title: Text(
                      isUnitSort ? unitLabel : currency.format(invoice['balance'] ?? 0),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isUnitSort ? Colors.black87 : Colors.redAccent,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isUnitSort)
                          Text(
                            "$tenantName • ${currency.format(invoice['balance'] ?? 0)}",
                            style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                          ),
                        Text("Due: $dueDate • $category"),
                        if (invoice['remarks'] != null && invoice['remarks'].toString().isNotEmpty)
                          Text("Remarks: ${invoice['remarks']}", style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                      ],
                    ),
                    trailing: (canReorder && !_isArrearsSelectionMode)
                        ? ReorderableDragStartListener(
                            index: index,
                            child: const Icon(Icons.drag_indicator, color: Colors.grey),
                          )
                        : null,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // --- PAYMENTS TAB (Synced with UnitDetailsPage) ---

  Widget _buildPaymentFilterChip(String label) {
    final isSelected = _paymentHistoryFilter == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          if (selected) setState(() => _paymentHistoryFilter = label);
        },
        selectedColor: Colors.indigo.withOpacity(0.2),
        labelStyle: TextStyle(
          color: isSelected ? Colors.indigo : Colors.black87,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }

  Widget _buildPaymentsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: TextField(
            controller: _paymentsSearchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: "Search payments...",
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          child: Row(
            children: [
              Text("Show:", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey[700])),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildPaymentFilterChip('All'),
                      _buildPaymentFilterChip('Rent'),
                      _buildPaymentFilterChip('Utilities'),
                      _buildPaymentFilterChip('Other'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(),

        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: supabase
                .from('payments')
                .select('*, invoice_id(*)')
                .eq('lease_id', widget.leaseId)
                .order('payment_date', ascending: false),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: Colors.amber));
              }
              if (snapshot.hasError) {
                return Center(child: Text("Error: ${snapshot.error}", style: const TextStyle(color: Colors.red)));
              }
              if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return const Center(child: Text("No payment history."));
              }

              final filteredPayments = snapshot.data!.where((p) {
                final searchQuery = _paymentsSearchController.text.toLowerCase();
                final method = (p['method'] ?? '').toString().toLowerCase();
                final ref = (p['reference_no'] ?? '').toString().toLowerCase();
                final remarks = (p['remarks'] ?? '').toString().toLowerCase();
                final formattedDate = p['payment_date'] != null
                    ? DateFormat('MMMM d, yyyy').format(DateTime.parse(p['payment_date'])).toLowerCase()
                    : '';

                final matchesSearch = method.contains(searchQuery) ||
                    ref.contains(searchQuery) ||
                    remarks.contains(searchQuery) ||
                    formattedDate.contains(searchQuery);

                if (!matchesSearch) return false;

                final category = _getPaymentCategory(p);
                if (_paymentHistoryFilter == 'Rent' && category != 'Rent') return false;
                if (_paymentHistoryFilter == 'Utilities' && !['Water', 'Electricity', 'Utilities'].contains(category)) return false;
                if (_paymentHistoryFilter == 'Other' && ['Rent', 'Water', 'Electricity', 'Utilities'].contains(category)) return false;

                return true;
              }).toList();

              if (filteredPayments.isEmpty) {
                return const Center(child: Text("No results found."));
              }

              return ListView.builder(
                itemCount: filteredPayments.length,
                itemBuilder: (context, index) {
                  final p = filteredPayments[index];
                  final pDate = p['payment_date'] != null ? DateFormat('MMM d, yyyy').format(DateTime.parse(p['payment_date'])) : '-';
                  final category = _getPaymentCategory(p);
                  final icon = _getCategoryIcon(category);
                  final iconColor = _getCategoryColor(category);

                  return Slidable(
                    key: ValueKey(p['id']),
                    endActionPane: ActionPane(
                      motion: const ScrollMotion(),
                      children: [
                        SlidableAction(
                          onPressed: (ctx) => _deletePayment(p['id']),
                          backgroundColor: Colors.red,
                          icon: Icons.delete,
                          label: 'Delete',
                        ),
                      ],
                    ),
                    child: Card(
                      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: iconColor.withOpacity(0.1),
                          child: Icon(icon, color: iconColor),
                        ),
                        title: Text("${currency.format(p['amount_paid'])}", style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("$pDate • ${p['method'] ?? '-'}"),
                            if (p['reference_no'] != null && p['reference_no'].toString().isNotEmpty)
                              Text("Ref: ${p['reference_no']}", style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                          ],
                        ),
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => PaymentDetailsPage(payment: p)));
                        },
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  // --- Visual Helpers ---

  String _getPaymentCategory(Map<String, dynamic> payment) {
    final invoice = payment['invoice_id'];
    if (invoice != null && invoice is Map) {
      return invoice['category']?.toString() ?? 'Other';
    }
    return 'Other';
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Rent': return Icons.home;
      case 'Electricity': return Icons.electric_bolt;
      case 'Water': return Icons.water_drop;
      default: return Icons.payment;
    }
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Rent': return Colors.indigo;
      case 'Electricity': return Colors.orange;
      case 'Water': return Colors.blue;
      default: return Colors.grey;
    }
  }

  Future<void> _deletePayment(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Payment'),
        content: const Text('Are you sure you want to delete this payment?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await supabase.from('payments').delete().eq('id', id);
      setState(() {});
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Payment deleted")));
    } catch(e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }
}

class LeaseDataCard extends StatelessWidget {
  final Map<String, dynamic> lease;
  final List<Map<String, dynamic>> contacts;
  final NumberFormat currency;
  final DateFormat dateFmt;
  final VoidCallback onRefresh;

  const LeaseDataCard({
    super.key,
    required this.lease,
    required this.contacts,
    required this.currency,
    required this.dateFmt,
    required this.onRefresh,
  });

  double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }


  String _monthlyDueDateLabel(dynamic value) {
    if (value == null) return '-';

    int? day;
    if (value is int) {
      day = value;
    } else if (value is num) {
      day = value.toInt();
    } else {
      final text = value.toString().trim();
      day = int.tryParse(text);
      if (day == null) {
        final parsed = DateTime.tryParse(text);
        if (parsed != null) day = parsed.day;
      }
    }

    if (day == null || day < 1 || day > 31) return value.toString();

    final suffix = (day >= 11 && day <= 13)
        ? 'th'
        : (day % 10 == 1)
            ? 'st'
            : (day % 10 == 2)
                ? 'nd'
                : (day % 10 == 3)
                    ? 'rd'
                    : 'th';

    return '$day$suffix of every month';
  }

  @override
  Widget build(BuildContext context) {
    final status = lease['status'] ?? 'Unknown';
    final startStr = lease['start_date'] != null ? dateFmt.format(DateTime.parse(lease['start_date'])) : '-';
    final endStr = lease['end_date'] != null ? dateFmt.format(DateTime.parse(lease['end_date'])) : '-';

    Color statusColor = Colors.grey;
    if (status == 'Active') statusColor = Colors.green;
    if (status == 'Ended') statusColor = Colors.red;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Lease Terms', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                  icon: const Icon(Icons.edit, color: Colors.blue),
                  onPressed: () async {
                    final updated = await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => EditLeasePage(lease: lease))
                    );
                    if (updated == true) onRefresh();
                  },
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: statusColor),
              ),
              child: Text(status, style: TextStyle(color: statusColor, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 12),
            _row("Start Date", startStr),
            _row("End Date", endStr),
            _row("Monthly Due Date", _monthlyDueDateLabel(lease['due_date'])),
            const Divider(),
            _row("Monthly Rent", currency.format(_d(lease['rent_amount']))),
            _row("Security Deposit", currency.format(_d(lease['security_deposit']))),
            _row("Advance Rent", currency.format(_d(lease['advance_rent']))),
            if (lease['advance_effectivity'] != null)
              _row("Adv. Effectivity", lease['advance_effectivity']),

            const SizedBox(height: 8),
            if (lease['escalation_rate'] != null)
              _row("Escalation", "${lease['escalation_rate']}% every ${lease['escalation_period_years'] ?? '?'} yrs"),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
