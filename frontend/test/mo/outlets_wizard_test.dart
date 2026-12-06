import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/outlets/data/mock_outlets_repository.dart';
import 'package:pos_billing/features/outlets/data/outlets_models.dart';
import 'package:pos_billing/features/outlets/presentation/outlets_screen.dart';

import '../ui/test_harness.dart';
import 'mo_test_helpers.dart';

const _tall = Size(1400, 1300);

Future<void> _open(WidgetTester tester, MockOutletsRepository repo) async {
  moSurface(tester, _tall);
  await tester.pumpWidget(moTestApp(child: const OutletsScreen(), outlets: repo));
  await tester.pumpAndSettle();
}

Future<void> _fillDetails(WidgetTester tester, {String name = 'Lounge', String code = 'LNG', String prefix = 'LNG'}) async {
  await moType(tester, 'mo-wiz-name', name);
  await moType(tester, 'mo-wiz-code', code);
  await moType(tester, 'mo-wiz-prefix', prefix);
}

/// The label of the StatusBadge with this key.
Finder _badge(String key, String label) =>
    find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(label));

void main() {
  testWidgets('cards show kind, ownership, GSTIN, counts and the franchise terms', (tester) async {
    await _open(tester, MockOutletsRepository());
    expect(find.byKey(const ValueKey('mo-outlet-o-main')), findsOneWidget);
    expect(find.byKey(const ValueKey('mo-outlet-o-roof')), findsOneWidget);
    expect(_badge('mo-outlet-kind-o-ck', 'Central kitchen'), findsOneWidget);
    expect(_badge('mo-outlet-own-o-pol', 'Franchise'), findsOneWidget);
    expect(_badge('mo-outlet-own-o-main', 'Company-owned'), findsOneWidget);
    expect(moText(tester, 'mo-outlet-gstin-o-pol'), 'GSTIN 33AAAAA0000A1Z5 · state 33');
    expect(moText(tester, 'mo-outlet-gstin-o-main'), 'No GSTIN');
    expect(moText(tester, 'mo-outlet-counts-o-main'), '14 users · 22 tables · 5 devices');
    expect(find.byKey(const ValueKey('mo-outlet-franchise-o-pol')), findsOneWidget);
    expect(find.byKey(const ValueKey('mo-outlet-franchise-o-main')), findsNothing);
    expect(find.text('Royalty 6.00% · marketing 2.00% · supply markup 10.00%'), findsOneWidget);
  });

  testWidgets('a person without outlets.manage sees the cards but no New outlet or Edit', (tester) async {
    moSurface(tester, _tall);
    await tester.pumpWidget(moTestApp(
      child: const OutletsScreen(),
      session: moSession(permissions: {}),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mo-outlet-o-main')), findsOneWidget);
    expect(find.byKey(const ValueKey('mo-outlet-new')), findsNothing);
    expect(find.byKey(const ValueKey('mo-outlet-edit-o-main')), findsNothing);
  });

  group('new outlet wizard', () {
    testWidgets('the franchise step appears only for a franchise', (tester) async {
      await _open(tester, MockOutletsRepository());
      await tapKey(tester, 'mo-outlet-new');
      await tester.pumpAndSettle();

      // Company-owned by default: details, type, copy, review.
      expect(find.byKey(const ValueKey('mo-wiz-step-details')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-wiz-step-franchise')), findsNothing);

      await _fillDetails(tester);
      await tapKey(tester, 'mo-wiz-next');
      expect(find.byKey(const ValueKey('mo-wiz-own-franchise')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-wiz-step-franchise')), findsNothing);

      await tapKey(tester, 'mo-wiz-own-franchise');
      expect(find.byKey(const ValueKey('mo-wiz-step-franchise')), findsOneWidget);
      await tapKey(tester, 'mo-wiz-next');
      expect(find.byKey(const ValueKey('mo-wiz-fr-name')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-wiz-fr-royalty')), findsOneWidget);

      // Back to the type step and to company-owned: the step is gone again.
      await tapKey(tester, 'mo-wiz-back');
      await tapKey(tester, 'mo-wiz-own-companyOwned');
      expect(find.byKey(const ValueKey('mo-wiz-step-franchise')), findsNothing);
      await tapKey(tester, 'mo-wiz-next');
      expect(find.byKey(const ValueKey('mo-wiz-copy-source')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-wiz-fr-name')), findsNothing);
    });

    testWidgets('the details step refuses an empty name and a bad prefix', (tester) async {
      await _open(tester, MockOutletsRepository());
      await tapKey(tester, 'mo-outlet-new');
      await tester.pumpAndSettle();
      await tapKey(tester, 'mo-wiz-next');
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.text('2 to 10 letters, digits or dashes'), findsOneWidget);
      expect(find.text('1 to 8 capital letters or digits'), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-wiz-own-franchise')), findsNothing);

      await _fillDetails(tester, prefix: 'TOO-LONG-PREFIX');
      await tapKey(tester, 'mo-wiz-next');
      expect(find.text('1 to 8 capital letters or digits'), findsOneWidget);
    });

    testWidgets('copies the chosen setup parts and reports what was copied', (tester) async {
      final repo = MockOutletsRepository();
      await _open(tester, repo);
      await tapKey(tester, 'mo-outlet-new');
      await tester.pumpAndSettle();
      await _fillDetails(tester);
      await tapKey(tester, 'mo-wiz-next'); // type
      await tapKey(tester, 'mo-wiz-next'); // copy

      // Every part is ticked; the current outlet is the default source.
      for (final p in cloneSetupParts) {
        expect(tester.widget<Checkbox>(find.byKey(ValueKey('mo-wiz-part-$p'))).value, isTrue, reason: p);
      }
      await tapKey(tester, 'mo-wiz-part-menu');
      await tapKey(tester, 'mo-wiz-part-hrConfig');
      await tapKey(tester, 'mo-wiz-next'); // review
      expect(find.byKey(const ValueKey('mo-wiz-review')), findsOneWidget);
      expect(find.text('From Main outlet: 8 parts'), findsOneWidget);

      await tapKey(tester, 'mo-wiz-create');
      await tester.pumpAndSettle();

      final input = repo.lastCreateInput!;
      expect(input.name, 'Lounge');
      expect(input.code, 'LNG');
      expect(input.invoicePrefix, 'LNG');
      expect(input.ownership, OutletOwnership.companyOwned);
      expect(input.kind, OutletKind.outlet);
      expect(input.franchise, isNull);
      final clone = repo.lastCloneFrom!;
      expect(clone.outletId, 'o-main');
      expect(clone.parts, contains('floor'));
      expect(clone.parts, contains('printers'));
      expect(clone.parts, isNot(contains('menu')));
      expect(clone.parts, isNot(contains('hrConfig')));
      expect(clone.parts.length, 8);

      // The toast names what was copied, and the new outlet is listed.
      expect(find.textContaining('Copied:'), findsOneWidget);
      expect(find.textContaining('Floor (areas and tables): 3 areas, 27 tables'), findsOneWidget);
      expect(find.textContaining('Menu prices and availability'), findsNothing);
      expect(find.byKey(const ValueKey('mo-outlet-o-100')), findsOneWidget);
    });

    testWidgets('"Don\'t copy anything" sends no cloneFrom', (tester) async {
      final repo = MockOutletsRepository();
      await _open(tester, repo);
      await tapKey(tester, 'mo-outlet-new');
      await tester.pumpAndSettle();
      await _fillDetails(tester);
      await tapKey(tester, 'mo-wiz-next');
      await tapKey(tester, 'mo-wiz-next');
      await moPick<String>(tester, 'mo-wiz-copy-source', "Don't copy anything");
      expect(find.byKey(const ValueKey('mo-wiz-part-floor')), findsNothing);
      await tapKey(tester, 'mo-wiz-next');
      await tapKey(tester, 'mo-wiz-create');
      await tester.pumpAndSettle();
      expect(repo.lastCreateInput, isNotNull);
      expect(repo.lastCloneFrom, isNull);
      expect(find.textContaining('Copied:'), findsNothing);
    });

    testWidgets('a franchise needs its terms, and sends them with the outlet', (tester) async {
      final repo = MockOutletsRepository();
      await _open(tester, repo);
      await tapKey(tester, 'mo-outlet-new');
      await tester.pumpAndSettle();
      await _fillDetails(tester, name: 'Coimbatore franchise', code: 'CBE', prefix: 'CBE');
      await moType(tester, 'mo-wiz-gstin', '33aaaaa0000a1z5');
      await tapKey(tester, 'mo-wiz-next');
      await tapKey(tester, 'mo-wiz-own-franchise');
      await tapKey(tester, 'mo-wiz-next');

      // Empty terms are refused.
      await tapKey(tester, 'mo-wiz-next');
      expect(find.text("Enter the franchisee's name"), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-wiz-copy-source')), findsNothing);

      await moType(tester, 'mo-wiz-fr-name', 'Green Valley Hospitality LLP');
      await moType(tester, 'mo-wiz-fr-start', '2026-11-01');
      await moType(tester, 'mo-wiz-fr-royalty', '6');
      await moType(tester, 'mo-wiz-fr-marketing', '2');
      await moType(tester, 'mo-wiz-fr-markup', '10');
      await tapKey(tester, 'mo-wiz-next'); // copy
      await tapKey(tester, 'mo-wiz-next'); // review
      expect(find.text('Royalty 6% · marketing 2% · supply markup 10%'), findsOneWidget);
      await tapKey(tester, 'mo-wiz-create');
      await tester.pumpAndSettle();

      final input = repo.lastCreateInput!;
      expect(input.ownership, OutletOwnership.franchise);
      expect(input.gstin, '33AAAAA0000A1Z5');
      final fr = input.franchise!;
      expect(fr.franchiseeName, 'Green Valley Hospitality LLP');
      expect(fr.royaltyPercent, '6');
      expect(fr.marketingFeePercent, '2');
      expect(fr.supplyMarkupPercent, '10');
      expect(fr.startDate, '2026-11-01');
      expect(input.toJson()['franchise'], isA<Map>());
    });

    testWidgets('a prefix another outlet uses is reported on the review step', (tester) async {
      await _open(tester, MockOutletsRepository());
      await tapKey(tester, 'mo-outlet-new');
      await tester.pumpAndSettle();
      await _fillDetails(tester, prefix: 'rtb');
      await tapKey(tester, 'mo-wiz-next');
      await tapKey(tester, 'mo-wiz-next');
      await tapKey(tester, 'mo-wiz-next');
      await tapKey(tester, 'mo-wiz-create');
      expect(find.text('Another outlet already uses this invoice prefix.'), findsOneWidget);
      // The wizard stays open so the prefix can be fixed.
      expect(find.byKey(const ValueKey('mo-wiz-create')), findsOneWidget);
    });
  });

  group('edit', () {
    testWidgets('saves the details and the franchise terms in two calls', (tester) async {
      final repo = MockOutletsRepository();
      await _open(tester, repo);
      await tapKey(tester, 'mo-outlet-edit-o-pol');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mo-edit-fr-royalty')), findsOneWidget);
      await moType(tester, 'mo-edit-fr-royalty', '7.5');
      await tapKey(tester, 'mo-edit-save');
      await tester.pumpAndSettle();
      expect(repo.lastFranchise!.royaltyPercent, '7.5');
      expect(find.text('Outlet saved.'), findsOneWidget);
    });

    testWidgets('a company outlet has no franchise panel', (tester) async {
      await _open(tester, MockOutletsRepository());
      await tapKey(tester, 'mo-outlet-edit-o-roof');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mo-edit-fr-royalty')), findsNothing);
      expect(find.byKey(const ValueKey('mo-edit-name')), findsOneWidget);
    });

    testWidgets('an invalid GSTIN is caught before the call', (tester) async {
      await _open(tester, MockOutletsRepository());
      await tapKey(tester, 'mo-outlet-edit-o-roof');
      await tester.pumpAndSettle();
      await moType(tester, 'mo-edit-gstin', 'NOT-A-GSTIN');
      await tapKey(tester, 'mo-edit-save');
      expect(find.text('GSTIN must be 15 characters, for example 33AAAAA0000A1Z5'), findsOneWidget);
    });
  });
}
