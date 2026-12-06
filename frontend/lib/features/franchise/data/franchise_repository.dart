import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../inventory/data/json_read.dart';
import '../../supply/data/outlet_directory.dart' show supplyMockEnabled;
import 'franchise_models.dart';
import 'mock_franchise_repository.dart';

/// Every call of the Franchise screen (PLAN 2.6). Dio errors come out as
/// [ApiError] with the server `code` (for example `DAYS_NOT_CLOSED` with
/// `details.dates`, `STATEMENT_EXISTS`, `AMOUNT_OVER_DUE`).
abstract interface class FranchiseRepository {
  /// POST /franchise/statements/preview
  Future<FrPreview> preview({required String outletId, required String month});

  /// POST /franchise/statements (a DRAFT)
  Future<FrStatement> create({required String outletId, required String month});

  /// GET /franchise/statements?outletId=&status=
  Future<List<FrStatement>> statements({String? outletId, String? status});

  /// GET /franchise/statements/:id
  Future<FrStatement> statement(String id);

  /// POST /franchise/statements/:id/issue
  Future<FrStatement> issue(String id);

  /// POST /franchise/statements/:id/void
  Future<FrStatement> voidStatement(String id);

  /// POST /franchise/receipts
  Future<void> recordReceipt(FrReceiptInput input);

  /// GET /franchise/account?outletId=
  Future<FrAccount> account(String outletId);

  /// GET /franchise/statements/:id/pdf
  Future<FrFile> pdf(String id);
}

final franchiseRepositoryProvider = Provider<FranchiseRepository>((ref) {
  if (supplyMockEnabled) return MockFranchiseRepository.shared;
  return HttpFranchiseRepository(ref.watch(dioProvider));
});

class HttpFranchiseRepository implements FranchiseRepository {
  HttpFranchiseRepository(this._dio);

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

  /// An error whose body arrived as bytes (a file download): decode the JSON
  /// so the `code` survives.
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

  @override
  Future<FrPreview> preview({required String outletId, required String month}) => _guard(() async {
        final r = await _dio.post<dynamic>('/franchise/statements/preview', data: {
          'outletId': outletId,
          'month': month,
        });
        return FrPreview.fromJson(jsonMap(r.data));
      });

  @override
  Future<FrStatement> create({required String outletId, required String month}) => _guard(() async {
        final r = await _dio.post<dynamic>('/franchise/statements', data: {
          'outletId': outletId,
          'month': month,
        });
        return FrStatement.fromJson(jsonMap(r.data));
      });

  @override
  Future<List<FrStatement>> statements({String? outletId, String? status}) => _guard(() async {
        final r = await _dio.get<dynamic>('/franchise/statements', queryParameters: {
          if (outletId != null && outletId.isNotEmpty) 'outletId': outletId,
          if (status != null && status.isNotEmpty) 'status': status,
        });
        return [for (final j in _rows(r.data)) FrStatement.fromJson(j)];
      });

  @override
  Future<FrStatement> statement(String id) => _guard(() async {
        final r = await _dio.get<dynamic>('/franchise/statements/$id');
        return FrStatement.fromJson(jsonMap(r.data));
      });

  @override
  Future<FrStatement> issue(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/franchise/statements/$id/issue');
        return FrStatement.fromJson(jsonMap(r.data));
      });

  @override
  Future<FrStatement> voidStatement(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/franchise/statements/$id/void');
        return FrStatement.fromJson(jsonMap(r.data));
      });

  @override
  Future<void> recordReceipt(FrReceiptInput input) => _guard(() async {
        await _dio.post<dynamic>('/franchise/receipts', data: input.toJson());
      });

  @override
  Future<FrAccount> account(String outletId) => _guard(() async {
        final r = await _dio.get<dynamic>('/franchise/account', queryParameters: {'outletId': outletId});
        return FrAccount.fromJson(jsonMap(r.data));
      });

  @override
  Future<FrFile> pdf(String id) => _guard(() async {
        final Response<List<int>> r;
        try {
          r = await _dio.get<List<int>>(
            '/franchise/statements/$id/pdf',
            options: Options(responseType: ResponseType.bytes),
          );
        } on DioException catch (e) {
          throw _bytesError(e);
        }
        final disposition = r.headers.value('content-disposition') ?? '';
        final named = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition)?.group(1);
        return FrFile(
          bytes: r.data ?? const <int>[],
          filename: named ?? 'statement-$id.pdf',
          mimeType: r.headers.value('content-type') ?? 'application/pdf',
        );
      });
}
