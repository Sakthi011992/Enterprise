/// Staff & HR models for the manager screens (PLAN 2.2, 2.4 and 2.5). Money keeps
/// the wire form (string, two decimals); dates are `YYYY-MM-DD` strings; instants
/// are shown in the device's local time. Every `fromJson` is tolerant of missing
/// keys, of money sent as a number and of the staff reference being nested under
/// `staff` or flattened into the row.
library;

import '../../accounting/data/accounting_models.dart' show wireDate;
import '../../pos/data/pos_models.dart';

double? _numOrNull(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

double _num(Object? v, [double fallback = 0]) => _numOrNull(v) ?? fallback;

DateTime? _instant(Object? v) {
  if (v is! String || v.isEmpty) return null;
  final d = DateTime.tryParse(v);
  return d?.toLocal();
}

/// Shift status as the API names it.
abstract final class HrShiftStatus {
  static const draft = 'DRAFT';
  static const published = 'PUBLISHED';
  static const cancelled = 'CANCELLED';
}

/// Attendance status (PLAN 2.3 `attendanceStatus`).
abstract final class HrAttStatus {
  static const scheduled = 'SCHEDULED';
  static const onShift = 'ON_SHIFT';
  static const onBreak = 'ON_BREAK';
  static const late = 'LATE';
  static const absent = 'ABSENT';
  static const done = 'DONE';
  static const missingClockOut = 'MISSING_CLOCK_OUT';
  static const onLeave = 'ON_LEAVE';
}

abstract final class HrEventType {
  static const clockIn = 'CLOCK_IN';
  static const breakStart = 'BREAK_START';
  static const breakEnd = 'BREAK_END';
  static const clockOut = 'CLOCK_OUT';
  static const all = [clockIn, breakStart, breakEnd, clockOut];
}

abstract final class HrLeaveStatus {
  static const pending = 'PENDING';
  static const approved = 'APPROVED';
  static const declined = 'DECLINED';
  static const cancelled = 'CANCELLED';
}

abstract final class HrTipMethod {
  static const hoursXPoints = 'HOURS_X_POINTS';
  static const equal = 'EQUAL';
  static const hours = 'HOURS';
  static const all = [hoursXPoints, equal, hours];
}

abstract final class HrExportFormat {
  static const xlsx = 'xlsx';
  static const tally = 'tally';
  static const zoho = 'zoho';
  static const all = [xlsx, tally, zoho];
}

// --- people -------------------------------------------------------------------

/// A staff member as the roster, attendance and leave rows name them.
class HrStaffRef {
  const HrStaffRef({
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

  /// "Meera · Bartender" as on the board.
  String get label {
    final d = designation?.trim() ?? '';
    return d.isEmpty ? name : '$name · $d';
  }

  /// Reads the reference from `j['staff']` when that is a map, else from [j] itself. A flat row
  /// that has a `staffId` (a leave request, a tip line) keeps its own `id` for itself.
  factory HrStaffRef.fromRow(Map<String, dynamic> j) {
    final nested = j['staff'];
    if (nested is Map) {
      final s = asMap(nested);
      return HrStaffRef(
        id: readString(s, 'id', readString(j, 'staffId')),
        userId: readString(s, 'userId'),
        name: readString(s, 'name', readString(s, 'displayName')),
        roleKey: readString(s, 'roleKey'),
        designation: readStringOrNull(s, 'designation'),
      );
    }
    return HrStaffRef(
      id: readString(j, 'staffId', readString(j, 'id')),
      userId: readString(j, 'userId'),
      name: readString(j, 'name', readString(j, 'displayName')),
      roleKey: readString(j, 'roleKey'),
      designation: readStringOrNull(j, 'designation'),
    );
  }
}

/// `GET /hr/staff` row.
class HrStaffProfile {
  const HrStaffProfile({
    required this.id,
    required this.userId,
    required this.name,
    this.phone,
    required this.roleKey,
    this.designation,
    this.defaultStationId,
    this.hourlyCost,
    this.maxWeeklyHours = 48,
    this.joinedOn,
    this.whatsappConsent = false,
    this.active = true,
  });

  final String id;
  final String userId;
  final String name;
  final String? phone;
  final String roleKey;
  final String? designation;
  final String? defaultStationId;

  /// Only sent to hr.roster EDIT users.
  final String? hourlyCost;
  final int maxWeeklyHours;
  final String? joinedOn;
  final bool whatsappConsent;
  final bool active;

  HrStaffRef get ref => HrStaffRef(id: id, userId: userId, name: name, roleKey: roleKey, designation: designation);

  factory HrStaffProfile.fromJson(Map<String, dynamic> j) {
    final user = asMap(j['user']);
    return HrStaffProfile(
      id: readString(j, 'id'),
      userId: readString(j, 'userId'),
      name: readString(j, 'name', readString(j, 'displayName', readString(user, 'displayName'))),
      phone: readStringOrNull(j, 'phone') ?? readStringOrNull(user, 'phone'),
      roleKey: readString(j, 'roleKey'),
      designation: readStringOrNull(j, 'designation'),
      defaultStationId: readStringOrNull(j, 'defaultStationId'),
      hourlyCost: readMoneyOrNull(j, 'hourlyCost'),
      maxWeeklyHours: readInt(j, 'maxWeeklyHours', 48),
      joinedOn: readStringOrNull(j, 'joinedOn') == null ? null : wireDate(j['joinedOn']),
      whatsappConsent: readBool(j, 'whatsappConsent'),
      active: readBool(j, 'active', true),
    );
  }
}

/// Body of `POST /hr/staff` and `PATCH /hr/staff/:id`.
class HrStaffInput {
  const HrStaffInput({
    this.userId,
    required this.roleKey,
    this.designation,
    this.defaultStationId,
    this.hourlyCost,
    this.maxWeeklyHours = 48,
    this.joinedOn,
    this.whatsappConsent = false,
    this.active = true,
  });

  /// Only sent on create.
  final String? userId;
  final String roleKey;
  final String? designation;
  final String? defaultStationId;
  final String? hourlyCost;
  final int maxWeeklyHours;
  final String? joinedOn;
  final bool whatsappConsent;
  final bool active;

  Map<String, dynamic> toJson() => {
        if (userId != null) 'userId': userId,
        'roleKey': roleKey,
        'designation': designation,
        'defaultStationId': defaultStationId,
        if (hourlyCost != null) 'hourlyCost': hourlyCost,
        'maxWeeklyHours': maxWeeklyHours,
        if (joinedOn != null) 'joinedOn': joinedOn,
        'whatsappConsent': whatsappConsent,
        'active': active,
      };
}

/// A user who may become a staff profile (`GET /users`).
class HrUserOption {
  const HrUserOption({required this.id, required this.name});

  final String id;
  final String name;

  factory HrUserOption.fromJson(Map<String, dynamic> j) => HrUserOption(
        id: readString(j, 'id'),
        name: readString(j, 'displayName', readString(j, 'username')),
      );
}

class HrStation {
  const HrStation({required this.id, required this.name, this.active = true});

  final String id;
  final String name;
  final bool active;

  factory HrStation.fromJson(Map<String, dynamic> j) =>
      HrStation(id: readString(j, 'id'), name: readString(j, 'name'), active: readBool(j, 'active', true));
}

class HrShiftTemplate {
  const HrShiftTemplate({
    required this.id,
    required this.name,
    required this.startTime,
    required this.endTime,
    this.breakMinutes = 30,
    this.color,
    this.active = true,
  });

  final String id;
  final String name;
  final String startTime;
  final String endTime;
  final int breakMinutes;

  /// Token name: accent, info, success, warning, danger, brass or neutral.
  final String? color;
  final bool active;

  factory HrShiftTemplate.fromJson(Map<String, dynamic> j) => HrShiftTemplate(
        id: readString(j, 'id'),
        name: readString(j, 'name'),
        startTime: readString(j, 'startTime'),
        endTime: readString(j, 'endTime'),
        breakMinutes: readInt(j, 'breakMinutes', 30),
        color: readStringOrNull(j, 'color'),
        active: readBool(j, 'active', true),
      );
}

/// Body for creating or editing a template.
class HrTemplateInput {
  const HrTemplateInput({
    required this.name,
    required this.startTime,
    required this.endTime,
    this.breakMinutes = 30,
    this.color,
    this.active = true,
  });

  final String name;
  final String startTime;
  final String endTime;
  final int breakMinutes;
  final String? color;
  final bool active;

  Map<String, dynamic> toJson() => {
        'name': name,
        'startTime': startTime,
        'endTime': endTime,
        'breakMinutes': breakMinutes,
        'color': color,
        'active': active,
      };
}

// --- roster -------------------------------------------------------------------

/// `ShiftView` (PLAN 2.4).
class HrShift {
  const HrShift({
    required this.id,
    required this.staff,
    required this.date,
    this.startAt,
    this.endAt,
    required this.startTime,
    required this.endTime,
    this.overnight = false,
    this.templateId,
    this.templateName,
    this.stationId,
    this.stationName,
    this.breakMinutes = 30,
    this.note,
    this.status = HrShiftStatus.draft,
    this.minutes = 0,
  });

  final String id;
  final HrStaffRef staff;
  final String date;
  final DateTime? startAt;
  final DateTime? endAt;
  final String startTime;
  final String endTime;
  final bool overnight;
  final String? templateId;
  final String? templateName;
  final String? stationId;
  final String? stationName;
  final int breakMinutes;
  final String? note;
  final String status;

  /// Scheduled minutes minus the break.
  final int minutes;

  bool get isCancelled => status == HrShiftStatus.cancelled;
  bool get isDraft => status == HrShiftStatus.draft;

  factory HrShift.fromJson(Map<String, dynamic> j) {
    final tpl = j['template'] is Map ? asMap(j['template']) : null;
    final st = j['station'] is Map ? asMap(j['station']) : null;
    return HrShift(
      id: readString(j, 'id'),
      staff: HrStaffRef.fromRow(j),
      date: wireDate(j['date']),
      startAt: _instant(j['startAt']),
      endAt: _instant(j['endAt']),
      startTime: readString(j, 'startTime'),
      endTime: readString(j, 'endTime'),
      overnight: readBool(j, 'overnight'),
      templateId: tpl == null ? readStringOrNull(j, 'templateId') : readStringOrNull(tpl, 'id'),
      templateName: tpl == null ? null : readStringOrNull(tpl, 'name'),
      stationId: st == null ? readStringOrNull(j, 'stationId') : readStringOrNull(st, 'id'),
      stationName: st == null ? null : readStringOrNull(st, 'name'),
      breakMinutes: readInt(j, 'breakMinutes', 30),
      note: readStringOrNull(j, 'note'),
      status: readString(j, 'status', HrShiftStatus.draft),
      minutes: readInt(j, 'minutes'),
    );
  }
}

class HrRosterRow {
  const HrRosterRow({required this.staff, required this.shifts, this.minutes = 0, this.overHours = false});

  final HrStaffRef staff;
  final List<HrShift> shifts;
  final int minutes;

  /// More scheduled hours than the member's weekly limit.
  final bool overHours;

  List<HrShift> onDate(String date) => [for (final s in shifts) if (s.date == date && !s.isCancelled) s];

  factory HrRosterRow.fromJson(Map<String, dynamic> j) {
    final ref = HrStaffRef.fromRow(j);
    final over = j['overHours'];
    return HrRosterRow(
      staff: ref,
      shifts: [for (final s in asMaps(j['shifts'])) HrShift.fromJson({'staff': {'id': ref.id, 'name': ref.name}, ...s})],
      minutes: readInt(j, 'minutes'),
      overHours: over is bool ? over : _num(over) > 0,
    );
  }
}

class HrRosterDay {
  const HrRosterDay({required this.date, this.forecastSales, this.scheduledCost});

  final String date;
  final String? forecastSales;
  final String? scheduledCost;

  factory HrRosterDay.fromJson(Map<String, dynamic> j) => HrRosterDay(
        date: wireDate(j['date']),
        forecastSales: readMoneyOrNull(j, 'forecastSales'),
        scheduledCost: readMoneyOrNull(j, 'scheduledCost'),
      );
}

/// `GET /hr/roster`.
class HrRoster {
  const HrRoster({
    required this.weekStart,
    this.staff = const [],
    this.days = const [],
    this.labourCostPercent,
    this.uncostedStaff = 0,
    this.published = false,
    this.hasDraftChanges = false,
  });

  final String weekStart;
  final List<HrRosterRow> staff;
  final List<HrRosterDay> days;

  /// Null when there is no sales forecast.
  final double? labourCostPercent;
  final int uncostedStaff;
  final bool published;
  final bool hasDraftChanges;

  List<HrShift> get allShifts => [for (final r in staff) ...r.shifts];

  factory HrRoster.fromJson(Map<String, dynamic> j) => HrRoster(
        weekStart: wireDate(j['weekStart']),
        staff: [for (final r in asMaps(j['staff'])) HrRosterRow.fromJson(r)],
        days: [for (final d in asMaps(j['days'])) HrRosterDay.fromJson(d)],
        labourCostPercent: _numOrNull(j['labourCostPercent']),
        uncostedStaff: readInt(j, 'uncostedStaff'),
        published: readBool(j, 'published'),
        hasDraftChanges: readBool(j, 'hasDraftChanges'),
      );
}

/// Body of `POST /hr/shifts` and `PATCH /hr/shifts/:id`. Either [templateId] or
/// [startTime] and [endTime].
class HrShiftInput {
  const HrShiftInput({
    required this.staffId,
    required this.date,
    this.templateId,
    this.startTime,
    this.endTime,
    this.stationId,
    this.breakMinutes,
    this.note,
    this.force = false,
  });

  final String staffId;
  final String date;
  final String? templateId;
  final String? startTime;
  final String? endTime;
  final String? stationId;
  final int? breakMinutes;
  final String? note;
  final bool force;

  HrShiftInput withForce() => HrShiftInput(
        staffId: staffId,
        date: date,
        templateId: templateId,
        startTime: startTime,
        endTime: endTime,
        stationId: stationId,
        breakMinutes: breakMinutes,
        note: note,
        force: true,
      );

  Map<String, dynamic> toJson() => {
        'staffId': staffId,
        'date': date,
        if (templateId != null) 'templateId': templateId,
        if (templateId == null && startTime != null) 'startTime': startTime,
        if (templateId == null && endTime != null) 'endTime': endTime,
        'stationId': stationId,
        if (breakMinutes != null) 'breakMinutes': breakMinutes,
        'note': note,
        if (force) 'force': true,
      };
}

class HrSkippedShift {
  const HrSkippedShift({required this.staffId, required this.date, required this.reason});

  final String staffId;
  final String date;
  final String reason;

  factory HrSkippedShift.fromJson(Map<String, dynamic> j) => HrSkippedShift(
        staffId: readString(j, 'staffId'),
        date: wireDate(j['date']),
        reason: readString(j, 'reason'),
      );
}

class HrCopyResult {
  const HrCopyResult({required this.created, this.skipped = const []});

  final int created;
  final List<HrSkippedShift> skipped;

  factory HrCopyResult.fromJson(Map<String, dynamic> j) => HrCopyResult(
        created: readInt(j, 'created'),
        skipped: [for (final s in asMaps(j['skipped'])) HrSkippedShift.fromJson(s)],
      );
}

class HrPublishResult {
  const HrPublishResult({required this.published, required this.notified});

  final int published;
  final int notified;

  factory HrPublishResult.fromJson(Map<String, dynamic> j) =>
      HrPublishResult(published: readInt(j, 'published'), notified: readInt(j, 'notified'));
}

/// One person `GET /hr/cover` suggests.
class HrCoverCandidate {
  const HrCoverCandidate({required this.staff, this.weekMinutes});

  final HrStaffRef staff;
  final int? weekMinutes;

  factory HrCoverCandidate.fromJson(Map<String, dynamic> j) => HrCoverCandidate(
        staff: HrStaffRef.fromRow(j),
        weekMinutes: readIntOrNull(j, 'weekMinutes') ?? readIntOrNull(j, 'weeklyMinutes'),
      );
}

// --- leave and swaps ----------------------------------------------------------

/// The "Match night · 1 bartender left" warning.
class HrClash {
  const HrClash({required this.roleKey, required this.remaining, required this.min, this.date, this.label});

  final String roleKey;
  final int remaining;
  final int min;
  final String? date;

  /// A server-written line such as "Match night"; optional.
  final String? label;

  factory HrClash.fromJson(Map<String, dynamic> j) => HrClash(
        roleKey: readString(j, 'roleKey'),
        remaining: readInt(j, 'remaining'),
        min: readInt(j, 'min'),
        date: j['date'] == null ? null : wireDate(j['date']),
        label: readStringOrNull(j, 'label'),
      );
}

class HrLeaveRequest {
  const HrLeaveRequest({
    required this.id,
    required this.staff,
    required this.typeKey,
    required this.fromDate,
    required this.toDate,
    required this.days,
    this.reason,
    this.status = HrLeaveStatus.pending,
    this.balanceAfter,
    this.clash,
    this.cover = const [],
  });

  final String id;
  final HrStaffRef staff;
  final String typeKey;
  final String fromDate;
  final String toDate;
  final double days;
  final String? reason;
  final String status;
  final double? balanceAfter;
  final HrClash? clash;

  /// Names of people who could cover the shifts of this leave, when the server found some.
  final List<String> cover;

  factory HrLeaveRequest.fromJson(Map<String, dynamic> j) {
    // `cover` is `{shiftId, date, candidates:[{id, name}]}`; a bare list is accepted too.
    var cover = j['cover'] ?? j['coverFound'];
    if (cover is Map) cover = cover['candidates'];
    return HrLeaveRequest(
      id: readString(j, 'id'),
      staff: HrStaffRef.fromRow(j),
      typeKey: readString(j, 'typeKey'),
      fromDate: wireDate(j['fromDate']),
      toDate: wireDate(j['toDate']),
      days: _num(j['days']),
      reason: readStringOrNull(j, 'reason'),
      status: readString(j, 'status', HrLeaveStatus.pending),
      balanceAfter: _numOrNull(j['balanceAfter']),
      clash: j['clash'] is Map ? HrClash.fromJson(asMap(j['clash'])) : null,
      cover: [
        if (cover is List)
          for (final c in cover)
            if (c is Map) readString(asMap(c), 'name', readString(asMap(c), 'displayName')) else c.toString(),
      ],
    );
  }
}

/// What approving a leave did: the shifts it cancelled, so the UI can offer cover.
class HrLeaveDecision {
  const HrLeaveDecision({required this.request, this.cancelledShifts = const []});

  final HrLeaveRequest request;
  final List<HrShift> cancelledShifts;

  factory HrLeaveDecision.fromJson(Map<String, dynamic> j) {
    final req = j['request'] is Map ? asMap(j['request']) : j;
    final cancelled = j['cancelledShifts'] ?? j['cancelled'] ?? j['shifts'];
    return HrLeaveDecision(
      request: HrLeaveRequest.fromJson(req),
      cancelledShifts: [if (cancelled is List) for (final s in cancelled) HrShift.fromJson(asMap(s))],
    );
  }
}

class HrLeaveBalance {
  const HrLeaveBalance({
    required this.staff,
    required this.typeKey,
    required this.year,
    required this.entitled,
    this.adjusted = 0,
    this.used = 0,
    this.pending = 0,
  });

  final HrStaffRef staff;
  final String typeKey;
  final int year;
  final double entitled;
  final double adjusted;
  final double used;
  final double pending;

  double get available => entitled + adjusted - used;

  factory HrLeaveBalance.fromJson(Map<String, dynamic> j) => HrLeaveBalance(
        staff: HrStaffRef.fromRow(j),
        typeKey: readString(j, 'typeKey'),
        year: readInt(j, 'year'),
        entitled: _num(j['entitled']),
        adjusted: _num(j['adjusted']),
        used: _num(j['used'] ?? j['approved'] ?? j['approvedDays']),
        pending: _num(j['pending'] ?? j['pendingDays']),
      );
}

class HrSwap {
  const HrSwap({
    required this.id,
    required this.status,
    this.fromName = '',
    this.toName = '',
    this.shift,
    this.note,
  });

  final String id;
  final String status;
  final String fromName;
  final String toName;
  final HrShift? shift;
  final String? note;

  factory HrSwap.fromJson(Map<String, dynamic> j) {
    String nameOf(String nested, String flat) {
      final n = j[nested];
      return n is Map ? readString(asMap(n), 'name') : readString(j, flat);
    }

    return HrSwap(
      id: readString(j, 'id'),
      status: readString(j, 'status'),
      fromName: nameOf('fromStaff', 'fromName'),
      toName: nameOf('toStaff', 'toName'),
      shift: j['shift'] is Map ? HrShift.fromJson(asMap(j['shift'])) : null,
      note: readStringOrNull(j, 'note'),
    );
  }
}

// --- attendance ---------------------------------------------------------------

/// A row of `GET /hr/attendance/today`.
class HrAttendanceRow {
  const HrAttendanceRow({
    required this.staff,
    this.shift,
    this.firstIn,
    this.breakMinutes = 0,
    required this.status,
    this.lateMinutes = 0,
  });

  final HrStaffRef staff;
  final HrShift? shift;
  final DateTime? firstIn;
  final int breakMinutes;
  final String status;
  final int lateMinutes;

  factory HrAttendanceRow.fromJson(Map<String, dynamic> j) => HrAttendanceRow(
        staff: HrStaffRef.fromRow(j),
        shift: j['shift'] is Map ? HrShift.fromJson({...asMap(j['shift']), if (j['staff'] is Map) 'staff': j['staff']}) : null,
        firstIn: _instant(j['firstIn']),
        breakMinutes: readInt(j, 'breakMinutes'),
        status: readString(j, 'status', HrAttStatus.scheduled),
        lateMinutes: readInt(j, 'lateMinutes'),
      );
}

class HrAttendanceEvent {
  const HrAttendanceEvent({
    required this.id,
    required this.type,
    required this.at,
    this.source = '',
    this.editReason,
    this.voided = false,
  });

  final String id;
  final String type;
  final DateTime at;
  final String source;
  final String? editReason;
  final bool voided;

  factory HrAttendanceEvent.fromJson(Map<String, dynamic> j) => HrAttendanceEvent(
        id: readString(j, 'id'),
        type: readString(j, 'type'),
        at: _instant(j['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
        source: readString(j, 'source'),
        editReason: readStringOrNull(j, 'editReason'),
        voided: j['voidedAt'] != null || readBool(j, 'voided'),
      );
}

/// Flag names on a day of `GET /hr/attendance`.
abstract final class HrFlag {
  static const missingClockOut = 'missingClockOut';
  static const late = 'late';
  static const absent = 'absent';
  static const edited = 'edited';
}

class HrAttendanceDay {
  const HrAttendanceDay({
    required this.staff,
    required this.date,
    this.events = const [],
    this.workedMinutes = 0,
    this.overtimeMinutes = 0,
    this.flags = const {},
  });

  final HrStaffRef staff;
  final String date;
  final List<HrAttendanceEvent> events;
  final int workedMinutes;
  final int overtimeMinutes;
  final Set<String> flags;

  List<HrAttendanceEvent> get liveEvents => [for (final e in events) if (!e.voided) e];

  factory HrAttendanceDay.fromJson(Map<String, dynamic> j) {
    final raw = j['flags'];
    final flags = <String>{
      if (raw is List) for (final f in raw) f.toString(),
      if (raw is Map)
        for (final e in raw.entries)
          if (e.value == true) e.key.toString(),
    };
    return HrAttendanceDay(
      staff: HrStaffRef.fromRow(j),
      date: wireDate(j['date']),
      events: [for (final e in asMaps(j['events'])) HrAttendanceEvent.fromJson(e)],
      workedMinutes: readInt(j, 'workedMinutes'),
      overtimeMinutes: readInt(j, 'overtimeMinutes'),
      flags: flags,
    );
  }
}

// --- tips ---------------------------------------------------------------------

class HrTipLine {
  const HrTipLine({
    required this.staffId,
    required this.name,
    this.roleKey = '',
    required this.points,
    required this.hours,
    required this.share,
    required this.amount,
    this.adjustment = '0.00',
    this.adjustNote,
  });

  final String staffId;
  final String name;
  final String roleKey;
  final double points;
  final double hours;

  /// Fraction 0 to 1.
  final double share;
  final String amount;
  final String adjustment;
  final String? adjustNote;

  factory HrTipLine.fromJson(Map<String, dynamic> j) {
    final ref = HrStaffRef.fromRow(j);
    return HrTipLine(
      staffId: readString(j, 'staffId', ref.id),
      name: ref.name,
      roleKey: ref.roleKey,
      points: _num(j['points']),
      hours: _num(j['hours']),
      share: _num(j['share']),
      amount: readMoney(j, 'amount'),
      adjustment: readMoney(j, 'adjustment'),
      adjustNote: readStringOrNull(j, 'adjustNote'),
    );
  }
}

class HrTipPool {
  const HrTipPool({
    required this.weekStart,
    required this.tips,
    required this.serviceCharge,
    required this.houseShare,
    required this.pool,
    required this.method,
    required this.status,
    this.lines = const [],
  });

  final String weekStart;
  final String tips;
  final String serviceCharge;
  final String houseShare;
  final String pool;
  final String method;
  final String status;
  final List<HrTipLine> lines;

  bool get locked => status == 'LOCKED';

  factory HrTipPool.fromJson(Map<String, dynamic> j) => HrTipPool(
        weekStart: wireDate(j['weekStart']),
        tips: readMoney(j, 'tips'),
        serviceCharge: readMoney(j, 'serviceCharge'),
        houseShare: readMoney(j, 'houseShare'),
        pool: readMoney(j, 'pool'),
        method: readString(j, 'method', HrTipMethod.hoursXPoints),
        status: readString(j, 'status', 'DRAFT'),
        lines: [for (final l in asMaps(j['lines'])) HrTipLine.fromJson(l)],
      );
}

class HrTipAdjustment {
  const HrTipAdjustment({required this.staffId, required this.adjustment, required this.note});

  final String staffId;
  final String adjustment;
  final String note;

  Map<String, dynamic> toJson() => {'staffId': staffId, 'adjustment': adjustment, 'note': note};
}

// --- payroll ------------------------------------------------------------------

class HrPayrollBlocker {
  const HrPayrollBlocker({required this.staffId, required this.name, required this.date, required this.kind});

  final String staffId;
  final String name;
  final String date;
  final String kind;

  factory HrPayrollBlocker.fromJson(Map<String, dynamic> j) => HrPayrollBlocker(
        staffId: readString(j, 'staffId'),
        name: readString(j, 'name', readString(j, 'staffName', HrStaffRef.fromRow(j).name)),
        date: wireDate(j['date']),
        kind: readString(j, 'kind', 'MISSING_CLOCK_OUT'),
      );
}

class HrPayrollPreview {
  const HrPayrollPreview({
    this.staffCount = 0,
    this.hours = 0,
    this.overtime = 0,
    this.tipsAndService = '0.00',
    this.blockers = const [],
  });

  final int staffCount;
  final double hours;
  final double overtime;
  final String tipsAndService;
  final List<HrPayrollBlocker> blockers;

  factory HrPayrollPreview.fromJson(Map<String, dynamic> j) => HrPayrollPreview(
        staffCount: readInt(j, 'staffCount'),
        hours: _num(j['hours']),
        overtime: _num(j['overtime']),
        tipsAndService: readMoney(j, 'tipsAndService'),
        blockers: [for (final b in asMaps(j['blockers'])) HrPayrollBlocker.fromJson(b)],
      );
}

/// A downloaded file.
class HrFile {
  const HrFile({required this.bytes, required this.filename, required this.mimeType});

  final List<int> bytes;
  final String filename;
  final String mimeType;
}

// --- config -------------------------------------------------------------------

class HrRole {
  const HrRole({required this.key, required this.name, required this.points, required this.minPerDay});

  final String key;
  final String name;
  final double points;
  final int minPerDay;

  factory HrRole.fromJson(Map<String, dynamic> j) => HrRole(
        key: readString(j, 'key'),
        name: readString(j, 'name'),
        points: _num(j['points'], 1),
        minPerDay: readInt(j, 'minPerDay'),
      );

  Map<String, dynamic> toJson() => {'key': key, 'name': name, 'points': points, 'minPerDay': minPerDay};
}

class HrLeaveType {
  const HrLeaveType({required this.key, required this.name, required this.perYear, this.paid = true});

  final String key;
  final String name;
  final double perYear;
  final bool paid;

  factory HrLeaveType.fromJson(Map<String, dynamic> j) => HrLeaveType(
        key: readString(j, 'key'),
        name: readString(j, 'name'),
        perYear: _num(j['perYear']),
        paid: readBool(j, 'paid', true),
      );

  Map<String, dynamic> toJson() => {'key': key, 'name': name, 'perYear': perYear, 'paid': paid};
}

/// `HrConfigValue` (PLAN 2.2). The whole value is sent on PUT.
class HrConfig {
  const HrConfig({
    required this.roles,
    required this.leaveTypes,
    this.leaveYearStartMonth = 1,
    this.lateGraceMinutes = 5,
    this.absentAfterMinutes = 15,
    this.dailyOvertimeAfterHours = 9,
    this.weeklyOvertimeAfterHours = 48,
    this.tipsMethod = HrTipMethod.hoursXPoints,
    this.houseSharePercentOfService = 20,
    this.includeCashTips = true,
    this.publishViaWhatsapp = true,
  });

  final List<HrRole> roles;
  final List<HrLeaveType> leaveTypes;
  final int leaveYearStartMonth;
  final int lateGraceMinutes;
  final int absentAfterMinutes;
  final int dailyOvertimeAfterHours;
  final int weeklyOvertimeAfterHours;
  final String tipsMethod;
  final double houseSharePercentOfService;
  final bool includeCashTips;
  final bool publishViaWhatsapp;

  HrRole? role(String key) {
    for (final r in roles) {
      if (r.key == key) return r;
    }
    return null;
  }

  factory HrConfig.fromJson(Map<String, dynamic> j) {
    final tips = asMap(j['tips']);
    return HrConfig(
      roles: [for (final r in asMaps(j['roles'])) HrRole.fromJson(r)],
      leaveTypes: [for (final r in asMaps(j['leaveTypes'])) HrLeaveType.fromJson(r)],
      leaveYearStartMonth: readInt(j, 'leaveYearStartMonth', 1),
      lateGraceMinutes: readInt(j, 'lateGraceMinutes', 5),
      absentAfterMinutes: readInt(j, 'absentAfterMinutes', 15),
      dailyOvertimeAfterHours: readInt(j, 'dailyOvertimeAfterHours', 9),
      weeklyOvertimeAfterHours: readInt(j, 'weeklyOvertimeAfterHours', 48),
      tipsMethod: readString(tips, 'method', HrTipMethod.hoursXPoints),
      houseSharePercentOfService: _num(tips['houseSharePercentOfService'], 20),
      includeCashTips: readBool(tips, 'includeCashTips', true),
      publishViaWhatsapp: readBool(j, 'publishViaWhatsapp', true),
    );
  }

  Map<String, dynamic> toJson() => {
        'roles': [for (final r in roles) r.toJson()],
        'leaveTypes': [for (final r in leaveTypes) r.toJson()],
        'leaveYearStartMonth': leaveYearStartMonth,
        'weekStartsOn': 1,
        'lateGraceMinutes': lateGraceMinutes,
        'absentAfterMinutes': absentAfterMinutes,
        'dailyOvertimeAfterHours': dailyOvertimeAfterHours,
        'weeklyOvertimeAfterHours': weeklyOvertimeAfterHours,
        'tips': {
          'method': tipsMethod,
          'houseSharePercentOfService': houseSharePercentOfService,
          'includeCashTips': includeCashTips,
        },
        'publishViaWhatsapp': publishViaWhatsapp,
      };
}
