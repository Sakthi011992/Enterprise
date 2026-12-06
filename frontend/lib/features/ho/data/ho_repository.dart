import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../outlets/data/outlets_repository.dart' show moMockEnabled;
import '../../pos/data/pos_models.dart';
import 'ho_models.dart';
import 'mock_ho_repository.dart';

/// Head office calls (PLAN 2.6), all under `/ho`. `outletIds` empty means every
/// outlet the user can see at head office.
abstract interface class HoRepository {
  /// GET /ho/outlets
  Future<List<HoOutletLive>> outlets();

  /// GET /ho/summary
  Future<HoSummary> summary({required String from, required String to, List<String> outletIds = const []});

  /// GET /ho/sales-by-hour
  Future<HoSalesByHour> salesByHour({required String date, List<String> outletIds = const []});

  /// GET /ho/top-products
  Future<List<HoTopProduct>> topProducts({
    required String from,
    required String to,
    List<String> outletIds = const [],
    int limit = 10,
  });

  /// GET /ho/day-close
  Future<List<HoDayClose>> dayClose({required String date, List<String> outletIds = const []});

  /// GET /ho/alerts
  Future<List<HoAlert>> alerts({List<String> outletIds = const []});

  /// GET /ho/approvals
  Future<List<HoApproval>> approvals({List<String> outletIds = const []});

  /// POST /ho/approvals/:id/decide with `decision` APPROVED or DECLINED.
  Future<void> decideApproval(String id, {required String decision});

  /// GET /ho/export (.xlsx)
  Future<HoFile> export({required String from, required String to, List<String> outletIds = const []});
}

final hoRepositoryProvider = Provider<HoRepository>((ref) {
  if (moMockEnabled) return MockHoRepository();
  return HttpHoRepository(ref.watch(dioProvider));
});

class HttpHoRepository implements HoRepository {
  HttpHoRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  static Map<String, dynamic> _q(Map<String, Object?> params, List<String> outletIds) => {
        for (final e in params.entries)
          if (e.value != null) e.key: e.value,
        if (outletIds.isNotEmpty) 'outletIds': outletIds.join(','),
      };

  static List<Map<String, dynamic>> _rows(Object? body) => asMaps(body is Map ? body['data'] : body);

  @override
  Future<List<HoOutletLive>> outlets() => _guard(() async {
        final r = await _dio.get<dynamic>('/ho/outlets');
        return [for (final j in _rows(r.data)) HoOutletLive.fromJson(j)];
      });

  @override
  Future<HoSummary> summary({required String from, required String to, List<String> outletIds = const []}) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/ho/summary', queryParameters: _q({'from': from, 'to': to}, outletIds));
        return HoSummary.fromJson(asMap(r.data));
      });

  @override
  Future<HoSalesByHour> salesByHour({required String date, List<String> outletIds = const []}) => _guard(() async {
        final r = await _dio.get<dynamic>('/ho/sales-by-hour', queryParameters: _q({'date': date}, outletIds));
        return HoSalesByHour.fromJson(asMap(r.data));
      });

  @override
  Future<List<HoTopProduct>> topProducts({
    required String from,
    required String to,
    List<String> outletIds = const [],
    int limit = 10,
  }) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/ho/top-products',
            queryParameters: _q({'from': from, 'to': to, 'limit': limit}, outletIds));
        return [for (final j in _rows(r.data)) HoTopProduct.fromJson(j)];
      });

  @override
  Future<List<HoDayClose>> dayClose({required String date, List<String> outletIds = const []}) => _guard(() async {
        final r = await _dio.get<dynamic>('/ho/day-close', queryParameters: _q({'date': date}, outletIds));
        return [for (final j in _rows(r.data)) HoDayClose.fromJson(j)];
      });

  @override
  Future<List<HoAlert>> alerts({List<String> outletIds = const []}) => _guard(() async {
        final r = await _dio.get<dynamic>('/ho/alerts', queryParameters: _q({}, outletIds));
        return [for (final j in _rows(r.data)) HoAlert.fromJson(j)];
      });

  @override
  Future<List<HoApproval>> approvals({List<String> outletIds = const []}) => _guard(() async {
        final r = await _dio.get<dynamic>('/ho/approvals', queryParameters: _q({}, outletIds));
        return [for (final j in _rows(r.data)) HoApproval.fromJson(j)];
      });

  @override
  Future<void> decideApproval(String id, {required String decision}) => _guard(() async {
        await _dio.post<dynamic>('/ho/approvals/$id/decide', data: {'decision': decision});
      });

  @override
  Future<HoFile> export({required String from, required String to, List<String> outletIds = const []}) async {
    try {
      final r = await _dio.get<List<int>>(
        '/ho/export',
        queryParameters: _q({'from': from, 'to': to}, outletIds),
        options: Options(responseType: ResponseType.bytes),
      );
      return HoFile(filename: 'head-office-$from-to-$to.xlsx', bytes: r.data ?? const []);
    } on DioException catch (e) {
      throw _bytesError(e);
    }
  }

  /// An error whose body arrived as bytes: decode the JSON so the `code` survives.
  static ApiError _bytesError(DioException e) {
    final data = e.response?.data;
    if (data is List<int>) {
      try {
        final json = jsonDecode(utf8.decode(data));
        return ApiError.fromDio(DioException(
          requestOptions: e.requestOptions,
          response: Response<dynamic>(
            requestOptions: e.requestOptions,
            statusCode: e.response?.statusCode,
            data: json,
          ),
        ));
      } catch (_) {
        // Not JSON: fall through to the plain error.
      }
    }
    return ApiError.fromDio(e);
  }
}
