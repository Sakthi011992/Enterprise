import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/supply/data/mock_supply_repository.dart';
import 'package:pos_billing/features/supply/data/supply_providers.dart';
import 'package:pos_billing/features/supply/presentation/supply_screen.dart';

import 'supply_test_helpers.dart';

const _wide = Size(1200, 1600);

Future<MockSupplyRepository> _open(WidgetTester tester) async {
  final repo = MockSupplyRepository(now: supNow, currentOutletId: mockCkId);
  useSurface(tester, _wide);
  await tester.pumpWidget(supTestApp(
    supply: repo,
    session: ckSession(),
    child: const SupplyScreen(initialTab: SupplyTab.production),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  group('production', () {
    testWidgets('recipes list what they make and what goes in', (tester) async {
      await _open(tester);
      expect(find.byKey(const ValueKey('sup-prod-recipe-rec-gravy')), findsOneWidget);
      expect(find.text('Makes 10 kg from 3 inputs'), findsOneWidget);
      expect(find.text('Makes 40 pc from 3 inputs'), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-prod-batches-empty')), findsOneWidget);
    });

    testWidgets('record batch previews the cost from the inputs, then records it', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'sup-prod-make-rec-gravy');

      // One batch: 5 kg onion at 100, 4 kg tomato at 150, 1 kg masala at 700 = INR 1,800 for 10 kg.
      expect(textOf(tester, 'sup-batch-output'), '10 kg');
      expect(textOf(tester, 'sup-batch-cost-total'), '₹1,800');
      expect(textOf(tester, 'sup-batch-cost-unit'), '₹180 / kg');

      // Two batches double the inputs and the cost; the unit cost is unchanged.
      await typeInto(tester, 'sup-batch-multiplier', '2');
      expect(fieldText(tester, 'sup-batch-input-$mockOnionId'), '10000');
      expect(textOf(tester, 'sup-batch-output'), '20 kg');
      expect(textOf(tester, 'sup-batch-cost-total'), '₹3,600');
      expect(textOf(tester, 'sup-batch-cost-unit'), '₹180 / kg');

      await tapKey(tester, 'sup-batch-confirm');
      expect(find.text('PB-0001 recorded: 20 kg made for ₹3,600'), findsOneWidget);
      expect(find.byKey(const ValueKey('sup-prod-batch-pb-1')), findsOneWidget);

      // Stock rises by the output and falls by the inputs.
      expect(repo.onHandAt(mockCkStoreId, mockGravyId), 24000);
      expect(repo.onHandAt(mockCkStoreId, mockOnionId), 40000);
      expect(repo.allBatches.single.totalCost, '3600.00');
    });

    testWidgets('actual inputs change the cost, and are sent', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'sup-prod-make-rec-gravy');
      // Only 4 kg of onion went in instead of 5 kg: 400 + 600 + 700.
      await typeInto(tester, 'sup-batch-input-$mockOnionId', '4000');
      expect(textOf(tester, 'sup-batch-cost-total'), '₹1,700');
      expect(textOf(tester, 'sup-batch-cost-unit'), '₹170 / kg');
      // A changed input keeps its value when the multiplier changes.
      await typeInto(tester, 'sup-batch-multiplier', '1');
      expect(fieldText(tester, 'sup-batch-input-$mockOnionId'), '4000');
      await tapKey(tester, 'sup-batch-confirm');
      final batch = repo.allBatches.single;
      expect(batch.totalCost, '1700.00');
      expect(batch.inputs.firstWhere((i) => i.stockItemId == mockOnionId).qty, '4000.000');
    });

    testWidgets('not enough stock shows the server’s refusal', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'sup-prod-make-rec-gravy');
      await typeInto(tester, 'sup-batch-multiplier', '20');
      await tapKey(tester, 'sup-batch-confirm');
      expect(find.text('There isn’t enough stock for this.'), findsOneWidget);
      expect(repo.allBatches, isEmpty);
    });

    testWidgets('a new recipe', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'sup-prod-new-recipe');
      await pickOption<String>(tester, 'sup-rec-output', 'Bread crumbs');
      await typeInto(tester, 'sup-rec-output-qty', '2000');
      await pickOption<String>(tester, 'sup-rec-line-item-0', 'Onion');
      await typeInto(tester, 'sup-rec-line-qty-0', '500');
      await tapKey(tester, 'sup-rec-save');
      expect(find.text('Recipe saved'), findsOneWidget);
      final recipes = await repo.recipes();
      expect(recipes.length, 3);
      expect(recipes.last.outputName, 'Bread crumbs');
      expect(recipes.last.lines.single.qty, '500.000');
    });

    testWidgets('a recipe needs an output and an input', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'sup-prod-new-recipe');
      await tapKey(tester, 'sup-rec-save');
      expect(find.text('Pick the item this recipe makes.'), findsOneWidget);
      expect((await repo.recipes()).length, 2);
    });
  });
}
