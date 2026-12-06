import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../inventory/data/json_read.dart';
import 'mock_supply_repository.dart';
import 'outlet_directory.dart' show supplyMockEnabled;
import 'supply_models.dart';

/// Every call of the Supply screen (PLAN 2.5), plus the stock lookups its
/// pickers need. Dio errors come out as [ApiError] with the server `code`
/// (for example `SHORT_REASON_REQUIRED`, `INSUFFICIENT_STOCK`).
abstract interface class SupplyRepository {
  /// GET /supply/indents?direction=out|in. `out` = my requests, `in` = what
  /// I supply.
  Future<List<Indent>> indents({required String direction, String? status, String? from, String? to});

  /// GET /supply/indents/:id
  Future<Indent> indent(String id);

  /// GET /supply/indents/suggest
  Future<List<SuggestLine>> suggest({required String toLocationId, required String fromOutletId});

  /// POST /supply/indents (DRAFT)
  Future<Indent> createIndent(IndentInput input);

  /// PUT /supply/indents/:id (DRAFT)
  Future<Indent> updateIndent(String id, IndentInput input);

  /// POST /supply/indents/:id/submit
  Future<Indent> submit(String id);

  /// POST /supply/indents/:id/cancel
  Future<Indent> cancel(String id);

  /// POST /supply/indents/:id/accept. A quantity of 0 drops the line.
  Future<Indent> accept(String id, List<({String lineId, String qtyApproved})> lines);

  /// POST /supply/indents/:id/reject
  Future<Indent> reject(String id, String reason);

  /// POST /supply/indents/:id/dispatch
  Future<Indent> dispatch(
    String id, {
    required String fromLocationId,
    required List<({String lineId, String qty})> lines,
    String? note,
  });

  /// POST /supply/indents/:id/receive
  Future<Indent> receive(String id, List<ReceiveLineInput> lines);

  /// GET /supply/board?date=
  Future<SupplyBoard> board({String? date});

  /// GET /supply/recipes
  Future<List<ProdRecipe>> recipes();

  /// POST /supply/recipes
  Future<ProdRecipe> createRecipe(RecipeInput input);

  /// PUT /supply/recipes/:id
  Future<ProdRecipe> updateRecipe(String id, RecipeInput input);

  /// DELETE /supply/recipes/:id (the recipe becomes inactive)
  Future<void> deleteRecipe(String id);

  /// GET /supply/production?from=&to=
  Future<List<ProdBatch>> production({String? from, String? to});

  /// POST /supply/production
  Future<ProdBatch> recordBatch(BatchRequest request);

  /// GET /stock/locations (the current outlet's).
  Future<List<SupLocation>> locations();

  /// GET /stock/items, optionally for one location.
  Future<List<SupStockItem>> stockItems({String? locationId});
}

final supplyRepositoryProvider = Provider<SupplyRepository>((ref) {
  if (supplyMockEnabled) return MockSupplyRepository.shared;
  return HttpSupplyRepository(ref.watch(dioProvider));
});

class HttpSupplyRepository implements SupplyRepository {
  HttpSupplyRepository(this._dio);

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
  Future<List<Indent>> indents({required String direction, String? status, String? from, String? to}) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/supply/indents', queryParameters: {
          'direction': direction,
          if (status != null && status.isNotEmpty) 'status': status,
          if (from != null) 'from': from,
          if (to != null) 'to': to,
        });
        return [for (final j in _rows(r.data)) Indent.fromJson(j)];
      });

  @override
  Future<Indent> indent(String id) => _guard(() async {
        final r = await _dio.get<dynamic>('/supply/indents/$id');
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<List<SuggestLine>> suggest({required String toLocationId, required String fromOutletId}) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/supply/indents/suggest', queryParameters: {
          'toLocationId': toLocationId,
          'fromOutletId': fromOutletId,
        });
        final body = r.data;
        final list = body is Map ? body['lines'] : body;
        return [for (final j in jsonMaps(list)) SuggestLine.fromJson(j)];
      });

  @override
  Future<Indent> createIndent(IndentInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/supply/indents', data: input.toJson());
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<Indent> updateIndent(String id, IndentInput input) => _guard(() async {
        final r = await _dio.put<dynamic>('/supply/indents/$id', data: input.toJson());
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<Indent> submit(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/supply/indents/$id/submit');
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<Indent> cancel(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/supply/indents/$id/cancel');
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<Indent> accept(String id, List<({String lineId, String qtyApproved})> lines) => _guard(() async {
        final r = await _dio.post<dynamic>('/supply/indents/$id/accept', data: {
          'lines': [for (final l in lines) {'lineId': l.lineId, 'qtyApproved': l.qtyApproved}],
        });
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<Indent> reject(String id, String reason) => _guard(() async {
        final r = await _dio.post<dynamic>('/supply/indents/$id/reject', data: {'reason': reason});
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<Indent> dispatch(
    String id, {
    required String fromLocationId,
    required List<({String lineId, String qty})> lines,
    String? note,
  }) =>
      _guard(() async {
        final r = await _dio.post<dynamic>('/supply/indents/$id/dispatch', data: {
          'fromLocationId': fromLocationId,
          'lines': [for (final l in lines) {'lineId': l.lineId, 'qty': l.qty}],
          if (note != null) 'note': note,
        });
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<Indent> receive(String id, List<ReceiveLineInput> lines) => _guard(() async {
        final r = await _dio.post<dynamic>('/supply/indents/$id/receive', data: {
          'lines': [for (final l in lines) l.toJson()],
        });
        return Indent.fromJson(jsonMap(r.data));
      });

  @override
  Future<SupplyBoard> board({String? date}) => _guard(() async {
        final r = await _dio.get<dynamic>('/supply/board', queryParameters: {
          if (date != null) 'date': date,
        });
        return SupplyBoard.fromJson(jsonMap(r.data));
      });

  @override
  Future<List<ProdRecipe>> recipes() => _guard(() async {
        final r = await _dio.get<dynamic>('/supply/recipes');
        return [for (final j in _rows(r.data)) ProdRecipe.fromJson(j)];
      });

  @override
  Future<ProdRecipe> createRecipe(RecipeInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/supply/recipes', data: input.toJson());
        return ProdRecipe.fromJson(jsonMap(r.data));
      });

  @override
  Future<ProdRecipe> updateRecipe(String id, RecipeInput input) => _guard(() async {
        final r = await _dio.put<dynamic>('/supply/recipes/$id', data: input.toJson());
        return ProdRecipe.fromJson(jsonMap(r.data));
      });

  @override
  Future<void> deleteRecipe(String id) => _guard(() async {
        await _dio.delete<dynamic>('/supply/recipes/$id');
      });

  @override
  Future<List<ProdBatch>> production({String? from, String? to}) => _guard(() async {
        final r = await _dio.get<dynamic>('/supply/production', queryParameters: {
          if (from != null) 'from': from,
          if (to != null) 'to': to,
        });
        return [for (final j in _rows(r.data)) ProdBatch.fromJson(j)];
      });

  @override
  Future<ProdBatch> recordBatch(BatchRequest request) => _guard(() async {
        final r = await _dio.post<dynamic>('/supply/production', data: request.toJson());
        return ProdBatch.fromJson(jsonMap(r.data));
      });

  @override
  Future<List<SupLocation>> locations() => _guard(() async {
        final r = await _dio.get<dynamic>('/stock/locations');
        return [for (final j in _rows(r.data)) SupLocation.fromJson(j)];
      });

  @override
  Future<List<SupStockItem>> stockItems({String? locationId}) => _guard(() async {
        final r = await _dio.get<dynamic>('/stock/items', queryParameters: {
          if (locationId != null) 'locationId': locationId,
        });
        return [for (final j in _rows(r.data)) SupStockItem.fromJson(j)];
      });
}
