import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/router/app_router.dart';
import 'package:pos_billing/features/online_order/data/online_order_models.dart';

void main() {
  test('the public ordering pages are exempt from the login redirect', () {
    expect(isOrderPublicPath('/o/MAIN'), isTrue);
    expect(isOrderPublicPath('/o/MAIN/'), isTrue);
    expect(isOrderPublicPath('/o/s/abc123'), isTrue);
  });

  test('other paths are not', () {
    expect(isOrderPublicPath('/o'), isFalse);
    expect(isOrderPublicPath('/orders'), isFalse);
    expect(isOrderPublicPath('/online'), isFalse);
    expect(isOrderPublicPath('/o/s/abc/extra'), isFalse);
  });

  test('clock text', () {
    expect(ordClockText('11:00'), '11:00 am');
    expect(ordClockText('20:40'), '8:40 pm');
    expect(ordClockText('0:05'), '12:05 am');
    expect(ordClockText('soon'), 'soon');
  });

  test('money text', () {
    expect(ordMoney('777.00'), '₹777');
    expect(ordMoney('1195.50'), '₹1,195.50');
  });

  test('cart lines merge by choices', () {
    const a = CartLine(productId: 'p', name: 'P', foodType: FoodType.veg, optionIds: ['b', 'a'], unitPrice: 10);
    const b = CartLine(productId: 'p', name: 'P', foodType: FoodType.veg, optionIds: ['a', 'b'], unitPrice: 10);
    expect(a.key, b.key);
  });
}
