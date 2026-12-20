import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/guest/data/guest_models.dart';
import 'package:pos_billing/features/guest/presentation/guest_order_views.dart';

GuestLine _line(double total, {GuestLineState state = GuestLineState.served}) =>
    GuestLine(name: 'x', qty: 1, lineTotal: total, state: state);

void main() {
  final order = GuestOrderView(
    table: 'T4',
    rounds: [
      GuestRound(id: 'r1', by: 'Deepa', status: GuestRoundStatus.confirmed, mine: true, lines: [_line(400)]),
      GuestRound(id: 'r2', by: 'Ravi', status: GuestRoundStatus.confirmed, lines: [_line(600)]),
      GuestRound(
          id: 'r3', by: 'Deepa', status: GuestRoundStatus.rejected, mine: true, lines: [_line(999)]),
    ],
    totals: const GuestTotals(subtotal: 1000, tax: 50, grandTotal: 1050),
  );

  test('full bill is the grand total', () {
    expect(billShare(order, BillSplitMode.full), 1050);
  });

  test('equal split rounds each share up to the rupee', () {
    expect(billShare(order, BillSplitMode.equal, ways: 4), 263); // 262.5 → 263
    expect(billShare(order, BillSplitMode.equal, ways: 1), 1050);
  });

  test('my items take the same share of tax; rejected rounds and cancelled lines do not count', () {
    expect(billShare(order, BillSplitMode.mine), 420); // 400 / 1000 × 1050
    final withCancelled = GuestOrderView(
      table: 'T4',
      rounds: [
        GuestRound(id: 'r1', by: 'Deepa', status: GuestRoundStatus.confirmed, mine: true, lines: [
          _line(400),
          _line(200, state: GuestLineState.cancelled),
        ]),
      ],
      totals: const GuestTotals(subtotal: 400, grandTotal: 420),
    );
    expect(billShare(withCancelled, BillSplitMode.mine), 420);
  });

  test('after a part payment the share is worked out on what is still due', () {
    const paid = GuestOrderView(
      table: 'T4',
      totals: GuestTotals(subtotal: 1000, grandTotal: 1050, paid: 450, due: 600),
    );
    expect(billShare(paid, BillSplitMode.full), 600);
    expect(billShare(paid, BillSplitMode.equal, ways: 3), 200);
  });

  test('foodType is read from the menu and upper-cased', () {
    final p = GuestProduct.fromJson({'id': 'p', 'name': 'Paneer', 'price': 290, 'foodType': 'veg'}, 'c');
    expect(p.foodType, 'VEG');
    expect(p.isVeg, isTrue);
    expect(GuestProduct.fromJson({'id': 'd', 'name': 'Soda', 'price': 90}, 'c').foodType, isNull);
  });
}
