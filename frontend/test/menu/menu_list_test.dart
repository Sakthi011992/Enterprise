import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/menu/data/menu_repository.dart';
import 'package:pos_billing/features/products/presentation/menu_item_editor.dart';
import 'package:pos_billing/features/products/presentation/products_screen.dart';
import 'package:pos_billing/features/tax/data/tax_repository.dart';

import '../mo/mo_test_helpers.dart';

final _products = [
  const MenuProduct(id: 'p1', name: 'Paneer tikka', price: 280, foodType: 'VEG', categoryId: 'c1'),
  const MenuProduct(id: 'p2', name: 'Chicken wings', price: 320, foodType: 'NON_VEG', categoryId: 'c1', is86: true),
  const MenuProduct(
    id: 'p3',
    name: 'Mojito',
    price: 180,
    categoryId: 'c2',
    variants: [
      MenuVariant(id: 'v1', name: 'Small', price: 180, isDefault: true),
      MenuVariant(id: 'v2', name: 'Large', price: 260),
    ],
  ),
  const MenuProduct(id: 'p4', name: 'Old soup', price: 120, isActive: false),
];

Widget _app() => moTestApp(
      child: const ProductsScreen(),
      overrides: [
        menuProductsProvider.overrideWith((ref) async => _products),
        menuCategoriesProvider.overrideWith(
          (ref) async => const [MenuCategory(id: 'c1', name: 'Starters'), MenuCategory(id: 'c2', name: 'Drinks')],
        ),
        taxClassesProvider.overrideWith(
          (ref) async => [TaxClass.fromJson({'id': 't1', 'name': 'GST 5%', 'rate': 5})],
        ),
      ],
    );

void main() {
  test('price range text', () {
    expect(priceRangeText([180]), '₹180');
    expect(priceRangeText([260, 180]), '₹180 – ₹260');
  });

  testWidgets('filters show counts and the 86 filter keeps only 86 items', (tester) async {
    moSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('All 4'), findsOneWidget);
    expect(find.text('On sale 2'), findsOneWidget);
    expect(find.text('Off 1'), findsOneWidget);
    expect(find.text('86 1'), findsOneWidget);
    expect(find.text('₹180 – ₹260'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('menu-filter-out86')));
    await tester.pumpAndSettle();
    expect(find.text('Chicken wings'), findsOneWidget);
    expect(find.text('Paneer tikka'), findsNothing);
  });

  testWidgets('selecting rows shows the bulk bar; a row opens the side editor', (tester) async {
    moSurface(tester, const Size(1280, 900));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('menu-bulk-bar')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('menu-select-p1')));
    await tester.tap(find.byKey(const ValueKey('menu-select-p3')));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Mark 86'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('menu-row-p3')));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemEditor), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-editor-size-name-1')), findsOneWidget);
    expect(find.text('2 sizes'), findsWidgets);
  });

  testWidgets('on a phone the editor opens as a sheet', (tester) async {
    moSurface(tester, const Size(400, 860));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-row-p1')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Edit item'), findsOneWidget);
  });
}
