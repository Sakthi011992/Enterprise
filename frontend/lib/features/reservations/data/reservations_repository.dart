import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../floor/data/floor_repository.dart';
import '../../pos/data/pos_models.dart';
import 'mock_reservations_repository.dart';
import 'reservation_models.dart';

/// `--dart-define=RESERVATIONS_MOCK=true` runs the staff screens on in-memory data.
const reservationsMockEnabled = bool.fromEnvironment('RESERVATIONS_MOCK');

/// Every staff call the reservation screens make (PLAN 2.2 and 2.5). Dio
/// errors come out as [ApiError] with the server `code` (for example
/// `TABLE_CONFLICT`).
abstract interface class ReservationsRepository {
  /// GET /reservations?date=YYYY-MM-DD (the outlet business day).
  Future<List<Reservation>> list({required String date});

  /// GET /reservations/availability?date=&partySize=&areaId=
  Future<Availability> availability({
    required String date,
    required int partySize,
    String? areaId,
  });

  /// POST /reservations
  Future<Reservation> create(ReservationDraft draft);

  /// PATCH /reservations/:id. [changes] holds only the fields that changed.
  Future<Reservation> update(String id, Map<String, dynamic> changes);

  /// POST /reservations/:id/confirm
  Future<Reservation> confirm(String id);

  /// POST /reservations/:id/seat `{tableIds?}`
  Future<Reservation> seat(String id, {List<String>? tableIds});

  /// POST /reservations/:id/complete
  Future<Reservation> complete(String id);

  /// POST /reservations/:id/cancel `{reason?, deposit?}`
  Future<Reservation> cancel(String id, {String? reason, String? deposit});

  /// POST /reservations/:id/no-show `{deposit?}`
  Future<Reservation> noShow(String id, {String? deposit});

  /// POST /reservations/:id/deposit `{amount, method, reference?}`
  Future<Reservation> recordDeposit(String id, DepositInput deposit);

  /// POST /reservations/:id/remind
  Future<Reservation> remind(String id);

  /// GET /reservations/config
  Future<ReservationConfig> config();

  /// PUT /reservations/config
  Future<ReservationConfig> saveConfig(ReservationConfig config);

  /// GET /areas (through the floor repository).
  Future<List<FloorArea>> areas();

  /// GET /tables (through the floor repository).
  Future<List<FloorTable>> tables();

  /// GET /orders/:id/reservation-deposit
  Future<OrderReservationDeposit> depositForOrder(String orderId);
}

final reservationsRepositoryProvider = Provider<ReservationsRepository>((ref) {
  if (reservationsMockEnabled) return MockReservationsRepository();
  return HttpReservationsRepository(ref.watch(dioProvider), ref.watch(floorRepositoryProvider));
});

/// Real implementation against the staff API.
class HttpReservationsRepository implements ReservationsRepository {
  HttpReservationsRepository(this._dio, this._floor);

  final Dio _dio;
  final FloorRepository _floor;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  static List<Map<String, dynamic>> _rows(Object? body) =>
      asMaps(body is Map ? body['data'] ?? body['items'] : body);

  Future<Reservation> _post(String path, [Object? data]) => _guard(() async {
        final r = await _dio.post<dynamic>(path, data: data);
        return Reservation.fromJson(asMap(r.data));
      });

  @override
  Future<List<Reservation>> list({required String date}) => _guard(() async {
        final r = await _dio.get<dynamic>('/reservations', queryParameters: {'date': date});
        return [for (final j in _rows(r.data)) Reservation.fromJson(j)];
      });

  @override
  Future<Availability> availability({
    required String date,
    required int partySize,
    String? areaId,
  }) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/reservations/availability', queryParameters: {
          'date': date,
          'partySize': partySize,
          if (areaId != null) 'areaId': areaId,
        });
        return Availability.fromJson(asMap(r.data));
      });

  @override
  Future<Reservation> create(ReservationDraft draft) => _post('/reservations', draft.toJson());

  @override
  Future<Reservation> update(String id, Map<String, dynamic> changes) => _guard(() async {
        final r = await _dio.patch<dynamic>('/reservations/$id', data: changes);
        return Reservation.fromJson(asMap(r.data));
      });

  @override
  Future<Reservation> confirm(String id) => _post('/reservations/$id/confirm');

  @override
  Future<Reservation> seat(String id, {List<String>? tableIds}) => _post(
        '/reservations/$id/seat',
        tableIds == null || tableIds.isEmpty ? <String, dynamic>{} : {'tableIds': tableIds},
      );

  @override
  Future<Reservation> complete(String id) => _post('/reservations/$id/complete');

  @override
  Future<Reservation> cancel(String id, {String? reason, String? deposit}) => _post(
        '/reservations/$id/cancel',
        {
          if (reason != null && reason.isNotEmpty) 'reason': reason,
          if (deposit != null) 'deposit': deposit,
        },
      );

  @override
  Future<Reservation> noShow(String id, {String? deposit}) =>
      _post('/reservations/$id/no-show', {if (deposit != null) 'deposit': deposit});

  @override
  Future<Reservation> recordDeposit(String id, DepositInput deposit) =>
      _post('/reservations/$id/deposit', deposit.toJson());

  @override
  Future<Reservation> remind(String id) => _post('/reservations/$id/remind');

  @override
  Future<ReservationConfig> config() => _guard(() async {
        final r = await _dio.get<dynamic>('/reservations/config');
        return ReservationConfig.fromJson(asMap(r.data));
      });

  @override
  Future<ReservationConfig> saveConfig(ReservationConfig config) => _guard(() async {
        final r = await _dio.put<dynamic>('/reservations/config', data: config.toJson());
        return ReservationConfig.fromJson(asMap(r.data));
      });

  @override
  Future<List<FloorArea>> areas() => _guard(_floor.areas);

  @override
  Future<List<FloorTable>> tables() => _guard(_floor.tables);

  @override
  Future<OrderReservationDeposit> depositForOrder(String orderId) => _guard(() async {
        final r = await _dio.get<dynamic>('/orders/$orderId/reservation-deposit');
        return OrderReservationDeposit.fromJson(asMap(r.data));
      });
}
