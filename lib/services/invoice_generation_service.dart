import 'package:supabase_flutter/supabase_flutter.dart';

class InvoiceGenerationService {
  final SupabaseClient supabase;

  InvoiceGenerationService({required this.supabase});

  Future<List<Map<String, dynamic>>> getActiveLeasesWithInvoiceStatusForCurrentMonth() async {
    final now = DateTime.now();
    final firstDayOfMonth = DateTime(now.year, now.month, 1);
    final lastDayOfMonth = DateTime(now.year, now.month + 1, 0);

    final leasesResponse = await supabase
        .from('leases')
        .select('id, tenant_id, rent_amount, due_date, tenants (name), units (building, unit_number)')
        .eq('status', 'Active');

    final leases = List<Map<String, dynamic>>.from(leasesResponse);

    if (leases.isEmpty) {
      return [];
    }

    final invoicesResponse = await supabase
        .from('invoices')
        .select('lease_id')
        .gte('due_date', firstDayOfMonth.toIso8601String())
        .lte('due_date', lastDayOfMonth.toIso8601String());

    final existingInvoices = List<Map<String, dynamic>>.from(invoicesResponse)
        .map((invoice) => invoice['lease_id'])
        .toSet();

    return leases.map((lease) {
      return {
        ...lease,
        'has_invoice': existingInvoices.contains(lease['id']),
        'invoice_due_date': _resolveInvoiceDueDateForCurrentMonth(lease['due_date']),
      };
    }).toList();
  }

  String _resolveInvoiceDueDateForCurrentMonth(dynamic leaseDueDate) {
    final now = DateTime.now();
    final defaultDueDate = DateTime(now.year, now.month, 1);
    final dayOfMonth = _extractDayOfMonth(leaseDueDate);

    if (dayOfMonth == null) {
      return defaultDueDate.toIso8601String();
    }

    final lastDay = DateTime(now.year, now.month + 1, 0).day;
    final clampedDay = dayOfMonth.clamp(1, lastDay);
    final dueDateThisMonth = DateTime(now.year, now.month, clampedDay);

    return dueDateThisMonth.toIso8601String();
  }

  int? _extractDayOfMonth(dynamic leaseDueDate) {
    if (leaseDueDate == null) return null;

    if (leaseDueDate is int) {
      return leaseDueDate;
    }

    if (leaseDueDate is num) {
      return leaseDueDate.toInt();
    }

    final asText = leaseDueDate.toString().trim();
    final asInt = int.tryParse(asText);
    if (asInt != null) {
      return asInt;
    }

    final parsedDate = DateTime.tryParse(asText);
    if (parsedDate != null) {
      return parsedDate.day;
    }

    return null;
  }
}
