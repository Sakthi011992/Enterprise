// Widget tests for the redesigned POS order screen (Dec 2026,
// agents/designer/designs/pos-order-screen/HANDOFF.md): tiles, variant sheet,
// qty row, ticket grouping, line panel, the one-row actions and the phone bar.

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/realtime/realtime_client.dart';
import 'package:pos_billing/features/pos/data/offline_queue.dart';
import 'package:pos_billing/features/pos/data/pos_models.dart';
import 'package:pos_billing/features/pos/data/pos_repository.dart';
import 'package:pos_billing/features/pos/presentation/pos_screen.dart';
import 'package:pos_billing/features/pos/presentation/pos_ticket_panel.dart';

import '../crm/crm_test_helpers.dart';
import '../guest_requests/guest_test_helpers.dart';

Map<String, dynamic> _item(String id, String name, {int qty = 1, int? seat, String status = 'NEW', String? variantId, String? variantName, String total = '100.00'}) => {
      'id': id,
      'productId': 'p-$id',
      'name': name,
      'variantId': variantId,
      'variantName': variantName,
      'seat': seat,
      'quantity': qty,
      'status': status,
      'unitPrice': total,
      'gross': total,
      'discount': '0.00',
      'net': total,
      'tax': '0.00',
      'total': total,
    };

/// One dine-in order at table R1 with four guests, and a small menu.
class _FakePos extends PosRepository {
  _FakePos({this.items = const []}) : super(Dio());

  final List<Map<String, dynamic>> items;
  final added = <AddItem>[];

  OrderView view() => OrderView.fromJson({
        'id': 'o-1',
        'orderNumber': 'A-7',
        'type': 'DINE_IN',
        'status': 'OPEN',
        'covers': 4,
        'table': {'id': 't-1', 'name': 'R1'},
        'waiter': {'id': 'w-1', 'name': 'Ravi'},
        'openedAt': DateTime.now().subtract(const Duration(minutes: 18)).toIso8601String(),
        'items': items,
        'totals': {'subtotal': '2110.00', 'taxTotal': '105.50', 'roundOff': '0.50', 'grandTotal': '2216.00', 'due': '2216.00', 'paid': '0.00'},
      });

  @override
  Future<OrderView> order(String id) async => view();

  @override
  Future<PosMenu> menu() async => PosMenu.fromJson({
        'categories': [
          {'id': 'c-spirits', 'name': 'Spirits', 'color': '#8B5CF6'},
          {'id': 'c-mains', 'name': 'Mains', 'color': '#3B82F6'},
        ],
        'products': [
          {'id': 'p-biryani', 'name': 'Chicken Biryani', 'categoryId': 'c-mains', 'price': '380.00', 'foodType': 'NON_VEG'},
          {'id': 'p-paneer', 'name': 'Paneer Tikka', 'categoryId': 'c-mains', 'price': '320.00', 'foodType': 'VEG'},
          {'id': 'p-brownie', 'name': 'Chocolate Brownie', 'categoryId': 'c-mains', 'price': '220.00', 'is86': true},
          {
            'id': 'p-whisky',
            'name': 'House Whisky',
            'categoryId': 'c-spirits',
            'price': '180.00',
            'variants': [
              {'id': 'v-30', 'name': '30 ml', 'price': '180.00', 'isDefault': true},
              {'id': 'v-60', 'name': '60 ml', 'price': '340.00'},
              {'id': 'v-btl', 'name': 'Bottle', 'price': '2400.00'},
            ],
          },
        ],
      });

  @override
  Future<OrderView> addItems(String orderId, List<AddItem> items) async {
    added.addAll(items);
    return view();
  }
}

Future<_FakePos> _pump(WidgetTester tester, {Size size = const Size(1180, 820), List<Map<String, dynamic>> items = const []}) async {
  final pos = _FakePos(items: items);
  useSurface(tester, size);
  await tester.pumpWidget(crmTestApp(
    repo: demoCrm(),
    // A captain-manager: takes orders and payments, gives discounts, voids.
    session: crmSession(permissions: {
      Perm.crmCustomers: grant(AccessLevel.view),
      Perm.salesOrdersTake: grant(AccessLevel.edit),
      Perm.salesPaymentsTake: grant(AccessLevel.edit),
      Perm.salesDiscountGive: grant(AccessLevel.edit),
      Perm.salesVoid: grant(AccessLevel.edit),
    }),
    overrides: [
      posRepositoryProvider.overrideWithValue(pos),
      offlinePendingCountProvider.overrideWith((ref) => Stream.value(0)),
      realtimeEventProvider.overrideWith((ref, event) => const Stream<RealtimeEvent>.empty()),
    ],
    child: const PosScreen(orderId: 'o-1'),
  ));
  await tester.pumpAndSettle();
  return pos;
}

/// Taps Add to order on the item sheet. The button sits below the fold on a
/// short phone sheet, so scroll it into view first.
Future<void> _addToOrder(WidgetTester tester) async {
  final add = find.byKey(const ValueKey('pos-item-add'));
  await tester.ensureVisible(add);
  await tester.pumpAndSettle();
  await tester.tap(add);
  await tester.pumpAndSettle();
}

/// The till opens on the first category (Spirits); most tests sell mains.
Future<void> _openMains(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('pos-category-c-mains')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tablet: small tiles, sizes tag, 86 tag and the one-row actions', (tester) async {
    await _pump(tester, items: [_item('i1', 'Chicken Wings (8 pc)')]);

    expect(find.text('from ₹180'), findsOneWidget);
    expect(find.text('3 sizes ›'), findsOneWidget);
    await _openMains(tester);
    expect(find.text('Chicken Biryani'), findsOneWidget);
    expect(find.text('86'), findsOneWidget);
    // Tiles are 96 px high (till rule).
    expect(tester.getSize(find.byKey(const ValueKey('pos-product-p-paneer'))).height, 96);

    // Ticket header: table, guests, minutes open, order number, waiter.
    expect(find.text('Table R1'), findsOneWidget);
    expect(find.text('4 guests'), findsOneWidget);
    expect(find.text('18 min'), findsOneWidget);
    expect(find.text('Order A-7'), findsOneWidget);

    // One row: Print, Send (n), Pay ₹… — all 56 px.
    expect(find.text('Send (1)'), findsOneWidget);
    expect(find.text('Pay ₹2,216'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('pos-pay'))).height, 56);
    expect(tester.getSize(find.byKey(const ValueKey('pos-print-bill'))).height, 56);

    // Hold and friends live in the ⋯ menu.
    expect(find.text('Hold'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pos-ticket-more')));
    await tester.pumpAndSettle();
    expect(find.text('Hold'), findsOneWidget);
    expect(find.text('Transfer'), findsOneWidget);
  });

  testWidgets('a product with sizes opens the item sheet and adds the chosen size', (tester) async {
    final pos = await _pump(tester);
    await tester.tap(find.text('House Whisky'));
    await tester.pumpAndSettle();

    expect(find.text('Add to order'), findsOneWidget);
    expect(find.text('₹180'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('pos-size-v-60')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('pos-stepper-more')).last);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('pos-seat-2')));
    await tester.pump();
    expect(find.text('₹680'), findsOneWidget);
    // Size tiles are 72 px (till rule).
    expect(tester.getSize(find.byKey(const ValueKey('pos-size-v-60'))).height, 72);

    await _addToOrder(tester);
    expect(pos.added.single.toJson(), {'productId': 'p-whisky', 'variantId': 'v-60', 'quantity': 2, 'seat': 2, 'modifierOptionIds': <String>[]});
  });

  testWidgets('no qty row: quantity is set on the item sheet and starts at 1 each time', (tester) async {
    final pos = await _pump(tester);
    await _openMains(tester);
    expect(find.byKey(const ValueKey('pos-qty-bar')), findsNothing);
    expect(find.text('Qty'), findsNothing);
    await tester.tap(find.text('Paneer Tikka'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pos-stepper-more')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('pos-stepper-more')));
    await tester.pump();
    await _addToOrder(tester);
    await tester.tap(find.text('Paneer Tikka'));
    await tester.pumpAndSettle();
    await _addToOrder(tester);
    expect(pos.added.map((a) => a.quantity), [3, 1]);
  });

  testWidgets("an 86'd tile cannot be tapped", (tester) async {
    final pos = await _pump(tester);
    await _openMains(tester);
    await tester.tap(find.text('Chocolate Brownie'));
    await tester.pumpAndSettle();
    expect(pos.added, isEmpty);
  });

  testWidgets('lines group by seat; tapping a line opens the panel and Repeat adds it again', (tester) async {
    final pos = await _pump(tester, items: [
      _item('i1', 'House Whisky', qty: 2, seat: 1, variantId: 'v-60', variantName: '60 ml', total: '680.00'),
      _item('i2', 'Chicken Biryani', seat: 3, status: 'SENT', total: '380.00'),
    ]);
    expect(find.text('SEAT 1'), findsOneWidget);
    expect(find.text('SEAT 3'), findsOneWidget);
    expect(find.text('KOT sent'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pos-line-i1')));
    await tester.pumpAndSettle();
    expect(find.text('Quantity'), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-line-remove')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pos-line-repeat')));
    await tester.pumpAndSettle();
    expect(pos.added.single.toJson(), {'productId': 'p-i1', 'variantId': 'v-60', 'quantity': 2, 'seat': 1, 'modifierOptionIds': <String>[]});

    // A sent line cannot be edited, only voided.
    await tester.tap(find.byKey(const ValueKey('pos-line-i2')));
    await tester.pumpAndSettle();
    expect(find.text('Quantity'), findsNothing);
    expect(find.byKey(const ValueKey('pos-line-void')), findsOneWidget);
  });

  testWidgets('phone: categories in one scrolling bar, Send and Pay in the bottom bar', (tester) async {
    await _pump(tester, size: const Size(390, 844), items: [_item('i1', 'Paneer Tikka')]);
    expect(find.byKey(const ValueKey('pos-category-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-phone-send')), findsOneWidget);
    expect(find.text('₹2,216'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('pos-phone-pay'))).height, 56);
    // Two tile columns on a phone.
    await _openMains(tester);
    final a = tester.getTopLeft(find.byKey(const ValueKey('pos-product-p-biryani')));
    final b = tester.getTopLeft(find.byKey(const ValueKey('pos-product-p-paneer')));
    expect(a.dy, b.dy);
    expect(tester.takeException(), isNull);
  });

  group('every item opens the item sheet; nothing is added until Add to order', () {
    for (final size in const [Size(1180, 820), Size(360, 780)]) {
      final label = size.width < 600 ? 'phone' : 'tablet';
      testWidgets('$label: a plain item (no sizes, no modifiers)', (tester) async {
        final pos = await _pump(tester, size: size);
        await _openMains(tester);
        await tester.tap(find.text('Paneer Tikka'));
        await tester.pumpAndSettle();
        // Same sheet as the Dark Rum one: seat, note, quantity, Add to order.
        expect(pos.added, isEmpty);
        expect(find.text('Seat and notes'), findsOneWidget);
        expect(find.text('Note for the kitchen or bar'), findsOneWidget);
        expect(find.byKey(const ValueKey('pos-seat-bar')), findsOneWidget);
        expect(find.byKey(const ValueKey('pos-stepper-more')), findsOneWidget);
        expect(find.text('Add to order'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('pos-stepper-more')));
        await tester.pump();
        await tester.enterText(find.byType(TextField).last, 'less spicy');
        await tester.pump();
        await _addToOrder(tester);
        expect(pos.added.single.toJson(), {
          'productId': 'p-paneer',
          'quantity': 2,
          'seat': 1,
          'note': 'less spicy',
          'modifierOptionIds': <String>[],
        });
        expect(find.byKey(const ValueKey('pos-qty-bar')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$label: closing the sheet adds nothing', (tester) async {
        final pos = await _pump(tester, size: size);
        await _openMains(tester);
        await tester.tap(find.text('Chicken Biryani'));
        await tester.pumpAndSettle();
        expect(find.text('Add to order'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.text('Add to order'), findsNothing);
        expect(pos.added, isEmpty);
      });
    }
  });

  group('no Favourites tab: the till opens on the first category', () {
    testWidgets('tablet rail', (tester) async {
      await _pump(tester);
      expect(find.text('Favourites'), findsNothing);
      // Spirits is first in the menu, so only its products show.
      expect(find.text('House Whisky'), findsOneWidget);
      expect(find.text('Chicken Biryani'), findsNothing);
      // Picking another category still works.
      await _openMains(tester);
      expect(find.text('Chicken Biryani'), findsOneWidget);
      expect(find.text('House Whisky'), findsNothing);
    });

    testWidgets('phone bar (Takeaway-sized screen)', (tester) async {
      await _pump(tester, size: const Size(360, 780));
      expect(find.text('Favourites'), findsNothing);
      final bar = find.byKey(const ValueKey('pos-category-bar'));
      final spirits = find.descendant(of: bar, matching: find.byKey(const ValueKey('pos-category-c-spirits')));
      final mains = find.descendant(of: bar, matching: find.byKey(const ValueKey('pos-category-c-mains')));
      // Spirits is the first segment, at the left of the bar.
      expect(tester.getTopLeft(spirits).dx, lessThan(tester.getTopLeft(mains).dx));
      expect(find.text('House Whisky'), findsOneWidget);
      expect(find.text('Paneer Tikka'), findsNothing);
      // Search still looks across every category.
      await tester.enterText(find.byType(TextField).first, 'paneer');
      await tester.pumpAndSettle();
      expect(find.text('Paneer Tikka'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('posCategoryFor picks a sensible default', () {
      final menu = PosMenu.fromJson({
        'categories': [
          {'id': 'c-a', 'name': 'A'},
          {'id': 'c-b', 'name': 'B'},
        ],
        'products': <Map<String, dynamic>>[],
      });
      // Nothing picked yet (and no favourites any more): the first category.
      expect(posCategoryFor(menu, null), 'c-a');
      expect(posCategoryFor(menu, 'c-b'), 'c-b');
      // A category removed from the menu falls back to the first one.
      expect(posCategoryFor(menu, 'c-gone'), 'c-a');
      // No categories at all: null, which shows every product.
      expect(posCategoryFor(const PosMenu(), null), isNull);
    });
  });

  test('groupLinesBySeat: seats in order, unseated lines last as Shared', () {
    OrderItemView line(String id, int? seat) => OrderItemView.fromJson(_item(id, id, seat: seat));
    final groups = groupLinesBySeat([line('a', 2), line('b', null), line('c', 1), line('d', 2)]);
    expect(groups.map((g) => g.heading), ['Seat 1', 'Seat 2', 'Shared']);
    expect(groups[1].items.map((i) => i.id), ['a', 'd']);
    // No seats at all: one group, no heading.
    final flat = groupLinesBySeat([line('a', null), line('b', null)]);
    expect(flat.single.heading, isNull);
  });
}
