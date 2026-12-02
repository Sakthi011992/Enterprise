import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/accounting/data/ledger_models.dart';
import 'package:pos_billing/features/accounting/data/mock_ledger_repository.dart';
import 'package:pos_billing/features/accounting/presentation/export_dialog.dart';

import 'ledger_test_utils.dart';

Future<MockLedgerRepository> _open(
  WidgetTester tester,
  List<ExportFile> saved, {
  Future<void> Function(ExportFile)? saver,
}) async {
  useLedgerSurface(tester, const Size(1000, 1200));
  final repo = demoLedger();
  await tester.pumpWidget(ledgerTestApp(
    repo: repo,
    saver: saver ?? (f) async => saved.add(f),
    child: Builder(
      builder: (context) => TextButton(
        key: const ValueKey('open-export'),
        onPressed: () => showAccountingExportDialog(context),
        child: const Text('Export to Tally / Xero'),
      ),
    ),
  ));
  await tapLedgerKey(tester, 'open-export');
  return repo;
}

void main() {
  testWidgets('defaults to this month and Tally XML, then downloads the file', (tester) async {
    final saved = <ExportFile>[];
    final repo = await _open(tester, saved);

    expect(tester.widget<TextField>(ledgerFieldIn('export-from')).controller!.text, '2026-11-01');
    expect(tester.widget<TextField>(ledgerFieldIn('export-to')).controller!.text, '2026-11-30');

    await tapLedgerKey(tester, 'export-run');

    expect(repo.lastExport!.format, ExportFormat.tally);
    expect(repo.lastExport!.from, '2026-11-01');
    expect(saved.single.filename, 'tally-2026-11-01-to-2026-11-30.xml');
    expect(find.byKey(const ValueKey('export-run')), findsNothing);
    expect(find.text('Exported tally-2026-11-01-to-2026-11-30.xml'), findsOneWidget);
  });

  testWidgets('CSV journal for a custom range', (tester) async {
    final saved = <ExportFile>[];
    final repo = await _open(tester, saved);

    await tapLedgerKey(tester, 'export-format-csv');
    expect(find.text('One row per journal line, for Xero, Zoho or a spreadsheet.'), findsOneWidget);
    await typeLedger(tester, 'export-from', '2026-10-01');
    await typeLedger(tester, 'export-to', '2026-10-31');
    await tapLedgerKey(tester, 'export-run');

    expect(repo.lastExport!.format, ExportFormat.csv);
    expect(saved.single.filename, 'journals-2026-10-01-to-2026-10-31.csv');
  });

  testWidgets('refuses a wrong range without exporting', (tester) async {
    final saved = <ExportFile>[];
    final repo = await _open(tester, saved);

    await typeLedger(tester, 'export-from', '2026-12-01');
    await tapLedgerKey(tester, 'export-run');
    expect(find.text('The start date is after the end date'), findsOneWidget);
    await typeLedger(tester, 'export-to', 'x');
    await tapLedgerKey(tester, 'export-run');
    expect(find.text('Enter a date as YYYY-MM-DD'), findsOneWidget);
    expect(repo.lastExport, isNull);
    expect(saved, isEmpty);
  });

  testWidgets('a failing save shows an error and keeps the dialog open', (tester) async {
    await _open(tester, [], saver: (_) async => throw StateError('disk'));

    await tapLedgerKey(tester, 'export-run');

    expect(find.byKey(const ValueKey('export-error')), findsOneWidget);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
  });

  testWidgets('cancel closes without exporting', (tester) async {
    final repo = await _open(tester, []);
    await tapLedgerKey(tester, 'export-cancel');
    expect(find.byKey(const ValueKey('export-run')), findsNothing);
    expect(repo.lastExport, isNull);
  });
}
