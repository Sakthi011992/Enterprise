import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../supply/data/outlet_directory.dart';
import '../../supply/data/supply_models.dart';
import 'franchise_models.dart';
import 'franchise_repository.dart';

/// Nav id of "Franchise" (nav_registry.dart).
const franchiseNavId = 'franchise';

/// "Today" for the month and receipt-date defaults. Tests override it.
final franchiseClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The tabs of `/franchise`.
enum FranchiseTab { statements, account }

/// `(outletId, status)`; empty strings mean all.
typedef FrStatementsQuery = (String outletId, String status);

final frStatementsProvider = FutureProvider.autoDispose.family<List<FrStatement>, FrStatementsQuery>(
  (ref, q) => ref.watch(franchiseRepositoryProvider).statements(outletId: q.$1, status: q.$2),
);

final frStatementProvider = FutureProvider.autoDispose.family<FrStatement, String>(
  (ref, id) => ref.watch(franchiseRepositoryProvider).statement(id),
);

final frAccountProvider = FutureProvider.autoDispose.family<FrAccount, String>(
  (ref, outletId) => ref.watch(franchiseRepositoryProvider).account(outletId),
);

/// The franchise outlets the screen can pick. A franchise session sees only
/// its own outlet.
final frOutletsProvider = FutureProvider.autoDispose<List<SupOutlet>>((ref) async {
  final current = await ref.watch(currentSupOutletProvider.future);
  if (current != null && current.isFranchise) return [current];
  return ref.watch(franchiseOutletsProvider.future);
});

/// Refreshes everything a statement or receipt change touches.
void refreshFranchise(WidgetRef ref) {
  ref.invalidate(frStatementsProvider);
  ref.invalidate(frStatementProvider);
  ref.invalidate(frAccountProvider);
}

/// Hands a file to the user: a browser download on the web, the system save
/// sheet on Android and iOS. Throws on failure. Tests override
/// [franchiseFileSaverProvider].
typedef FranchiseFileSaver = Future<void> Function(FrFile file);

Future<void> _saveFile(FrFile file) async {
  final dot = file.filename.lastIndexOf('.');
  final ext = dot < 0 ? 'pdf' : file.filename.substring(dot + 1);
  await FilePicker.platform.saveFile(
    dialogTitle: file.filename,
    fileName: file.filename,
    type: FileType.custom,
    allowedExtensions: [ext],
    bytes: Uint8List.fromList(file.bytes),
  );
}

final franchiseFileSaverProvider = Provider<FranchiseFileSaver>((ref) => _saveFile);
