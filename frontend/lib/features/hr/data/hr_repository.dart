import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';
import '../../pos/data/pos_models.dart';
import 'hr_models.dart';
import 'mock_hr_repository.dart';

/// `--dart-define=HR_MOCK=true` runs the Staff & shifts screens on in-memory
/// data with the design board's people and figures.
const hrMockEnabled = bool.fromEnvironment('HR_MOCK');

/// Every call of the Staff & shifts screens and `/settings/hr` (PLAN 2.2, 2.4
/// and 2.5). Dio errors come out as [ApiError] with the server `code`
/// (for example `SHIFT_OVERLAP`).
abstract interface class HrRepository {
  /// GET /hr/config
  Future<HrConfig> config();

  /// PUT /hr/config
  Future<HrConfig> saveConfig(HrConfig config);

  /// GET /hr/staff
  Future<List<HrStaffProfile>> staff();

  /// POST /hr/staff
  Future<HrStaffProfile> createStaff(HrStaffInput input);

  /// PATCH /hr/staff/:id
  Future<HrStaffProfile> updateStaff(String id, HrStaffInput input);

  /// GET /users: people who may get a staff profile.
  Future<List<HrUserOption>> users();

  /// GET /hr/stations
  Future<List<HrStation>> stations();

  /// POST /hr/stations
  Future<HrStation> createStation(String name);

  /// PATCH /hr/stations/:id
  Future<HrStation> updateStation(String id, {String? name, bool? active});

  /// GET /hr/shift-templates
  Future<List<HrShiftTemplate>> templates();

  /// POST /hr/shift-templates
  Future<HrShiftTemplate> createTemplate(HrTemplateInput input);

  /// PATCH /hr/shift-templates/:id
  Future<HrShiftTemplate> updateTemplate(String id, HrTemplateInput input);

  /// GET /hr/roster?weekStart=
  Future<HrRoster> roster(String weekStart);

  /// POST /hr/shifts
  Future<HrShift> createShift(HrShiftInput input);

  /// PATCH /hr/shifts/:id
  Future<HrShift> updateShift(String id, HrShiftInput input);

  /// DELETE /hr/shifts/:id
  Future<void> deleteShift(String id);

  /// POST /hr/roster/copy-week
  Future<HrCopyResult> copyWeek({required String fromWeekStart, required String toWeekStart});

  /// POST /hr/roster/publish
  Future<HrPublishResult> publish(String weekStart);

  /// GET /hr/cover?shiftId=
  Future<List<HrCoverCandidate>> cover(String shiftId);

  /// GET /hr/leave
  Future<List<HrLeaveRequest>> leave({String? status, String? from, String? to});

  /// POST /hr/leave/:id/approve
  Future<HrLeaveDecision> approveLeave(String id);

  /// POST /hr/leave/:id/decline
  Future<HrLeaveRequest> declineLeave(String id);

  /// GET /hr/leave/balances
  Future<List<HrLeaveBalance>> leaveBalances();

  /// PATCH /hr/leave/balances/:staffId
  Future<void> adjustBalance(String staffId, {required String typeKey, required double adjusted, required String reason});

  /// GET /hr/swaps
  Future<List<HrSwap>> swaps();

  /// POST /hr/swaps/:id/approve
  Future<void> approveSwap(String id);

  /// POST /hr/swaps/:id/decline
  Future<void> declineSwap(String id);

  /// GET /hr/attendance/today
  Future<List<HrAttendanceRow>> attendanceToday();

  /// GET /hr/attendance?from=&to=&staffId=
  Future<List<HrAttendanceDay>> attendance({required String from, required String to, String? staffId});

  /// POST /hr/attendance/events
  Future<void> addEvent({required String staffId, required String type, required DateTime at, required String reason});

  /// PATCH /hr/attendance/events/:id
  Future<void> editEvent(String id, {required DateTime at, required String reason});

  /// POST /hr/attendance/mark-leave
  Future<void> markLeave({required String staffId, required String date, required String typeKey});

  /// GET /hr/tips?weekStart=
  Future<HrTipPool> tips(String weekStart);

  /// PUT /hr/tips/:weekStart
  Future<HrTipPool> saveTips(String weekStart, {String? method, List<HrTipAdjustment>? adjustments});

  /// POST /hr/tips/:weekStart/lock
  Future<HrTipPool> lockTips(String weekStart);

  /// GET /hr/payroll/preview
  Future<HrPayrollPreview> payrollPreview({required String from, required String to, List<String> outletIds = const []});

  /// GET /hr/payroll/export
  Future<HrFile> payrollExport({
    required String from,
    required String to,
    required String format,
    List<String> outletIds = const [],
  });
}

final hrRepositoryProvider = Provider<HrRepository>((ref) {
  if (hrMockEnabled) return MockHrRepository();
  return HttpHrRepository(ref.watch(dioProvider));
});

/// Real implementation against the staff API.
class HttpHrRepository implements HrRepository {
  HttpHrRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// A list body: a bare array, or `{data: [...]}` / `{items: [...]}`.
  static List<Map<String, dynamic>> _rows(Object? body, [String key = 'data']) {
    if (body is Map) return asMaps(body[key] ?? body['items']);
    return asMaps(body);
  }

  /// An error whose body arrived as bytes (a file download): decode the JSON so
  /// the `code` (for example `PAYROLL_BLOCKED`) survives.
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
  Future<HrConfig> config() => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/config');
        return HrConfig.fromJson(asMap(r.data));
      });

  @override
  Future<HrConfig> saveConfig(HrConfig config) => _guard(() async {
        final r = await _dio.put<dynamic>('/hr/config', data: config.toJson());
        return HrConfig.fromJson(asMap(r.data));
      });

  @override
  Future<List<HrStaffProfile>> staff() => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/staff');
        return [for (final j in _rows(r.data)) HrStaffProfile.fromJson(j)];
      });

  @override
  Future<HrStaffProfile> createStaff(HrStaffInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/staff', data: input.toJson());
        return HrStaffProfile.fromJson(asMap(r.data));
      });

  @override
  Future<HrStaffProfile> updateStaff(String id, HrStaffInput input) => _guard(() async {
        final r = await _dio.patch<dynamic>('/hr/staff/$id', data: input.toJson());
        return HrStaffProfile.fromJson(asMap(r.data));
      });

  @override
  Future<List<HrUserOption>> users() => _guard(() async {
        final r = await _dio.get<dynamic>('/users', queryParameters: {'limit': 100});
        return [for (final j in _rows(r.data)) HrUserOption.fromJson(j)];
      });

  @override
  Future<List<HrStation>> stations() => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/stations');
        return [for (final j in _rows(r.data)) HrStation.fromJson(j)];
      });

  @override
  Future<HrStation> createStation(String name) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/stations', data: {'name': name});
        return HrStation.fromJson(asMap(r.data));
      });

  @override
  Future<HrStation> updateStation(String id, {String? name, bool? active}) => _guard(() async {
        final r = await _dio.patch<dynamic>('/hr/stations/$id', data: {
          if (name != null) 'name': name,
          if (active != null) 'active': active,
        });
        return HrStation.fromJson(asMap(r.data));
      });

  @override
  Future<List<HrShiftTemplate>> templates() => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/shift-templates');
        return [for (final j in _rows(r.data)) HrShiftTemplate.fromJson(j)];
      });

  @override
  Future<HrShiftTemplate> createTemplate(HrTemplateInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/shift-templates', data: input.toJson());
        return HrShiftTemplate.fromJson(asMap(r.data));
      });

  @override
  Future<HrShiftTemplate> updateTemplate(String id, HrTemplateInput input) => _guard(() async {
        final r = await _dio.patch<dynamic>('/hr/shift-templates/$id', data: input.toJson());
        return HrShiftTemplate.fromJson(asMap(r.data));
      });

  @override
  Future<HrRoster> roster(String weekStart) => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/roster', queryParameters: {'weekStart': weekStart});
        return HrRoster.fromJson(asMap(r.data));
      });

  @override
  Future<HrShift> createShift(HrShiftInput input) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/shifts', data: input.toJson());
        return HrShift.fromJson(asMap(r.data));
      });

  @override
  Future<HrShift> updateShift(String id, HrShiftInput input) => _guard(() async {
        final r = await _dio.patch<dynamic>('/hr/shifts/$id', data: input.toJson());
        return HrShift.fromJson(asMap(r.data));
      });

  @override
  Future<void> deleteShift(String id) => _guard(() async {
        await _dio.delete<dynamic>('/hr/shifts/$id');
      });

  @override
  Future<HrCopyResult> copyWeek({required String fromWeekStart, required String toWeekStart}) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/roster/copy-week', data: {
          'fromWeekStart': fromWeekStart,
          'toWeekStart': toWeekStart,
        });
        return HrCopyResult.fromJson(asMap(r.data));
      });

  @override
  Future<HrPublishResult> publish(String weekStart) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/roster/publish', data: {'weekStart': weekStart});
        return HrPublishResult.fromJson(asMap(r.data));
      });

  @override
  Future<List<HrCoverCandidate>> cover(String shiftId) => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/cover', queryParameters: {'shiftId': shiftId});
        return [for (final j in _rows(r.data)) HrCoverCandidate.fromJson(j)];
      });

  @override
  Future<List<HrLeaveRequest>> leave({String? status, String? from, String? to}) => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/leave', queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          if (from != null) 'from': from,
          if (to != null) 'to': to,
        });
        return [for (final j in _rows(r.data)) HrLeaveRequest.fromJson(j)];
      });

  @override
  Future<HrLeaveDecision> approveLeave(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/leave/$id/approve');
        return HrLeaveDecision.fromJson(asMap(r.data));
      });

  @override
  Future<HrLeaveRequest> declineLeave(String id) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/leave/$id/decline');
        return HrLeaveRequest.fromJson(asMap(r.data));
      });

  @override
  Future<List<HrLeaveBalance>> leaveBalances() => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/leave/balances');
        return [for (final j in _rows(r.data)) HrLeaveBalance.fromJson(j)];
      });

  @override
  Future<void> adjustBalance(String staffId,
          {required String typeKey, required double adjusted, required String reason}) =>
      _guard(() async {
        await _dio.patch<dynamic>('/hr/leave/balances/$staffId',
            data: {'typeKey': typeKey, 'adjusted': adjusted, 'reason': reason});
      });

  @override
  Future<List<HrSwap>> swaps() => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/swaps');
        return [for (final j in _rows(r.data)) HrSwap.fromJson(j)];
      });

  @override
  Future<void> approveSwap(String id) => _guard(() async {
        await _dio.post<dynamic>('/hr/swaps/$id/approve');
      });

  @override
  Future<void> declineSwap(String id) => _guard(() async {
        await _dio.post<dynamic>('/hr/swaps/$id/decline');
      });

  @override
  Future<List<HrAttendanceRow>> attendanceToday() => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/attendance/today');
        return [for (final j in _rows(r.data)) HrAttendanceRow.fromJson(j)];
      });

  @override
  Future<List<HrAttendanceDay>> attendance({required String from, required String to, String? staffId}) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/hr/attendance', queryParameters: {
          'from': from,
          'to': to,
          if (staffId != null && staffId.isNotEmpty) 'staffId': staffId,
        });
        return [for (final j in _rows(r.data, 'days')) HrAttendanceDay.fromJson(j)];
      });

  @override
  Future<void> addEvent({required String staffId, required String type, required DateTime at, required String reason}) =>
      _guard(() async {
        await _dio.post<dynamic>('/hr/attendance/events', data: {
          'staffId': staffId,
          'type': type,
          'at': at.toUtc().toIso8601String(),
          'reason': reason,
        });
      });

  @override
  Future<void> editEvent(String id, {required DateTime at, required String reason}) => _guard(() async {
        await _dio.patch<dynamic>('/hr/attendance/events/$id',
            data: {'at': at.toUtc().toIso8601String(), 'reason': reason});
      });

  @override
  Future<void> markLeave({required String staffId, required String date, required String typeKey}) =>
      _guard(() async {
        await _dio.post<dynamic>('/hr/attendance/mark-leave',
            data: {'staffId': staffId, 'date': date, 'typeKey': typeKey});
      });

  @override
  Future<HrTipPool> tips(String weekStart) => _guard(() async {
        final r = await _dio.get<dynamic>('/hr/tips', queryParameters: {'weekStart': weekStart});
        return HrTipPool.fromJson(asMap(r.data));
      });

  @override
  Future<HrTipPool> saveTips(String weekStart, {String? method, List<HrTipAdjustment>? adjustments}) =>
      _guard(() async {
        final r = await _dio.put<dynamic>('/hr/tips/$weekStart', data: {
          if (method != null) 'method': method,
          if (adjustments != null) 'adjustments': [for (final a in adjustments) a.toJson()],
        });
        return HrTipPool.fromJson(asMap(r.data));
      });

  @override
  Future<HrTipPool> lockTips(String weekStart) => _guard(() async {
        final r = await _dio.post<dynamic>('/hr/tips/$weekStart/lock');
        return HrTipPool.fromJson(asMap(r.data));
      });

  @override
  Future<HrPayrollPreview> payrollPreview({required String from, required String to, List<String> outletIds = const []}) =>
      _guard(() async {
        final r = await _dio.get<dynamic>('/hr/payroll/preview', queryParameters: {
          'from': from,
          'to': to,
          if (outletIds.isNotEmpty) 'outletIds': outletIds.join(','),
        });
        return HrPayrollPreview.fromJson(asMap(r.data));
      });

  @override
  Future<HrFile> payrollExport({
    required String from,
    required String to,
    required String format,
    List<String> outletIds = const [],
  }) =>
      _guard(() async {
        final Response<List<int>> r;
        try {
          r = await _dio.get<List<int>>(
            '/hr/payroll/export',
            queryParameters: {
              'from': from,
              'to': to,
              'format': format,
              if (outletIds.isNotEmpty) 'outletIds': outletIds.join(','),
            },
            options: Options(responseType: ResponseType.bytes),
          );
        } on DioException catch (e) {
          throw _bytesError(e);
        }
        final disposition = r.headers.value('content-disposition') ?? '';
        final named = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition)?.group(1);
        final ext = format == HrExportFormat.xlsx ? 'xlsx' : 'csv';
        return HrFile(
          bytes: r.data ?? const <int>[],
          filename: named ?? 'payroll-$format-$from-$to.$ext',
          mimeType: r.headers.value('content-type') ?? 'application/octet-stream',
        );
      });
}
