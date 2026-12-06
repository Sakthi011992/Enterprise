import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/menu/data/mock_outlet_prices_repository.dart';
import 'package:pos_billing/features/menu/presentation/outlet_prices_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';
import 'mo_test_helpers.dart';

const _wide = Size(1400, 1200);

Future<MockOutletPricesRepository> _open(
  WidgetTester tester, {
  Size size = _wide,
  Session? session,
  MockOutletPricesRepository? repo,
}) async {
  final prices = repo ?? MockOutletPricesRepository();
  moSurface(tester, size);
  await tester.pumpWidget(moTestApp(child: const OutletPricesScreen(), session: session, prices: prices));
  await tester.pumpAndSettle();
  return prices;
}

String _price(WidgetTester tester, String id) => moText(tester, 'mo-op-price-$id');

Future<void> _edit(WidgetTester tester, String id, String value) async {
  await tapKey(tester, 'mo-op-cell-$id');
  await tester.enterText(find.byKey(ValueKey('mo-op-input-$id')), value);
  await tester.pump();
  await tapKey(tester, 'mo-op-ok-$id');
}

void main() {
  group('matrix', () {
    testWidgets('shows a column per outlet with base prices, strike-through and 86 dots', (tester) async {
      await _open(tester);
      expect(find.byKey(const ValueKey('mo-op-head-o-main')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-head-o-roof')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-head-o-pol')), findsOneWidget);
      expect(_price(tester, 'p-mojito-o-main'), 'Base ₹350');
      expect(_price(tester, 'p-mojito-o-roof'), 'Base ₹350');
      // Pollachi does not list liquor: struck through. Main does.
      expect(tester.widget<Text>(find.byKey(const ValueKey('mo-op-price-p-mojito-o-pol'))).style!.decoration,
          TextDecoration.lineThrough);
      expect(tester.widget<Text>(find.byKey(const ValueKey('mo-op-price-p-mojito-o-main'))).style!.decoration, isNull);
      // 86 at Rooftop only.
      expect(find.byKey(const ValueKey('mo-op-86-p-wings-o-roof')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-86-p-wings-o-main')), findsNothing);
      // The combo has its own row.
      expect(find.byKey(const ValueKey('mo-op-crow-c-happy')), findsOneWidget);
    });

    testWidgets('sizes are listed under the product when expanded', (tester) async {
      await _open(tester);
      expect(find.byKey(const ValueKey('mo-op-vrow-v-w60')), findsNothing);
      await tapKey(tester, 'mo-op-expand-p-whisky');
      expect(find.byKey(const ValueKey('mo-op-vrow-v-w60')), findsOneWidget);
      expect(_price(tester, 'v-v-w60-o-main'), 'Base ₹480');
    });

    testWidgets('search and category narrow the rows', (tester) async {
      await _open(tester);
      await moType(tester, 'mo-op-search', 'mojito');
      expect(find.byKey(const ValueKey('mo-op-row-p-mojito')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-row-p-wings')), findsNothing);
      await moType(tester, 'mo-op-search', '');
      await moPick<String>(tester, 'mo-op-category', 'Starters');
      expect(find.byKey(const ValueKey('mo-op-row-p-wings')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-row-p-mojito')), findsNothing);
    });
  });

  group('inline edits and the pending bar', () {
    testWidgets('edits wait in the bar and go out in one PUT', (tester) async {
      final repo = await _open(tester);
      expect(find.byKey(const ValueKey('mo-op-pending-bar')), findsNothing);

      await _edit(tester, 'p-mojito-o-roof', '385');
      expect(_price(tester, 'p-mojito-o-roof'), '₹385');
      expect(find.text('1 pending change'), findsOneWidget);

      await tapKey(tester, 'mo-op-listed-p-paneer-o-pol');
      expect(find.text('2 pending changes'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('mo-op-price-p-paneer-o-pol'))).style!.decoration,
        TextDecoration.lineThrough,
      );
      // Nothing is sent before Save.
      expect(repo.saveCalls, 0);

      await tapKey(tester, 'mo-op-save');
      await tester.pumpAndSettle();
      expect(repo.saveCalls, 1);
      final sent = [for (final c in repo.lastSaved!) c.toJson()];
      expect(sent.length, 2);
      expect(sent, contains(equals({'outletId': 'o-roof', 'productId': 'p-mojito', 'price': '385.00'})));
      expect(sent, contains(equals({'outletId': 'o-pol', 'productId': 'p-paneer', 'listed': false})));
      expect(find.text('Saved 2 changes'), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-pending-bar')), findsNothing);
      // The reloaded matrix carries the saved price; Main is untouched.
      expect(_price(tester, 'p-mojito-o-roof'), '₹385');
      expect(_price(tester, 'p-mojito-o-main'), 'Base ₹350');
    });

    testWidgets('an empty price clears the override back to base', (tester) async {
      final repo = await _open(tester);
      await _edit(tester, 'p-mojito-o-roof', '385');
      await tapKey(tester, 'mo-op-save');
      await tester.pumpAndSettle();
      expect(_price(tester, 'p-mojito-o-roof'), '₹385');
      // Let the "saved" toast go, or it covers the pending bar's Save button.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tapKey(tester, 'mo-op-cell-p-mojito-o-roof');
      await tester.enterText(find.byKey(const ValueKey('mo-op-input-p-mojito-o-roof')), '');
      await tester.pump();
      await tapKey(tester, 'mo-op-ok-p-mojito-o-roof');
      expect(_price(tester, 'p-mojito-o-roof'), 'Base ₹350');
      await tapKey(tester, 'mo-op-save');
      await tester.pumpAndSettle();
      expect(repo.lastSaved!.single.toJson(), {'outletId': 'o-roof', 'productId': 'p-mojito', 'price': null});
    });

    testWidgets('putting a cell back the way it was drops the pending change', (tester) async {
      await _open(tester);
      await tapKey(tester, 'mo-op-listed-p-paneer-o-main');
      expect(find.byKey(const ValueKey('mo-op-pending-bar')), findsOneWidget);
      await tapKey(tester, 'mo-op-listed-p-paneer-o-main');
      expect(find.byKey(const ValueKey('mo-op-pending-bar')), findsNothing);
    });

    testWidgets('discard throws the edits away', (tester) async {
      final repo = await _open(tester);
      await _edit(tester, 'p-biryani-o-main', '300');
      expect(_price(tester, 'p-biryani-o-main'), '₹300');
      await tapKey(tester, 'mo-op-discard');
      expect(_price(tester, 'p-biryani-o-main'), 'Base ₹280');
      expect(find.byKey(const ValueKey('mo-op-pending-bar')), findsNothing);
      expect(repo.saveCalls, 0);
    });

    testWidgets('a price that is not a number is refused', (tester) async {
      await _open(tester);
      await _edit(tester, 'p-biryani-o-main', 'abc');
      expect(find.text('Enter a price'), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-pending-bar')), findsNothing);
    });

    testWidgets('variants and combos are edited the same way', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'mo-op-expand-p-whisky');
      await _edit(tester, 'v-v-w60-o-roof', '520');
      await _edit(tester, 'c-c-happy-o-roof', '649');
      expect(find.text('2 pending changes'), findsOneWidget);
      await tapKey(tester, 'mo-op-save');
      await tester.pumpAndSettle();
      final sent = [for (final c in repo.lastSaved!) c.toJson()];
      expect(sent, contains(equals({'outletId': 'o-roof', 'variantId': 'v-w60', 'price': '520.00'})));
      expect(sent, contains(equals({'outletId': 'o-roof', 'comboId': 'c-happy', 'price': '649.00'})));
    });
  });

  group('who sees what', () {
    testWidgets('without menu.central only the current outlet is shown', (tester) async {
      await _open(
        tester,
        session: moSession(permissions: {Perm.menuEdit: grant(AccessLevel.edit)}),
      );
      expect(find.byKey(const ValueKey('mo-op-head-o-main')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-head-o-roof')), findsNothing);
      expect(find.byKey(const ValueKey('mo-op-head-o-pol')), findsNothing);
    });

    testWidgets('with menu.edit at VIEW the matrix is read only', (tester) async {
      await _open(
        tester,
        session: moSession(permissions: {Perm.menuEdit: grant(AccessLevel.view)}),
      );
      await tapKey(tester, 'mo-op-cell-p-mojito-o-main');
      expect(find.byKey(const ValueKey('mo-op-input-p-mojito-o-main')), findsNothing);
      expect(find.byKey(const ValueKey('mo-op-adjust')), findsNothing);
    });
  });

  group('adjust prices', () {
    Future<void> openAdjust(WidgetTester tester) async {
      await tapKey(tester, 'mo-op-adjust');
      await tester.pumpAndSettle();
      await moPick<String>(tester, 'mo-adj-outlet', 'Rooftop bar (ROOF)');
      // Cocktails only.
      for (final c in ['cat-starters', 'cat-spirits', 'cat-mains']) {
        await tapKey(tester, 'mo-adj-cat-$c');
      }
    }

    testWidgets('previews +10 % rounded to ₹5, then applies it', (tester) async {
      final repo = await _open(tester);
      await openAdjust(tester);
      await moType(tester, 'mo-adj-percent', '10');
      // The default rounding is the nearest ₹5.
      await tapKey(tester, 'mo-adj-preview');
      await tester.pumpAndSettle();

      expect(repo.lastBulk!.dryRun, isTrue);
      expect(repo.lastBulk!.toJson(), {
        'outletId': 'o-roof',
        'categoryIds': ['cat-cocktails'],
        'mode': 'PERCENT',
        'percent': '10',
        'rounding': 'NEAREST_5',
        'dryRun': true,
      });
      expect(find.text('2 prices will change'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('mo-adj-row-0')), matching: find.text('Classic Mojito')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('mo-adj-row-0')), matching: find.text('₹350')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('mo-adj-row-0')), matching: find.text('₹385')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('mo-adj-row-1')), matching: find.text('₹460')), findsOneWidget);
      // A preview changes nothing yet.
      expect(_price(tester, 'p-mojito-o-roof'), 'Base ₹350');

      await tapKey(tester, 'mo-adj-apply');
      await tester.pumpAndSettle();
      expect(repo.lastBulk!.dryRun, isFalse);
      expect(find.text('Adjusted 2 prices'), findsOneWidget);
      expect(_price(tester, 'p-mojito-o-roof'), '₹385');
      expect(_price(tester, 'p-mojito-o-main'), 'Base ₹350');
      expect(_price(tester, 'p-wings-o-roof'), 'Base ₹320');
    });

    testWidgets('apply stays off until there is a preview, and a change clears it', (tester) async {
      await _open(tester);
      await openAdjust(tester);
      expect(pressedOf(tester, 'mo-adj-apply'), isNull);
      await moType(tester, 'mo-adj-percent', '10');
      await tapKey(tester, 'mo-adj-preview');
      await tester.pumpAndSettle();
      expect(pressedOf(tester, 'mo-adj-apply'), isNotNull);
      await moType(tester, 'mo-adj-percent', '12');
      expect(pressedOf(tester, 'mo-adj-apply'), isNull);
      expect(find.byKey(const ValueKey('mo-adj-preview-count')), findsNothing);
    });

    testWidgets('a percent that is not a number is refused', (tester) async {
      final repo = await _open(tester);
      await openAdjust(tester);
      await tapKey(tester, 'mo-adj-preview');
      expect(find.text('Enter a percentage between -100 and 1000'), findsOneWidget);
      expect(repo.lastBulk, isNull);
    });

    testWidgets('"Back to base prices" previews a clear', (tester) async {
      final repo = await _open(tester);
      await openAdjust(tester);
      await tapKey(tester, 'mo-adj-mode-CLEAR');
      expect(find.byKey(const ValueKey('mo-adj-percent')), findsNothing);
      await tapKey(tester, 'mo-adj-preview');
      await tester.pumpAndSettle();
      expect(repo.lastBulk!.mode, 'CLEAR');
      expect(repo.lastBulk!.toJson().containsKey('percent'), isFalse);
      expect(find.text('Base'), findsWidgets);
    });
  });

  group('phone', () {
    testWidgets('below 1000 px the matrix becomes an outlet picker and cards', (tester) async {
      await _open(tester, size: const Size(700, 1400));
      expect(find.byKey(const ValueKey('mo-op-header')), findsNothing);
      expect(find.byKey(const ValueKey('mo-op-outlet-pick')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-op-card-p-mojito')), findsOneWidget);
      expect(_price(tester, 'p-mojito-o-main'), 'Base ₹350');
      expect(find.byKey(const ValueKey('mo-op-price-p-mojito-o-roof')), findsNothing);

      await moPick<String>(tester, 'mo-op-outlet-pick', 'Rooftop bar');
      expect(_price(tester, 'p-mojito-o-roof'), 'Base ₹350');
      await _edit(tester, 'p-mojito-o-roof', '385');
      expect(find.text('1 pending change'), findsOneWidget);
    });
  });
}
