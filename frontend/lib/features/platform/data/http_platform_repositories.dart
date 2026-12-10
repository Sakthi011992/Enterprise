import 'package:dio/dio.dart';

import '../../../core/auth/api_error.dart';
import '../../inventory/data/json_read.dart';
import 'platform_models.dart';
import 'platform_repositories.dart';

/// Runs a Dio call and turns a Dio failure into an [ApiError] with the server `code`.
Future<T> _guard<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw ApiError.fromDio(e);
  }
}

Map<String, dynamic> _body(Response<dynamic> r) => jsonMap(r.data);

List<Map<String, dynamic>> _rows(Response<dynamic> r) {
  final d = r.data;
  if (d is List) return jsonMaps(d);
  return jsonMaps(jsonMap(d)['data']);
}

class HttpPlatformAuthRepository implements PlatformAuthRepository {
  HttpPlatformAuthRepository(this._dio);

  final Dio _dio;

  @override
  Future<PlatformLoginResult> login(String email, String password) => _guard(() async {
        final r = await _dio.post('/platform/auth/login', data: {'email': email, 'password': password});
        return PlatformLoginResult.fromJson(_body(r));
      });

  @override
  Future<PlatformAuthResult> verify(String challenge, String code, {bool trustBrowser = false}) => _guard(() async {
        final r = await _dio.post(
          '/platform/auth/verify',
          data: {'challenge': challenge, 'code': code, 'trustBrowser': trustBrowser},
        );
        return PlatformAuthResult.fromJson(_body(r));
      });

  @override
  Future<void> logout(String? refreshToken) => _guard(() async {
        await _dio.post('/platform/auth/logout', data: {if (refreshToken != null) 'refreshToken': refreshToken});
      });

  @override
  Future<PlatformUser> me() => _guard(() async {
        final r = await _dio.get('/platform/me');
        final body = _body(r);
        return PlatformUser.fromJson(body['user'] is Map ? jsonMap(body['user']) : body);
      });
}

class HttpPlatformTenantsRepository implements PlatformTenantsRepository {
  HttpPlatformTenantsRepository(this._dio);

  final Dio _dio;

  @override
  Future<TenantList> tenants({String? plan, String? status, String? q}) => _guard(() async {
        final r = await _dio.get('/platform/tenants', queryParameters: {
          if (plan != null && plan.isNotEmpty) 'plan': plan,
          if (status != null && status.isNotEmpty) 'status': status,
          if (q != null && q.isNotEmpty) 'q': q,
        });
        return TenantList.fromJson(_body(r));
      });

  @override
  Future<TenantDetail> tenant(String id) => _guard(() async {
        final r = await _dio.get('/platform/tenants/$id');
        return TenantDetail.fromJson(_body(r));
      });

  @override
  Future<NewTenantResult> createTenant(NewTenantInput input) => _guard(() async {
        final r = await _dio.post('/platform/tenants', data: input.toJson());
        return NewTenantResult.fromJson(_body(r));
      });

  @override
  Future<void> changeSubscription(String id, SubscriptionChange change) => _guard(() async {
        await _dio.patch('/platform/tenants/$id/subscription', data: change.toJson());
      });

  @override
  Future<void> saveOverrides(
    String id, {
    required List<TenantFeatureOverride> features,
    required List<TenantLimitOverride> limits,
    required String reason,
  }) =>
      _guard(() async {
        await _dio.put('/platform/tenants/$id/overrides', data: {
          'features': [
            for (final f in features)
              {
                'featureKey': f.featureKey,
                'enabled': f.enabled,
                if (f.until != null) 'until': f.until!.toIso8601String(),
                'reason': f.reason ?? reason,
              },
          ],
          'limits': [
            for (final l in limits) {'key': l.key, 'value': l.value, 'reason': l.reason ?? reason},
          ],
        });
      });

  @override
  Future<void> saveFlags(String id, {required Map<String, bool?> flags, required bool beta}) => _guard(() async {
        await _dio.put('/platform/tenants/$id/flags', data: {
          'flags': [
            for (final e in flags.entries) {'flagKey': e.key, 'enabled': e.value},
          ],
          'beta': beta,
        });
      });

  @override
  Future<void> suspend(String id, String reason) => _guard(() async {
        await _dio.post('/platform/tenants/$id/suspend', data: {'reason': reason});
      });

  @override
  Future<void> reactivate(String id) => _guard(() async {
        await _dio.post('/platform/tenants/$id/reactivate');
      });

  @override
  Future<List<PlanRequest>> planRequests() => _guard(() async {
        final r = await _dio.get('/platform/plan-requests', queryParameters: {'status': 'PENDING'});
        return [for (final j in _rows(r)) PlanRequest.fromJson(j)];
      });

  @override
  Future<void> decidePlanRequest(String id, {required bool approve, String? note}) => _guard(() async {
        await _dio.post('/platform/plan-requests/$id/decide', data: {'approve': approve, if (note != null) 'note': note});
      });
}

class HttpPlatformPlansRepository implements PlatformPlansRepository {
  HttpPlatformPlansRepository(this._dio);

  final Dio _dio;

  @override
  Future<PlatformCatalog> catalog() => _guard(() async {
        final r = await _dio.get('/platform/catalog');
        return PlatformCatalog.fromJson(_body(r));
      });

  @override
  Future<void> saveDraft(PlanDef plan) => _guard(() async {
        await _dio.put('/platform/plans/${plan.key}/draft', data: plan.toDraftJson());
      });

  @override
  Future<int> publish(String key) => _guard(() async {
        final r = await _dio.post('/platform/plans/$key/publish');
        return jsonInt(_body(r), 'version');
      });

  @override
  Future<List<PlanVersion>> versions(String key) => _guard(() async {
        final r = await _dio.get('/platform/plans/$key/versions');
        return [for (final j in _rows(r)) PlanVersion.fromJson(j)];
      });

  @override
  Future<void> saveAddon(AddonDef addon) => _guard(() async {
        await _dio.put('/platform/addons/${addon.key}', data: {
          'name': addon.name,
          'priceMonthly': addon.priceMonthly,
          'priceYearly': addon.priceYearly,
          'isActive': addon.active,
        });
      });

  @override
  Future<List<PlatformFlag>> flags() => _guard(() async {
        final r = await _dio.get('/platform/flags');
        return [for (final j in _rows(r)) PlatformFlag.fromJson(j)];
      });

  @override
  Future<void> setStage(String key, String stage) => _guard(() async {
        await _dio.post('/platform/flags/$key/stage', data: {'stage': stage});
      });

  @override
  Future<void> kill(String key, String reason) => _guard(() async {
        await _dio.post('/platform/flags/$key/kill', data: {'reason': reason});
      });

  @override
  Future<void> unkill(String key) => _guard(() async {
        await _dio.post('/platform/flags/$key/unkill');
      });
}

class HttpPlatformRevenueRepository implements PlatformRevenueRepository {
  HttpPlatformRevenueRepository(this._dio);

  final Dio _dio;

  @override
  Future<RevenueMetrics> revenue({int months = 12}) => _guard(() async {
        final r = await _dio.get('/platform/metrics/revenue', queryParameters: {'months': months});
        return RevenueMetrics.fromJson(_body(r));
      });

  @override
  Future<List<PlatformInvoice>> invoices({String? status, String? tenantId}) => _guard(() async {
        final r = await _dio.get('/platform/invoices', queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          if (tenantId != null && tenantId.isNotEmpty) 'tenantId': tenantId,
        });
        return [for (final j in _rows(r)) PlatformInvoice.fromJson(j)];
      });

  @override
  Future<void> recordPayment(String id, {required String paidAt, required String method, required String reference}) =>
      _guard(() async {
        await _dio.post('/platform/invoices/$id/payment', data: {'paidAt': paidAt, 'method': method, 'reference': reference});
      });

  @override
  Future<PlatformFile> invoicePdf(String id) => _guard(() async {
        final r = await _dio.get<List<int>>('/platform/invoices/$id/pdf', options: Options(responseType: ResponseType.bytes));
        return PlatformFile(filename: 'invoice-$id.pdf', bytes: r.data ?? const <int>[]);
      });
}

class HttpPlatformSupportRepository implements PlatformSupportRepository {
  HttpPlatformSupportRepository(this._dio);

  final Dio _dio;

  @override
  Future<SupportOverview> overview() => _guard(() async {
        final r = await _dio.get('/platform/support/overview');
        final d = r.data;
        return SupportOverview.fromJson(d is List ? {'tenants': d} : _body(r));
      });

  @override
  Future<SupportTenantPanel> tenantPanel(String tenantId) => _guard(() async {
        final r = await _dio.get('/platform/support/tenants/$tenantId');
        return SupportTenantPanel.fromJson(_body(r));
      });

  @override
  Future<List<LogLine>> logs(String tenantId, {String? severity, String? deviceId, DateTime? after}) => _guard(() async {
        final r = await _dio.get('/platform/support/tenants/$tenantId/logs', queryParameters: {
          if (severity != null && severity.isNotEmpty) 'severity': severity,
          if (deviceId != null && deviceId.isNotEmpty) 'deviceId': deviceId,
          if (after != null) 'after': after.toUtc().toIso8601String(),
        });
        return [for (final j in _rows(r)) LogLine.fromJson(j)];
      });

  @override
  Future<List<SupportTicketItem>> tickets() => _guard(() async {
        final r = await _dio.get('/platform/support/tickets');
        return [for (final j in _rows(r)) SupportTicketItem.fromJson(j)];
      });

  @override
  Future<String> requestSession(SessionRequest request) => _guard(() async {
        final r = await _dio.post('/platform/support/sessions', data: request.toJson());
        return jsonStr(_body(r), 'id');
      });

  @override
  Future<SupportSessionDetail> session(String id) => _guard(() async {
        final r = await _dio.get('/platform/support/sessions/$id');
        return SupportSessionDetail.fromJson(_body(r));
      });

  @override
  Future<void> runAction(String sessionId, String action, {String? target}) => _guard(() async {
        await _dio.post('/platform/support/sessions/$sessionId/actions', data: {
          'action': action,
          if (target != null) 'target': target,
        });
      });

  @override
  Future<void> endSession(String sessionId) => _guard(() async {
        await _dio.post('/platform/support/sessions/$sessionId/end');
      });

  @override
  Future<void> addNote(String ticketId, String body) => _guard(() async {
        await _dio.post('/platform/support/tickets/$ticketId/notes', data: {'body': body});
      });

  @override
  Future<void> closeTicket(String ticketId, {required String resolution, required String customerMessage}) => _guard(() async {
        await _dio.post('/platform/support/tickets/$ticketId/close', data: {
          'resolution': resolution,
          'customerMessage': customerMessage,
        });
      });
}
