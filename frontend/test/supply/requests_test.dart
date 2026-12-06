import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/supply/data/mock_supply_repository.dart';
import 'package:pos_billing/features/supply/data/supply_models.dart';
import 'package:pos_billing/features/supply/data/supply_providers.dart';
import 'package:pos_billing/features/supply/presentation/supply_screen.dart';

import 'supply_test_helpers.dart';

const _wide = Size(1200, 1200);

Future<void> _open(WidgetTester tester, MockSupplyRepository repo) async {
  useSurface(tester, _wide);
  await tester.pumpWidget(supTestApp(
    supply: repo,
    child: const SupplyScreen(initialTab: SupplyTab.requests),
  ));
  await tester.pumpAndSettle();
}

/// The central kitchen accepts and dispatches Rooftop's seeded request.
Future<void> _dispatchSeeded(MockSupplyRepository repo, {String patty = '40'}) async {
  repo.currentOutletId = mockCkId;
  await repo.accept('ind-1', [(lineId: 'ind-1-l1', qtyApproved: '4000'), (lineId: 'ind-1-l2', qtyApproved: patty)]);
  await repo.dispatch('ind-1', fromLocationId: mockCkStoreId, lines: [
    (lineId: 'ind-1-l1', qty: '4000'),
    (lineId: 'ind-1-l2', qty: patty),
  ]);
  repo.currentOutletId = mockRoofId;
}

void main() {
  group('requests', () {
    testWidgets('lists my requests with their status', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      await _open(tester, repo);
      expect(find.byKey(const ValueKey('sup-req-row-ind-1')), findsOneWidget);
      expect(find.text('IND-0001'), findsOneWidget);
      expect(find.text('Submitted'), findsOneWidget);
      expect(find.text('Central kitchen'), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-req-cancel-ind-1')), findsOneWidget);
      // Nothing to receive yet.
      expect(find.byKey(const ValueKey('sup-req-receive-ind-1')), findsNothing);
    });

    testWidgets('new request: Suggest from par fills gravy base and burger patty, then submit', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      await _open(tester, repo);
      await tapKey(tester, 'sup-req-new');

      // Central kitchen is the first supplier; the first location is Rooftop's.
      expect(find.byKey(const ValueKey('sup-new-supplier')), findsOneWidget);
      await tapKey(tester, 'sup-new-suggest');

      expect(fieldText(tester, 'sup-new-line-qty-0'), '6000');
      expect(fieldText(tester, 'sup-new-line-qty-1'), '40');
      // The helper line turns base units into kg.
      expect(find.text('6 kg'), findsOneWidget);
      expect(find.text('40 pc'), findsOneWidget);

      await tapKey(tester, 'sup-new-submit');
      expect(find.text('IND-0002 submitted'), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-req-row-ind-2')), findsOneWidget);

      final saved = repo.indentById('ind-2');
      expect(saved.status, IndentStatus.submitted);
      expect(saved.fromOutletId, mockCkId);
      expect(saved.toLocationId, mockRoofKitchenId);
      expect([for (final l in saved.lines) '${l.stockItemId}:${l.qtyRequested}'],
          ['$mockGravyId:6000.000', '$mockPattyId:40.000']);
    });

    testWidgets('a request without items is refused', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      await _open(tester, repo);
      await tapKey(tester, 'sup-req-new');
      await tapKey(tester, 'sup-new-submit');
      expect(find.text('Add at least one item.'), findsOneWidget);
      expect(repo.allIndents.length, 1);
    });

    testWidgets('save as a draft, then submit it from the list', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      await _open(tester, repo);
      await tapKey(tester, 'sup-req-new');
      await tapKey(tester, 'sup-new-suggest');
      await tapKey(tester, 'sup-new-save');
      expect(find.text('IND-0002 saved as a draft'), findsOneWidget);
      expect(repo.indentById('ind-2').status, IndentStatus.draft);
      await tapKey(tester, 'sup-req-submit-ind-2');
      expect(find.text('IND-0002 submitted'), findsOneWidget);
      expect(repo.indentById('ind-2').status, IndentStatus.submitted);
    });

    testWidgets('cancel asks first', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      await _open(tester, repo);
      await tester.tap(find.byKey(const ValueKey('sup-req-cancel-ind-1')));
      await tester.pumpAndSettle();
      expect(find.text('Cancel IND-0001?'), findsOneWidget);
      await tester.tap(find.text('Yes, cancel it'));
      await tester.pumpAndSettle();
      expect(repo.indentById('ind-1').status, IndentStatus.cancelled);
    });
  });

  group('receive', () {
    testWidgets('a short line needs a reason, then stock moves in', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      await _dispatchSeeded(repo);
      await _open(tester, repo);
      expect(find.text('On the way'), findsOneWidget);
      await tapKey(tester, 'sup-req-receive-ind-1');

      // Gravy base arrives in full, 2 of 40 patties are damaged.
      expect(fieldText(tester, 'sup-recv-qty-ind-1-l2'), '40');
      await typeInto(tester, 'sup-recv-qty-ind-1-l2', '38');
      await tapKey(tester, 'sup-recv-confirm');
      expect(find.text('Choose a reason for the short line'), findsOneWidget);
      expect(repo.indentById('ind-1').status, IndentStatus.dispatched);

      await pickOption<String>(tester, 'sup-recv-reason-ind-1-l2', 'Damaged');
      expect(find.text('Choose a reason for the short line'), findsNothing);
      await tapKey(tester, 'sup-recv-confirm');

      expect(find.text('IND-0001 received'), findsOneWidget);
      final done = repo.indentById('ind-1');
      expect(done.status, IndentStatus.received);
      final patty = done.lines.firstWhere((l) => l.stockItemId == mockPattyId);
      expect(patty.qtyReceived, '38.000');
      expect(patty.shortReason, 'DAMAGED');
      expect(repo.onHandAt(mockRoofKitchenId, mockPattyId), 38);
      expect(repo.onHandAt(mockRoofKitchenId, mockGravyId), 4000);
    });

    testWidgets('more than was sent is refused', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      await _dispatchSeeded(repo);
      await _open(tester, repo);
      await tapKey(tester, 'sup-req-receive-ind-1');
      await typeInto(tester, 'sup-recv-qty-ind-1-l2', '41');
      await tapKey(tester, 'sup-recv-confirm');
      expect(find.text('You can’t receive more than was sent.'), findsOneWidget);
      expect(repo.indentById('ind-1').status, IndentStatus.dispatched);
    });

    testWidgets('a full receipt needs no reason', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      await _dispatchSeeded(repo);
      await _open(tester, repo);
      await tapKey(tester, 'sup-req-receive-ind-1');
      expect(find.byKey(const ValueKey('sup-recv-reason-ind-1-l2')), findsNothing);
      await tapKey(tester, 'sup-recv-confirm');
      expect(repo.indentById('ind-1').status, IndentStatus.received);
      expect(repo.onHandAt(mockRoofKitchenId, mockPattyId), 40);
    });

    testWidgets('a franchise receipt shows the supply invoice with GST', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      // Pollachi asks the central kitchen for 20 kg of gravy base.
      repo.currentOutletId = mockPolId;
      var d = await repo.createIndent(const IndentInput(
        fromOutletId: mockCkId,
        toLocationId: mockPolStoreId,
        neededBy: '2026-11-21',
        lines: [IndentLineInput(stockItemId: mockGravyId, qty: '20000.000')],
      ));
      d = await repo.submit(d.id);
      repo.currentOutletId = mockCkId;
      // Produce enough gravy base first: 4 kg on hand plus 2 batches.
      await repo.recordBatch(const BatchRequest(recipeId: 'rec-gravy', locationId: mockCkStoreId, multiplier: '2.000'));
      final lineId = d.lines.single.id;
      await repo.accept(d.id, [(lineId: lineId, qtyApproved: '20000')]);
      await repo.dispatch(d.id, fromLocationId: mockCkStoreId, lines: [(lineId: lineId, qty: '20000')]);
      repo.currentOutletId = mockPolId;
      await repo.receive(d.id, [ReceiveLineInput(lineId: lineId, qtyReceived: '20000.000')]);

      useSurface(tester, _wide);
      await tester.pumpWidget(supTestApp(
        supply: repo,
        session: polSession(),
        child: const SupplyScreen(initialTab: SupplyTab.requests),
      ));
      await tester.pumpAndSettle();
      await tapKey(tester, 'sup-req-view-${d.id}');
      expect(textOf(tester, 'sup-detail-invoice'), 'SUP-0001');
      expect(textOf(tester, 'sup-detail-total'), '₹4,158');
    });
  });
}
