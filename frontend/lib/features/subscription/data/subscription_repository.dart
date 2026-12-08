import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/entitlements/entitlements_repository.dart' show saasMockEnabled;
import '../../../core/providers.dart';
import '../../inventory/data/json_read.dart';
import 'mock_subscription_repository.dart';
import 'subscription_models.dart';

/// Every call of Settings > Subscription & features (PLAN 2.5). Dio errors come
/// out as [ApiError] with the server `code` (for example `FEATURE_DEPENDENCY`).
abstract interface class SubscriptionRepository {
  /// GET /subscription. [outletId] picks the outlet whose toggles the table shows.
  Future<SubscriptionView> subscription({String? outletId});

  /// PUT /subscription/outlet-features
  Future<void> setOutletFeature({required String outletId, required String featureKey, required bool enabled});

  /// POST /subscription/requests
  Future<void> request(PlanRequestInput input);

  /// GET /subscription/invoices
  Future<List<SaasInvoiceRow>> invoices();

  /// GET /subscription/invoices/:id/pdf
  Future<List<int>> invoicePdf(String id);

  /// GET /subscription/export (asynchronous: the zip of CSVs is prepared on the server).
  Future<void> startExport();
}

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  if (saasMockEnabled) return MockSubscriptionRepository.shared;
  return HttpSubscriptionRepository(ref.watch(dioProvider));
});

class HttpSubscriptionRepository implements SubscriptionRepository {
  HttpSubscriptionRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<SubscriptionView> subscription({String? outletId}) => _guard(() async {
        final res = await _dio.get('/subscription', queryParameters: {if (outletId != null) 'outletId': outletId});
        return SubscriptionView.fromJson(jsonMap(res.data));
      });

  @override
  Future<void> setOutletFeature({required String outletId, required String featureKey, required bool enabled}) =>
      _guard(() async {
        await _dio.put('/subscription/outlet-features',
            data: {'outletId': outletId, 'featureKey': featureKey, 'enabled': enabled});
      });

  @override
  Future<void> request(PlanRequestInput input) => _guard(() async {
        await _dio.post('/subscription/requests', data: input.toJson());
      });

  @override
  Future<List<SaasInvoiceRow>> invoices() => _guard(() async {
        final res = await _dio.get('/subscription/invoices');
        final body = res.data;
        final rows = body is Map ? body['data'] : body;
        return [for (final m in jsonMaps(rows)) SaasInvoiceRow.fromJson(m)];
      });

  @override
  Future<List<int>> invoicePdf(String id) => _guard(() async {
        final res = await _dio.get<List<int>>(
          '/subscription/invoices/$id/pdf',
          options: Options(responseType: ResponseType.bytes),
        );
        return res.data ?? const <int>[];
      });

  @override
  Future<void> startExport() => _guard(() async {
        await _dio.get('/subscription/export');
      });
}
