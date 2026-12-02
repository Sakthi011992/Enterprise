import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/features/accounting/presentation/cash_movement_dialog.dart';

import 'accounting_test_helpers.dart';

Future<void> pumpHost(WidgetTester tester, MockAccountingRepository repo, {List<bool>? results}) async {
  useSurface(tester, const Size(1000, 1400));
  await tester.pumpWidget(accountingTestApp(
    repo: repo,
    child: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async {
              final saved = await showCashMovementDialog(context);
              results?.add(saved);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('paid in with the deposit chip sends the customer-deposits counter', (tester) async {
    final repo = demoAccounting();
    final results = <bool>[];
    await pumpHost(tester, repo, results: results);
    await typeInto(tester, fieldIn('acc-cash-amount'), '2000');
    await typeInto(tester, fieldIn('acc-cash-reason'), 'Table deposit');
    await tapVisible(tester, find.byKey(const ValueKey('acc-cash-deposit')));
    await tapVisible(tester, find.byKey(const ValueKey('acc-cash-save')));

    final sent = repo.lastCashMovement!;
    expect(sent.type, CashMovementTypes.paidIn);
    expect(sent.amount, '2000.00');
    expect(sent.reason, 'Table deposit');
    expect(sent.counterKey, 'CUSTOMER_DEPOSITS');
    expect(results, [true]);
  });

  testWidgets('paid out has no deposit option and sends no counter', (tester) async {
    final repo = demoAccounting();
    await pumpHost(tester, repo);
    await tapVisible(tester, find.byKey(const ValueKey('acc-cash-out')));
    expect(find.byKey(const ValueKey('acc-cash-deposit')), findsNothing);
    await typeInto(tester, fieldIn('acc-cash-amount'), '350.50');
    await typeInto(tester, fieldIn('acc-cash-reason'), 'Gas cylinder');
    await tapVisible(tester, find.byKey(const ValueKey('acc-cash-save')));

    final sent = repo.lastCashMovement!;
    expect(sent.type, CashMovementTypes.paidOut);
    expect(sent.amount, '350.50');
    expect(sent.counterKey, isNull);
  });

  testWidgets('amount and reason are required', (tester) async {
    final repo = demoAccounting();
    await pumpHost(tester, repo);
    await tapVisible(tester, find.byKey(const ValueKey('acc-cash-save')));
    // One problem is shown at a time: the amount first, then the reason.
    expect(find.text('Enter an amount above zero.'), findsOneWidget);
    await typeInto(tester, fieldIn('acc-cash-amount'), '100');
    await tapVisible(tester, find.byKey(const ValueKey('acc-cash-save')));
    expect(find.text('Give a reason of at least 3 characters.'), findsOneWidget);
    expect(repo.lastCashMovement, isNull);
  });

  testWidgets('a locked day shows the server message and keeps the dialog open', (tester) async {
    final repo = demoAccounting();
    await lockBoardDay(repo);
    await pumpHost(tester, repo);
    await typeInto(tester, fieldIn('acc-cash-amount'), '100');
    await typeInto(tester, fieldIn('acc-cash-reason'), 'Float top up');
    await tapVisible(tester, find.byKey(const ValueKey('acc-cash-save')));
    expect(find.text('This day is locked, so it can’t be changed.'), findsOneWidget);
    expect(repo.lastCashMovement, isNull);
    expect(find.byKey(const ValueKey('acc-cash-save')), findsOneWidget);
  });
}
