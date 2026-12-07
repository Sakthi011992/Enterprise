import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../inventory/data/json_read.dart';
import 'mock_online_repository.dart';
import 'online_models.dart';

/// `--dart-define=ONLINE_MOCK=true` runs the Online channels screens on
/// in-memory data (the Phase 10 exit-test figures).
const onlineMockEnabled = bool.fromEnvironment('ONLINE_MOCK');

/// Every call of the Online channels screens (PLAN 2.4 to 2.6). Dio errors come
/// out as [ApiError] with the server `code` (for example `ORDER_NEEDS_ATTENTION`).
abstract interface class OnlineRepository {
  // --- channels and credentials (PLAN 2.4) ---

  /// GET /online/channels
  Future<List<OnlineChannel>> channels();

  /// POST /online/channels
  Future<OnlineChannel> createChannel({required String kind, required String provider});

  /// PATCH /online/channels/:id with the changed config fields.
  Future<OnlineChannel> updateChannel(String id, Map<String, dynamic> patch);

  /// POST /online/channels/:id/pause
  Future<void> pause(String id, int minutes);

  /// POST /online/channels/:id/resume
  Future<void> resume(String id);

  /// GET /online/credentials/:provider
  Future<OnlineCredentials> credentials(String provider);

  /// PUT /online/credentials/:provider. [apiKey] is sent only when given.
  Future<OnlineCredentials> saveCredentials(String provider, {String? username, String? apiKey, String? bizId});

  /// POST /online/credentials/:provider/rotate-webhook
  Future<OnlineCredentials> rotateWebhook(String provider);

  /// GET /users: the cashiers an auto-accepted order can be recorded on.
  Future<List<OnlineUserRef>> users();

  // --- orders (PLAN 2.5) ---

  /// GET /online/orders
  Future<List<OnlineOrderSummary>> orders({String? status, String? from, String? to, String? kind});

  /// GET /online/orders/:id
  Future<OnlineOrderDetail> order(String id);

  /// GET /online/orders/alerts
  Future<OnlineAlerts> alerts();

  /// POST /online/orders/:id/map-line
  Future<void> mapLine(String id, {required int index, required String productId, String? variantId});

  /// POST /online/orders/:id/accept
  Future<void> accept(String id, {int? prepMinutes});

  /// POST /online/orders/:id/reject
  Future<void> reject(String id, {required String reasonCode, String? message});

  /// POST /online/orders/:id/ready
  Future<void> ready(String id);

  /// POST /online/orders/:id/dispatch
  Future<void> dispatch(String id, {String? riderName, String? riderPhone});

  /// POST /online/orders/:id/complete. [tender] is `CASH` or `UPI` for own orders.
  Future<void> complete(String id, {String? tender});

  /// POST /online/orders/:id/cancel
  Future<void> cancel(String id, {required String reasonCode, String? message});

  /// GET /products: the picker of "Map item".
  Future<List<OnlineProductRef>> products();

  // --- simulator (PLAN 2.4) ---

  /// POST /online/simulate/order
  Future<void> simulateOrder(SimulateOrderInput input);

  /// POST /online/simulate/status
  Future<void> simulateStatus(String onlineOrderId, {required String status, String? riderStatus, String? riderName});

  // --- channel menu and sync log (PLAN 2.4) ---

  /// GET /online/channels/:id/menu
  Future<ChannelMenu> menu(String channelId);

  /// PUT /online/channels/:id/menu
  Future<void> saveMenu(String channelId, List<ChannelMenuChange> changes);

  /// POST /online/channels/:id/publish. `MENU_HAS_PROBLEMS` unless [force].
  Future<void> publish(String channelId, {bool force = false});

  /// GET /online/sync-jobs
  Future<List<SyncJob>> syncJobs({String? channelId, String? status, String? from});

  /// POST /online/sync-jobs/:id/retry
  Future<void> retryJob(String id);

  // --- settlements and report (PLAN 2.6) ---

  /// GET /online/settlements
  Future<List<OnlineSettlement>> settlements({String? channelId, String? status});

  /// POST /online/settlements/preview
  Future<SettlementPreview> previewSettlement({required String channelId, required String periodFrom, required String periodTo});

  /// POST /online/settlements (DRAFT)
  Future<OnlineSettlement> createSettlement(SettlementInput input);

  /// PATCH /online/settlements/:id (DRAFT)
  Future<OnlineSettlement> updateSettlement(String id, SettlementInput input);

  /// POST /online/settlements/:id/post
  Future<OnlineSettlement> postSettlement(String id);

  /// POST /online/settlements/:id/void
  Future<OnlineSettlement> voidSettlement(String id);

  /// GET /reports/channels
  Future<ChannelsReport> channelsReport({required String from, required String to});
}

final onlineRepositoryProvider = Provider<OnlineRepository>((ref) {
  if (onlineMockEnabled) return MockOnlineRepository.shared;
  return HttpOnlineRepository(ref.watch(dioProvider));
});

class HttpOnlineRepository implements OnlineRepository {
  HttpOnlineRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// A list body: a bare array, or `{data: [...]}` / `{items: [...]}`.
  static List<Map<String, dynamic>> _rows(Object? body) {
    if (body is Map) return jsonMaps(body['data'] ?? body['items']);
    return jsonMaps(body);
  }

  @override
  Future<List<OnlineChannel>> channels() => _guard(() async {
        final r = await _dio.get<dynamic>('/online/channels');
        return [for (final j in _rows(r.data)) OnlineChannel.fromJson(j)];
      });

  @override
  Future<OnlineChannel> createChannel({required String kind, required String provider}) => _guard(() async {
        final r = await _dio.post<dynamic>('/online/channels', data: {'kind': kind, 'provider': provider});
        return OnlineChannel.fromJson(jsonMap(r.data));
      });

  @override
  Future<OnlineChannel> updateChannel(String id, Map<String, dynamic> patch) => _guard(() async {
        final r = await _dio.patch<dynamic>('/online/channels/$id', data: patch);
        return OnlineChannel.fromJson(jsonMap(r.data));
      });

  @override
  Future<void> pause(String id, int minutes) =>
      _guard(() => _dio.post<dynamic>('/online/channels/$id/pause', data: {'minutes': minutes}));

  @override
  Future<void> resume(String id) => _guard(() => _dio.post<dynamic>('/online/channels/$id/resume'));

  @override
  Future<OnlineCredentials> credentials(String provider) => _guard(() async {
        final r = await _dio.get<dynamic>('/online/credentials/$provider');
        return OnlineCredentials.fromJson(jsonMap(r.data));
      });

  @override
  Future<OnlineCredentials> saveCredentials(String provider, {String? username, String? apiKey, String? bizId}) =>
      _guard(() async {
        final r = await _dio.put<dynamic>('/online/credentials/$provider', data: {
          'username': username,
          if (apiKey != null && apiKey.isNotEmpty) 'apiKey': apiKey,
          'bizId': bizId,
        });
        // The PUT may answer with the new state or nothing; read it back either way.
        final body = jsonMap(r.data);
        if (body.containsKey('webhookUrl')) return OnlineCredentials.fromJson(body);
        final again = await _dio.get<dynamic>('/online/credentials/$provider');
        return OnlineCredentials.fromJson(jsonMap(again.data));
      });

  @override
  Future<OnlineCredentials> rotateWebhook(String provider) => _guard(() async {
        final r = await _dio.post<dynamic>('/online/credentials/$provider/rotate-webhook');
        final body = jsonMap(r.data);
        if (body.containsKey('webhookUrl')) return OnlineCredentials.fromJson(body);
        final again = await _dio.get<dynamic>('/online/credentials/$provider');
        return OnlineCredentials.fromJson(jsonMap(again.data));
      });

  @override
  Future<List<OnlineUserRef>> users() => _guard(() async {
        final r = await _dio.get<dynamic>('/users', queryParameters: {'limit': 100});
        return [for (final j in _rows(r.data)) OnlineUserRef.fromJson(j)];
      });

  @override
  Future<List<OnlineOrderSummary>> orders({String? status, String? from, String? to, String? kind}) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/online/orders', queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          if (from != null) 'from': from,
          if (to != null) 'to': to,
          if (kind != null && kind.isNotEmpty) 'kind': kind,
        });
        final now = DateTime.now();
        return [for (final j in _rows(r.data)) OnlineOrderSummary.fromJson(j, now: now)];
      });

  @override
  Future<OnlineOrderDetail> order(String id) => _guard(() async {
        final r = await _dio.get<dynamic>('/online/orders/$id');
        return OnlineOrderDetail.fromJson(jsonMap(r.data));
      });

  @override
  Future<OnlineAlerts> alerts() => _guard(() async {
        final r = await _dio.get<dynamic>('/online/orders/alerts');
        return OnlineAlerts.fromJson(jsonMap(r.data));
      });

  @override
  Future<void> mapLine(String id, {required int index, required String productId, String? variantId}) => _guard(
        () => _dio.post<dynamic>('/online/orders/$id/map-line', data: {
          'index': index,
          'productId': productId,
          if (variantId != null) 'variantId': variantId,
        }),
      );

  @override
  Future<void> accept(String id, {int? prepMinutes}) => _guard(
        () => _dio.post<dynamic>('/online/orders/$id/accept', data: {if (prepMinutes != null) 'prepMinutes': prepMinutes}),
      );

  @override
  Future<void> reject(String id, {required String reasonCode, String? message}) => _guard(
        () => _dio.post<dynamic>('/online/orders/$id/reject', data: {
          'reasonCode': reasonCode,
          if (message != null && message.isNotEmpty) 'message': message,
        }),
      );

  @override
  Future<void> ready(String id) => _guard(() => _dio.post<dynamic>('/online/orders/$id/ready'));

  @override
  Future<void> dispatch(String id, {String? riderName, String? riderPhone}) => _guard(
        () => _dio.post<dynamic>('/online/orders/$id/dispatch', data: {
          if (riderName != null) 'riderName': riderName,
          if (riderPhone != null) 'riderPhone': riderPhone,
        }),
      );

  @override
  Future<void> complete(String id, {String? tender}) =>
      _guard(() => _dio.post<dynamic>('/online/orders/$id/complete', data: {if (tender != null) 'tender': tender}));

  @override
  Future<void> cancel(String id, {required String reasonCode, String? message}) => _guard(
        () => _dio.post<dynamic>('/online/orders/$id/cancel', data: {
          'reasonCode': reasonCode,
          if (message != null && message.isNotEmpty) 'message': message,
        }),
      );

  @override
  Future<List<OnlineProductRef>> products() => _guard(() async {
        final out = <OnlineProductRef>[];
        for (var page = 1; page <= 10; page++) {
          final r = await _dio.get<dynamic>('/products', queryParameters: {'limit': 100, 'page': page});
          out.addAll([for (final j in _rows(r.data)) OnlineProductRef.fromJson(j)]);
          final meta = r.data is Map ? (r.data as Map)['meta'] : null;
          final totalPages = meta is Map ? (meta['totalPages'] as num?)?.toInt() ?? 1 : 1;
          if (page >= totalPages) break;
        }
        return out;
      });

  @override
  Future<void> simulateOrder(SimulateOrderInput input) =>
      _guard(() => _dio.post<dynamic>('/online/simulate/order', data: input.toJson()));

  @override
  Future<void> simulateStatus(String onlineOrderId, {required String status, String? riderStatus, String? riderName}) =>
      _guard(
        () => _dio.post<dynamic>('/online/simulate/status', data: {
          'onlineOrderId': onlineOrderId,
          'status': status,
          if (riderStatus != null) 'riderStatus': riderStatus,
          if (riderName != null) 'riderName': riderName,
        }),
      );

  @override
  Future<ChannelMenu> menu(String channelId) => _guard(() async {
        final r = await _dio.get<dynamic>('/online/channels/$channelId/menu');
        return ChannelMenu.fromJson(jsonMap(r.data));
      });

  @override
  Future<void> saveMenu(String channelId, List<ChannelMenuChange> changes) => _guard(
        () => _dio.put<dynamic>('/online/channels/$channelId/menu', data: {'changes': [for (final c in changes) c.toJson()]}),
      );

  @override
  Future<void> publish(String channelId, {bool force = false}) =>
      _guard(() => _dio.post<dynamic>('/online/channels/$channelId/publish', data: {'force': force}));

  @override
  Future<List<SyncJob>> syncJobs({String? channelId, String? status, String? from}) => _guard(() async {
        final r = await _dio.get<dynamic>('/online/sync-jobs', queryParameters: {
          if (channelId != null && channelId.isNotEmpty) 'channelId': channelId,
          if (status != null && status.isNotEmpty) 'status': status,
          if (from != null) 'from': from,
        });
        return [for (final j in _rows(r.data)) SyncJob.fromJson(j)];
      });

  @override
  Future<void> retryJob(String id) => _guard(() => _dio.post<dynamic>('/online/sync-jobs/$id/retry'));

  @override
  Future<List<OnlineSettlement>> settlements({String? channelId, String? status}) => _guard(() async {
        final r = await _dio.get<dynamic>('/online/settlements', queryParameters: {
          if (channelId != null && channelId.isNotEmpty) 'channelId': channelId,
          if (status != null && status.isNotEmpty) 'status': status,
        });
        return [for (final j in _rows(r.data)) OnlineSettlement.fromJson(j)];
      });

  @override
  Future<SettlementPreview> previewSettlement({required String channelId, required String periodFrom, required String periodTo}) =>
      _guard(() async {
        final r = await _dio.post<dynamic>('/online/settlements/preview',
            data: {'channelId': channelId, 'periodFrom': periodFrom, 'periodTo': periodTo});
        return SettlementPreview.fromJson(jsonMap(r.data));
      });

  @override
  Future<OnlineSettlement> createSettlement(SettlementInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/online/settlements', data: input.toJson());
        return OnlineSettlement.fromJson(jsonMap(r.data));
      });

  @override
  Future<OnlineSettlement> updateSettlement(String id, SettlementInput input) => _guard(() async {
        final r = await _dio.patch<dynamic>('/online/settlements/$id', data: input.toJson());
        return OnlineSettlement.fromJson(jsonMap(r.data));
      });

  @override
  Future<OnlineSettlement> postSettlement(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/online/settlements/$id/post');
        return OnlineSettlement.fromJson(jsonMap(r.data));
      });

  @override
  Future<OnlineSettlement> voidSettlement(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/online/settlements/$id/void');
        return OnlineSettlement.fromJson(jsonMap(r.data));
      });

  @override
  Future<ChannelsReport> channelsReport({required String from, required String to}) => _guard(() async {
        final r = await _dio.get<dynamic>('/reports/channels', queryParameters: {'from': from, 'to': to});
        return ChannelsReport.fromJson(jsonMap(r.data));
      });
}
