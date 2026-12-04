/// Staff app data (Phase 8, H-E): `GET /hr/me`, leave and swap requests, the
/// colleague picker and `POST /hr/clock` (PLAN 2.4 self-service and 2.5).
///
/// Models, the repository (interface, Http and Mock) and the providers live in
/// this one file. Dates are `YYYY-MM-DD` strings, money keeps the wire form,
/// instants are parsed to local time. Every `fromJson` tolerates missing keys
/// and numbers sent as strings.
/// `--dart-define=HR_MOCK=true` runs the screens on Meera's board data.
library;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/providers.dart';

const myHrMockEnabled = bool.fromEnvironment('HR_MOCK');

// --- Constants --------------------------------------------------------------

/// `POST /hr/clock` actions.
abstract final class ClockAction {
  static const clockIn = 'IN';
  static const breakStart = 'BREAK_START';
  static const breakEnd = 'BREAK_END';
  static const clockOut = 'OUT';
  static const all = [clockIn, breakStart, breakEnd, clockOut];
}

/// Attendance status words from `attendanceStatus` (hr-math).
abstract final class AttendanceStatuses {
  static const scheduled = 'SCHEDULED';
  static const onShift = 'ON_SHIFT';
  static const onBreak = 'ON_BREAK';
  static const late = 'LATE';
  static const absent = 'ABSENT';
  static const done = 'DONE';
  static const missingClockOut = 'MISSING_CLOCK_OUT';
  static const onLeave = 'ON_LEAVE';
}

abstract final class SwapStatuses {
  static const offered = 'OFFERED';
  static const accepted = 'ACCEPTED';
  static const approved = 'APPROVED';
  static const declined = 'DECLINED';
  static const cancelled = 'CANCELLED';
}

abstract final class LeaveStatuses {
  static const pending = 'PENDING';
  static const approved = 'APPROVED';
  static const declined = 'DECLINED';
  static const cancelled = 'CANCELLED';
}

// --- Parsing helpers --------------------------------------------------------

double _num(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

int _int(Object? v) => _num(v).round();

String _str(Object? v) => v?.toString() ?? '';

String? _strOrNull(Object? v) {
  final s = v?.toString();
  return (s == null || s.isEmpty) ? null : s;
}

/// `YYYY-MM-DD` from an ISO date or timestamp. Empty when it is not one.
String hrWireDate(Object? v) {
  final m = RegExp(r'^\d{4}-\d{2}-\d{2}').firstMatch(_str(v));
  return m == null ? '' : m.group(0)!;
}

/// `YYYY-MM-DD` for a local date.
String hrDateToWire(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Local midnight for a wire date, or null.
DateTime? hrWireToDate(String? wire) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(wire ?? '');
  if (m == null) return null;
  return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
}

DateTime? _instant(Object? v) {
  final s = _strOrNull(v);
  return s == null ? null : DateTime.tryParse(s)?.toLocal();
}

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(Object? v) =>
    v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];

// --- Models -----------------------------------------------------------------

class MyStaff {
  const MyStaff({
    required this.id,
    this.userId = '',
    required this.name,
    this.roleKey = '',
    this.designation,
  });

  final String id;
  final String userId;
  final String name;
  final String roleKey;
  final String? designation;

  factory MyStaff.fromJson(Map<String, dynamic> j) => MyStaff(
        id: _str(j['id']),
        userId: _str(j['userId']),
        name: _str(j['name']),
        roleKey: _str(j['roleKey']),
        designation: _strOrNull(j['designation']),
      );
}

/// A rostered shift as `ShiftView` (PLAN 2.4), the keys the app uses.
class MyShift {
  const MyShift({
    required this.id,
    required this.date,
    required this.startTime,
    required this.endTime,
    this.overnight = false,
    this.templateName,
    this.stationName,
    this.breakMinutes = 0,
    this.note,
    this.status = 'PUBLISHED',
    this.minutes = 0,
    this.staffName,
  });

  final String id;

  /// Outlet-local day the shift belongs to (`YYYY-MM-DD`).
  final String date;

  /// Outlet-local `HH:mm`.
  final String startTime;
  final String endTime;
  final bool overnight;
  final String? templateName;
  final String? stationName;
  final int breakMinutes;
  final String? note;
  final String status;
  final int minutes;

  /// Holder of the shift, when the server sends it (incoming offers).
  final String? staffName;

  factory MyShift.fromJson(Map<String, dynamic> j) => MyShift(
        id: _str(j['id']),
        date: hrWireDate(j['date']),
        startTime: _str(j['startTime']),
        endTime: _str(j['endTime']),
        overnight: j['overnight'] == true,
        templateName: _strOrNull(_map(j['template'])['name']),
        stationName: _strOrNull(_map(j['station'])['name']),
        breakMinutes: _int(j['breakMinutes']),
        note: _strOrNull(j['note']),
        status: _strOrNull(j['status']) ?? 'PUBLISHED',
        minutes: _int(j['minutes']),
        staffName: _strOrNull(_map(j['staff'])['name']),
      );
}

class MyToday {
  const MyToday({
    this.shift,
    this.status = AttendanceStatuses.scheduled,
    this.clockedInAt,
    this.onBreak = false,
    this.lateMinutes = 0,
  });

  final MyShift? shift;
  final String status;
  final DateTime? clockedInAt;
  final bool onBreak;
  final int lateMinutes;

  factory MyToday.fromJson(Map<String, dynamic> j) {
    final rawShift = j['shift'];
    // `status` is a word, or `{status, lateMinutes}` like attendanceStatus.
    final rawStatus = j['status'];
    final status = rawStatus is Map ? _str(rawStatus['status']) : _str(rawStatus);
    final late = rawStatus is Map ? rawStatus['lateMinutes'] : j['lateMinutes'];
    return MyToday(
      shift: rawShift is Map ? MyShift.fromJson(Map<String, dynamic>.from(rawShift)) : null,
      status: status.isEmpty ? AttendanceStatuses.scheduled : status,
      clockedInAt: _instant(j['clockedInAt']),
      onBreak: j['onBreak'] == true,
      lateMinutes: _int(late),
    );
  }
}

class MyLeaveBalance {
  const MyLeaveBalance({
    required this.typeKey,
    required this.name,
    required this.available,
    this.entitled = 0,
    this.paid = true,
  });

  final String typeKey;
  final String name;

  /// Days that can still be requested.
  final double available;
  final double entitled;

  /// Unpaid types skip the balance check (server rule).
  final bool paid;

  factory MyLeaveBalance.fromJson(Map<String, dynamic> j) {
    final entitled = _num(j['entitled']);
    final adjusted = _num(j['adjusted']);
    final key = _str(j['typeKey']);
    return MyLeaveBalance(
      typeKey: key,
      name: _strOrNull(j['name']) ?? key,
      available: j['available'] != null ? _num(j['available']) : entitled + adjusted,
      entitled: entitled,
      paid: j['paid'] != false,
    );
  }
}

class MyLeaveRequest {
  const MyLeaveRequest({
    required this.id,
    required this.typeKey,
    required this.fromDate,
    required this.toDate,
    required this.days,
    this.status = LeaveStatuses.pending,
  });

  final String id;
  final String typeKey;
  final String fromDate;
  final String toDate;
  final double days;
  final String status;

  factory MyLeaveRequest.fromJson(Map<String, dynamic> j) => MyLeaveRequest(
        id: _str(j['id']),
        typeKey: _str(j['typeKey']),
        fromDate: hrWireDate(j['fromDate']),
        toDate: hrWireDate(j['toDate']),
        days: _num(j['days']),
        status: _strOrNull(j['status']) ?? LeaveStatuses.pending,
      );
}

class MySwap {
  const MySwap({
    required this.id,
    required this.shiftId,
    required this.fromStaffId,
    required this.toStaffId,
    this.status = SwapStatuses.offered,
    this.note,
    this.shift,
    this.fromName,
    this.toName,
  });

  final String id;
  final String shiftId;
  final String fromStaffId;
  final String toStaffId;
  final String status;
  final String? note;

  /// The shift on offer, when the server embeds it.
  final MyShift? shift;
  final String? fromName;
  final String? toName;

  /// Still open: the colleague has not answered, or the manager has not.
  bool get isOpen => status == SwapStatuses.offered || status == SwapStatuses.accepted;

  factory MySwap.fromJson(Map<String, dynamic> j) {
    final rawShift = j['shift'];
    return MySwap(
      id: _str(j['id']),
      shiftId: _str(j['shiftId']),
      fromStaffId: _str(j['fromStaffId']),
      toStaffId: _str(j['toStaffId']),
      status: _strOrNull(j['status']) ?? SwapStatuses.offered,
      note: _strOrNull(j['note']),
      shift: rawShift is Map ? MyShift.fromJson(Map<String, dynamic>.from(rawShift)) : null,
      fromName: _strOrNull(_map(j['from'])['name']) ?? _strOrNull(j['fromName']),
      toName: _strOrNull(_map(j['to'])['name']) ?? _strOrNull(j['toName']),
    );
  }
}

/// `GET /hr/me`.
class MyHr {
  const MyHr({
    required this.staff,
    this.today = const MyToday(),
    this.upcoming = const [],
    this.tipsThisWeek = '0.00',
    this.balances = const [],
    this.pendingLeave = const [],
    this.swaps = const [],
  });

  final MyStaff staff;
  final MyToday today;
  final List<MyShift> upcoming;

  /// Rupees, wire form.
  final String tipsThisWeek;
  final List<MyLeaveBalance> balances;
  final List<MyLeaveRequest> pendingLeave;
  final List<MySwap> swaps;

  /// The open swap on [shiftId] that this member offered, or null.
  MySwap? openSwapFor(String shiftId) {
    for (final s in swaps) {
      if (s.shiftId == shiftId && s.fromStaffId == staff.id && s.isOpen) return s;
    }
    return null;
  }

  /// Offers from colleagues waiting for this member's answer.
  List<MySwap> get incomingOffers => [
        for (final s in swaps)
          if (s.toStaffId == staff.id && s.status == SwapStatuses.offered) s,
      ];

  MyLeaveBalance? balanceOf(String typeKey) {
    for (final b in balances) {
      if (b.typeKey == typeKey) return b;
    }
    return null;
  }

  factory MyHr.fromJson(Map<String, dynamic> j) => MyHr(
        staff: MyStaff.fromJson(_map(j['staff'])),
        today: MyToday.fromJson(_map(j['today'])),
        upcoming: [for (final s in _maps(j['upcoming'])) MyShift.fromJson(s)],
        tipsThisWeek: _num(j['tipsThisWeek']).toStringAsFixed(2),
        balances: [for (final b in _maps(j['leaveBalances'])) MyLeaveBalance.fromJson(b)],
        pendingLeave: [for (final l in _maps(j['pendingLeave'])) MyLeaveRequest.fromJson(l)],
        swaps: [for (final s in _maps(j['swaps'])) MySwap.fromJson(s)],
      );
}

class Colleague {
  const Colleague({required this.id, required this.name, this.roleKey = ''});

  final String id;
  final String name;
  final String roleKey;

  factory Colleague.fromJson(Map<String, dynamic> j) => Colleague(
        id: _str(j['id']),
        name: _str(j['name']),
        roleKey: _str(j['roleKey']),
      );
}

class LeaveInput {
  const LeaveInput({
    required this.typeKey,
    required this.fromDate,
    required this.toDate,
    this.halfDay = false,
    this.reason,
  });

  final String typeKey;
  final String fromDate;
  final String toDate;
  final bool halfDay;
  final String? reason;

  Map<String, dynamic> toJson() => {
        'typeKey': typeKey,
        'fromDate': fromDate,
        'toDate': toDate,
        if (halfDay) 'halfDay': true,
        if (reason != null && reason!.isNotEmpty) 'reason': reason,
      };
}

class SwapInput {
  const SwapInput({required this.shiftId, required this.toStaffId, this.note});

  final String shiftId;
  final String toStaffId;
  final String? note;

  Map<String, dynamic> toJson() => {
        'shiftId': shiftId,
        'toStaffId': toStaffId,
        if (note != null && note!.isNotEmpty) 'note': note,
      };
}

/// `POST /hr/clock` answer.
class ClockResult {
  const ClockResult({
    required this.staffName,
    required this.action,
    this.at,
    this.status = '',
    this.lateMinutes = 0,
    this.workedMinutes = 0,
  });

  final String staffName;
  final String action;
  final DateTime? at;
  final String status;
  final int lateMinutes;
  final int workedMinutes;

  bool get isLate => status == AttendanceStatuses.late && lateMinutes > 0;

  factory ClockResult.fromJson(Map<String, dynamic> j) {
    final rawStatus = j['status'];
    final status = rawStatus is Map ? _str(rawStatus['status']) : _str(rawStatus);
    final late = rawStatus is Map ? rawStatus['lateMinutes'] : j['lateMinutes'];
    return ClockResult(
      staffName: _str(_map(j['staff'])['name']),
      action: _str(j['action']),
      at: _instant(j['at']),
      status: status,
      lateMinutes: _int(late),
      workedMinutes: _int(j['workedMinutes']),
    );
  }
}

// --- Repository -------------------------------------------------------------

abstract class MyHrRepository {
  /// GET /hr/me
  Future<MyHr> me();

  /// GET /hr/me/colleagues
  Future<List<Colleague>> colleagues();

  /// POST /hr/me/leave. Errors: INSUFFICIENT_BALANCE, LEAVE_OVERLAP.
  Future<void> requestLeave(LeaveInput input);

  /// POST /hr/me/leave/:id/cancel (pending only)
  Future<void> cancelLeave(String id);

  /// POST /hr/me/swaps
  Future<void> offerSwap(SwapInput input);

  /// POST /hr/me/swaps/:id/accept
  Future<void> acceptSwap(String id);

  /// POST /hr/me/swaps/:id/decline
  Future<void> declineSwap(String id);

  /// POST /hr/clock. With [pin] on a shared POS device it acts for the owner
  /// of that PIN, otherwise for the signed-in staff member. Errors:
  /// CLOCK_SEQUENCE, PIN_INVALID, PIN_LOCKED.
  ///
  /// PINs are not unique: PIN_AMBIGUOUS (409, `details.candidates`) means the
  /// same action and PIN must be sent again with the picked [staffId]
  /// (a StaffProfile id).
  Future<ClockResult> clock(String action, {String? pin, String? staffId});
}

final myHrRepositoryProvider = Provider<MyHrRepository>((ref) {
  if (myHrMockEnabled) return MockMyHrRepository();
  return HttpMyHrRepository(ref.watch(dioProvider));
});

/// The clock the screens use for "today". Tests override it.
final myHrClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// `GET /hr/me`. An error (no staff profile at this outlet) is shown by the screen.
final myHrProvider = FutureProvider.autoDispose<MyHr>(
  (ref) => ref.watch(myHrRepositoryProvider).me(),
);

final myColleaguesProvider = FutureProvider.autoDispose<List<Colleague>>(
  (ref) => ref.watch(myHrRepositoryProvider).colleagues(),
);

/// Real implementation against the staff API.
class HttpMyHrRepository implements MyHrRepository {
  HttpMyHrRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<MyHr> me() => _guard(() async {
        final res = await _dio.get<Object?>('/hr/me');
        return MyHr.fromJson(_map(res.data));
      });

  @override
  Future<List<Colleague>> colleagues() => _guard(() async {
        final res = await _dio.get<Object?>('/hr/me/colleagues');
        final data = res.data;
        final rows = data is Map ? _maps(data['items']) : _maps(data);
        return [for (final r in rows) Colleague.fromJson(r)];
      });

  @override
  Future<void> requestLeave(LeaveInput input) => _guard(() async {
        await _dio.post<Object?>('/hr/me/leave', data: input.toJson());
      });

  @override
  Future<void> cancelLeave(String id) => _guard(() async {
        await _dio.post<Object?>('/hr/me/leave/$id/cancel');
      });

  @override
  Future<void> offerSwap(SwapInput input) => _guard(() async {
        await _dio.post<Object?>('/hr/me/swaps', data: input.toJson());
      });

  @override
  Future<void> acceptSwap(String id) => _guard(() async {
        await _dio.post<Object?>('/hr/me/swaps/$id/accept');
      });

  @override
  Future<void> declineSwap(String id) => _guard(() async {
        await _dio.post<Object?>('/hr/me/swaps/$id/decline');
      });

  @override
  Future<ClockResult> clock(String action, {String? pin, String? staffId}) => _guard(() async {
        final res = await _dio.post<Object?>('/hr/clock', data: {
          'action': action,
          if (pin != null) 'pin': pin,
          if (staffId != null) 'staffId': staffId,
        });
        return ClockResult.fromJson(_map(res.data));
      });
}

// --- Mock -------------------------------------------------------------------

/// PINs of the seeded staff (the mock accepts exactly these).
/// A PIN that Priya and Daniel both have: the mock answers PIN_AMBIGUOUS until
/// a `staffId` is sent.
const mockSharedPin = '1111';

const mockStaffPins = <String, String>{
  '1357': 'meera',
  '2468': 'arun',
  '3579': 'priya',
  '4680': 'daniel',
  '5791': 'ravi',
};

enum _Phase { out, working, onBreak }

class _MockPerson {
  _MockPerson(this.id, this.userId, this.name, this.roleKey, {this.shiftToday = false});

  final String id;
  final String userId;
  final String name;
  final String roleKey;
  final bool shiftToday;
  _Phase phase = _Phase.out;
  DateTime? clockedInAt;
  DateTime? breakStartedAt;
  int breakMinutes = 0;
  bool done = false;
  int lateMinutes = 0;
}

/// In-memory staff API with Meera's board data: today 7:00 pm to 2:00 am at
/// the Main bar, clocked in 6:52 pm on time; Sat Late, Sun Evening with a
/// swap requested, Mon off; tips this week 3,420; casual leave 6 days.
/// Arun and Priya also have today's 7 pm shift but are not clocked in, so a PIN
/// clock-in at 7:14 pm reads "Late 14 min". Used by `--dart-define=HR_MOCK=true`
/// and by widget tests; it records what the screens sent.
class MockMyHrRepository implements MyHrRepository {
  MockMyHrRepository({DateTime? now, this.withIncomingOffer = true, this.hasProfile = true}) {
    _now = now ?? DateTime(2026, 11, 20, 19, 14);
    _people = {
      'meera': _MockPerson('sp-meera', 'u-meera', 'Meera', 'bartender', shiftToday: true),
      'arun': _MockPerson('sp-arun', 'u-arun', 'Arun', 'captain', shiftToday: true),
      'priya': _MockPerson('sp-priya', 'u-priya', 'Priya', 'manager'),
      'daniel': _MockPerson('sp-daniel', 'u-daniel', 'Daniel', 'chef'),
      'ravi': _MockPerson('sp-ravi', 'u-ravi', 'Ravi', 'cashier'),
    };
    final meera = _people['meera']!;
    meera.phase = _Phase.working;
    meera.clockedInAt = DateTime(_now.year, _now.month, _now.day, 18, 52);
    final today = _day(0);
    final sat = _day(1);
    final sun = _day(2);
    final tue = _day(4);
    _shifts = [
      MyShift(
        id: 'sh-sat',
        date: sat,
        startTime: '19:00',
        endTime: '02:00',
        overnight: true,
        templateName: 'Late',
        stationName: 'Rooftop bar',
        breakMinutes: 30,
        minutes: 390,
      ),
      MyShift(
        id: 'sh-sun',
        date: sun,
        startTime: '16:00',
        endTime: '00:00',
        templateName: 'Evening',
        stationName: 'Main bar',
        breakMinutes: 30,
        minutes: 450,
      ),
    ];
    _todayShift = MyShift(
      id: 'sh-today',
      date: today,
      startTime: '19:00',
      endTime: '02:00',
      overnight: true,
      templateName: 'Late',
      stationName: 'Main bar',
      breakMinutes: 30,
      minutes: 390,
    );
    _swaps = [
      MySwap(
        id: 'sw-1',
        shiftId: 'sh-sun',
        fromStaffId: 'sp-meera',
        toStaffId: 'sp-arun',
        fromName: 'Meera',
        toName: 'Arun',
        shift: _shifts[1],
      ),
      if (withIncomingOffer)
        MySwap(
          id: 'sw-in',
          shiftId: 'sh-arun-tue',
          fromStaffId: 'sp-arun',
          toStaffId: 'sp-meera',
          fromName: 'Arun',
          toName: 'Meera',
          note: 'Family function',
          shift: MyShift(
            id: 'sh-arun-tue',
            date: tue,
            startTime: '16:00',
            endTime: '00:00',
            templateName: 'Evening',
            stationName: 'Floor',
            breakMinutes: 30,
            minutes: 450,
            staffName: 'Arun',
          ),
        ),
    ];
    _balances = [
      const MyLeaveBalance(typeKey: 'casual', name: 'Casual', available: 6, entitled: 8),
      const MyLeaveBalance(typeKey: 'sick', name: 'Sick', available: 6, entitled: 6),
      const MyLeaveBalance(typeKey: 'earned', name: 'Earned', available: 12, entitled: 12),
    ];
  }

  late DateTime _now;
  late Map<String, _MockPerson> _people;
  late List<MyShift> _shifts;
  late MyShift _todayShift;
  late List<MySwap> _swaps;
  late List<MyLeaveBalance> _balances;
  final List<MyLeaveRequest> _pending = [];
  int _seq = 100;
  int _wrongPins = 0;

  /// An incoming swap offer from Arun is part of the fixture.
  final bool withIncomingOffer;

  /// False makes `me()` answer 404 (a user without a staff profile).
  final bool hasProfile;

  /// What the screens sent.
  LeaveInput? lastLeave;
  SwapInput? lastSwap;
  ({String action, String? pin, String? staffId})? lastClock;
  String? lastCancelledLeave;
  String? lastAcceptedSwap;
  String? lastDeclinedSwap;
  final List<String> log = [];

  /// Makes the next call throw this once.
  ApiError? failNext;

  String _day(int offset) {
    final base = DateTime(_now.year, _now.month, _now.day).add(Duration(days: offset));
    return hrDateToWire(DateTime(base.year, base.month, base.day));
  }

  void _maybeFail() {
    final e = failNext;
    if (e != null) {
      failNext = null;
      throw e;
    }
  }

  MyToday _todayOf(_MockPerson p) {
    final hasShift = p.shiftToday;
    var status = AttendanceStatuses.scheduled;
    if (p.phase == _Phase.working) status = p.lateMinutes > 0 ? AttendanceStatuses.late : AttendanceStatuses.onShift;
    if (p.phase == _Phase.onBreak) status = AttendanceStatuses.onBreak;
    if (p.done) status = AttendanceStatuses.done;
    return MyToday(
      shift: hasShift ? _todayShift : null,
      status: status,
      clockedInAt: p.clockedInAt,
      onBreak: p.phase == _Phase.onBreak,
      lateMinutes: p.lateMinutes,
    );
  }

  @override
  Future<MyHr> me() async {
    log.add('me');
    _maybeFail();
    if (!hasProfile) {
      throw const ApiError(status: 404, code: 'STAFF_NOT_FOUND', message: 'No staff profile.');
    }
    final meera = _people['meera']!;
    return MyHr(
      staff: MyStaff(id: meera.id, userId: meera.userId, name: meera.name, roleKey: meera.roleKey),
      today: _todayOf(meera),
      upcoming: List.of(_shifts),
      tipsThisWeek: '3420.00',
      balances: List.of(_balances),
      pendingLeave: List.of(_pending),
      swaps: List.of(_swaps),
    );
  }

  @override
  Future<List<Colleague>> colleagues() async {
    log.add('colleagues');
    _maybeFail();
    return [
      for (final p in _people.values)
        if (p.id != 'sp-meera') Colleague(id: p.id, name: p.name, roleKey: p.roleKey),
    ];
  }

  @override
  Future<void> requestLeave(LeaveInput input) async {
    log.add('requestLeave');
    _maybeFail();
    lastLeave = input;
    for (final r in _pending) {
      if (input.fromDate.compareTo(r.toDate) <= 0 && input.toDate.compareTo(r.fromDate) >= 0) {
        throw const ApiError(status: 409, code: 'LEAVE_OVERLAP', message: 'Overlaps another request.');
      }
    }
    final from = hrWireToDate(input.fromDate)!;
    final to = hrWireToDate(input.toDate)!;
    final days = input.halfDay ? 0.5 : (to.difference(from).inDays + 1).toDouble();
    final balance = _balances.where((b) => b.typeKey == input.typeKey).firstOrNull;
    if (balance != null && balance.paid && days > balance.available) {
      throw const ApiError(status: 409, code: 'INSUFFICIENT_BALANCE', message: 'Not enough leave.');
    }
    _pending.add(MyLeaveRequest(
      id: 'lv-${_seq++}',
      typeKey: input.typeKey,
      fromDate: input.fromDate,
      toDate: input.toDate,
      days: days,
    ));
  }

  @override
  Future<void> cancelLeave(String id) async {
    log.add('cancelLeave');
    _maybeFail();
    lastCancelledLeave = id;
    _pending.removeWhere((r) => r.id == id);
  }

  @override
  Future<void> offerSwap(SwapInput input) async {
    log.add('offerSwap');
    _maybeFail();
    lastSwap = input;
    final shift = _shifts.where((s) => s.id == input.shiftId).firstOrNull;
    final to = _people.values.where((p) => p.id == input.toStaffId).firstOrNull;
    _swaps.add(MySwap(
      id: 'sw-${_seq++}',
      shiftId: input.shiftId,
      fromStaffId: 'sp-meera',
      toStaffId: input.toStaffId,
      note: input.note,
      shift: shift,
      fromName: 'Meera',
      toName: to?.name,
    ));
  }

  @override
  Future<void> acceptSwap(String id) async {
    log.add('acceptSwap');
    _maybeFail();
    lastAcceptedSwap = id;
    _setSwapStatus(id, SwapStatuses.accepted);
  }

  @override
  Future<void> declineSwap(String id) async {
    log.add('declineSwap');
    _maybeFail();
    lastDeclinedSwap = id;
    _swaps.removeWhere((s) => s.id == id);
  }

  void _setSwapStatus(String id, String status) {
    _swaps = [
      for (final s in _swaps)
        if (s.id == id)
          MySwap(
            id: s.id,
            shiftId: s.shiftId,
            fromStaffId: s.fromStaffId,
            toStaffId: s.toStaffId,
            status: status,
            note: s.note,
            shift: s.shift,
            fromName: s.fromName,
            toName: s.toName,
          )
        else
          s,
    ];
  }

  @override
  Future<ClockResult> clock(String action, {String? pin, String? staffId}) async {
    log.add('clock');
    _maybeFail();
    lastClock = (action: action, pin: pin, staffId: staffId);
    _MockPerson person;
    if (pin == null) {
      person = _people['meera']!;
    } else if (pin == mockSharedPin) {
      final sharing = [_people['priya']!, _people['daniel']!];
      final picked = sharing.where((p) => p.id == staffId).firstOrNull;
      if (picked == null) {
        throw ApiError(
          status: 409,
          code: 'PIN_AMBIGUOUS',
          message: 'More than one person has this PIN.',
          details: {
            'candidates': [
              for (final p in sharing) {'id': p.id, 'name': p.name},
            ],
          },
        );
      }
      person = picked;
    } else {
      final key = mockStaffPins[pin];
      if (_wrongPins >= 5) {
        throw ApiError(
          status: 423,
          code: 'PIN_LOCKED',
          message: 'Locked.',
          details: {'lockedUntil': DateTime.now().add(const Duration(minutes: 15)).toUtc().toIso8601String()},
        );
      }
      if (key == null) {
        _wrongPins++;
        if (_wrongPins >= 5) {
          throw ApiError(
            status: 423,
            code: 'PIN_LOCKED',
            message: 'Locked.',
            details: {'lockedUntil': DateTime.now().add(const Duration(minutes: 15)).toUtc().toIso8601String()},
          );
        }
        throw ApiError(
          status: 401,
          code: 'PIN_INVALID',
          message: 'Wrong PIN.',
          details: {'attemptsLeft': 5 - _wrongPins},
        );
      }
      _wrongPins = 0;
      person = _people[key]!;
    }
    final ok = switch (action) {
      ClockAction.clockIn => person.phase == _Phase.out,
      ClockAction.breakStart => person.phase == _Phase.working,
      ClockAction.breakEnd => person.phase == _Phase.onBreak,
      ClockAction.clockOut => person.phase == _Phase.working,
      _ => false,
    };
    if (!ok) {
      throw const ApiError(status: 409, code: 'CLOCK_SEQUENCE', message: 'Out of order.');
    }
    var status = AttendanceStatuses.onShift;
    var worked = 0;
    switch (action) {
      case ClockAction.clockIn:
        person.phase = _Phase.working;
        person.done = false;
        person.clockedInAt = _now;
        person.breakMinutes = 0;
        if (person.shiftToday) {
          final start = DateTime(_now.year, _now.month, _now.day, 19);
          final late = _now.difference(start).inMinutes;
          person.lateMinutes = late > 5 ? late : 0;
        } else {
          person.lateMinutes = 0;
        }
        if (person.lateMinutes > 0) status = AttendanceStatuses.late;
      case ClockAction.breakStart:
        person.phase = _Phase.onBreak;
        person.breakStartedAt = _now;
        status = AttendanceStatuses.onBreak;
      case ClockAction.breakEnd:
        person.phase = _Phase.working;
        person.breakMinutes += _now.difference(person.breakStartedAt ?? _now).inMinutes;
        person.breakStartedAt = null;
        status = person.lateMinutes > 0 ? AttendanceStatuses.late : AttendanceStatuses.onShift;
      case ClockAction.clockOut:
        worked = _now.difference(person.clockedInAt ?? _now).inMinutes - person.breakMinutes;
        person.phase = _Phase.out;
        person.done = true;
        status = AttendanceStatuses.done;
    }
    return ClockResult(
      staffName: person.name,
      action: action,
      at: _now,
      status: status,
      lateMinutes: status == AttendanceStatuses.late ? person.lateMinutes : 0,
      workedMinutes: worked,
    );
  }
}
