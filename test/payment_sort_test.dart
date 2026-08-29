import 'package:flutter_test/flutter_test.dart';
import 'package:leverizaland_incorporated_tenant_management_app/pages/monthly_payments_page.dart';

Map<String, dynamic> payment({
  required String date,
  required String tenant,
  required String building,
  required String unit,
}) =>
    {
      'payment_date': date,
      'tenants': {'name': tenant},
      'invoices': {
        'leases': {
          'units': {'building': building, 'unit_number': unit},
        },
      },
    };

void main() {
  final older = payment(date: '2026-08-04', tenant: 'Zulu', building: 'Z', unit: '9');
  final newer = payment(date: '2026-08-05', tenant: 'Alpha', building: 'A', unit: '1');

  test('tenant newest sorts by payment date before tenant name', () {
    final payments = [older, newer]..sort(
        (a, b) => comparePaymentsBySortOption(a, b, PaymentSortOption.tenantNewest),
      );

    expect(payments, [newer, older]);
  });

  test('unit newest sorts by payment date before unit name', () {
    final payments = [older, newer]..sort(
        (a, b) => comparePaymentsBySortOption(a, b, PaymentSortOption.unitNewest),
      );

    expect(payments, [newer, older]);
  });

  test('oldest options sort payment dates in ascending order', () {
    for (final option in [PaymentSortOption.tenantOldest, PaymentSortOption.unitOldest]) {
      final payments = [newer, older]..sort(
          (a, b) => comparePaymentsBySortOption(a, b, option),
        );

      expect(payments, [older, newer]);
    }
  });
}
