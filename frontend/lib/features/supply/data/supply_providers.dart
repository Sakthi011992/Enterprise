import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'supply_models.dart';
import 'supply_repository.dart';

/// Nav id of "Supply" (nav_registry.dart).
const supplyNavId = 'supply';

/// "Today" for the needed-by default and the board chips. Tests override it.
final supplyClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The tabs of `/supply`.
enum SupplyTab { requests, incoming, board, production }

/// Indents the current outlet asked for.
final indentsOutProvider = FutureProvider.autoDispose<List<Indent>>(
  (ref) => ref.watch(supplyRepositoryProvider).indents(direction: 'out'),
);

/// Indents other outlets asked the current outlet to supply.
final indentsInProvider = FutureProvider.autoDispose<List<Indent>>(
  (ref) => ref.watch(supplyRepositoryProvider).indents(direction: 'in'),
);

final indentDetailProvider = FutureProvider.autoDispose.family<Indent, String>(
  (ref, id) => ref.watch(supplyRepositoryProvider).indent(id),
);

/// The dispatch board for a needed-by date (null: every open indent).
final supplyBoardProvider = FutureProvider.autoDispose.family<SupplyBoard, String?>(
  (ref, date) => ref.watch(supplyRepositoryProvider).board(date: date),
);

final prodRecipesProvider = FutureProvider.autoDispose<List<ProdRecipe>>(
  (ref) => ref.watch(supplyRepositoryProvider).recipes(),
);

final prodBatchesProvider = FutureProvider.autoDispose<List<ProdBatch>>(
  (ref) => ref.watch(supplyRepositoryProvider).production(),
);

/// Stock locations of the current outlet.
final supLocationsProvider = FutureProvider.autoDispose<List<SupLocation>>(
  (ref) => ref.watch(supplyRepositoryProvider).locations(),
);

/// Stock items for a location id (null: all items, with tenant-wide cost).
final supStockItemsProvider = FutureProvider.autoDispose.family<List<SupStockItem>, String?>(
  (ref, locationId) => ref.watch(supplyRepositoryProvider).stockItems(locationId: locationId),
);

/// Refreshes everything a supply change touches.
void refreshSupply(WidgetRef ref) {
  ref.invalidate(indentsOutProvider);
  ref.invalidate(indentsInProvider);
  ref.invalidate(indentDetailProvider);
  ref.invalidate(supplyBoardProvider);
  ref.invalidate(prodBatchesProvider);
  ref.invalidate(supStockItemsProvider);
}
