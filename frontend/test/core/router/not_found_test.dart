// QA B-2: old or mangled links open the page they meant, never a 404.
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/router/not_found.dart';

void main() {
  String? r(String s) => rescueRoute(Uri.parse(s));

  test('leaves good routes alone', () {
    expect(r('/t/abc'), isNull);
    expect(r('/q/s/p1'), isNull);
    expect(r('/reset-password?token=x'), isNull);
    expect(r('/dashboard'), isNull);
  });

  test('finds the guest page inside a mangled route', () {
    expect(r('/Enterprise/t/abc'), '/t/abc');
    expect(r('/index.html/q/s/p1'), '/q/s/p1');
    expect(r('/Enterprise/book/s/r1'), '/book/s/r1');
    expect(r('/Enterprise/o/s/w1'), '/o/s/w1');
    expect(r('/Enterprise/reset-password?token=x'), '/reset-password?token=x');
  });

  test('drops a trailing slash', () {
    expect(r('/t/abc/'), '/t/abc');
    expect(r('/dashboard/'), '/dashboard');
  });

  test('has nothing to save for an unknown page', () {
    expect(r('/no-such-page'), isNull);
  });
}
