import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/entitlements/entitlements_repository.dart' show saasMockEnabled;
import '../../../core/providers.dart';
import '../../inventory/data/json_read.dart';
import 'mock_monitoring_repository.dart';
import 'monitoring_models.dart';

/// Every call of Settings > Monitoring & support and the live session approval (PLAN 2.6, tenant side).
/// Dio errors come out as [ApiError].
abstract interface class MonitoringRepository {
  /// GET /diagnostics/consent
  Future<ConsentState> consent();

  /// PUT /diagnostics/consent `{ level }`
  Future<ConsentState> setConsent(String level);

  /// POST /diagnostics/consent/end-all-access
  Future<void> endAllAccess();

  /// GET /diagnostics/health?outletId=
  Future<HealthView> health({String? outletId});

  /// GET /diagnostics/issues?outletId=
  Future<List<IssueRow>> issues({String? outletId});

  /// POST /diagnostics/issues/:id/action `{ action }` (RESTART_DEVICE or RETRY)
  Future<void> issueAction(String id, String action);

  /// GET /diagnostics/checks
  Future<List<CheckRow>> checks();

  /// GET /support/access-log
  Future<List<AccessLogEntry>> accessLog();

  /// GET /support/tickets
  Future<List<TicketRow>> tickets();

  /// GET /support/tickets/:id (with notes)
  Future<TicketRow> ticket(String id);

  /// POST /support/tickets `{ subject, description, outletId? }`
  Future<TicketRow> createTicket({required String subject, String? description, String? outletId});

  /// POST /support/tickets/:id/notes `{ body }`
  Future<void> addTicketNote(String id, String body);

  /// GET /support/sessions?status=
  Future<List<SupportSessionRow>> sessions({String? status});

  /// POST /support/sessions/:id/decide `{ approve, minutes? }`
  Future<void> decideSession(String id, {required bool approve, int? minutes});

  /// POST /support/sessions/:id/end
  Future<void> endSession(String id);
}

final monitoringRepositoryProvider = Provider<MonitoringRepository>((ref) {
  if (saasMockEnabled) return MockMonitoringRepository.shared;
  return HttpMonitoringRepository(ref.watch(dioProvider));
});

class HttpMonitoringRepository implements MonitoringRepository {
  HttpMonitoringRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// A list body: a bare array, or `{data: [...]}`.
  static List<Map<String, dynamic>> _rows(Object? body) => jsonMaps(body is Map ? body['data'] : body);

  @override
  Future<ConsentState> consent() => _guard(() async {
        final res = await _dio.get('/diagnostics/consent');
        return ConsentState.fromJson(jsonMap(res.data));
      });

  @override
  Future<ConsentState> setConsent(String level) => _guard(() async {
        final res = await _dio.put('/diagnostics/consent', data: {'level': level});
        final body = jsonMap(res.data);
        return body.containsKey('level') ? ConsentState.fromJson(body) : ConsentState(level: level);
      });

  @override
  Future<void> endAllAccess() => _guard(() async {
        await _dio.post('/diagnostics/consent/end-all-access');
      });

  @override
  Future<HealthView> health({String? outletId}) => _guard(() async {
        final res = await _dio.get('/diagnostics/health', queryParameters: {if (outletId != null) 'outletId': outletId});
        return HealthView.fromJson(jsonMap(res.data));
      });

  @override
  Future<List<IssueRow>> issues({String? outletId}) => _guard(() async {
        final res = await _dio.get('/diagnostics/issues', queryParameters: {if (outletId != null) 'outletId': outletId});
        return [for (final m in _rows(res.data)) IssueRow.fromJson(m)];
      });

  @override
  Future<void> issueAction(String id, String action) => _guard(() async {
        await _dio.post('/diagnostics/issues/$id/action', data: {'action': action});
      });

  @override
  Future<List<CheckRow>> checks() => _guard(() async {
        final res = await _dio.get('/diagnostics/checks');
        return [for (final m in _rows(res.data)) CheckRow.fromJson(m)];
      });

  @override
  Future<List<AccessLogEntry>> accessLog() => _guard(() async {
        final res = await _dio.get('/support/access-log');
        return [for (final m in _rows(res.data)) AccessLogEntry.fromJson(m)];
      });

  @override
  Future<List<TicketRow>> tickets() => _guard(() async {
        final res = await _dio.get('/support/tickets');
        return [for (final m in _rows(res.data)) TicketRow.fromJson(m)];
      });

  @override
  Future<TicketRow> ticket(String id) => _guard(() async {
        final res = await _dio.get('/support/tickets/$id');
        return TicketRow.fromJson(jsonMap(res.data));
      });

  @override
  Future<TicketRow> createTicket({required String subject, String? description, String? outletId}) => _guard(() async {
        final res = await _dio.post('/support/tickets', data: {
          'subject': subject,
          if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
          if (outletId != null) 'outletId': outletId,
        });
        return TicketRow.fromJson(jsonMap(res.data));
      });

  @override
  Future<void> addTicketNote(String id, String body) => _guard(() async {
        await _dio.post('/support/tickets/$id/notes', data: {'body': body});
      });

  @override
  Future<List<SupportSessionRow>> sessions({String? status}) => _guard(() async {
        final res = await _dio.get('/support/sessions', queryParameters: {if (status != null) 'status': status});
        return [for (final m in _rows(res.data)) SupportSessionRow.fromJson(m)];
      });

  @override
  Future<void> decideSession(String id, {required bool approve, int? minutes}) => _guard(() async {
        await _dio.post('/support/sessions/$id/decide', data: {'approve': approve, if (minutes != null) 'minutes': minutes});
      });

  @override
  Future<void> endSession(String id) => _guard(() async {
        await _dio.post('/support/sessions/$id/end');
      });
}
