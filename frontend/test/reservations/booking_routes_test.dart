import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/router/app_router.dart';

void main() {
  test('the public booking pages are exempt from the login redirect', () {
    expect(isBookingPublicPath('/book/PB01'), isTrue);
    expect(isBookingPublicPath('/book/PB01/'), isTrue);
    expect(isBookingPublicPath('/book/s/abc123'), isTrue);
  });

  test('other paths are not', () {
    expect(isBookingPublicPath('/book'), isFalse);
    expect(isBookingPublicPath('/reservations'), isFalse);
    expect(isBookingPublicPath('/settings/reservations'), isFalse);
    expect(isBookingPublicPath('/book/s/abc/extra'), isFalse);
    expect(isBookingPublicPath('/booking/PB01'), isFalse);
  });
}
