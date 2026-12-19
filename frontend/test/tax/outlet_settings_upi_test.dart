// The outlet's UPI ID for the Pay screen QR (Dec 2026 redesign): read, kept
// through other edits, and sent as null to clear it.

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/tax/data/tax_repository.dart';

void main() {
  test('reads the UPI ID and payee name, and keeps them through copyWith', () {
    final s = OutletSettings.fromJson({'invoicePrefix': 'INV', 'upiId': 'venue@okbank', 'upiPayeeName': 'Hop House'});
    expect(s.upiId, 'venue@okbank');
    final edited = s.copyWith(serviceChargePercent: 5);
    expect(edited.toJson()['upiId'], 'venue@okbank');
    expect(edited.toJson()['upiPayeeName'], 'Hop House');
  });

  test('a cleared UPI ID is sent as null so the server removes it', () {
    const s = OutletSettings(upiId: null);
    expect(s.toJson().containsKey('upiId'), isTrue);
    expect(s.toJson()['upiId'], isNull);
  });
}
