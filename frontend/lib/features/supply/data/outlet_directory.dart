import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/providers.dart';
import '../../inventory/data/json_read.dart';
import 'mock_supply_repository.dart';
import 'supply_models.dart';

/// `--dart-define=SUPPLY_MOCK=true` runs the Supply, Franchise and Book
/// screens on in-memory data (the exit-test outlets and figures).
const supplyMockEnabled = bool.fromEnvironment('SUPPLY_MOCK');

/// Which outlets the supply, franchise and book screens can pick (PLAN 2.4).
abstract interface class OutletDirectory {
  /// GET /outlets: every outlet the caller can see, with kind and ownership.
  Future<List<SupOutlet>> outlets();

  /// GET /supply/suppliers: active, non-franchise outlets other than the
  /// current one (central kitchens first). Falls back to [outlets] when the
  /// endpoint is absent.
  Future<List<SupOutlet>> suppliers();

  /// GET /franchise/outlets: franchise outlets the caller may bill. Falls
  /// back to [outlets] filtered by ownership.
  Future<List<SupOutlet>> franchiseOutlets();
}

final outletDirectoryProvider = Provider<OutletDirectory>((ref) {
  if (supplyMockEnabled) return MockOutletDirectory();
  return HttpOutletDirectory(ref.watch(dioProvider));
});

class HttpOutletDirectory implements OutletDirectory {
  HttpOutletDirectory(this._dio);

  final Dio _dio;

  static List<SupOutlet> _parse(Object? body) {
    final list = body is Map ? (body['data'] ?? body['items']) : body;
    return [for (final j in jsonMaps(list)) SupOutlet.fromJson(j)];
  }

  Future<List<SupOutlet>> _get(String path) async {
    try {
      final r = await _dio.get<dynamic>(path);
      return _parse(r.data);
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<List<SupOutlet>> outlets() => _get('/outlets');

  @override
  Future<List<SupOutlet>> suppliers() async {
    try {
      return await _get('/supply/suppliers');
    } on ApiError catch (e) {
      if (e.status != 404) rethrow;
      final all = await _get('/outlets');
      return [for (final o in all) if (o.isActive && !o.isFranchise) o];
    }
  }

  @override
  Future<List<SupOutlet>> franchiseOutlets() async {
    try {
      return await _get('/franchise/outlets');
    } on ApiError catch (e) {
      if (e.status != 404) rethrow;
      final all = await _get('/outlets');
      return [for (final o in all) if (o.isFranchise) o];
    }
  }
}

/// All outlets the caller can see (the Book selector's options).
final supOutletsProvider = FutureProvider.autoDispose<List<SupOutlet>>(
  (ref) => ref.watch(outletDirectoryProvider).outlets(),
);

/// Active outlets that can supply the current one.
final supSuppliersProvider = FutureProvider.autoDispose<List<SupOutlet>>(
  (ref) => ref.watch(outletDirectoryProvider).suppliers(),
);

/// Franchise outlets for statements and the statement of account.
final franchiseOutletsProvider = FutureProvider.autoDispose<List<SupOutlet>>(
  (ref) => ref.watch(outletDirectoryProvider).franchiseOutlets(),
);

/// The signed-in outlet with its kind and ownership. The session model does
/// not carry them, so they come from `GET /outlets`. Null while loading or
/// when the outlet is not in the list.
final currentSupOutletProvider = FutureProvider<SupOutlet?>((ref) async {
  final id = ref.watch(sessionProvider.select((s) => s.session?.outlet.id));
  if (id == null) return null;
  final all = await ref.watch(outletDirectoryProvider).outlets();
  for (final o in all) {
    if (o.id == id) return o;
  }
  return null;
});

/// True in a franchise session. Defaults to false until the outlet is known.
bool isFranchiseSession(WidgetRef ref) =>
    ref.watch(currentSupOutletProvider).valueOrNull?.isFranchise ?? false;
