import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/features/accounting/data/accounting_book.dart';
import 'package:pos_billing/features/accounting/data/ledger_repository.dart';
import 'package:pos_billing/features/accounting/presentation/book_selector.dart';

import '../supply/supply_test_helpers.dart' as sup;
import 'accounting_test_helpers.dart';

Widget _selectorApp({Session? session}) => accountingTestApp(
      repo: demoAccounting(),
      session: session,
      child: const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: BookSelector())),
    );

void main() {
  testWidgets('picking an outlet sets the book to outlet:<id>', (tester) async {
    useSurface(tester, const Size(900, 700));
    await tester.pumpWidget(_selectorApp());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(BookSelector)));
    expect(container.read(accountingBookProvider), companyBook);

    await openSelect<String>(tester, 'acc-book');
    await tester.tap(find.text('Pollachi').last);
    await tester.pumpAndSettle();
    expect(container.read(accountingBookProvider), 'outlet:o-pol');
  });

  testWidgets('the selector is hidden in a franchise session', (tester) async {
    useSurface(tester, const Size(900, 700));
    await tester.pumpWidget(_selectorApp(session: sup.polSession()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('acc-book')), findsNothing);
  });

  group('HttpLedgerRepository', () {
    test('sends book for an outlet book', () async {
      final a = sup.CaptureAdapter((o) => {'data': []});
      final repo = HttpLedgerRepository(sup.captureDio(a), book: 'outlet:o-pol');
      await repo.accounts();
      expect(a.requests.single.path, '/accounting/accounts');
      expect(a.requests.single.queryParameters['book'], 'outlet:o-pol');
    });

    test('omits book for the company book', () async {
      final a = sup.CaptureAdapter((o) => {'data': []});
      final repo = HttpLedgerRepository(sup.captureDio(a));
      await repo.accounts();
      expect(a.requests.single.queryParameters.containsKey('book'), isFalse);
    });

    test('the provider follows accountingBookProvider', () async {
      final a = sup.CaptureAdapter((o) => {'data': []});
      final container = ProviderContainer(overrides: [
        dioProvider.overrideWithValue(sup.captureDio(a)),
      ]);
      addTearDown(container.dispose);
      container.read(accountingBookProvider.notifier).state = 'outlet:o-pol';
      await container.read(ledgerRepositoryProvider).accounts();
      expect(a.requests.single.queryParameters['book'], 'outlet:o-pol');
    });
  });
}
