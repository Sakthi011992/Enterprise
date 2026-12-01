import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ledger_models.dart';
import 'ledger_repository.dart';

/// Chart of accounts with balances as of today (flat, sorted by code).
final ledgerAccountsProvider = FutureProvider.autoDispose<List<LedgerAccount>>(
  (ref) => ref.watch(ledgerRepositoryProvider).accounts(),
);

/// One page of an account's ledger.
final ledgerPageProvider = FutureProvider.autoDispose.family<LedgerPage, LedgerQuery>(
  (ref, q) => ref.watch(ledgerRepositoryProvider).ledger(q),
);

/// Profit and loss for `(from, to)` (`YYYY-MM-DD`), with the previous period.
final ledgerPlProvider = FutureProvider.autoDispose.family<PlReport, (String, String)>(
  (ref, range) => ref.watch(ledgerRepositoryProvider).profitLoss(from: range.$1, to: range.$2),
);

/// Trial balance as of a date (`YYYY-MM-DD`).
final ledgerTrialBalanceProvider = FutureProvider.autoDispose.family<TrialBalance, String>(
  (ref, asOf) => ref.watch(ledgerRepositoryProvider).trialBalance(asOf: asOf),
);

/// Every imported bank line with its suggestions.
final ledgerBankLinesProvider = FutureProvider.autoDispose<List<BankLine>>(
  (ref) => ref.watch(ledgerRepositoryProvider).bankLines(),
);

/// The accounting config (also read by the expense category picker).
final ledgerConfigProvider = FutureProvider.autoDispose<LedgerConfig>(
  (ref) => ref.watch(ledgerRepositoryProvider).config(),
);

/// "Today" for the period presets and default dates. Tests override it.
final ledgerClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// A CSV file the user picked.
class PickedCsv {
  const PickedCsv({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

/// Opens the file picker for a bank statement; null when cancelled. Tests
/// override [ledgerCsvPickerProvider].
typedef BankCsvPicker = Future<PickedCsv?> Function();

Future<PickedCsv?> _pickBankCsv() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['csv'],
    withData: true,
  );
  final file = result?.files.single;
  final bytes = file?.bytes;
  if (file == null || bytes == null) return null;
  return PickedCsv(name: file.name, bytes: bytes);
}

final ledgerCsvPickerProvider = Provider<BankCsvPicker>((ref) => _pickBankCsv);

/// Hands an export to the user. On the web `FilePicker.saveFile` with bytes
/// triggers the browser download; on Android and iOS it opens the system save
/// sheet (the same call the QR sheet print uses). Throws on failure. Tests
/// override [ledgerExportSaverProvider].
typedef ExportSaver = Future<void> Function(ExportFile file);

Future<void> _saveExport(ExportFile file) async {
  final dot = file.filename.lastIndexOf('.');
  final ext = dot < 0 ? 'txt' : file.filename.substring(dot + 1);
  await FilePicker.platform.saveFile(
    dialogTitle: file.filename,
    fileName: file.filename,
    type: FileType.custom,
    allowedExtensions: [ext],
    bytes: Uint8List.fromList(file.bytes),
  );
}

final ledgerExportSaverProvider = Provider<ExportSaver>((ref) => _saveExport);

/// Refreshes everything the ledger screens show after a posting changed.
void refreshLedgerData(WidgetRef ref) {
  ref.invalidate(ledgerAccountsProvider);
  ref.invalidate(ledgerPageProvider);
  ref.invalidate(ledgerPlProvider);
  ref.invalidate(ledgerTrialBalanceProvider);
  ref.invalidate(ledgerBankLinesProvider);
}
