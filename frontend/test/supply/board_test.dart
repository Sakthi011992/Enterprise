import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/supply/data/mock_supply_repository.dart';
import 'package:pos_billing/features/supply/data/supply_models.dart';
import 'package:pos_billing/features/supply/data/supply_providers.dart';
import 'package:pos_billing/features/supply/presentation/supply_screen.dart';

import 'supply_test_helpers.dart';

const _wide = Size(1200, 1400);

void main() {
  group('dispatch board', () {
    testWidgets('the pick list adds up open requests and flags a shortfall', (tester) async {
      final repo = MockSupplyRepository(now: supNow, currentOutletId: mockMainId);
      // Main asks for 2 kg more gravy base on the same day.
      final d = await repo.createIndent(const IndentInput(
        fromOutletId: mockCkId,
        toLocationId: 'loc-main-store',
        neededBy: '2026-11-21',
        lines: [IndentLineInput(stockItemId: mockGravyId, qty: '2000.000')],
      ));
      await repo.submit(d.id);
      repo.currentOutletId = mockCkId;

      useSurface(tester, _wide);
      await tester.pumpWidget(supTestApp(
        supply: repo,
        session: ckSession(),
        child: const SupplyScreen(initialTab: SupplyTab.board),
      ));
      await tester.pumpAndSettle();

      // 6 kg from Rooftop + 2 kg from Main, and 40 patties.
      expect(textOf(tester, 'sup-board-pick-qty-$mockGravyId'), '8 kg');
      expect(textOf(tester, 'sup-board-pick-qty-$mockPattyId'), '40 pc');
      expect(find.text('Requests: 2'), findsOneWidget);
      expect(find.text('Requests: 1'), findsOneWidget);
      // The store holds 4 kg of gravy base: short by 4 kg. Patties are covered.
      expect(find.byKey(const ValueKey('sup-board-short-$mockGravyId')), findsOneWidget);
      expect(find.text('Short by 4 kg'), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-board-short-$mockPattyId')), findsNothing);

      // One card per request, under its needed-by date.
      expect(find.byKey(const ValueKey('sup-board-indent-ind-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-board-indent-${d.id}')), findsOneWidget);
      // The group title and each card carry the date.
      expect(find.text('Needed by 21 Nov'), findsNWidgets(3));
    });

    testWidgets('Today leaves out what is needed tomorrow', (tester) async {
      final repo = MockSupplyRepository(now: supNow, currentOutletId: mockCkId);
      useSurface(tester, _wide);
      await tester.pumpWidget(supTestApp(
        supply: repo,
        session: ckSession(),
        child: const SupplyScreen(initialTab: SupplyTab.board),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sup-board-indent-ind-1')), findsOneWidget);

      await tapKey(tester, 'sup-board-when-today');
      expect(find.byKey(const ValueKey('sup-board-empty')), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-board-indent-ind-1')), findsNothing);

      await tapKey(tester, 'sup-board-when-tomorrow');
      expect(find.byKey(const ValueKey('sup-board-indent-ind-1')), findsOneWidget);
    });

    testWidgets('a request can be accepted straight from the board', (tester) async {
      final repo = MockSupplyRepository(now: supNow, currentOutletId: mockCkId);
      useSurface(tester, _wide);
      await tester.pumpWidget(supTestApp(
        supply: repo,
        session: ckSession(),
        child: const SupplyScreen(initialTab: SupplyTab.board),
      ));
      await tester.pumpAndSettle();
      await tapKey(tester, 'sup-board-accept-ind-1');
      await tapKey(tester, 'sup-acc-confirm');
      expect(repo.indentById('ind-1').status, IndentStatus.accepted);
      expect(find.byKey(const ValueKey('sup-board-dispatch-ind-1')), findsOneWidget);
    });
  });
}
