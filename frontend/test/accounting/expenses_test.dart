import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/files/pick_file.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/data/mock_accounting_repository.dart';
import 'package:pos_billing/features/accounting/presentation/expense_dialog.dart';
import 'package:pos_billing/features/accounting/presentation/expenses_tab.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'accounting_test_helpers.dart';

Future<void> pumpTab(
  WidgetTester tester,
  MockAccountingRepository repo, {
  Session? session,
  Size size = const Size(1500, 1200),
}) async {
  useSurface(tester, size);
  await tester.pumpWidget(accountingTestApp(
    repo: repo,
    session: session,
    child: const Scaffold(body: ExpensesTab()),
  ));
  await tester.pumpAndSettle();
}

/// A page with one button that opens the Record expense dialog.
Future<void> pumpDialogHost(
  WidgetTester tester,
  MockAccountingRepository repo, {
  Session? session,
  AccExpense? existing,
  Future<PickedFileData?> Function()? picker,
  List<bool>? results,
}) async {
  useSurface(tester, const Size(1200, 1600));
  await tester.pumpWidget(accountingTestApp(
    repo: repo,
    session: session,
    child: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async {
              final saved = await showExpenseDialog(context, existing: existing, receiptPicker: picker);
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

Future<void> pickCategory(WidgetTester tester, String name) async {
  await openSelect<String>(tester, 'acc-exp-category');
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

Finder dialogButton(String label) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(AppButton, label),
    );

String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data ?? '';

void main() {
  group('Expenses tab', () {
    testWidgets('lists the board expenses with receipt status', (tester) async {
      await pumpTab(tester, demoAccounting());
      expect(find.text('Expenses'), findsWidgets);
      expect(find.text('Ice supplier'), findsOneWidget);
      expect(find.text('Beer line cleaning'), findsOneWidget);
      expect(find.text('Electricity board'), findsOneWidget);
      expect(find.text('₹1,800'), findsOneWidget);
      expect(find.text('₹4,500'), findsOneWidget);
      expect(find.text('₹62,400'), findsOneWidget);
      expect(find.text('Cash drawer'), findsOneWidget);
      expect(find.text('Bank'), findsNWidgets(2));
      expect(find.descendant(of: find.byKey(const ValueKey('acc-exp-receipt-e-1')), matching: find.text('Attached')),
          findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('acc-exp-receipt-e-2')), matching: find.text('Attached')),
          findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('acc-exp-receipt-e-3')), matching: find.text('Missing')),
          findsOneWidget);
      expect(textOf(tester, 'acc-exp-total'), 'Total ₹68,700');
    });

    testWidgets('category chips narrow the list and send the filter', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tester.tap(find.byKey(const ValueKey('acc-exp-cat-utilities')));
      await tester.pumpAndSettle();
      expect(repo.lastExpenseQuery?.category, 'utilities');
      expect(find.text('Electricity board'), findsOneWidget);
      expect(find.text('Ice supplier'), findsNothing);
      expect(textOf(tester, 'acc-exp-total'), 'Total ₹62,400');
      // Tapping the chip again clears it; so does All categories.
      await tester.tap(find.byKey(const ValueKey('acc-exp-cat-all')));
      await tester.pumpAndSettle();
      expect(repo.lastExpenseQuery?.category, '');
      expect(find.text('Ice supplier'), findsOneWidget);
    });

    testWidgets('search narrows by who was paid', (tester) async {
      await pumpTab(tester, demoAccounting());
      await typeInto(tester, fieldIn('acc-exp-search'), 'beer');
      expect(find.text('Beer line cleaning'), findsOneWidget);
      expect(find.text('Ice supplier'), findsNothing);
      await typeInto(tester, fieldIn('acc-exp-search'), 'zzz');
      expect(find.byKey(const ValueKey('acc-exp-empty')), findsOneWidget);
    });

    testWidgets('the week filter moves to last week and the month', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      expect(repo.lastExpenseQuery?.from, '2026-11-16');
      expect(repo.lastExpenseQuery?.to, '2026-11-22');
      await openSelect<ExpenseRange>(tester, 'acc-exp-range');
      await tester.tap(find.text('Last week').last);
      await tester.pumpAndSettle();
      expect(repo.lastExpenseQuery?.from, '2026-11-09');
      expect(find.byKey(const ValueKey('acc-exp-empty')), findsOneWidget);
      await openSelect<ExpenseRange>(tester, 'acc-exp-range');
      await tester.tap(find.text('This month').last);
      await tester.pumpAndSettle();
      expect(repo.lastExpenseQuery?.from, '2026-11-01');
      expect(repo.lastExpenseQuery?.to, '2026-11-30');
      expect(find.text('Ice supplier'), findsOneWidget);
    });

    testWidgets('phones get cards instead of the wide table', (tester) async {
      await pumpTab(tester, demoAccounting(), size: const Size(430, 1200));
      expect(find.byKey(const ValueKey('acc-exp-table')), findsNothing);
      expect(find.byKey(const ValueKey('acc-exp-card-e-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-exp-card-e-3')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-exp-edit-e-3')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('delete asks first, then removes the expense', (tester) async {
      final repo = demoAccounting();
      await pumpTab(tester, repo);
      await tester.tap(find.byKey(const ValueKey('acc-exp-delete-e-1')));
      await tester.pumpAndSettle();
      expect(find.text('Delete this expense?'), findsOneWidget);
      await tester.tap(dialogButton('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.lastDeletedExpense, isNull);

      await tester.tap(find.byKey(const ValueKey('acc-exp-delete-e-1')));
      await tester.pumpAndSettle();
      await tester.tap(dialogButton('Delete'));
      await tester.pumpAndSettle();
      expect(repo.lastDeletedExpense, 'e-1');
      expect(find.text('Ice supplier'), findsNothing);
      expect(find.text('Expense deleted.'), findsOneWidget);
    });

    testWidgets('a locked day refuses the delete and says why', (tester) async {
      final repo = demoAccounting();
      await lockBoardDay(repo);
      await pumpTab(tester, repo);
      await tester.tap(find.byKey(const ValueKey('acc-exp-delete-e-1')));
      await tester.pumpAndSettle();
      await tester.tap(dialogButton('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('This day is locked, so it can’t be changed.'), findsOneWidget);
      expect(find.text('Ice supplier'), findsOneWidget);
    });

    testWidgets('a cashier can only change a drawer expense from today', (tester) async {
      await pumpTab(
        tester,
        demoAccounting(),
        session: accountingSession(permissions: cashierPermissions(), persona: 'cashier'),
      );
      // e-1 is the 20 Nov cash drawer expense; the other two are not today or not the drawer.
      expect(find.byKey(const ValueKey('acc-exp-edit-e-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-exp-edit-e-2')), findsNothing);
      expect(find.byKey(const ValueKey('acc-exp-edit-e-3')), findsNothing);
    });

    testWidgets('a viewer sees the list without edit or delete', (tester) async {
      await pumpTab(
        tester,
        demoAccounting(),
        session: accountingSession(permissions: {Perm.accountingExpenses: grant(AccessLevel.view)}),
      );
      expect(find.text('Ice supplier'), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-exp-edit-e-1')), findsNothing);
      expect(find.byKey(const ValueKey('acc-exp-delete-e-1')), findsNothing);
    });

    testWidgets('a failed load shows the error with a retry', (tester) async {
      final repo = demoAccounting();
      useSurface(tester, const Size(1500, 1200));
      repo.failNext = const ApiError(status: 500, message: 'Boom');
      await tester.pumpWidget(accountingTestApp(repo: repo, child: const Scaffold(body: ExpensesTab())));
      await tester.pumpAndSettle();
      expect(find.text('Boom'), findsOneWidget);
    });
  });

  group('Record expense dialog', () {
    testWidgets('empty form shows what is missing and sends nothing', (tester) async {
      final repo = demoAccounting();
      await pumpDialogHost(tester, repo);
      expect(find.text('Record expense'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('acc-exp-save')));
      await tester.pumpAndSettle();
      expect(find.text('This is required.'), findsNWidgets(2));
      expect(find.text('Enter an amount above zero, such as 1800.'), findsOneWidget);
      expect(repo.lastExpenseInput, isNull);
    });

    testWidgets('records the Electricity expense from the bank with a receipt', (tester) async {
      final repo = demoAccounting();
      final results = <bool>[];
      await pumpDialogHost(
        tester,
        repo,
        results: results,
        picker: () async => PickedFileData(
          bytes: Uint8List.fromList([1, 2, 3]),
          name: 'bill.jpg',
          mimeType: 'image/jpeg',
        ),
      );
      expect(find.text('No receipt yet. The expense shows as Missing in the list.'), findsOneWidget);
      await pickCategory(tester, 'Utilities');
      await typeInto(tester, fieldIn('acc-exp-paid-to'), 'Electricity board');
      await typeInto(tester, fieldIn('acc-exp-amount'), '62400');
      await typeInto(tester, fieldIn('acc-exp-gst'), '9518.64');
      expect(textOf(tester, 'acc-exp-net'), 'Net of GST ₹52,881.36');

      await openSelect<String>(tester, 'acc-exp-paid-from');
      await tester.tap(find.text('Bank').last);
      await tester.pumpAndSettle();

      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-attach')));
      expect(repo.lastUploadName, 'bill.jpg');
      expect(find.text('Attached: bill.jpg'), findsOneWidget);

      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-save')));
      expect(repo.lastExpenseInput!.toJson(), {
        'date': '2026-11-20',
        'category': 'utilities',
        'paidTo': 'Electricity board',
        'amount': '62400.00',
        'gstAmount': '9518.64',
        'paidFrom': 'BANK',
        'receiptUrl': '/uploads/receipts/bill.jpg',
      });
      expect(results, [true]);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('without a receipt the expense is sent without a URL', (tester) async {
      final repo = demoAccounting();
      await pumpDialogHost(tester, repo);
      await pickCategory(tester, 'Petty cash');
      await typeInto(tester, fieldIn('acc-exp-paid-to'), 'Ice supplier');
      await typeInto(tester, fieldIn('acc-exp-amount'), '1800');
      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-save')));
      final sent = repo.lastExpenseInput!.toJson();
      expect(sent['paidFrom'], 'CASH_DRAWER');
      expect(sent.containsKey('receiptUrl'), isFalse);
      expect(sent['gstAmount'], '0.00');
    });

    testWidgets('GST above the amount is refused', (tester) async {
      final repo = demoAccounting();
      await pumpDialogHost(tester, repo);
      await pickCategory(tester, 'Rent');
      await typeInto(tester, fieldIn('acc-exp-paid-to'), 'Landlord');
      await typeInto(tester, fieldIn('acc-exp-amount'), '1000');
      await typeInto(tester, fieldIn('acc-exp-gst'), '1200');
      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-save')));
      expect(find.text('GST can’t be more than the amount.'), findsOneWidget);
      expect(repo.lastExpenseInput, isNull);
    });

    testWidgets('a receipt can be removed again', (tester) async {
      final repo = demoAccounting();
      await pumpDialogHost(
        tester,
        repo,
        picker: () async => PickedFileData(bytes: Uint8List(1), name: 'a.png', mimeType: 'image/png'),
      );
      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-attach')));
      expect(find.byKey(const ValueKey('acc-exp-remove-receipt')), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-remove-receipt')));
      expect(find.text('No receipt yet. The expense shows as Missing in the list.'), findsOneWidget);
    });

    testWidgets('a cancelled picker changes nothing', (tester) async {
      final repo = demoAccounting();
      await pumpDialogHost(tester, repo, picker: () async => null);
      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-attach')));
      expect(repo.lastUploadName, isNull);
      expect(find.byKey(const ValueKey('acc-exp-remove-receipt')), findsNothing);
    });

    testWidgets('a failed upload shows the error and keeps the form', (tester) async {
      final repo = demoAccounting();
      await pumpDialogHost(
        tester,
        repo,
        picker: () async => PickedFileData(bytes: Uint8List(1), name: 'a.png', mimeType: 'image/png'),
      );
      repo.failNext = const ApiError(status: 0, message: 'offline');
      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-attach')));
      expect(find.text('Can’t reach the server. Check the connection and try again.'), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-exp-remove-receipt')), findsNothing);
    });

    testWidgets('a cashier can only pick the cash drawer', (tester) async {
      await pumpDialogHost(
        tester,
        demoAccounting(),
        session: accountingSession(permissions: cashierPermissions(), persona: 'cashier'),
      );
      expect(find.byKey(const ValueKey('acc-exp-paid-from')), findsNothing);
      expect(find.text('Cash drawer'), findsOneWidget);
      // And the date is today, not a picker.
      expect(find.byType(AppButton).evaluate().where((e) => (e.widget as AppButton).key == const ValueKey('acc-exp-date')), isEmpty);
    });

    testWidgets('editing starts from the saved values and sends an update', (tester) async {
      final repo = demoAccounting();
      final results = <bool>[];
      final electricity = MockAccountingRepository.demoExpenses().last;
      await pumpDialogHost(tester, repo, existing: electricity, results: results);
      expect(find.text('Edit expense'), findsOneWidget);
      expect(tester.widget<TextField>(fieldIn('acc-exp-paid-to')).controller!.text, 'Electricity board');
      expect(tester.widget<TextField>(fieldIn('acc-exp-amount')).controller!.text, '62400');
      await typeInto(tester, fieldIn('acc-exp-amount'), '63000');
      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-save')));
      expect(repo.lastExpenseId, 'e-3');
      expect(repo.lastExpenseInput!.amount, '63000.00');
      expect(repo.lastExpenseInput!.category, 'utilities');
      expect(repo.lastExpenseInput!.paidFrom, 'BANK');
      expect(results, [true]);
    });

    testWidgets('a locked day refuses the save and the dialog stays open', (tester) async {
      final repo = demoAccounting();
      await lockBoardDay(repo);
      await pumpDialogHost(tester, repo);
      await pickCategory(tester, 'Petty cash');
      await typeInto(tester, fieldIn('acc-exp-paid-to'), 'Ice supplier');
      await typeInto(tester, fieldIn('acc-exp-amount'), '1800');
      await tapVisible(tester, find.byKey(const ValueKey('acc-exp-save')));
      expect(find.text('This day is locked, so it can’t be changed.'), findsOneWidget);
      expect(find.byKey(const ValueKey('acc-exp-save')), findsOneWidget);
    });

    testWidgets('Cancel closes without saving', (tester) async {
      final repo = demoAccounting();
      final results = <bool>[];
      await pumpDialogHost(tester, repo, results: results);
      await tester.tap(find.widgetWithText(AppButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(results, [false]);
      expect(repo.lastExpenseInput, isNull);
    });
  });
}
