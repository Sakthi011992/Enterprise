import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/files/pick_file.dart';
import '../../../core/providers.dart';
import '../../pos/data/pos_models.dart';
import '../../reports/data/day_close_repository.dart';
import 'accounting_models.dart';
import 'gst_models.dart';
import 'mock_accounting_repository.dart';

/// `--dart-define=ACCOUNTING_MOCK=true` runs the accounting screens on
/// in-memory data with the design board's figures.
const accountingMockEnabled = bool.fromEnvironment('ACCOUNTING_MOCK');

/// Every call of the Day close, Expenses, Payables and Receivables tabs, the
/// X-report, the POS house-account option and Cash in / out (PLAN 2.6 to 2.8).
/// Dio errors come out as [ApiError] with the server `code`
/// (for example `DAY_LOCKED`).
abstract interface class AccountingRepository {
  /// GET /day-close/z-preview?date=. A null [date] means today's business date.
  Future<ZPreview> zPreview({String? date});

  /// POST /day-close/z-lock
  Future<ZPreview> zLock(ZLockInput input);

  /// GET /reports/gst-summary?month=2026-11: output GST by tax class.
  Future<GstSummary> gstSummary(String month);

  /// GET /accounting/config: expense categories, tolerance and the PIN rule.
  Future<AccountingBasics> basics();

  /// GET /reports/x: the live shift totals (existing endpoint).
  Future<DaySummary> xReport();

  /// GET /accounting/expenses
  Future<ExpensePage> expenses(ExpenseQuery query);

  /// POST /accounting/expenses
  Future<AccExpense> createExpense(ExpenseInput input);

  /// PATCH /accounting/expenses/:id
  Future<AccExpense> updateExpense(String id, ExpenseInput input);

  /// DELETE /accounting/expenses/:id
  Future<void> deleteExpense(String id);

  /// POST /stock/uploads (multipart `file`), the same upload the GRN invoice
  /// photo uses. Returns the stored URL.
  Future<String> uploadReceipt(PickedFileData file);

  /// GET /accounting/bills
  Future<BillList> bills({String? status});

  /// GET /accounting/bills/:id
  Future<BillDetail> bill(String id);

  /// PATCH /accounting/bills/:id
  Future<AccBill> updateBill(String id, BillEdit edit);

  /// POST /accounting/vendor-payments
  Future<VendorPaymentResult> payVendor(VendorPaymentInput input);

  /// GET /accounting/house-accounts
  Future<List<HouseAccount>> houseAccounts();

  /// GET /accounting/house-accounts/:customerId/statement
  Future<HouseStatement> houseStatement(String customerId, {String? from, String? to});

  /// POST /accounting/house-accounts/:customerId/settlements
  Future<void> settleHouse(String customerId, SettlementInput input);

  /// PUT /crm/customers/:id/house-account
  Future<void> setHouseAccount(String customerId, {required bool enabled, String? creditLimit});

  /// POST /accounting/cash-movements
  Future<void> createCashMovement(CashMovementInput input);

  /// The customer's house account for the Pay screen, or null when there is none.
  Future<HouseAccountInfo?> houseAccountFor(String customerId);
}

final accountingRepositoryProvider = Provider<AccountingRepository>((ref) {
  if (accountingMockEnabled) return MockAccountingRepository();
  return HttpAccountingRepository(ref.watch(dioProvider));
});

/// Real implementation against the staff API.
class HttpAccountingRepository implements AccountingRepository {
  HttpAccountingRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<ZPreview> zPreview({String? date}) => _guard(() async {
        final r = await _dio.get<dynamic>(
          '/day-close/z-preview',
          queryParameters: {if (date != null) 'date': date},
        );
        return ZPreview.fromJson(asMap(r.data));
      });

  @override
  Future<GstSummary> gstSummary(String month) => _guard(() async {
        final r = await _dio.get<dynamic>('/reports/gst-summary', queryParameters: {'month': month});
        return GstSummary.fromJson(asMap(r.data));
      });

  @override
  Future<ZPreview> zLock(ZLockInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/day-close/z-lock', data: input.toJson());
        final body = asMap(r.data);
        // The lock may answer with the saved Z; the screen reloads the preview anyway.
        // `warnings` carries ledger warnings such as UNBALANCED_TO_SUSPENSE.
        if (body.containsKey('rows')) return ZPreview.fromJson(body);
        return ZPreview(date: input.date, status: 'LOCKED', warnings: asStrings(body['warnings']));
      });

  @override
  Future<AccountingBasics> basics() => _guard(() async {
        final r = await _dio.get<dynamic>('/accounting/config');
        return AccountingBasics.fromJson(asMap(r.data));
      });

  @override
  Future<DaySummary> xReport() => _guard(() async {
        final r = await _dio.get<dynamic>('/reports/x');
        return DaySummary.fromJson(asMap(r.data));
      });

  @override
  Future<ExpensePage> expenses(ExpenseQuery query) => _guard(() async {
        final r = await _dio.get<dynamic>('/accounting/expenses', queryParameters: query.toQuery());
        return ExpensePage.fromJson(asMap(r.data));
      });

  @override
  Future<AccExpense> createExpense(ExpenseInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/accounting/expenses', data: input.toJson());
        return AccExpense.fromJson(asMap(r.data));
      });

  @override
  Future<AccExpense> updateExpense(String id, ExpenseInput input) => _guard(() async {
        final r = await _dio.patch<dynamic>('/accounting/expenses/$id', data: input.toJson());
        return AccExpense.fromJson(asMap(r.data));
      });

  @override
  Future<void> deleteExpense(String id) => _guard(() async {
        await _dio.delete<dynamic>('/accounting/expenses/$id');
      });

  @override
  Future<String> uploadReceipt(PickedFileData file) => _guard(() async {
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(file.bytes, filename: file.name),
        });
        final r = await _dio.post<dynamic>('/stock/uploads', data: form);
        return readString(asMap(r.data), 'url');
      });

  @override
  Future<BillList> bills({String? status}) => _guard(() async {
        final r = await _dio.get<dynamic>(
          '/accounting/bills',
          queryParameters: {if (status != null && status.isNotEmpty) 'status': status},
        );
        return BillList.fromJson(asMap(r.data));
      });

  @override
  Future<BillDetail> bill(String id) => _guard(() async {
        final r = await _dio.get<dynamic>('/accounting/bills/$id');
        return BillDetail.fromJson(asMap(r.data));
      });

  @override
  Future<AccBill> updateBill(String id, BillEdit edit) => _guard(() async {
        final r = await _dio.patch<dynamic>('/accounting/bills/$id', data: edit.toJson());
        return AccBill.fromJson(asMap(r.data));
      });

  @override
  Future<VendorPaymentResult> payVendor(VendorPaymentInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/accounting/vendor-payments', data: input.toJson());
        return VendorPaymentResult.fromJson(asMap(r.data));
      });

  @override
  Future<List<HouseAccount>> houseAccounts() => _guard(() async {
        final r = await _dio.get<dynamic>('/accounting/house-accounts');
        final body = r.data;
        return [for (final j in asMaps(body is Map ? body['data'] : body)) HouseAccount.fromJson(j)];
      });

  @override
  Future<HouseStatement> houseStatement(String customerId, {String? from, String? to}) => _guard(() async {
        final r = await _dio.get<dynamic>(
          '/accounting/house-accounts/$customerId/statement',
          queryParameters: {
            if (from != null) 'from': from,
            if (to != null) 'to': to,
          },
        );
        final s = HouseStatement.fromJson(asMap(r.data));
        return s.customerId.isEmpty
            ? HouseStatement(
                customerId: customerId,
                name: s.name,
                entries: s.entries,
                closingBalance: s.closingBalance,
              )
            : s;
      });

  @override
  Future<void> settleHouse(String customerId, SettlementInput input) => _guard(() async {
        await _dio.post<dynamic>('/accounting/house-accounts/$customerId/settlements', data: input.toJson());
      });

  @override
  Future<void> setHouseAccount(String customerId, {required bool enabled, String? creditLimit}) =>
      _guard(() async {
        await _dio.put<dynamic>(
          '/crm/customers/$customerId/house-account',
          data: {'enabled': enabled, 'creditLimit': creditLimit},
        );
      });

  @override
  Future<void> createCashMovement(CashMovementInput input) => _guard(() async {
        await _dio.post<dynamic>('/accounting/cash-movements', data: input.toJson());
      });

  @override
  Future<HouseAccountInfo?> houseAccountFor(String customerId) async {
    // A cashier (receivables LIMITED) may not read the list; no answer means no option.
    try {
      final all = await houseAccounts();
      for (final a in all) {
        if (a.customerId == customerId) return HouseAccountInfo.fromAccount(a);
      }
      return null;
    } on ApiError {
      return null;
    }
  }
}
