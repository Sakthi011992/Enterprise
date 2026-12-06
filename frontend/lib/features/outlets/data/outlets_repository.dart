import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../pos/data/pos_models.dart';
import 'mock_outlets_repository.dart';
import 'outlets_models.dart';

export 'outlets_models.dart';

/// `--dart-define=MO_MOCK=true` runs Phase 9 M-E screens (outlets, outlet
/// prices, head office) on in-memory data.
const moMockEnabled = bool.fromEnvironment('MO_MOCK');

/// Outlets admin (PLAN 2.4). Dio errors come out as [ApiError] with the
/// server `code` (for example `INVOICE_PREFIX_TAKEN`).
abstract interface class OutletsRepository {
  /// GET /outlets: `outlets.manage` or `admin.settings` sees every outlet; others see their own.
  Future<List<Outlet>> list();

  /// POST /outlets
  Future<CreateOutletResult> create(OutletInput input, {CloneRequest? cloneFrom});

  /// PATCH /outlets/:id
  Future<Outlet> update(String id, OutletInput input);

  /// PUT /outlets/:id/franchise
  Future<FranchiseAgreement> saveFranchise(String outletId, FranchiseAgreement agreement);
}

final outletsRepositoryProvider = Provider<OutletsRepository>((ref) {
  if (moMockEnabled) return MockOutletsRepository();
  return HttpOutletsRepository(ref.watch(dioProvider));
});

class HttpOutletsRepository implements OutletsRepository {
  HttpOutletsRepository(this._dio);
  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<List<Outlet>> list() => _guard(() async {
        final res = await _dio.get<dynamic>('/outlets');
        final body = res.data;
        return [for (final j in asMaps(body is Map ? body['data'] : body)) Outlet.fromJson(j)];
      });

  @override
  Future<CreateOutletResult> create(OutletInput input, {CloneRequest? cloneFrom}) => _guard(() async {
        final res = await _dio.post<dynamic>('/outlets', data: {
          ...input.toJson(),
          if (cloneFrom != null) 'cloneFrom': cloneFrom.toJson(),
        });
        return CreateOutletResult.fromJson(asMap(res.data));
      });

  @override
  Future<Outlet> update(String id, OutletInput input) => _guard(() async {
        final res = await _dio.patch<dynamic>('/outlets/$id', data: input.toJson());
        return Outlet.fromJson(asMap(res.data));
      });

  @override
  Future<FranchiseAgreement> saveFranchise(String outletId, FranchiseAgreement agreement) => _guard(() async {
        final res = await _dio.put<dynamic>('/outlets/$outletId/franchise', data: agreement.toJson());
        return FranchiseAgreement.fromJson(asMap(res.data));
      });
}

final outletsListProvider = FutureProvider.autoDispose<List<Outlet>>(
  (ref) => ref.watch(outletsRepositoryProvider).list(),
);
