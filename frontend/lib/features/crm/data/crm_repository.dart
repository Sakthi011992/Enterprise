import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../pos/data/pos_models.dart';
import 'crm_models.dart';
import 'mock_crm_repository.dart';

/// `--dart-define=CRM_MOCK=true` runs the CRM screens on in-memory data.
const crmMockEnabled = bool.fromEnvironment('CRM_MOCK');

/// Every staff call the CRM screens and the POS customer features make
/// (PLAN 2.2, 2.4 and 2.5). Dio errors come out as [ApiError] with the server
/// `code` (for example `CUSTOMER_EXISTS`).
abstract interface class CrmRepository {
  /// GET /crm/customers
  Future<CrmCustomerPage> customers(CrmCustomerQuery query);

  /// GET /crm/customers/lookup?phone=. Null when there is no such customer.
  Future<CrmCustomer?> lookup(String phone);

  /// POST /crm/customers
  Future<CrmCustomer> create(CrmCustomerInput input);

  /// PATCH /crm/customers/:id
  Future<CrmCustomer> update(String id, CrmCustomerInput input);

  /// GET /crm/customers/:id
  Future<CrmCustomerDetail> detail(String id);

  /// GET /crm/customers/:id/ledger
  Future<List<CrmLedgerEntry>> ledger(String id);

  /// POST /crm/customers/:id/points
  Future<CrmCustomer> adjustPoints(String id, {required int points, required String reason});

  /// POST /crm/customers/:id/erase `{confirm: "ERASE"}`
  Future<CrmCustomer> erase(String id);

  /// POST /crm/customers/import (multipart `file`)
  Future<CrmImportResult> importCsv(List<int> bytes, {String filename = 'customers.csv'});

  /// GET /crm/config
  Future<CrmConfig> config();

  /// PUT /crm/config
  Future<CrmConfig> saveConfig(CrmConfig config);

  /// PUT /orders/:id/customer. A null [customerId] removes the customer.
  Future<OrderView> setOrderCustomer(String orderId, String? customerId);

  /// GET /orders/:id/loyalty
  Future<OrderLoyalty> orderLoyalty(String orderId);

  /// GET /orders/:id/reservation-deposit
  Future<ReservationDeposit> reservationDeposit(String orderId);

  /// GET /reservations?date=&status=UNCONFIRMED: only the count is used (nav badge).
  Future<int> unconfirmedToday();
}

final crmRepositoryProvider = Provider<CrmRepository>((ref) {
  if (crmMockEnabled) return MockCrmRepository();
  return HttpCrmRepository(ref.watch(dioProvider));
});

/// Real implementation against the staff API.
class HttpCrmRepository implements CrmRepository {
  HttpCrmRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  Future<CrmCustomer> _customer(Future<Response<dynamic>> Function() call) => _guard(() async {
        final r = await call();
        return CrmCustomer.fromJson(asMap(r.data));
      });

  @override
  Future<CrmCustomerPage> customers(CrmCustomerQuery query) => _guard(() async {
        final r = await _dio.get<dynamic>('/crm/customers', queryParameters: query.toQuery());
        return CrmCustomerPage.fromJson(asMap(r.data));
      });

  @override
  Future<CrmCustomer?> lookup(String phone) async {
    try {
      final r = await _dio.get<dynamic>('/crm/customers/lookup', queryParameters: {'phone': phone});
      return CrmCustomer.fromJson(asMap(r.data));
    } on DioException catch (e) {
      final err = ApiError.fromDio(e);
      if (err.code == 'CUSTOMER_NOT_FOUND') return null;
      throw err;
    }
  }

  @override
  Future<CrmCustomer> create(CrmCustomerInput input) =>
      _customer(() => _dio.post<dynamic>('/crm/customers', data: input.toJson()));

  @override
  Future<CrmCustomer> update(String id, CrmCustomerInput input) =>
      _customer(() => _dio.patch<dynamic>('/crm/customers/$id', data: input.toJson()));

  @override
  Future<CrmCustomerDetail> detail(String id) => _guard(() async {
        final r = await _dio.get<dynamic>('/crm/customers/$id');
        return CrmCustomerDetail.fromJson(asMap(r.data));
      });

  @override
  Future<List<CrmLedgerEntry>> ledger(String id) => _guard(() async {
        final r = await _dio.get<dynamic>('/crm/customers/$id/ledger');
        final body = r.data;
        return [for (final j in asMaps(body is Map ? body['data'] : body)) CrmLedgerEntry.fromJson(j)];
      });

  @override
  Future<CrmCustomer> adjustPoints(String id, {required int points, required String reason}) =>
      _customer(() => _dio.post<dynamic>(
            '/crm/customers/$id/points',
            data: {'points': points, 'reason': reason},
          ));

  @override
  Future<CrmCustomer> erase(String id) =>
      _customer(() => _dio.post<dynamic>('/crm/customers/$id/erase', data: {'confirm': 'ERASE'}));

  @override
  Future<CrmImportResult> importCsv(List<int> bytes, {String filename = 'customers.csv'}) =>
      _guard(() async {
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(bytes, filename: filename),
        });
        final r = await _dio.post<dynamic>('/crm/customers/import', data: form);
        return CrmImportResult.fromJson(asMap(r.data));
      });

  @override
  Future<CrmConfig> config() => _guard(() async {
        final r = await _dio.get<dynamic>('/crm/config');
        return CrmConfig.fromJson(asMap(r.data));
      });

  @override
  Future<CrmConfig> saveConfig(CrmConfig config) => _guard(() async {
        final r = await _dio.put<dynamic>('/crm/config', data: config.toJson());
        return CrmConfig.fromJson(asMap(r.data));
      });

  @override
  Future<OrderView> setOrderCustomer(String orderId, String? customerId) => _guard(() async {
        final r = await _dio.put<dynamic>('/orders/$orderId/customer', data: {'customerId': customerId});
        return OrderView.fromJson(asMap(r.data));
      });

  @override
  Future<OrderLoyalty> orderLoyalty(String orderId) => _guard(() async {
        final r = await _dio.get<dynamic>('/orders/$orderId/loyalty');
        return OrderLoyalty.fromJson(asMap(r.data));
      });

  @override
  Future<ReservationDeposit> reservationDeposit(String orderId) => _guard(() async {
        final r = await _dio.get<dynamic>('/orders/$orderId/reservation-deposit');
        return ReservationDeposit.fromJson(asMap(r.data));
      });

  @override
  Future<int> unconfirmedToday() => _guard(() async {
        final r = await _dio.get<dynamic>('/reservations', queryParameters: {
          'date': todayWire(),
          'status': 'UNCONFIRMED',
        });
        final body = r.data;
        return asMaps(body is Map ? body['data'] : body).length;
      });
}

/// Today's local date as `YYYY-MM-DD`.
String todayWire([DateTime? now]) {
  final d = now ?? DateTime.now();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// UTF-8 bytes of CSV text, for [CrmRepository.importCsv].
List<int> csvBytes(String text) => utf8.encode(text);
