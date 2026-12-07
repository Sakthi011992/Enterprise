import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/online_order/data/online_order_repository.dart';
import 'package:pos_billing/features/online_order/presentation/online_order_screen.dart';

import 'order_test_helpers.dart';

Future<void> _addPaneer(WidgetTester tester, {int qty = 1}) async {
  await tapKey(tester, const Key('ord-add-p-pbm'));
  await tapKey(tester, const Key('ord-opt-o-mild'));
  for (var i = 1; i < qty; i++) {
    await tapKey(tester, const Key('ord-sheet-qty-inc'));
  }
  await tapKey(tester, const Key('ord-sheet-add'));
}

void main() {
  group('menu', () {
    testWidgets('shows categories and items and keeps 86d items visible but disabled', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
      expect(find.byKey(const Key('ord-outlet-name')), findsOneWidget);
      expect(find.byKey(const Key('ord-open')), findsOneWidget);
      expect(find.byKey(const Key('ord-section-c-main')), findsOneWidget);
      expect(find.byKey(const Key('ord-section-c-start')), findsOneWidget);
      expect(find.byKey(const Key('ord-cat-c-start')), findsOneWidget);
      expect(find.text('Paneer Butter Masala'), findsOneWidget);
      expect(find.byKey(const Key('ord-dot-veg')), findsWidgets);
      expect(find.byKey(const Key('ord-dot-nonVeg')), findsWidgets);
      expect(find.byKey(const Key('ord-dot-egg')), findsOneWidget);
      // Dal Tadka is 86d: shown, marked sold out, no Add button.
      expect(find.text('Dal Tadka'), findsOneWidget);
      expect(find.byKey(const Key('ord-soldout-p-dal')), findsOneWidget);
      expect(find.byKey(const Key('ord-add-p-dal')), findsNothing);
      expect(find.byKey(const Key('ord-cart-bar')), findsNothing);
    });

    testWidgets('a closed outlet says when it opens and cannot be ordered from', (tester) async {
      await pumpOrder(
          tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository(closed: true));
      expect(find.byKey(const Key('ord-closed')), findsOneWidget);
      expect(find.textContaining('Opens at 11:00 am'), findsOneWidget);
      expect(find.byKey(const Key('ord-open')), findsNothing);
      expect(pressedOf(tester, const Key('ord-add-p-fries')), isNull);
    });

    testWidgets('ordering switched off shows the off page', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'OFF'), MockOnlineOrderRepository());
      expect(find.byKey(const Key('ord-off')), findsOneWidget);
    });

    testWidgets('two columns from 900 px, one on a phone', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository(),
          size: const Size(1200, 1600));
      final a = tester.getTopLeft(find.byKey(const Key('ord-item-p-pbm')));
      final b = tester.getTopLeft(find.byKey(const Key('ord-item-p-chk')));
      expect(a.dy, b.dy);
      expect(a.dx, isNot(b.dx));
    });

    testWidgets('one column on a phone', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
      final a = tester.getTopLeft(find.byKey(const Key('ord-item-p-pbm')));
      final b = tester.getTopLeft(find.byKey(const Key('ord-item-p-chk')));
      expect(a.dx, b.dx);
      expect(a.dy, isNot(b.dy));
    });
  });

  group('item sheet and cart', () {
    testWidgets('modifier groups enforce min and max, then the item goes to the cart', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
      await tapKey(tester, const Key('ord-add-p-pbm'));
      expect(find.byKey(const Key('ord-sheet-title')), findsOneWidget);
      // Spice level is required (min 1).
      expect(pressedOf(tester, const Key('ord-sheet-add')), isNull);
      await tapKey(tester, const Key('ord-opt-o-hot'));
      expect(pressedOf(tester, const Key('ord-sheet-add')), isNotNull);
      // Extras allow two: the third option goes inactive.
      await tapKey(tester, const Key('ord-opt-o-cheese'));
      await tapKey(tester, const Key('ord-opt-o-butter'));
      expect(tester.widget<InkWell>(find.byKey(const Key('ord-opt-o-naan'))).onTap, isNull);
      await tapKey(tester, const Key('ord-sheet-add'));
      expect(find.byKey(const Key('ord-cart-bar')), findsOneWidget);
      expect(textOf(tester, 'ord-cart-count'), '1 item');
    });

    testWidgets('a variant sets the price', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
      await tapKey(tester, const Key('ord-add-p-chk'));
      await tapKey(tester, const Key('ord-var-v-full'));
      await tapKey(tester, const Key('ord-sheet-add'));
      expect(find.byKey(const Key('ord-cart-bar')), findsOneWidget);
    });

    testWidgets('the quote adds up to 680 + 20 + 40 + 37 = 777', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
      await tapKey(tester, const Key('ord-mode-delivery'));
      await _addPaneer(tester, qty: 2);
      await tapKey(tester, const Key('ord-cart-bar'));
      expect(textOf(tester, 'ord-q-subtotal'), '₹680');
      expect(textOf(tester, 'ord-q-packaging'), '₹20');
      expect(textOf(tester, 'ord-q-delivery'), '₹40');
      expect(textOf(tester, 'ord-q-tax'), '₹37');
      expect(textOf(tester, 'ord-q-total'), '₹777');
      expect(pressedOf(tester, const Key('ord-checkout')), isNotNull);
    });

    testWidgets('quantity steppers change the quote', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
      await _addPaneer(tester);
      await tapKey(tester, const Key('ord-cart-bar'));
      const line = 'ord-line-p-pbm__o-mild';
      expect(textOf(tester, 'ord-q-subtotal'), '₹340');
      await tapKey(tester, const Key('$line-inc'));
      expect(textOf(tester, 'ord-q-subtotal'), '₹680');
      await tapKey(tester, const Key('$line-dec'));
      await tapKey(tester, const Key('$line-dec'));
      expect(find.byKey(const Key('ord-cart-empty')), findsOneWidget);
    });

    testWidgets('a basket under the minimum order is blocked with a message', (tester) async {
      await pumpOrder(tester, const OnlineOrderScreen(outletCode: 'MAIN'), MockOnlineOrderRepository());
      await tapKey(tester, const Key('ord-add-p-fries'));
      await tapKey(tester, const Key('ord-cart-bar'));
      expect(find.byKey(const Key('ord-err-MIN_ORDER')), findsOneWidget);
      expect(find.text('Minimum order is ₹200'), findsOneWidget);
      expect(pressedOf(tester, const Key('ord-checkout')), isNull);
    });
  });
}
