import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/crm/data/mock_crm_repository.dart';
import 'package:pos_billing/features/crm/presentation/pos_customer_chip.dart';
import 'package:pos_billing/features/pos/data/pos_models.dart';

import 'crm_test_helpers.dart';

/// Holds the order like the ticket panel does: the chip hands back the order
/// the server returned and the parent re-renders with its customer.
class _Host extends StatefulWidget {
  const _Host({this.canChange = true, this.canCreate = true, this.initial});

  final bool canChange;
  final bool canCreate;
  final OrderCustomerInfo? initial;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late OrderCustomerInfo? _customer = widget.initial;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: PosCustomerChip(
            orderId: 'o-1',
            customer: _customer,
            canChange: widget.canChange,
            canCreate: widget.canCreate,
            onOrder: (o) => setState(() => _customer = o.customer),
          ),
        ),
      );
}

Future<void> pumpChip(
  WidgetTester tester,
  MockCrmRepository repo, {
  bool canChange = true,
  bool canCreate = true,
  OrderCustomerInfo? initial,
}) async {
  useSurface(tester, const Size(900, 1000));
  await tester.pumpWidget(crmTestApp(
    repo: repo,
    child: _Host(canChange: canChange, canCreate: canCreate, initial: initial),
  ));
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.enterText(fieldIn(key), text);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('without a customer the chip offers Customer', (tester) async {
    await pumpChip(tester, demoCrm());
    expect(find.byKey(const ValueKey('pos-customer-add')), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-customer-chip')), findsNothing);
  });

  testWidgets('search by name lists matches and attaches the one tapped', (tester) async {
    final repo = demoCrm();
    await pumpChip(tester, repo);
    await tester.tap(find.byKey(const ValueKey('pos-customer-add')));
    await tester.pumpAndSettle();

    await type(tester, 'crm-pick-search', 'anita');
    expect(find.byKey(const ValueKey('crm-pick-c-anita')), findsOneWidget);
    expect(find.byKey(const ValueKey('crm-pick-c-vikram')), findsNothing);
    expect(repo.lastQuery?.q, 'anita');

    await tester.tap(find.byKey(const ValueKey('crm-pick-c-anita')));
    await tester.pumpAndSettle();

    expect(repo.lastOrderCustomer?.orderId, 'o-1');
    expect(repo.lastOrderCustomer?.customerId, 'c-anita');
    expect(find.byKey(const ValueKey('pos-customer-chip')), findsOneWidget);
    expect(find.text('Anita P · Silver · 1,240 pts'), findsOneWidget);
  });

  testWidgets('a known mobile number is found by lookup', (tester) async {
    final repo = demoCrm();
    await pumpChip(tester, repo);
    await tester.tap(find.byKey(const ValueKey('pos-customer-add')));
    await tester.pumpAndSettle();
    await type(tester, 'crm-pick-search', '98765 47720');
    expect(repo.log, contains('lookup:98765 47720'));
    expect(find.byKey(const ValueKey('crm-pick-c-vikram')), findsOneWidget);
  });

  testWidgets('an unknown number offers quick-create and attaches the new profile', (tester) async {
    final repo = demoCrm();
    await pumpChip(tester, repo);
    await tester.tap(find.byKey(const ValueKey('pos-customer-add')));
    await tester.pumpAndSettle();

    await type(tester, 'crm-pick-search', '98000 00020');
    expect(find.byKey(const ValueKey('crm-pick-name')), findsOneWidget);
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('crm-pick-create'))).onPressed, isNull);

    await type(tester, 'crm-pick-name', 'Anita P');
    await type(tester, 'crm-pick-birthday', '22-11');
    await tester.tap(find.byKey(const ValueKey('crm-pick-whatsapp')));
    await tester.pump();
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('crm-pick-create'))).onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('crm-pick-create')));
    await tester.pumpAndSettle();

    expect(repo.lastCreate?.name, 'Anita P');
    expect(repo.lastCreate?.phone, '98000 00020');
    expect(repo.lastCreate?.birthday, '2000-11-22');
    expect(repo.lastCreate?.consent?.whatsapp, isTrue);
    expect(repo.lastOrderCustomer?.customerId, isNotNull);
    expect(find.byKey(const ValueKey('pos-customer-chip')), findsOneWidget);
    expect(find.textContaining('Anita P'), findsWidgets);
  });

  testWidgets('a bad birthday blocks the quick-create button', (tester) async {
    await pumpChip(tester, demoCrm());
    await tester.tap(find.byKey(const ValueKey('pos-customer-add')));
    await tester.pumpAndSettle();
    await type(tester, 'crm-pick-search', '98000 00020');
    await type(tester, 'crm-pick-name', 'Anita P');
    await type(tester, 'crm-pick-birthday', '99-99');
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('crm-pick-create'))).onPressed, isNull);
    expect(find.text('Check this value'), findsOneWidget);
  });

  testWidgets('without crm.customers EDIT an unknown number cannot be created', (tester) async {
    await pumpChip(tester, demoCrm(), canCreate: false);
    await tester.tap(find.byKey(const ValueKey('pos-customer-add')));
    await tester.pumpAndSettle();
    await type(tester, 'crm-pick-search', '98000 00020');
    expect(find.byKey(const ValueKey('crm-pick-create')), findsNothing);
    expect(find.byKey(const ValueKey('crm-pick-empty')), findsOneWidget);
  });

  testWidgets('a name with no match explains how to add someone', (tester) async {
    await pumpChip(tester, demoCrm());
    await tester.tap(find.byKey(const ValueKey('pos-customer-add')));
    await tester.pumpAndSettle();
    await type(tester, 'crm-pick-search', 'zzz');
    expect(find.byKey(const ValueKey('crm-pick-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('crm-pick-create')), findsNothing);
  });

  testWidgets('the remove button clears the customer with a null id', (tester) async {
    final repo = demoCrm();
    await pumpChip(
      tester,
      repo,
      initial: const OrderCustomerInfo(id: 'c-anita', name: 'Anita P', tier: 'Silver', pointsBalance: 1240),
    );
    expect(find.text('Anita P · Silver · 1,240 pts'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pos-customer-remove')));
    await tester.pumpAndSettle();
    expect(repo.lastOrderCustomer?.customerId, isNull);
    expect(repo.log, contains('order-customer:o-1:none'));
    expect(find.byKey(const ValueKey('pos-customer-chip')), findsNothing);
    expect(find.byKey(const ValueKey('pos-customer-add')), findsOneWidget);
  });

  testWidgets('a closed order shows the customer but no remove button', (tester) async {
    await pumpChip(
      tester,
      demoCrm(),
      canChange: false,
      initial: const OrderCustomerInfo(id: 'c-anita', name: 'Anita P', tier: 'Silver', pointsBalance: 1240),
    );
    expect(find.byKey(const ValueKey('pos-customer-chip')), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-customer-remove')), findsNothing);
  });

  testWidgets('a closed order with no customer shows nothing', (tester) async {
    await pumpChip(tester, demoCrm(), canChange: false);
    expect(find.byKey(const ValueKey('pos-customer-add')), findsNothing);
  });

  testWidgets('an API error on attach is toasted and the chip stays empty', (tester) async {
    final repo = demoCrm();
    await pumpChip(tester, repo);
    await tester.tap(find.byKey(const ValueKey('pos-customer-add')));
    await tester.pumpAndSettle();
    await type(tester, 'crm-pick-search', 'anita');
    repo.failNext = Exception('boom');
    await tester.tap(find.byKey(const ValueKey('crm-pick-c-anita')));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-customer-add')), findsOneWidget);
  });
}
