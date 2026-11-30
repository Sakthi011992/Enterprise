import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../pos/data/pos_models.dart';
import '../../tabs/data/tabs_models.dart';
import '../../tabs/data/tabs_repository.dart';
import 'mock_queue_repository.dart';
import 'queue_models.dart';

/// `--dart-define=QUEUE_MOCK=true` runs the host desk on in-memory data.
const queueMockEnabled = bool.fromEnvironment('QUEUE_MOCK');

/// Every staff call the host desk makes (PLAN 2.2 and 2.4). Dio errors come
/// out as [ApiError] with the server `code` (for example `TABLE_OCCUPIED`).
abstract interface class QueueRepository {
  /// GET /queue?status=&group=. [status] is one of [QueueFilters].
  Future<List<QueueEntry>> entries({String status = QueueFilters.active, String? group});

  /// GET /queue/stats
  Future<QueueStats> stats();

  /// POST /queue
  Future<QueueEntry> create(NewQueueToken body);

  /// PATCH /queue/:id. [changes] holds only the fields that changed.
  Future<QueueEntry> update(String id, Map<String, dynamic> changes);

  /// POST /queue/:id/call (also the re-call).
  Future<QueueEntry> call(String id);

  /// POST /queue/:id/hold
  Future<QueueEntry> hold(String id);

  /// POST /queue/:id/resume
  Future<QueueEntry> resume(String id);

  /// POST /queue/:id/seat `{tableId}`
  Future<QueueEntry> seat(String id, {required String tableId});

  /// POST /queue/:id/no-show
  Future<QueueEntry> noShow(String id);

  /// POST /queue/:id/cancel `{reason?}`
  Future<QueueEntry> cancel(String id, {String? reason});

  /// POST /queue/:id/link-tab `{tabId}`
  Future<QueueEntry> linkTab(String id, {required String tabId});

  /// POST /queue/:id/print. Returns the print job id.
  Future<String> print(String id);

  /// GET /queue/:id/messages
  Future<List<QueueMessage>> messages(String id);

  /// GET /queue/suggestions
  Future<List<QueueSuggestion>> suggestions();

  /// GET /queue/config
  Future<QueueConfig> config();

  /// PUT /queue/config
  Future<QueueConfig> saveConfig(QueueConfig config);

  /// POST /queue/pause `{paused}`
  Future<QueueConfig> setPaused(bool paused);

  /// GET /areas: the seating preference choices.
  Future<List<QueueArea>> areas();

  /// GET /tables: tables for the seat dialog (the dialog keeps FREE ones).
  Future<List<QueueTable>> tables();

  /// OPEN bar tabs that are not on a table yet (through the tabs repository).
  Future<List<TabView>> linkableTabs();
}

final queueRepositoryProvider = Provider<QueueRepository>((ref) {
  if (queueMockEnabled) return MockQueueRepository();
  return HttpQueueRepository(ref.watch(dioProvider), ref.watch(tabsRepositoryProvider));
});

/// Real implementation against the staff API.
class HttpQueueRepository implements QueueRepository {
  HttpQueueRepository(this._dio, this._tabs);

  final Dio _dio;
  final TabsRepository _tabs;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  static List<Map<String, dynamic>> _rows(Object? body) =>
      asMaps(body is Map ? body['data'] ?? body['items'] : body);

  Future<QueueEntry> _post(String path, [Object? data]) => _guard(() async {
        final r = await _dio.post<dynamic>(path, data: data);
        return QueueEntry.fromJson(asMap(r.data));
      });

  @override
  Future<List<QueueEntry>> entries({String status = QueueFilters.active, String? group}) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/queue', queryParameters: {
          'status': status,
          if (group != null) 'group': group,
        });
        return [for (final j in _rows(r.data)) QueueEntry.fromJson(j)];
      });

  @override
  Future<QueueStats> stats() => _guard(() async {
        final r = await _dio.get<dynamic>('/queue/stats');
        return QueueStats.fromJson(asMap(r.data));
      });

  @override
  Future<QueueEntry> create(NewQueueToken body) => _post('/queue', body.toJson());

  @override
  Future<QueueEntry> update(String id, Map<String, dynamic> changes) => _guard(() async {
        final r = await _dio.patch<dynamic>('/queue/$id', data: changes);
        return QueueEntry.fromJson(asMap(r.data));
      });

  @override
  Future<QueueEntry> call(String id) => _post('/queue/$id/call');

  @override
  Future<QueueEntry> hold(String id) => _post('/queue/$id/hold');

  @override
  Future<QueueEntry> resume(String id) => _post('/queue/$id/resume');

  @override
  Future<QueueEntry> seat(String id, {required String tableId}) =>
      _post('/queue/$id/seat', {'tableId': tableId});

  @override
  Future<QueueEntry> noShow(String id) => _post('/queue/$id/no-show');

  @override
  Future<QueueEntry> cancel(String id, {String? reason}) =>
      _post('/queue/$id/cancel', {if (reason != null && reason.isNotEmpty) 'reason': reason});

  @override
  Future<QueueEntry> linkTab(String id, {required String tabId}) =>
      _post('/queue/$id/link-tab', {'tabId': tabId});

  @override
  Future<String> print(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/queue/$id/print');
        return readString(asMap(r.data), 'printJobId');
      });

  @override
  Future<List<QueueMessage>> messages(String id) => _guard(() async {
        final r = await _dio.get<dynamic>('/queue/$id/messages');
        return [for (final j in _rows(r.data)) QueueMessage.fromJson(j)];
      });

  @override
  Future<List<QueueSuggestion>> suggestions() => _guard(() async {
        final r = await _dio.get<dynamic>('/queue/suggestions');
        return [for (final j in _rows(r.data)) QueueSuggestion.fromJson(j)];
      });

  @override
  Future<QueueConfig> config() => _guard(() async {
        final r = await _dio.get<dynamic>('/queue/config');
        return QueueConfig.fromJson(asMap(r.data));
      });

  @override
  Future<QueueConfig> saveConfig(QueueConfig config) => _guard(() async {
        final r = await _dio.put<dynamic>('/queue/config', data: config.toJson());
        final body = asMap(r.data);
        return body.isEmpty ? config : QueueConfig.fromJson(body);
      });

  @override
  Future<QueueConfig> setPaused(bool paused) => _guard(() async {
        final r = await _dio.post<dynamic>('/queue/pause', data: {'paused': paused});
        return QueueConfig.fromJson(asMap(r.data));
      });

  @override
  Future<List<QueueArea>> areas() => _guard(() async {
        final r = await _dio.get<dynamic>('/areas');
        return [
          for (final j in _rows(r.data))
            QueueArea(id: readString(j, 'id'), name: readString(j, 'name')),
        ];
      });

  @override
  Future<List<QueueTable>> tables() => _guard(() async {
        final results = await Future.wait([
          _dio.get<dynamic>('/tables'),
          _dio.get<dynamic>('/areas'),
        ]);
        final areaNames = {
          for (final a in _rows(results[1].data)) readString(a, 'id'): readString(a, 'name'),
        };
        return [
          for (final j in _rows(results[0].data))
            if (j['mergedIntoId'] == null)
              QueueTable(
                id: readString(j, 'id'),
                name: readString(j, 'name'),
                seats: readInt(j, 'seats', 1),
                areaId: readStringOrNull(j, 'areaId'),
                areaName: areaNames[readString(j, 'areaId')],
                status: readString(j, 'status', 'FREE'),
              ),
        ];
      });

  @override
  Future<List<TabView>> linkableTabs() async {
    final page = await _tabs.tabs(status: TabStatuses.open);
    return [
      for (final t in page.items)
        if (t.isOpen && t.table == null && t.linkType != TabLinkTypes.table) t,
    ];
  }
}
