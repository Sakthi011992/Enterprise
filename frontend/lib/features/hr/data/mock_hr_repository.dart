import '../../../core/auth/api_error.dart';
import '../../accounting/data/accounting_models.dart' show dateToWire, wireToDate;
import '../domain/hr_rules.dart';
import 'hr_models.dart';
import 'hr_repository.dart';

ApiError _err(int status, String code, String message) => ApiError(status: status, code: code, message: message);

/// In-memory HR backend with the design board's people (Meera, Arun, Priya,
/// Daniel, Ravi, plus Lena for cover), the roster of the week around [now],
/// today's attendance, three pending leave requests and a tips pool. It
/// enforces the same rules as the server where the screens depend on them
/// (overlap, approved leave, weekly hours, locked pool, payroll blockers).
class MockHrRepository implements HrRepository {
  MockHrRepository({DateTime? now}) : _now = now ?? DateTime(2026, 11, 20, 12) {
    _seed();
  }

  final DateTime _now;
  int _seq = 100;

  late HrConfig _config;
  final List<HrStaffProfile> _staff = [];
  final List<HrStation> _stations = [];
  final List<HrShiftTemplate> _templates = [];
  final Map<String, HrShift> _shifts = {};
  final List<HrLeaveRequest> _leave = [];
  final List<HrLeaveBalance> _balances = [];
  final List<HrSwap> _swaps = [];
  final Map<String, List<HrAttendanceEvent>> _events = {};
  final Map<String, HrTipPool> _pools = {};
  final Set<String> _approvedLeave = {};
  final Set<String> _markedLeave = {};
  double _forecast = 1;

  /// What the tests check: the last file handed out, the last force flag, etc.
  HrShiftInput? lastShiftInput;
  String? lastExportFormat;

  String get _today => dateToWire(_now);
  String get _weekStart => mondayOfWire(_now);

  String _id(String prefix) => '$prefix-${_seq++}';

  void _seed() {
    _config = const HrConfig(
      roles: [
        HrRole(key: 'bartender', name: 'Bartender', points: 1.2, minPerDay: 2),
        HrRole(key: 'captain', name: 'Captain', points: 1.3, minPerDay: 1),
        HrRole(key: 'chef', name: 'Chef', points: 1.2, minPerDay: 1),
        HrRole(key: 'cashier', name: 'Cashier', points: 1.0, minPerDay: 1),
        HrRole(key: 'manager', name: 'Manager', points: 1.0, minPerDay: 1),
        HrRole(key: 'waiter', name: 'Waiter', points: 1.0, minPerDay: 2),
      ],
      leaveTypes: [
        HrLeaveType(key: 'casual', name: 'Casual', perYear: 8),
        HrLeaveType(key: 'sick', name: 'Sick', perYear: 6),
        HrLeaveType(key: 'earned', name: 'Earned', perYear: 12),
      ],
    );
    HrStaffProfile p(String key, String name, String role, String designation, String cost, bool consent) =>
        HrStaffProfile(
          id: 'st-$key',
          userId: 'u-$key',
          name: name,
          phone: '+91 98765 xxx20${_staff.length + 1}',
          roleKey: role,
          designation: designation,
          hourlyCost: cost,
          maxWeeklyHours: 48,
          whatsappConsent: consent,
        );
    _staff.addAll([
      p('meera', 'Meera', 'bartender', 'Bartender', '220.00', true),
      p('arun', 'Arun', 'captain', 'Captain', '260.00', true),
      p('priya', 'Priya', 'manager', 'Manager', '300.00', true),
      p('daniel', 'Daniel', 'chef', 'Chef', '250.00', false),
      p('ravi', 'Ravi', 'cashier', 'Cashier', '180.00', true),
      HrStaffProfile(
        id: 'st-lena',
        userId: 'u-lena',
        name: 'Lena',
        phone: '+91 98765 xxx206',
        roleKey: 'cashier',
        designation: 'Cashier',
        whatsappConsent: true,
      ),
    ]);
    _stations.addAll(const [
      HrStation(id: 'sn-main', name: 'Main bar'),
      HrStation(id: 'sn-roof', name: 'Rooftop bar'),
      HrStation(id: 'sn-kitchen', name: 'Kitchen'),
      HrStation(id: 'sn-floor', name: 'Floor'),
    ]);
    _templates.addAll(const [
      HrShiftTemplate(id: 'tpl-evening', name: 'Evening', startTime: '16:00', endTime: '00:00'),
      HrShiftTemplate(id: 'tpl-late', name: 'Late', startTime: '19:00', endTime: '02:00', color: 'accent'),
    ]);

    // The board's grid, Monday to Sunday. E = Evening, L = Late, . = off.
    const grid = {
      'meera': '.EELLLE',
      'arun': 'EE.ELLE',
      'priya': 'E.EELL.',
      'daniel': 'EEE.EEE',
      'ravi': '.EEEEL.',
    };
    final week = weekDatesOf(_weekStart);
    for (final e in grid.entries) {
      final profile = _profile('st-${e.key}');
      for (var i = 0; i < 7; i++) {
        final c = e.value[i];
        if (c == '.') continue;
        final tpl = c == 'E' ? _templates[0] : _templates[1];
        var station = tpl.name == 'Late' ? 'sn-main' : null;
        if (e.key == 'meera' && i == 5) station = 'sn-roof';
        final s = _build(_id('sh'), profile, week[i], tpl.startTime, tpl.endTime,
            templateId: tpl.id, stationId: station, brk: 30, status: HrShiftStatus.published);
        _shifts[s.id] = s;
      }
    }
    final cost = _weekCost(_weekStart);
    _forecast = cost / 0.182;

    _approvedLeave.add('st-ravi|${week[0]}');
    _approvedLeave.add('st-ravi|${addDaysWire(_weekStart, 8)}');

    for (final s in _staff) {
      for (final t in _config.leaveTypes) {
        var used = 0.0;
        if (s.id == 'st-meera' && t.key == 'casual') used = 2;
        if (s.id == 'st-ravi' && t.key == 'sick') used = 1;
        _balances.add(HrLeaveBalance(staff: s.ref, typeKey: t.key, year: _now.year, entitled: t.perYear, used: used));
      }
    }

    final nextSunday = addDaysWire(_weekStart, 13);
    final dec = addDaysWire(_weekStart, 21);
    _leave.addAll([
      HrLeaveRequest(
        id: 'lv-meera',
        staff: _profile('st-meera').ref,
        typeKey: 'casual',
        fromDate: nextSunday,
        toDate: nextSunday,
        days: 1,
        balanceAfter: 5,
        clash: const HrClash(roleKey: 'bartender', remaining: 1, min: 2, label: 'Match night'),
      ),
      HrLeaveRequest(
        id: 'lv-ravi',
        staff: _profile('st-ravi').ref,
        typeKey: 'sick',
        fromDate: week[4],
        toDate: week[4],
        days: 1,
        balanceAfter: 4,
        cover: const ['Lena'],
      ),
      HrLeaveRequest(
        id: 'lv-daniel',
        staff: _profile('st-daniel').ref,
        typeKey: 'earned',
        fromDate: dec,
        toDate: addDaysWire(dec, 4),
        days: 5,
        balanceAfter: 7,
      ),
    ]);

    final sunShift = _shifts.values.firstWhere((s) => s.staff.id == 'st-meera' && s.date == week[6]);
    _swaps.add(HrSwap(
      id: 'sw-1',
      status: 'ACCEPTED',
      fromName: 'Meera',
      toName: 'Lena',
      shift: sunShift,
      note: 'Family function',
    ));

    HrAttendanceEvent ev(String type, DateTime at) => HrAttendanceEvent(id: _id('ev'), type: type, at: at, source: 'PIN');
    final d14 = '2026-11-14';
    _events['st-arun|$d14'] = [ev(HrEventType.clockIn, DateTime(2026, 11, 14, 16, 2))];
    _events['st-lena|2026-11-18'] = [ev(HrEventType.clockIn, DateTime(2026, 11, 18, 16, 0))];
    _events['st-meera|2026-11-13'] = [
      ev(HrEventType.clockIn, DateTime(2026, 11, 13, 18, 52)),
      ev(HrEventType.breakStart, DateTime(2026, 11, 13, 22, 0)),
      ev(HrEventType.breakEnd, DateTime(2026, 11, 13, 22, 30)),
      ev(HrEventType.clockOut, DateTime(2026, 11, 14, 2, 5)),
    ];
    _events['st-meera|$_today'] = [ev(HrEventType.clockIn, DateTime(_now.year, _now.month, _now.day, 18, 52))];
    _events['st-arun|$_today'] = [ev(HrEventType.clockIn, DateTime(_now.year, _now.month, _now.day, 19, 14))];
  }

  HrStaffProfile _profile(String id) {
    for (final p in _staff) {
      if (p.id == id) return p;
    }
    throw _err(404, 'NOT_FOUND', 'Staff not found');
  }

  HrShift _build(
    String id,
    HrStaffProfile p,
    String date,
    String start,
    String end, {
    String? templateId,
    String? stationId,
    int brk = 30,
    String? note,
    String status = HrShiftStatus.draft,
  }) {
    final d = wireToDate(date)!;
    final a = parseHhmm(start)!;
    final over = isOvernight(start, end);
    final startAt = DateTime(d.year, d.month, d.day, a ~/ 60, a % 60);
    final b = parseHhmm(end)!;
    final endAt = DateTime(d.year, d.month, d.day + (over ? 1 : 0), b ~/ 60, b % 60);
    String? tplName;
    for (final t in _templates) {
      if (t.id == templateId) tplName = t.name;
    }
    String? stName;
    for (final s in _stations) {
      if (s.id == stationId) stName = s.name;
    }
    return HrShift(
      id: id,
      staff: p.ref,
      date: date,
      startAt: startAt,
      endAt: endAt,
      startTime: start,
      endTime: end,
      overnight: over,
      templateId: templateId,
      templateName: tplName,
      stationId: stationId,
      stationName: stName,
      breakMinutes: brk,
      note: note,
      status: status,
      minutes: shiftMinutes(start, end, brk),
    );
  }

  List<HrShift> _weekShifts(String staffId, String weekStart, {String? except}) {
    final dates = weekDatesOf(weekStart).toSet();
    return [
      for (final s in _shifts.values)
        if (s.staff.id == staffId && !s.isCancelled && dates.contains(s.date) && s.id != except) s,
    ];
  }

  double _weekCost(String weekStart) {
    var cost = 0.0;
    for (final p in _staff) {
      final rate = double.tryParse(p.hourlyCost ?? '');
      if (rate == null) continue;
      final mins = _weekShifts(p.id, weekStart).fold<int>(0, (a, s) => a + s.minutes);
      cost += mins / 60 * rate;
    }
    return cost;
  }

  // --- config / master data ---------------------------------------------------

  @override
  Future<HrConfig> config() async => _config;

  @override
  Future<HrConfig> saveConfig(HrConfig config) async {
    _config = config;
    return _config;
  }

  @override
  Future<List<HrStaffProfile>> staff() async => List.of(_staff);

  @override
  Future<HrStaffProfile> createStaff(HrStaffInput input) async {
    final userId = input.userId ?? '';
    if (_staff.any((s) => s.userId == userId)) throw _err(409, 'STAFF_EXISTS', 'Already a staff member');
    final users = await this.users();
    final name = users.where((u) => u.id == userId).map((u) => u.name).firstOrNull ?? 'New staff';
    final profile = HrStaffProfile(
      id: _id('st'),
      userId: userId,
      name: name,
      phone: '+91 98765 xxx999',
      roleKey: input.roleKey,
      designation: input.designation,
      defaultStationId: input.defaultStationId,
      hourlyCost: input.hourlyCost,
      maxWeeklyHours: input.maxWeeklyHours,
      joinedOn: input.joinedOn,
      whatsappConsent: input.whatsappConsent,
      active: input.active,
    );
    _staff.add(profile);
    return profile;
  }

  @override
  Future<HrStaffProfile> updateStaff(String id, HrStaffInput input) async {
    final i = _staff.indexWhere((s) => s.id == id);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Staff not found');
    final old = _staff[i];
    _staff[i] = HrStaffProfile(
      id: old.id,
      userId: old.userId,
      name: old.name,
      phone: old.phone,
      roleKey: input.roleKey,
      designation: input.designation,
      defaultStationId: input.defaultStationId,
      hourlyCost: input.hourlyCost ?? old.hourlyCost,
      maxWeeklyHours: input.maxWeeklyHours,
      joinedOn: input.joinedOn ?? old.joinedOn,
      whatsappConsent: input.whatsappConsent,
      active: input.active,
    );
    return _staff[i];
  }

  @override
  Future<List<HrUserOption>> users() async => [
        for (final s in _staff) HrUserOption(id: s.userId, name: s.name),
        const HrUserOption(id: 'u-sam', name: 'Sam Thomas'),
      ];

  @override
  Future<List<HrStation>> stations() async => List.of(_stations);

  @override
  Future<HrStation> createStation(String name) async {
    if (_stations.any((s) => s.name.toLowerCase() == name.toLowerCase())) {
      throw _err(409, 'STATION_EXISTS', 'A station with this name exists');
    }
    final s = HrStation(id: _id('sn'), name: name);
    _stations.add(s);
    return s;
  }

  @override
  Future<HrStation> updateStation(String id, {String? name, bool? active}) async {
    final i = _stations.indexWhere((s) => s.id == id);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Station not found');
    _stations[i] = HrStation(id: id, name: name ?? _stations[i].name, active: active ?? _stations[i].active);
    return _stations[i];
  }

  @override
  Future<List<HrShiftTemplate>> templates() async => List.of(_templates);

  HrShiftTemplate _tpl(String id, HrTemplateInput t) => HrShiftTemplate(
        id: id,
        name: t.name,
        startTime: t.startTime,
        endTime: t.endTime,
        breakMinutes: t.breakMinutes,
        color: t.color,
        active: t.active,
      );

  @override
  Future<HrShiftTemplate> createTemplate(HrTemplateInput input) async {
    final t = _tpl(_id('tpl'), input);
    _templates.add(t);
    return t;
  }

  @override
  Future<HrShiftTemplate> updateTemplate(String id, HrTemplateInput input) async {
    final i = _templates.indexWhere((t) => t.id == id);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Template not found');
    _templates[i] = _tpl(id, input);
    return _templates[i];
  }

  // --- roster -------------------------------------------------------------------

  @override
  Future<HrRoster> roster(String weekStart) async {
    final rows = <HrRosterRow>[];
    var uncosted = 0;
    var cost = 0.0;
    var any = false;
    var draft = false;
    for (final p in _staff.where((s) => s.active)) {
      final shifts = _weekShifts(p.id, weekStart)..sort((a, b) => a.date.compareTo(b.date));
      final mins = shifts.fold<int>(0, (a, s) => a + s.minutes);
      if (shifts.isNotEmpty) {
        any = true;
        final rate = double.tryParse(p.hourlyCost ?? '');
        if (rate == null) {
          uncosted++;
        } else {
          cost += mins / 60 * rate;
        }
        if (shifts.any((s) => s.isDraft)) draft = true;
      }
      rows.add(HrRosterRow(staff: p.ref, shifts: shifts, minutes: mins, overHours: mins > p.maxWeeklyHours * 60));
    }
    return HrRoster(
      weekStart: weekStart,
      staff: rows,
      days: [for (final d in weekDatesOf(weekStart)) HrRosterDay(date: d, forecastSales: (_forecast / 7).toStringAsFixed(2))],
      labourCostPercent: any ? double.parse((cost / _forecast * 100).toStringAsFixed(1)) : null,
      uncostedStaff: uncosted,
      published: any && !draft,
      hasDraftChanges: draft,
    );
  }

  ({String start, String end, int brk, String? tpl}) _times(HrShiftInput input) {
    final tid = input.templateId;
    if (tid != null) {
      final t = _templates.firstWhere((x) => x.id == tid, orElse: () => throw _err(404, 'NOT_FOUND', 'Template not found'));
      return (start: t.startTime, end: t.endTime, brk: input.breakMinutes ?? t.breakMinutes, tpl: tid);
    }
    return (start: input.startTime ?? '', end: input.endTime ?? '', brk: input.breakMinutes ?? 30, tpl: null);
  }

  HrShift _checked(String? id, HrShiftInput input) {
    lastShiftInput = input;
    final p = _profile(input.staffId);
    final t = _times(input);
    if (parseHhmm(t.start) == null || parseHhmm(t.end) == null) {
      throw _err(400, 'VALIDATION_FAILED', 'Enter the start and end time');
    }
    if (_approvedLeave.contains('${p.id}|${input.date}') || _markedLeave.contains('${p.id}|${input.date}')) {
      throw _err(409, 'ON_LEAVE', 'On approved leave that day');
    }
    final draft = _build(id ?? _id('sh'), p, input.date, t.start, t.end,
        templateId: t.tpl, stationId: input.stationId, brk: t.brk, note: input.note);
    for (final other in _shifts.values) {
      if (other.id == id || other.isCancelled || other.staff.id != p.id) continue;
      final a = other.startAt!;
      final b = other.endAt!;
      if (draft.startAt!.isBefore(b) && a.isBefore(draft.endAt!)) {
        throw _err(409, 'SHIFT_OVERLAP', 'Overlaps another shift');
      }
    }
    final week = mondayOfWire(wireToDate(input.date)!);
    final mins = _weekShifts(p.id, week, except: id).fold<int>(0, (a, s) => a + s.minutes) + draft.minutes;
    if (!input.force && mins > p.maxWeeklyHours * 60) {
      throw _err(409, 'OVER_WEEKLY_HOURS', 'Over the weekly hours limit');
    }
    return draft;
  }

  @override
  Future<HrShift> createShift(HrShiftInput input) async {
    final s = _checked(null, input);
    _shifts[s.id] = s;
    return s;
  }

  @override
  Future<HrShift> updateShift(String id, HrShiftInput input) async {
    final old = _shifts[id];
    if (old == null) throw _err(404, 'NOT_FOUND', 'Shift not found');
    final s = _checked(id, input);
    _shifts[id] = s; // a changed shift is a draft again
    return s;
  }

  @override
  Future<void> deleteShift(String id) async {
    final old = _shifts[id];
    if (old == null) throw _err(404, 'NOT_FOUND', 'Shift not found');
    _shifts[id] = _copy(old, status: HrShiftStatus.cancelled);
  }

  HrShift _copy(HrShift s, {String? status}) => HrShift(
        id: s.id,
        staff: s.staff,
        date: s.date,
        startAt: s.startAt,
        endAt: s.endAt,
        startTime: s.startTime,
        endTime: s.endTime,
        overnight: s.overnight,
        templateId: s.templateId,
        templateName: s.templateName,
        stationId: s.stationId,
        stationName: s.stationName,
        breakMinutes: s.breakMinutes,
        note: s.note,
        status: status ?? s.status,
        minutes: s.minutes,
      );

  @override
  Future<HrCopyResult> copyWeek({required String fromWeekStart, required String toWeekStart}) async {
    final from = wireToDate(fromWeekStart)!;
    final to = wireToDate(toWeekStart)!;
    final offset = DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
    final dates = weekDatesOf(fromWeekStart).toSet();
    var created = 0;
    final skipped = <HrSkippedShift>[];
    for (final s in List.of(_shifts.values)) {
      if (s.isCancelled || !dates.contains(s.date)) continue;
      final date = addDaysWire(s.date, offset);
      final p = _profile(s.staff.id);
      if (!p.active) {
        skipped.add(HrSkippedShift(staffId: p.id, date: date, reason: 'INACTIVE'));
        continue;
      }
      if (_approvedLeave.contains('${p.id}|$date')) {
        skipped.add(HrSkippedShift(staffId: p.id, date: date, reason: 'ON_LEAVE'));
        continue;
      }
      final n = _build(_id('sh'), p, date, s.startTime, s.endTime,
          templateId: s.templateId, stationId: s.stationId, brk: s.breakMinutes, note: s.note);
      _shifts[n.id] = n;
      created++;
    }
    return HrCopyResult(created: created, skipped: skipped);
  }

  @override
  Future<HrPublishResult> publish(String weekStart) async {
    final dates = weekDatesOf(weekStart).toSet();
    var published = 0;
    final people = <String>{};
    for (final s in List.of(_shifts.values)) {
      if (s.isCancelled || !dates.contains(s.date) || !s.isDraft) continue;
      _shifts[s.id] = _copy(s, status: HrShiftStatus.published);
      published++;
      final p = _profile(s.staff.id);
      if (p.whatsappConsent && (p.phone ?? '').isNotEmpty) people.add(p.id);
    }
    return HrPublishResult(published: published, notified: people.length);
  }

  @override
  Future<List<HrCoverCandidate>> cover(String shiftId) async {
    final shift = _shifts[shiftId];
    if (shift == null) throw _err(404, 'NOT_FOUND', 'Shift not found');
    final role = _profile(shift.staff.id).roleKey;
    final week = mondayOfWire(wireToDate(shift.date)!);
    final out = <HrCoverCandidate>[];
    for (final p in _staff) {
      if (!p.active || p.id == shift.staff.id || p.roleKey != role) continue;
      if (_weekShifts(p.id, week).any((s) => s.date == shift.date)) continue;
      if (_approvedLeave.contains('${p.id}|${shift.date}')) continue;
      final mins = _weekShifts(p.id, week).fold<int>(0, (a, s) => a + s.minutes);
      if (mins + shift.minutes > p.maxWeeklyHours * 60) continue;
      out.add(HrCoverCandidate(staff: p.ref, weekMinutes: mins));
    }
    out.sort((a, b) => (a.weekMinutes ?? 0).compareTo(b.weekMinutes ?? 0));
    return out;
  }

  // --- leave and swaps -----------------------------------------------------------

  @override
  Future<List<HrLeaveRequest>> leave({String? status, String? from, String? to}) async => [
        for (final r in _leave)
          if ((status == null || status.isEmpty || r.status == status) &&
              (from == null || r.toDate.compareTo(from) >= 0) &&
              (to == null || r.fromDate.compareTo(to) <= 0))
            r,
      ];

  HrLeaveRequest _leaveWith(HrLeaveRequest r, String status) => HrLeaveRequest(
        id: r.id,
        staff: r.staff,
        typeKey: r.typeKey,
        fromDate: r.fromDate,
        toDate: r.toDate,
        days: r.days,
        reason: r.reason,
        status: status,
        balanceAfter: r.balanceAfter,
        clash: r.clash,
        cover: r.cover,
      );

  @override
  Future<HrLeaveDecision> approveLeave(String id) async {
    final i = _leave.indexWhere((r) => r.id == id);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Request not found');
    final r = _leave[i];
    _leave[i] = _leaveWith(r, HrLeaveStatus.approved);
    final cancelled = <HrShift>[];
    var d = r.fromDate;
    while (d.compareTo(r.toDate) <= 0) {
      _approvedLeave.add('${r.staff.id}|$d');
      for (final s in List.of(_shifts.values)) {
        if (s.staff.id == r.staff.id && s.date == d && !s.isCancelled) {
          final c = _copy(s, status: HrShiftStatus.cancelled);
          _shifts[s.id] = c;
          cancelled.add(c);
        }
      }
      d = addDaysWire(d, 1);
    }
    final b = _balances.indexWhere((x) => x.staff.id == r.staff.id && x.typeKey == r.typeKey);
    if (b >= 0) {
      final o = _balances[b];
      _balances[b] = HrLeaveBalance(
        staff: o.staff,
        typeKey: o.typeKey,
        year: o.year,
        entitled: o.entitled,
        adjusted: o.adjusted,
        used: o.used + r.days,
      );
    }
    return HrLeaveDecision(request: _leave[i], cancelledShifts: cancelled);
  }

  @override
  Future<HrLeaveRequest> declineLeave(String id) async {
    final i = _leave.indexWhere((r) => r.id == id);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Request not found');
    _leave[i] = _leaveWith(_leave[i], HrLeaveStatus.declined);
    return _leave[i];
  }

  @override
  Future<List<HrLeaveBalance>> leaveBalances() async => List.of(_balances);

  @override
  Future<void> adjustBalance(String staffId,
      {required String typeKey, required double adjusted, required String reason}) async {
    if (reason.trim().isEmpty) throw _err(400, 'REASON_REQUIRED', 'A reason is needed');
    final b = _balances.indexWhere((x) => x.staff.id == staffId && x.typeKey == typeKey);
    if (b < 0) throw _err(404, 'NOT_FOUND', 'Balance not found');
    final o = _balances[b];
    _balances[b] = HrLeaveBalance(
      staff: o.staff,
      typeKey: o.typeKey,
      year: o.year,
      entitled: o.entitled,
      adjusted: adjusted,
      used: o.used,
      pending: o.pending,
    );
  }

  @override
  Future<List<HrSwap>> swaps() async => List.of(_swaps);

  HrSwap _swapWith(HrSwap s, String status) =>
      HrSwap(id: s.id, status: status, fromName: s.fromName, toName: s.toName, shift: s.shift, note: s.note);

  @override
  Future<void> approveSwap(String id) async {
    final i = _swaps.indexWhere((s) => s.id == id);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Swap not found');
    final swap = _swaps[i];
    final shift = swap.shift;
    if (shift != null) {
      final to = _staff.firstWhere((p) => p.name == swap.toName);
      final moved = _build(shift.id, to, shift.date, shift.startTime, shift.endTime,
          templateId: shift.templateId, stationId: shift.stationId, brk: shift.breakMinutes, status: HrShiftStatus.published);
      _shifts[shift.id] = moved;
    }
    _swaps[i] = _swapWith(swap, 'APPROVED');
  }

  @override
  Future<void> declineSwap(String id) async {
    final i = _swaps.indexWhere((s) => s.id == id);
    if (i < 0) throw _err(404, 'NOT_FOUND', 'Swap not found');
    _swaps[i] = _swapWith(_swaps[i], 'DECLINED');
  }

  // --- attendance --------------------------------------------------------------

  HrAttendanceDay _day(String key) {
    final parts = key.split('|');
    final staff = _profile(parts[0]);
    final events = _events[key] ?? const <HrAttendanceEvent>[];
    final live = [for (final e in events) if (!e.voided) e]..sort((a, b) => a.at.compareTo(b.at));
    DateTime? firstIn;
    DateTime? lastOut;
    DateTime? breakStart;
    var breaks = 0;
    for (final e in live) {
      switch (e.type) {
        case HrEventType.clockIn:
          firstIn ??= e.at;
        case HrEventType.clockOut:
          lastOut = e.at;
        case HrEventType.breakStart:
          breakStart = e.at;
        case HrEventType.breakEnd:
          if (breakStart != null) breaks += e.at.difference(breakStart).inMinutes;
          breakStart = null;
      }
    }
    final missing = firstIn != null && lastOut == null && parts[1].compareTo(_today) < 0;
    final worked = firstIn != null && lastOut != null ? lastOut.difference(firstIn).inMinutes - breaks : 0;
    return HrAttendanceDay(
      staff: staff.ref,
      date: parts[1],
      events: events,
      workedMinutes: worked,
      flags: {
        if (missing) HrFlag.missingClockOut,
        if (events.any((e) => e.editReason != null)) HrFlag.edited,
        if (parts[1] == _today && parts[0] == 'st-arun') HrFlag.late,
      },
    );
  }

  @override
  Future<List<HrAttendanceRow>> attendanceToday() async {
    HrShift? shiftOf(String staffId) {
      for (final s in _shifts.values) {
        if (s.staff.id == staffId && s.date == _today && !s.isCancelled) return s;
      }
      return null;
    }

    final rows = <HrAttendanceRow>[];
    for (final id in ['st-meera', 'st-arun', 'st-ravi']) {
      final p = _profile(id);
      final events = [for (final e in _events['$id|$_today'] ?? const <HrAttendanceEvent>[]) if (!e.voided) e];
      final firstIn = events.where((e) => e.type == HrEventType.clockIn).map((e) => e.at).firstOrNull;
      var status = firstIn != null ? HrAttStatus.onShift : HrAttStatus.absent;
      var late = 0;
      final shift = shiftOf(id);
      if (firstIn != null && shift?.startAt != null) {
        late = firstIn.difference(shift!.startAt!).inMinutes;
        if (late > _config.lateGraceMinutes) status = HrAttStatus.late;
      }
      if (_markedLeave.contains('$id|$_today') || _approvedLeave.contains('$id|$_today')) status = HrAttStatus.onLeave;
      rows.add(HrAttendanceRow(
        staff: p.ref,
        shift: shift,
        firstIn: firstIn,
        status: status,
        lateMinutes: late > _config.lateGraceMinutes ? late : 0,
      ));
    }
    return rows;
  }

  @override
  Future<List<HrAttendanceDay>> attendance({required String from, required String to, String? staffId}) async {
    final days = <HrAttendanceDay>[];
    for (final key in _events.keys) {
      final parts = key.split('|');
      if (parts[1].compareTo(from) < 0 || parts[1].compareTo(to) > 0) continue;
      if (staffId != null && staffId.isNotEmpty && parts[0] != staffId) continue;
      days.add(_day(key));
    }
    days.sort((a, b) => b.date.compareTo(a.date));
    return days;
  }

  @override
  Future<void> addEvent({required String staffId, required String type, required DateTime at, required String reason}) async {
    if (reason.trim().isEmpty) throw _err(400, 'REASON_REQUIRED', 'A reason is needed');
    // A clock-out after midnight still belongs to the day the shift started.
    final key = _events.keys.firstWhere(
      (k) => k.startsWith('$staffId|') && at.difference(DateTime.parse(k.split('|')[1])).inHours < 30 && !at.isBefore(DateTime.parse(k.split('|')[1])),
      orElse: () => '$staffId|${dateToWire(at)}',
    );
    (_events[key] ??= []).add(HrAttendanceEvent(
      id: _id('ev'),
      type: type,
      at: at,
      source: 'MANAGER',
      editReason: reason,
    ));
  }

  @override
  Future<void> editEvent(String id, {required DateTime at, required String reason}) async {
    if (reason.trim().isEmpty) throw _err(400, 'REASON_REQUIRED', 'A reason is needed');
    for (final list in _events.values) {
      final i = list.indexWhere((e) => e.id == id);
      if (i < 0) continue;
      final old = list[i];
      list[i] = HrAttendanceEvent(id: old.id, type: old.type, at: old.at, source: old.source, editReason: old.editReason, voided: true);
      list.add(HrAttendanceEvent(id: _id('ev'), type: old.type, at: at, source: 'MANAGER', editReason: reason));
      return;
    }
    throw _err(404, 'NOT_FOUND', 'Event not found');
  }

  @override
  Future<void> markLeave({required String staffId, required String date, required String typeKey}) async {
    _markedLeave.add('$staffId|$date');
    for (final s in List.of(_shifts.values)) {
      if (s.staff.id == staffId && s.date == date && !s.isCancelled) {
        _shifts[s.id] = _copy(s, status: HrShiftStatus.cancelled);
      }
    }
  }

  // --- tips ----------------------------------------------------------------------

  HrTipPool _computePool(String weekStart, {String? method, List<HrTipAdjustment>? adjustments}) {
    final old = _pools[weekStart];
    final m = method ?? old?.method ?? _config.tipsMethod;
    final allocated = weekStart.compareTo(_weekStart) <= 0;
    final hours = {'st-meera': 46.0, 'st-arun': 48.0, 'st-priya': 40.0, 'st-daniel': 48.0, 'st-ravi': 40.0};
    final entries = [
      for (final e in hours.entries)
        (staff: _profile(e.key), hours: allocated ? e.value : 0.0, points: _config.role(_profile(e.key).roleKey)?.points ?? 1.0),
    ];
    final weights = [
      for (final e in entries)
        switch (m) {
          HrTipMethod.equal => e.hours > 0 ? 1.0 : 0.0,
          HrTipMethod.hours => e.hours,
          _ => e.hours * e.points,
        },
    ];
    final total = weights.fold<double>(0, (a, b) => a + b);
    const tips = 31200.0;
    const service = 12540.0;
    final house = (service * _config.houseSharePercentOfService / 100);
    final pool = allocated ? tips + service - house : 0.0;
    final paise = <int>[];
    for (final w in weights) {
      paise.add(total == 0 ? 0 : (pool * 100 * w / total).floor());
    }
    if (total > 0) {
      final rest = (pool * 100).round() - paise.fold<int>(0, (a, b) => a + b);
      final big = weights.indexOf(weights.reduce((a, b) => a > b ? a : b));
      paise[big] += rest;
    }
    final lines = <HrTipLine>[];
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      HrTipLine? prev;
      for (final l in old?.lines ?? const <HrTipLine>[]) {
        if (l.staffId == e.staff.id) prev = l;
      }
      final adj = adjustments?.where((a) => a.staffId == e.staff.id).firstOrNull;
      lines.add(HrTipLine(
        staffId: e.staff.id,
        name: e.staff.name,
        roleKey: e.staff.roleKey,
        points: e.points,
        hours: e.hours,
        share: total == 0 ? 0 : weights[i] / total,
        amount: (paise[i] / 100).toStringAsFixed(2),
        adjustment: adj != null ? adj.adjustment : (prev?.adjustment ?? '0.00'),
        adjustNote: adj != null ? adj.note : prev?.adjustNote,
      ));
    }
    return HrTipPool(
      weekStart: weekStart,
      tips: allocated ? tips.toStringAsFixed(2) : '0.00',
      serviceCharge: allocated ? service.toStringAsFixed(2) : '0.00',
      houseShare: allocated ? house.toStringAsFixed(2) : '0.00',
      pool: pool.toStringAsFixed(2),
      method: m,
      status: old?.status ?? 'DRAFT',
      lines: lines,
    );
  }

  @override
  Future<HrTipPool> tips(String weekStart) async {
    final old = _pools[weekStart];
    if (old != null && old.locked) return old;
    return _computePool(weekStart);
  }

  @override
  Future<HrTipPool> saveTips(String weekStart, {String? method, List<HrTipAdjustment>? adjustments}) async {
    if (_pools[weekStart]?.locked ?? false) throw _err(409, 'TIP_POOL_LOCKED', 'This week is already locked');
    final pool = _computePool(weekStart, method: method, adjustments: adjustments);
    _pools[weekStart] = pool;
    return pool;
  }

  @override
  Future<HrTipPool> lockTips(String weekStart) async {
    if (_pools[weekStart]?.locked ?? false) throw _err(409, 'TIP_POOL_LOCKED', 'This week is already locked');
    final pool = _computePool(weekStart);
    if (pool.lines.every((l) => l.hours == 0)) {
      throw _err(409, 'TIP_POOL_UNALLOCATED', 'Nobody has hours this week');
    }
    final locked = HrTipPool(
      weekStart: pool.weekStart,
      tips: pool.tips,
      serviceCharge: pool.serviceCharge,
      houseShare: pool.houseShare,
      pool: pool.pool,
      method: pool.method,
      status: 'LOCKED',
      lines: pool.lines,
    );
    _pools[weekStart] = locked;
    return locked;
  }

  // --- payroll -------------------------------------------------------------------

  List<HrPayrollBlocker> _blockers(String from, String to) {
    final out = <HrPayrollBlocker>[];
    for (final key in _events.keys) {
      final parts = key.split('|');
      if (parts[1].compareTo(from) < 0 || parts[1].compareTo(to) > 0) continue;
      final day = _day(key);
      if (day.flags.contains(HrFlag.missingClockOut)) {
        out.add(HrPayrollBlocker(staffId: parts[0], name: day.staff.name, date: parts[1], kind: 'MISSING_CLOCK_OUT'));
      }
    }
    out.sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  @override
  Future<HrPayrollPreview> payrollPreview({required String from, required String to, List<String> outletIds = const []}) async =>
      HrPayrollPreview(
        staffCount: 15,
        hours: 2840,
        overtime: 112,
        tipsAndService: '196400.00',
        blockers: _blockers(from, to),
      );

  @override
  Future<HrFile> payrollExport({
    required String from,
    required String to,
    required String format,
    List<String> outletIds = const [],
  }) async {
    final blockers = _blockers(from, to);
    if (blockers.isNotEmpty) {
      throw _err(409, 'PAYROLL_BLOCKED', '${blockers.length} staff have missing clock-outs');
    }
    lastExportFormat = format;
    final ext = format == HrExportFormat.xlsx ? 'xlsx' : 'csv';
    return HrFile(
      bytes: const [80, 75],
      filename: 'payroll-$format-$from-$to.$ext',
      mimeType: ext == 'csv' ? 'text/csv' : 'application/octet-stream',
    );
  }
}
