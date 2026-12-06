import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../outlets/data/outlets_repository.dart' show moMockEnabled;
import '../../pos/data/pos_models.dart';
import 'mock_outlet_prices_repository.dart';
import 'outlet_prices_models.dart';

/// The outlet prices matrix (PLAN 2.4). `--dart-define=MO_MOCK=true` uses the mock.
abstract interface class OutletPricesRepository {
  /// GET /menu/outlet-prices
  Future<OpMatrix> matrix({List<String> outletIds = const []});

  /// PUT /menu/outlet-prices: every pending change in one call. Resolves to `updated`.
  Future<int> save(List<OpChange> changes);

  /// POST /menu/outlet-prices/bulk: a preview when `request.dryRun`, else applies.
  Future<List<OpBulkChange>> bulk(OpBulkRequest request);
}

final outletPricesRepositoryProvider = Provider<OutletPricesRepository>((ref) {
  if (moMockEnabled) return MockOutletPricesRepository();
  return HttpOutletPricesRepository(ref.watch(dioProvider));
});

class HttpOutletPricesRepository implements OutletPricesRepository {
  HttpOutletPricesRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<OpMatrix> matrix({List<String> outletIds = const []}) => _guard(() async {
        final r = await _dio.get<dynamic>(
          '/menu/outlet-prices',
          queryParameters: {if (outletIds.isNotEmpty) 'outletIds': outletIds.join(',')},
        );
        return OpMatrix.fromJson(asMap(r.data));
      });

  @override
  Future<int> save(List<OpChange> changes) => _guard(() async {
        final r = await _dio.put<dynamic>(
          '/menu/outlet-prices',
          data: {'changes': [for (final c in changes) c.toJson()]},
        );
        return readInt(asMap(r.data), 'updated', changes.length);
      });

  @override
  Future<List<OpBulkChange>> bulk(OpBulkRequest request) => _guard(() async {
        final r = await _dio.post<dynamic>('/menu/outlet-prices/bulk', data: request.toJson());
        return [for (final c in asMaps(asMap(r.data)['changes'])) OpBulkChange.fromJson(c)];
      });
}

/// The matrix for these outlets (one sorted comma-separated string).
final outletPricesProvider = FutureProvider.autoDispose.family<OpMatrix, String>((ref, outletIds) {
  return ref.watch(outletPricesRepositoryProvider).matrix(
        outletIds: outletIds.isEmpty ? const [] : outletIds.split(','),
      );
});
