import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../inventory/data/json_read.dart';
import 'ai_models.dart';
import 'mock_ai_repository.dart';

/// `--dart-define=AI_MOCK=true` runs the AI Assistant on in-memory data (the Phase 11 menu import).
const aiMockEnabled = bool.fromEnvironment('AI_MOCK');

/// Every call of the AI Assistant screens and the dashboard insight cards (PLAN 2.7). Dio errors come out as
/// [ApiError] with the server `code` (`AI_CREDITS_EXHAUSTED` 402, `AI_NOT_CONFIGURED` 503).
abstract interface class AiRepository {
  /// GET /ai/credits. Null when the server has no such answer (the chip is hidden then).
  Future<AiCredits?> credits();

  /// GET /ai/checklist
  Future<List<AiChecklistStep>> checklist();

  /// POST /ai/sessions: the id of a new session.
  Future<String> createSession();

  /// POST /ai/sessions/:id/messages
  Future<AiSendResult> sendMessage(String sessionId, String text, {List<String> fileIds = const []});

  /// POST /ai/files (multipart `file`).
  Future<AiFileRef> uploadFile(String name, List<int> bytes);

  /// POST /ai/mappings/suggest
  Future<AiMappingSuggestion> suggestMapping({required String fileId, required String sheet, required String kind});

  /// POST /ai/mappings/profiles
  Future<void> saveMappingProfile({
    required String kind,
    required String name,
    required List<String> headers,
    required Map<String, String?> mapping,
  });

  /// POST /ai/change-sets/build
  Future<AiChangeSetSummary> buildChangeSet({
    required String kind,
    required String fileId,
    required String sheet,
    required Map<String, String?> mapping,
    bool createMissingCategories = false,
  });

  /// GET /ai/change-sets?kind=
  Future<List<AiChangeSetSummary>> history({String? kind});

  /// GET /ai/change-sets/:id?filter=&page=
  Future<AiChangeSetPage> changeSet(String id, {String filter = 'all', int page = 1});

  /// PATCH /ai/change-sets/:id/items/:itemId
  Future<AiChangeItem> patchItem(String id, String itemId, {Map<String, dynamic>? data, String? action});

  /// POST /ai/change-sets/:id/apply
  Future<AiApplyResult> apply(String id, {required bool skipIssues, bool createMissingCategories = false});

  /// POST /ai/change-sets/:id/undo
  Future<void> undo(String id);

  /// GET /ai/insights/daily
  Future<AiDailyInsight> dailyInsight({required String outletId, required String date});

  /// GET /ai/insights/forecast
  Future<AiForecast> forecast({required String outletId, int days = 7});
}

final aiRepositoryProvider = Provider<AiRepository>((ref) {
  if (aiMockEnabled) return MockAiRepository.shared;
  return HttpAiRepository(ref.watch(dioProvider));
});

class HttpAiRepository implements AiRepository {
  HttpAiRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  static List<Map<String, dynamic>> _rows(Object? body) {
    if (body is Map) return jsonMaps(body['data'] ?? body['items']);
    return jsonMaps(body);
  }

  @override
  Future<AiCredits?> credits() async {
    try {
      final r = await _dio.get<dynamic>('/ai/credits');
      final body = jsonMap(r.data);
      return body.isEmpty ? null : AiCredits.fromJson(body);
    } on DioException {
      return null;
    }
  }

  @override
  Future<List<AiChecklistStep>> checklist() => _guard(() async {
        final r = await _dio.get<dynamic>('/ai/checklist');
        final body = r.data;
        final rows = body is Map ? jsonMaps(body['steps'] ?? body['items'] ?? body['data']) : jsonMaps(body);
        return [for (final j in rows) AiChecklistStep.fromJson(j)];
      });

  @override
  Future<String> createSession() => _guard(() async {
        final r = await _dio.post<dynamic>('/ai/sessions');
        return jsonStr(jsonMap(r.data), 'id');
      });

  @override
  Future<AiSendResult> sendMessage(String sessionId, String text, {List<String> fileIds = const []}) =>
      _guard(() async {
        final r = await _dio.post<dynamic>('/ai/sessions/$sessionId/messages', data: {
          'text': text,
          if (fileIds.isNotEmpty) 'fileIds': fileIds,
        });
        return AiSendResult.fromJson(jsonMap(r.data));
      });

  @override
  Future<AiFileRef> uploadFile(String name, List<int> bytes) => _guard(() async {
        final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: name)});
        final r = await _dio.post<dynamic>('/ai/files', data: form);
        return AiFileRef.fromJson(jsonMap(r.data));
      });

  @override
  Future<AiMappingSuggestion> suggestMapping({required String fileId, required String sheet, required String kind}) =>
      _guard(() async {
        final r = await _dio.post<dynamic>('/ai/mappings/suggest',
            data: {'fileId': fileId, 'sheet': sheet, 'kind': kind});
        return AiMappingSuggestion.fromJson(jsonMap(r.data));
      });

  @override
  Future<void> saveMappingProfile({
    required String kind,
    required String name,
    required List<String> headers,
    required Map<String, String?> mapping,
  }) =>
      _guard(() => _dio.post<dynamic>('/ai/mappings/profiles',
          data: {'kind': kind, 'name': name, 'headers': headers, 'mapping': mapping}));

  @override
  Future<AiChangeSetSummary> buildChangeSet({
    required String kind,
    required String fileId,
    required String sheet,
    required Map<String, String?> mapping,
    bool createMissingCategories = false,
  }) =>
      _guard(() async {
        final r = await _dio.post<dynamic>('/ai/change-sets/build', data: {
          'kind': kind,
          'fileId': fileId,
          'sheet': sheet,
          'mapping': mapping,
          if (createMissingCategories) 'createMissingCategories': true,
        });
        return AiChangeSetSummary.fromJson(jsonMap(r.data));
      });

  @override
  Future<List<AiChangeSetSummary>> history({String? kind}) => _guard(() async {
        final r = await _dio.get<dynamic>('/ai/change-sets', queryParameters: {if (kind != null) 'kind': kind});
        return [for (final j in _rows(r.data)) AiChangeSetSummary.fromJson(j)];
      });

  @override
  Future<AiChangeSetPage> changeSet(String id, {String filter = 'all', int page = 1}) => _guard(() async {
        final r = await _dio.get<dynamic>('/ai/change-sets/$id', queryParameters: {'filter': filter, 'page': page});
        return AiChangeSetPage.fromJson(jsonMap(r.data));
      });

  @override
  Future<AiChangeItem> patchItem(String id, String itemId, {Map<String, dynamic>? data, String? action}) =>
      _guard(() async {
        final r = await _dio.patch<dynamic>('/ai/change-sets/$id/items/$itemId', data: {
          if (data != null) 'data': data,
          if (action != null) 'action': action,
        });
        return AiChangeItem.fromJson(jsonMap(r.data));
      });

  @override
  Future<AiApplyResult> apply(String id, {required bool skipIssues, bool createMissingCategories = false}) =>
      _guard(() async {
        final r = await _dio.post<dynamic>('/ai/change-sets/$id/apply', data: {
          'skipIssues': skipIssues,
          if (createMissingCategories) 'createMissingCategories': true,
        });
        return AiApplyResult.fromJson(jsonMap(r.data));
      });

  @override
  Future<void> undo(String id) => _guard(() => _dio.post<dynamic>('/ai/change-sets/$id/undo'));

  @override
  Future<AiDailyInsight> dailyInsight({required String outletId, required String date}) => _guard(() async {
        final r = await _dio.get<dynamic>('/ai/insights/daily', queryParameters: {'outletId': outletId, 'date': date});
        return AiDailyInsight.fromJson(jsonMap(r.data));
      });

  @override
  Future<AiForecast> forecast({required String outletId, int days = 7}) => _guard(() async {
        final r = await _dio.get<dynamic>('/ai/insights/forecast', queryParameters: {'outletId': outletId, 'days': days});
        return AiForecast.fromJson(jsonMap(r.data));
      });
}
