import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/online_order/data/online_order_models.dart';
import 'package:pos_billing/features/online_order/data/online_order_repository.dart';
import 'package:pos_billing/features/online_order/presentation/online_order_tracking_screen.dart';

import 'order_test_helpers.dart';

OrderTracking _order(
  TrackStatus status, {
  bool delivery = true,
  String? rider,
  DateTime? readyBy,
  String? reason,
}) =>
    OrderTracking(
      displayNumber: 'W-0012',
      status: status,
      delivery: delivery,
      items: const [TrackItem(name: 'Paneer Butter Masala', qty: 2, total: '680.00')],
      totals: const TrackTotals(
        subtotal: '680.00',
        packaging: '20.00',
        deliveryFee: '40.00',
        tax: '37.00',
        total: '777.00',
      ),
      riderName: rider,
      readyBy: readyBy,
      outletName: 'Pegs & Bottles',
      outletPhone: '+919876500010',
      cancelReason: reason,
    );

MockOnlineOrderRepository _repo(OrderTracking o) => MockOnlineOrderRepository()..setTracking('tok', o);

Future<void> _pump(WidgetTester tester, MockOnlineOrderRepository repo, {Duration? poll}) =>
    pumpOrder(tester, const OnlineOrderTrackingScreen(publicToken: 'tok'), repo, poll: poll);

void main() {
  testWidgets('Placed: first step current, cancel offered, items and totals shown', (tester) async {
    await _pump(tester, _repo(_order(TrackStatus.placed)));
    expect(find.byKey(const Key('ord-status-placed')), findsOneWidget);
    expect(find.byKey(const Key('ord-step-placed-current')), findsOneWidget);
    expect(find.byKey(const Key('ord-step-accepted-todo')), findsOneWidget);
    expect(find.byKey(const Key('ord-step-dispatched-todo')), findsOneWidget);
    expect(find.byKey(const Key('ord-step-completed-todo')), findsOneWidget);
    expect(find.text('Order W-0012'), findsOneWidget);
    expect(find.text('2 × Paneer Butter Masala'), findsOneWidget);
    expect(textOf(tester, 'ord-track-total'), '₹777');
    expect(find.byKey(const Key('ord-call')), findsOneWidget);
    expect(find.byKey(const Key('ord-cancel')), findsOneWidget);
  });

  testWidgets('Accepted shows the ready-by time and no cancel', (tester) async {
    await _pump(tester, _repo(_order(TrackStatus.accepted, readyBy: DateTime(2026, 12, 20, 20, 40))));
    expect(find.byKey(const Key('ord-step-placed-done')), findsOneWidget);
    expect(find.byKey(const Key('ord-step-accepted-current')), findsOneWidget);
    expect(find.text('Ready by 8:40 pm'), findsOneWidget);
    expect(find.byKey(const Key('ord-cancel')), findsNothing);
  });

  testWidgets('On the way names the rider', (tester) async {
    await _pump(tester, _repo(_order(TrackStatus.dispatched, rider: 'Ravi')));
    expect(find.byKey(const Key('ord-step-accepted-done')), findsOneWidget);
    expect(find.byKey(const Key('ord-step-dispatched-current')), findsOneWidget);
    expect(find.text('Your rider: Ravi'), findsOneWidget);
    expect(find.byKey(const Key('ord-cancel')), findsNothing);
  });

  testWidgets('pickup steps end at Picked up and Ready is its own step', (tester) async {
    await _pump(tester, _repo(_order(TrackStatus.ready, delivery: false)));
    expect(find.byKey(const Key('ord-step-ready-current')), findsOneWidget);
    expect(find.byKey(const Key('ord-step-dispatched-todo')), findsNothing);
    expect(find.text('Picked up'), findsWidgets);
  });

  testWidgets('Delivered marks every step done', (tester) async {
    await _pump(tester, _repo(_order(TrackStatus.completed, rider: 'Ravi')));
    expect(find.byKey(const Key('ord-step-completed-done')), findsOneWidget);
    expect(find.byKey(const Key('ord-step-placed-done')), findsOneWidget);
    expect(find.byKey(const Key('ord-status-completed')), findsOneWidget);
  });

  testWidgets('Cancelled shows the reason and no stepper', (tester) async {
    await _pump(tester, _repo(_order(TrackStatus.cancelled, reason: 'Kitchen is closed early')));
    expect(find.byKey(const Key('ord-status-cancelled')), findsOneWidget);
    expect(find.text('Kitchen is closed early'), findsOneWidget);
    expect(find.byKey(const Key('ord-step-placed-current')), findsNothing);
    expect(find.byKey(const Key('ord-cancel')), findsNothing);
  });

  testWidgets('cancelling a Placed order asks first, then shows Cancelled', (tester) async {
    await _pump(tester, _repo(_order(TrackStatus.placed)));
    await tapKey(tester, const Key('ord-cancel'));
    expect(find.byKey(const Key('ord-cancel-dialog')), findsOneWidget);
    // Keeping it changes nothing.
    await tapKey(tester, const Key('ord-cancel-keep'));
    expect(find.byKey(const Key('ord-status-placed')), findsOneWidget);
    await tapKey(tester, const Key('ord-cancel'));
    await tapKey(tester, const Key('ord-cancel-confirm'));
    expect(find.byKey(const Key('ord-status-cancelled')), findsOneWidget);
    expect(find.byKey(const Key('ord-cancel')), findsNothing);
  });

  testWidgets('an unknown token shows not found', (tester) async {
    await pumpOrder(tester, const OnlineOrderTrackingScreen(publicToken: 'nope'), MockOnlineOrderRepository());
    expect(find.byKey(const Key('ord-track-not-found')), findsOneWidget);
  });

  testWidgets('polling picks up a new status and stops when the page is gone', (tester) async {
    final repo = _repo(_order(TrackStatus.placed));
    await _pump(tester, repo, poll: const Duration(milliseconds: 200));
    expect(find.byKey(const Key('ord-status-placed')), findsOneWidget);
    repo.setTracking('tok', _order(TrackStatus.accepted));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('ord-status-accepted')), findsOneWidget);
    expect(repo.trackingCalls, greaterThan(1));

    await tester.pumpWidget(const SizedBox());
    final calls = repo.trackingCalls;
    await tester.pump(const Duration(seconds: 2));
    expect(repo.trackingCalls, calls);
  });
}
