import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/supply/data/mock_supply_repository.dart';
import 'package:pos_billing/features/supply/data/supply_models.dart';
import 'package:pos_billing/features/supply/presentation/supply_screen.dart';

import '../guest_requests/guest_test_helpers.dart' show grant;
import 'supply_test_helpers.dart';

const _wide = Size(1200, 1200);

/// Opens Supply as the central kitchen: it lands on Incoming.
Future<MockSupplyRepository> _openAsKitchen(WidgetTester tester) async {
  final repo = MockSupplyRepository(now: supNow, currentOutletId: mockCkId);
  useSurface(tester, _wide);
  await tester.pumpWidget(supTestApp(supply: repo, session: ckSession(), child: const SupplyScreen()));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  group('incoming', () {
    testWidgets('a central kitchen opens on Incoming and sees Rooftop’s request', (tester) async {
      await _openAsKitchen(tester);
      expect(find.byKey(const ValueKey('sup-in-row-ind-1')), findsOneWidget);
      expect(find.text('Rooftop bar'), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-in-accept-ind-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-in-reject-ind-1')), findsOneWidget);
      // Dispatch comes after accept.
      expect(find.byKey(const ValueKey('sup-in-dispatch-ind-1')), findsNothing);
    });

    testWidgets('an outlet that is not a kitchen opens on Requests', (tester) async {
      final repo = MockSupplyRepository(now: supNow);
      useSurface(tester, _wide);
      await tester.pumpWidget(supTestApp(supply: repo, child: const SupplyScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sup-req-new')), findsOneWidget);
    });

    testWidgets('accept with a trimmed quantity, then dispatch', (tester) async {
      final repo = await _openAsKitchen(tester);
      await tapKey(tester, 'sup-in-accept-ind-1');

      // Asked for 6 kg gravy base and 40 patties; the kitchen can send 36.
      expect(fieldText(tester, 'sup-acc-qty-ind-1-l1'), '6000');
      expect(fieldText(tester, 'sup-acc-qty-ind-1-l2'), '40');
      await typeInto(tester, 'sup-acc-qty-ind-1-l2', '36');
      await tapKey(tester, 'sup-acc-confirm');

      expect(find.text('IND-0001 accepted'), findsOneWidget);
      var stored = repo.indentById('ind-1');
      expect(stored.status, IndentStatus.accepted);
      expect(stored.lines.map((l) => l.qtyApproved).toList(), ['6000.000', '36.000']);

      // The accepted request now offers Dispatch.
      expect(find.byKey(const ValueKey('sup-in-accept-ind-1')), findsNothing);
      await tapKey(tester, 'sup-in-dispatch-ind-1');
      expect(fieldText(tester, 'sup-dsp-qty-ind-1-l2'), '36');
      // Only 4 kg of gravy base is in the store: the line shows it.
      expect(textOf(tester, 'sup-dsp-onhand-ind-1-l1'), 'Approved: 6 kg · On hand: 4 kg');

      await tapKey(tester, 'sup-dsp-confirm');
      expect(find.text('There isn’t enough stock for this.'), findsOneWidget);
      expect(repo.indentById('ind-1').status, IndentStatus.accepted);

      await typeInto(tester, 'sup-dsp-qty-ind-1-l1', '4000');
      await tapKey(tester, 'sup-dsp-confirm');
      expect(find.text('IND-0001 dispatched'), findsOneWidget);

      stored = repo.indentById('ind-1');
      expect(stored.status, IndentStatus.dispatched);
      expect(stored.fromLocationId, mockCkStoreId);
      expect(repo.onHandAt(mockCkStoreId, mockGravyId), 0);
      expect(repo.onHandAt(mockCkStoreId, mockPattyId), 64);
    });

    testWidgets('accepting more than was requested is refused', (tester) async {
      final repo = await _openAsKitchen(tester);
      await tapKey(tester, 'sup-in-accept-ind-1');
      await typeInto(tester, 'sup-acc-qty-ind-1-l2', '41');
      await tapKey(tester, 'sup-acc-confirm');
      expect(find.text('That is more than was requested.'), findsOneWidget);
      expect(repo.indentById('ind-1').status, IndentStatus.submitted);
    });

    testWidgets('reject needs a reason', (tester) async {
      final repo = await _openAsKitchen(tester);
      await tapKey(tester, 'sup-in-reject-ind-1');
      await tapKey(tester, 'sup-rej-confirm');
      expect(find.text('Enter a reason.'), findsOneWidget);
      await typeInto(tester, 'sup-rej-reason', 'Closed for stock take');
      await tapKey(tester, 'sup-rej-confirm');
      expect(find.text('IND-0001 rejected'), findsOneWidget);
      final stored = repo.indentById('ind-1');
      expect(stored.status, IndentStatus.rejected);
      expect(stored.rejectReason, 'Closed for stock take');
      // It leaves "Needs action"; Done keeps it.
      expect(find.byKey(const ValueKey('sup-in-row-ind-1')), findsNothing);
      await tapKey(tester, 'sup-in-filter-done');
      expect(find.byKey(const ValueKey('sup-in-row-ind-1')), findsOneWidget);
      expect(find.text('Rejected: Closed for stock take'), findsOneWidget);
    });

    testWidgets('a user without dispatch edit sees no actions', (tester) async {
      final repo = MockSupplyRepository(now: supNow, currentOutletId: mockCkId);
      useSurface(tester, _wide);
      await tester.pumpWidget(supTestApp(
        supply: repo,
        session: ckSession(permissions: {
          Perm.supplyDispatch: grant(AccessLevel.view),
        }),
        child: const SupplyScreen(),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sup-in-row-ind-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-in-accept-ind-1')), findsNothing);
    });
  });
}
