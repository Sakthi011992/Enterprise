import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/crm/data/mock_crm_repository.dart';
import 'package:pos_billing/features/crm/presentation/customers_tab.dart';

import '../guest_requests/guest_test_helpers.dart';
import 'crm_test_helpers.dart';

Future<void> pumpTab(
  WidgetTester tester,
  MockCrmRepository repo, {
  Session? session,
  Size size = const Size(1500, 1000),
  Future<String?> Function()? csv,
}) async {
  useSurface(tester, size);
  await tester.pumpWidget(crmTestApp(
    repo: repo,
    session: session,
    child: Scaffold(body: CustomersTab(csvPicker: csv)),
  ));
  await tester.pumpAndSettle();
}

/// Types in the search box and waits out the 250 ms debounce.
Future<void> search(WidgetTester tester, String text) async {
  await tester.enterText(fieldIn('crm-search'), text);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists the board customers with tier, points and last visit', (tester) async {
    await pumpTab(tester, demoCrm());
    expect(find.text('Vikram S'), findsOneWidget);
    expect(find.text('Anita P'), findsOneWidget);
    expect(find.text('Rahul S'), findsOneWidget);
    expect(find.text('Erased customer'), findsOneWidget);
    expect(find.text('Gold'), findsOneWidget);
    expect(find.text('4,820'), findsOneWidget);
    expect(find.text('₹2,14,600'), findsOneWidget);
    expect(find.text('2 Nov'), findsOneWidget);
    expect(find.text('Today'), findsWidgets);
  });

  testWidgets('the tier filter narrows the list', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    await openSelect(tester, 'crm-tier-filter');
    await tester.tap(find.text('Gold').last);
    await tester.pumpAndSettle();
    expect(repo.lastQuery?.tier, 'GOLD');
    expect(find.text('Vikram S'), findsOneWidget);
    expect(find.text('Anita P'), findsNothing);
  });

  testWidgets('Birthday this week shows Anita', (tester) async {
    // Friday 20 Nov 2026: the week is Mon 16 to Sun 22 Nov.
    final repo = demoCrm(now: DateTime(2026, 11, 20, 12));
    await pumpTab(tester, repo);
    await openSelect(tester, 'crm-segment-filter');
    await tester.tap(find.text('Birthday this week').last);
    await tester.pumpAndSettle();
    expect(repo.lastQuery?.segment, 'birthday_week');
    expect(find.text('Anita P'), findsOneWidget);
    expect(find.text('Vikram S'), findsNothing);
  });

  testWidgets('Not visited 60 days filters by the lapsed segment', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    await openSelect(tester, 'crm-segment-filter');
    await tester.tap(find.text('Not visited 60 days').last);
    await tester.pumpAndSettle();
    expect(repo.lastQuery?.segment, 'lapsed');
    expect(find.text('Vikram S'), findsNothing);
    expect(find.text('Erased customer'), findsOneWidget);
  });

  testWidgets('search sends the text to the API', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    await search(tester, 'anita');
    expect(repo.lastQuery?.q, 'anita');
    expect(find.text('Anita P'), findsOneWidget);
    expect(find.text('Rahul S'), findsNothing);
  });

  testWidgets('a search with no match shows the empty state', (tester) async {
    await pumpTab(tester, demoCrm());
    await search(tester, 'zzz');
    expect(find.byKey(const ValueKey('crm-empty')), findsOneWidget);
    expect(find.text('No customers found'), findsOneWidget);
  });

  testWidgets('Edit opens the drawer filled with the customer', (tester) async {
    await pumpTab(tester, demoCrm());
    await tester.tap(find.byKey(const ValueKey('crm-edit-c-vikram')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('crm-customer-form')), findsOneWidget);
    expect(tester.widget<TextField>(fieldIn('crm-field-name')).controller!.text, 'Vikram S');
    expect(tester.widget<TextField>(fieldIn('crm-field-birthday')).controller!.text, '14-12');
    expect(tester.widget<TextField>(fieldIn('crm-field-notes')).controller!.text,
        'Single malt neat · rooftop · bottle locker');
    expect(find.byKey(const ValueKey('crm-form-points')), findsOneWidget);
    expect(tester.widget<Checkbox>(find.descendant(
      of: find.byKey(const ValueKey('crm-consent-whatsapp')),
      matching: find.byType(Checkbox),
    )).value, isTrue);
  });

  testWidgets('the form refuses an empty name and a bad mobile number', (tester) async {
    await pumpTab(tester, demoCrm());
    await tester.tap(find.byKey(const ValueKey('crm-edit-c-vikram')));
    await tester.pumpAndSettle();

    await tester.enterText(fieldIn('crm-field-name'), '');
    await tester.pump();
    expect(find.text('This field is required'), findsOneWidget);
    expect(tester.widget<AppButton>(saveButton()).onPressed, isNull);

    await tester.enterText(fieldIn('crm-field-name'), 'Vikram Singh');
    await tester.enterText(fieldIn('crm-field-phone'), '12');
    await tester.pump();
    expect(find.text('Check this value'), findsOneWidget);
    expect(tester.widget<AppButton>(saveButton()).onPressed, isNull);

    await tester.enterText(fieldIn('crm-field-phone'), '');
    await tester.pump();
    expect(tester.widget<AppButton>(saveButton()).onPressed, isNotNull);
  });

  testWidgets('saving sends only the changed fields', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    await tester.tap(find.byKey(const ValueKey('crm-edit-c-vikram')));
    await tester.pumpAndSettle();
    await tester.enterText(fieldIn('crm-field-name'), 'Vikram Singh');
    await tester.pump();
    await tapKey(tester, 'crm-save');

    expect(repo.log, contains('update:c-vikram'));
    expect(repo.lastUpdate?.name, 'Vikram Singh');
    expect(repo.lastUpdate?.phone, isNull);
    expect(repo.lastUpdate?.email, isNull);
    expect(repo.lastUpdate?.consent, isNull);
    expect(find.text('Vikram Singh'), findsWidgets);
  });

  testWidgets('New customer creates with consent and birthday', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    await tester.tap(find.byKey(const ValueKey('crm-new-customer')));
    await tester.pumpAndSettle();
    expect(tester.widget<AppButton>(saveButton()).onPressed, isNull);

    await tester.enterText(fieldIn('crm-field-name'), 'Meera K');
    await tester.enterText(fieldIn('crm-field-phone'), '98765 11122');
    await tester.enterText(fieldIn('crm-field-birthday'), '22-11');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('crm-consent-whatsapp')));
    await tester.tap(find.byKey(const ValueKey('crm-consent-whatsapp')));
    await tester.pump();
    await tapKey(tester, 'crm-save');

    expect(repo.lastCreate?.name, 'Meera K');
    expect(repo.lastCreate?.phone, '98765 11122');
    expect(repo.lastCreate?.birthday, '2000-11-22');
    expect(repo.lastCreate?.consent?.whatsapp, isTrue);
    expect(find.text('Meera K'), findsOneWidget);
  });

  testWidgets('a duplicate mobile number shows the server message', (tester) async {
    await pumpTab(tester, demoCrm());
    await tester.tap(find.byKey(const ValueKey('crm-new-customer')));
    await tester.pumpAndSettle();
    await tester.enterText(fieldIn('crm-field-name'), 'Someone');
    await tester.enterText(fieldIn('crm-field-phone'), '+91 98765 47720');
    await tester.pump();
    await tapKey(tester, 'crm-save');
    expect(find.text('A customer with this mobile number already exists.'), findsOneWidget);
  });

  testWidgets('Adjust points needs a reason and writes the new balance', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    await tester.tap(find.byKey(const ValueKey('crm-edit-c-anita')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'crm-adjust-points');

    expect(tester.widget<AppButton>(find.byKey(const ValueKey('crm-adjust-save'))).onPressed, isNull);
    await tester.enterText(fieldIn('crm-adjust-points-field'), '100');
    await tester.pump();
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('crm-adjust-save'))).onPressed, isNull);
    expect(find.text('Give a reason of at least 3 characters'), findsOneWidget);

    await tester.enterText(fieldIn('crm-adjust-reason-field'), 'Complaint goodwill');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('crm-adjust-save')));
    await tester.pumpAndSettle();

    expect(repo.lastAdjust?.points, 100);
    expect(repo.lastAdjust?.reason, 'Complaint goodwill');
    expect(tester.widget<Text>(find.byKey(const ValueKey('crm-form-points'))).data, '1,340');
  });

  testWidgets('taking away more points than the balance is refused', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    await tester.tap(find.byKey(const ValueKey('crm-edit-c-rahul')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'crm-adjust-points');
    await tester.enterText(fieldIn('crm-adjust-points-field'), '-500');
    await tester.enterText(fieldIn('crm-adjust-reason-field'), 'Correction');
    await tester.pump();
    expect(find.text('That would take the balance below zero'), findsOneWidget);
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('crm-adjust-save'))).onPressed, isNull);
    expect(repo.lastAdjust, isNull);
  });

  testWidgets('Erase stays disabled until ERASE is typed, then anonymises', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    await tester.tap(find.byKey(const ValueKey('crm-edit-c-anita')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'crm-erase');

    final confirm = find.byKey(const ValueKey('crm-erase-confirm'));
    expect(tester.widget<AppButton>(confirm).onPressed, isNull);
    await tester.enterText(fieldIn('crm-erase-field'), 'erase');
    await tester.pump();
    expect(tester.widget<AppButton>(confirm).onPressed, isNull);
    await tester.enterText(fieldIn('crm-erase-field'), 'ERASE');
    await tester.pump();
    expect(tester.widget<AppButton>(confirm).onPressed, isNotNull);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(repo.log, contains('erase:c-anita'));
    expect(find.text('Anita P'), findsNothing);
    expect(find.text('Erased'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('crm-customer-form')), findsNothing);
  });

  testWidgets('an erased customer has no Edit button', (tester) async {
    await pumpTab(tester, demoCrm());
    expect(find.byKey(const ValueKey('crm-edit-c-erased')), findsNothing);
    expect(find.byKey(const ValueKey('crm-details-c-erased')), findsOneWidget);
  });

  testWidgets('Import shows the created count and the bad row', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo, csv: () async => 'name,mobile\nAsha R,98450 11111\nBala K,98450 22222\nChitra,12\n');
    await tester.tap(find.byKey(const ValueKey('crm-import')));
    await tester.pumpAndSettle();
    expect(tester.widget<AppButton>(find.byKey(const ValueKey('crm-import-upload'))).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('crm-import-choose')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('crm-import-upload')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('crm-import-summary')), findsOneWidget);
    expect(find.text('2 created, 0 updated.'), findsOneWidget);
    expect(find.text('Row 4: Enter a valid mobile number.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('crm-import-close')));
    await tester.pumpAndSettle();
    expect(find.text('Asha R'), findsOneWidget);
  });

  testWidgets('view-only users cannot add, import or edit', (tester) async {
    final session = crmSession(permissions: {Perm.crmCustomers: grant(AccessLevel.view)});
    await pumpTab(tester, demoCrm(), session: session);
    expect(find.byKey(const ValueKey('crm-new-customer')), findsNothing);
    expect(find.byKey(const ValueKey('crm-import')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('crm-edit-c-vikram')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('crm-save')), findsNothing);
    expect(find.byKey(const ValueKey('crm-adjust-points')), findsNothing);
    expect(find.byKey(const ValueKey('crm-erase')), findsNothing);
  });

  testWidgets('a failed load shows the error with a retry', (tester) async {
    final repo = demoCrm();
    await pumpTab(tester, repo);
    repo.failNext = Exception('boom');
    await search(tester, 'zzz');
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No customers found'), findsOneWidget);
  });

  testWidgets('on a phone width Edit opens a full page', (tester) async {
    await pumpTab(tester, demoCrm(), size: const Size(430, 900));
    await tapKey(tester, 'crm-edit-c-vikram');
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byKey(const ValueKey('crm-customer-form')), findsOneWidget);
  });
}

Finder saveButton() => find.byKey(const ValueKey('crm-save'));

/// Scrolls the widget with [key] into view, taps it and lets the UI settle.
Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Opens the dropdown inside the kit select with this key.
Future<void> openSelect(WidgetTester tester, String key) async {
  await tester.tap(find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(DropdownButtonFormField<String>),
  ));
  await tester.pumpAndSettle();
}
