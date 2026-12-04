import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../accounting/data/accounting_models.dart' show dateToWire, wireToDate;
import '../data/hr_models.dart';
import '../data/hr_providers.dart';
import '../data/hr_repository.dart';
import '../domain/hr_rules.dart';
import 'hr_l10n.dart';
import 'hr_widgets.dart';

/// The Attendance tab: today against the roster (with Edit, Mark leave and Find cover) and a
/// date-range view with flags (missing clock-out, late, absent, edited).
class AttendanceTab extends ConsumerStatefulWidget {
  const AttendanceTab({super.key});

  @override
  ConsumerState<AttendanceTab> createState() => _AttendanceTabState();
}

class _AttendanceTabState extends ConsumerState<AttendanceTab> {
  late final TextEditingController _from;
  late final TextEditingController _to;
  late HrAttendanceQuery _query;
  String _staff = '';
  String? _rangeError;

  @override
  void initState() {
    super.initState();
    final today = ref.read(hrClockProvider)();
    final from = dateToWire(DateTime(today.year, today.month, today.day - 6));
    final to = dateToWire(today);
    _from = TextEditingController(text: from);
    _to = TextEditingController(text: to);
    _query = (from, to, '');
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _apply() {
    final l = context.hrL10n;
    final from = _from.text.trim();
    final to = _to.text.trim();
    final problem = hrRangeProblem(from, to);
    if (problem != null) {
      setState(() => _rangeError = problem == 'order' ? l.hr_err_range_order : l.hr_err_date_invalid);
      return;
    }
    setState(() {
      _rangeError = null;
      _query = (from, to, _staff);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.hrAttendance, AccessLevel.edit);
    final today = ref.watch(hrAttendanceTodayProvider);
    final range = ref.watch(hrAttendanceProvider(_query));
    final staff = ref.watch(hrStaffProvider).valueOrNull ?? const <HrStaffProfile>[];
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        HrSection(
          title: l.hr_att_today_title,
          trailing: Text(l.hr_att_today_hint, style: TextStyle(color: t.color.content.secondary)),
          child: today.when(
            loading: () => const HrLoading(),
            error: (e, _) => ErrorState(
              message: hrErrorMessage(l, e),
              onRetry: () => ref.invalidate(hrAttendanceTodayProvider),
            ),
            data: (rows) => rows.isEmpty
                ? EmptyState(title: l.hr_att_today_empty)
                : _TodayTable(rows: rows, canEdit: canEdit),
          ),
        ),
        SizedBox(height: t.spacing.md),
        HrSection(
          title: l.hr_att_range_title,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  HrSized(
                    width: 170,
                    child: HrDateField(
                      key: const ValueKey('hr-att-from'),
                      label: l.hr_from,
                      controller: _from,
                      errorText: _rangeError,
                    ),
                  ),
                  HrSized(
                    width: 170,
                    child: HrDateField(key: const ValueKey('hr-att-to'), label: l.hr_to, controller: _to),
                  ),
                  HrSized(
                    width: 200,
                    child: AppSelect<String>(
                      key: const ValueKey('hr-att-staff'),
                      label: l.hr_att_staff_filter,
                      value: _staff,
                      items: [
                        AppSelectItem<String>('', l.hr_att_everyone),
                        for (final p in staff) AppSelectItem<String>(p.id, p.name),
                      ],
                      onChanged: (v) => setState(() => _staff = v ?? ''),
                    ),
                  ),
                  AppButton(key: const ValueKey('hr-att-apply'), label: l.hr_apply, onPressed: _apply),
                ],
              ),
              SizedBox(height: t.spacing.md),
              range.when(
                loading: () => const HrLoading(),
                error: (e, _) => ErrorState(
                  message: hrErrorMessage(l, e),
                  onRetry: () => ref.invalidate(hrAttendanceProvider),
                ),
                data: (days) => days.isEmpty
                    ? EmptyState(title: l.hr_att_range_empty)
                    : _RangeTable(days: days, canEdit: canEdit),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TodayTable extends ConsumerWidget {
  const _TodayTable({required this.rows, required this.canEdit});

  final List<HrAttendanceRow> rows;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrL10n;
    final today = dateToWire(ref.watch(hrClockProvider)());
    return HrTable(
      lastIsActions: true,
      flex: const [2, 2, 2, 1, 2, 3],
      headers: [l.hr_col_staff, l.hr_att_col_scheduled, l.hr_att_col_in, l.hr_att_col_break, l.hr_att_col_status, l.hr_col_actions],
      rowKeys: [for (final r in rows) ValueKey('hr-today-${r.staff.id}')],
      rows: [
        for (final r in rows)
          [
            Text(r.staff.name),
            Text(r.shift == null ? '—' : timeLabel(r.shift!.startTime), key: ValueKey('hr-today-sched-${r.staff.id}')),
            Text(r.firstIn == null ? '—' : clockLabel(r.firstIn!), key: ValueKey('hr-today-in-${r.staff.id}')),
            Text(r.breakMinutes > 0 ? l.hr_minutes_short(r.breakMinutes) : '—'),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(
                key: ValueKey('hr-today-status-${r.staff.id}'),
                label: hrAttStatusLabel(l, r),
                tone: hrStatusTone(attendanceTone(r.status)),
              ),
            ),
            if (!canEdit)
              const SizedBox.shrink()
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    key: ValueKey('hr-today-edit-${r.staff.id}'),
                    label: l.hr_edit,
                    size: AppControlSize.sm,
                    onPressed: () => showAttendanceEventsDialog(context, staff: r.staff, date: today),
                  ),
                  if (r.status == HrAttStatus.absent || r.status == HrAttStatus.late) ...[
                    AppButton(
                      key: ValueKey('hr-today-leave-${r.staff.id}'),
                      label: l.hr_att_mark_leave,
                      size: AppControlSize.sm,
                      onPressed: () => showMarkLeaveDialog(context, staff: r.staff, date: today),
                    ),
                    if (r.shift != null)
                      AppButton(
                        key: ValueKey('hr-today-cover-${r.staff.id}'),
                        label: l.hr_att_find_cover,
                        size: AppControlSize.sm,
                        onPressed: () => showFindCoverDialog(context, shift: r.shift!),
                      ),
                  ],
                ],
              ),
          ],
      ],
    );
  }
}

class _RangeTable extends StatelessWidget {
  const _RangeTable({required this.days, required this.canEdit});

  final List<HrAttendanceDay> days;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    String key(HrAttendanceDay d) => '${d.staff.id}-${d.date}';
    HrAttendanceEvent? first(HrAttendanceDay d, String type) {
      final list = [for (final e in d.liveEvents) if (e.type == type) e];
      if (list.isEmpty) return null;
      return type == HrEventType.clockOut ? list.last : list.first;
    }

    return HrTable(
      lastIsActions: true,
      flex: const [2, 2, 1, 1, 1, 1, 3, 2],
      headers: [
        l.hr_staff_col_name,
        l.hr_att_col_date,
        l.hr_att_col_in,
        l.hr_att_col_out,
        l.hr_att_col_worked,
        l.hr_att_col_overtime,
        l.hr_att_col_flags,
        l.hr_col_actions,
      ],
      rowKeys: [for (final d in days) ValueKey('hr-day-${key(d)}')],
      rows: [
        for (final d in days)
          [
            Text(d.staff.name),
            Text(hrDayTitle(d.date)),
            Text(first(d, HrEventType.clockIn) == null ? '—' : clockLabel(first(d, HrEventType.clockIn)!.at)),
            Text(first(d, HrEventType.clockOut) == null ? '—' : clockLabel(first(d, HrEventType.clockOut)!.at)),
            Text(d.workedMinutes == 0 ? '—' : durationLabel(d.workedMinutes), key: ValueKey('hr-day-worked-${key(d)}')),
            Text(d.overtimeMinutes == 0 ? '—' : durationLabel(d.overtimeMinutes)),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in d.flags)
                  StatusBadge(key: ValueKey('hr-flag-$f-${key(d)}'), label: hrFlagLabel(l, f), tone: hrFlagTone(f)),
              ],
            ),
            canEdit
                ? Wrap(children: [
                    AppButton(
                      key: ValueKey('hr-day-edit-${key(d)}'),
                      label: l.hr_edit,
                      size: AppControlSize.sm,
                      onPressed: () => showAttendanceEventsDialog(context, staff: d.staff, date: d.date),
                    ),
                  ])
                : const SizedBox.shrink(),
          ],
      ],
    );
  }
}

// --- events -------------------------------------------------------------------

/// The events of one staff member's day: edit one (the old one is voided and a new one inserted,
/// with a reason) or add one (for example a missing clock-out).
Future<void> showAttendanceEventsDialog(
  BuildContext context, {
  required HrStaffRef staff,
  required String date,
}) =>
    showDialog<void>(context: context, builder: (_) => _EventsDialog(staff: staff, date: date));

class _EventsDialog extends ConsumerWidget {
  const _EventsDialog({required this.staff, required this.date});

  final HrStaffRef staff;
  final String date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrL10n;
    final t = context.tokens;
    final query = (date, date, staff.id);
    final day = ref.watch(hrAttendanceProvider(query));
    return PosDialogFrame(
      title: l.hr_events_title(staff.name, hrDayTitle(date)),
      width: 560,
      actions: [
        AppButton(
          key: const ValueKey('hr-events-add'),
          label: l.hr_events_add,
          onPressed: () async {
            final saved = await showDialog<bool>(
              context: context,
              builder: (_) => _EventForm(staff: staff, date: date),
            );
            if (saved == true) refreshHrAttendance(ref);
          },
        ),
        AppButton(
          key: const ValueKey('hr-events-close'),
          label: l.hr_close,
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: day.when(
        loading: () => const SizedBox(height: 80, child: HrLoading()),
        error: (e, _) => Text(hrErrorMessage(l, e)),
        data: (days) {
          final events = [for (final d in days) ...d.events]..sort((a, b) => a.at.compareTo(b.at));
          if (events.isEmpty) return Text(l.hr_events_empty);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in events)
                Padding(
                  key: ValueKey('hr-event-row-${e.id}'),
                  padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                  child: Opacity(
                    opacity: e.voided ? 0.5 : 1,
                    child: Wrap(
                      spacing: t.spacing.sm,
                      runSpacing: t.spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(hrEventTypeLabel(l, e.type), style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(clockLabel(e.at)),
                        if (e.voided) StatusBadge(label: l.hr_event_voided),
                        if (!e.voided && e.source == 'MANAGER') StatusBadge(label: l.hr_flag_edited),
                        if ((e.editReason ?? '').isNotEmpty)
                          Text(e.editReason!, style: TextStyle(color: t.color.content.secondary)),
                        if (!e.voided)
                          AppButton(
                            key: ValueKey('hr-event-edit-${e.id}'),
                            label: l.hr_edit,
                            size: AppControlSize.sm,
                            onPressed: () async {
                              final saved = await showDialog<bool>(
                                context: context,
                                builder: (_) => _EventForm(staff: staff, date: date, existing: e),
                              );
                              if (saved == true) refreshHrAttendance(ref);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Edit one event's time, or add an event, always with a reason.
class _EventForm extends ConsumerStatefulWidget {
  const _EventForm({required this.staff, required this.date, this.existing});

  final HrStaffRef staff;
  final String date;
  final HrAttendanceEvent? existing;

  @override
  ConsumerState<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends ConsumerState<_EventForm> {
  late final TextEditingController _date;
  late final TextEditingController _time;
  final _reason = TextEditingController();
  String _type = HrEventType.clockOut;
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _date = TextEditingController(text: e == null ? widget.date : dateToWire(e.at));
    _time = TextEditingController(text: e == null ? '' : hhmmOf(e.at));
  }

  @override
  void dispose() {
    _date.dispose();
    _time.dispose();
    _reason.dispose();
    super.dispose();
  }

  DateTime? get _at {
    final d = wireToDate(_date.text.trim());
    final m = parseHhmm(_time.text);
    if (d == null || m == null || hrRangeProblem(_date.text.trim(), _date.text.trim()) != null) return null;
    return DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
  }

  Future<void> _save() async {
    final l = context.hrL10n;
    setState(() => _tried = true);
    final at = _at;
    if (at == null || _reason.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(hrRepositoryProvider);
      final e = widget.existing;
      if (e == null) {
        await repo.addEvent(staffId: widget.staff.id, type: _type, at: at, reason: _reason.text.trim());
      } else {
        await repo.editEvent(e.id, at: at, reason: _reason.text.trim());
      }
      if (!mounted) return;
      showAppToast(context, l.hr_event_saved);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = hrErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final adding = widget.existing == null;
    return PosDialogFrame(
      title: adding ? l.hr_event_add_title : l.hr_event_edit_title,
      subtitle: widget.staff.name,
      width: 460,
      actions: [
        AppButton(
          key: const ValueKey('hr-event-cancel'),
          label: l.hr_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('hr-event-save'),
          label: l.hr_save,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (adding) ...[
            AppSelect<String>(
              key: const ValueKey('hr-event-type'),
              label: l.hr_event_type,
              value: _type,
              items: [for (final x in HrEventType.all) AppSelectItem<String>(x, hrEventTypeLabel(l, x))],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            SizedBox(height: t.spacing.sm),
          ],
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              HrSized(
                width: 180,
                child: HrDateField(
                  key: const ValueKey('hr-event-date'),
                  label: l.hr_shift_date,
                  controller: _date,
                  errorText: _tried && _at == null && parseHhmm(_time.text) != null ? l.hr_err_date_invalid : null,
                ),
              ),
              HrSized(
                width: 140,
                child: AppTextField(
                  key: const ValueKey('hr-event-time'),
                  label: l.hr_event_time,
                  controller: _time,
                  hint: 'HH:mm',
                  errorText: _tried && parseHhmm(_time.text) == null ? l.hr_shift_err_time : null,
                ),
              ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('hr-event-reason'),
            label: l.hr_event_reason,
            controller: _reason,
            errorText: _tried && _reason.text.trim().isEmpty ? l.hr_err_reason_required : null,
            onChanged: (_) => setState(() {}),
          ),
          HrErrorLine(_error),
        ],
      ),
    );
  }
}

// --- mark leave ---------------------------------------------------------------

/// Marks [staff] on leave for [date]: an approved leave request that cancels the day's shift.
Future<void> showMarkLeaveDialog(BuildContext context, {required HrStaffRef staff, required String date}) =>
    showDialog<void>(context: context, builder: (_) => _MarkLeaveDialog(staff: staff, date: date));

class _MarkLeaveDialog extends ConsumerStatefulWidget {
  const _MarkLeaveDialog({required this.staff, required this.date});

  final HrStaffRef staff;
  final String date;

  @override
  ConsumerState<_MarkLeaveDialog> createState() => _MarkLeaveDialogState();
}

class _MarkLeaveDialogState extends ConsumerState<_MarkLeaveDialog> {
  String? _type;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final l = context.hrL10n;
    final type = _type;
    if (type == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).markLeave(staffId: widget.staff.id, date: widget.date, typeKey: type);
      refreshHrAttendance(ref);
      ref.invalidate(hrRosterProvider);
      ref.invalidate(hrBalancesProvider);
      if (!mounted) return;
      showAppToast(context, l.hr_markleave_done(widget.staff.name));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = hrErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final config = ref.watch(hrConfigProvider);
    final types = config.valueOrNull?.leaveTypes ?? const <HrLeaveType>[];
    if (_type == null && types.isNotEmpty) _type = types.first.key;
    return PosDialogFrame(
      title: l.hr_markleave_title(widget.staff.name),
      subtitle: hrDayTitle(widget.date),
      width: 440,
      actions: [
        AppButton(
          key: const ValueKey('hr-markleave-cancel'),
          label: l.hr_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('hr-markleave-save'),
          label: l.hr_markleave_confirm,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _type == null ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('hr-markleave-type'),
            label: l.hr_leave_col_type,
            value: _type,
            items: [for (final x in types) AppSelectItem<String>(x.key, x.name)],
            onChanged: (v) => setState(() => _type = v),
          ),
          HrErrorLine(_error),
        ],
      ),
    );
  }
}

// --- find cover ---------------------------------------------------------------

/// Same role, not rostered, not on leave, under the hours limit: assign one to [shift].
Future<void> showFindCoverDialog(BuildContext context, {required HrShift shift}) =>
    showDialog<void>(context: context, builder: (_) => _CoverDialog(shift: shift));

class _CoverDialog extends ConsumerStatefulWidget {
  const _CoverDialog({required this.shift});

  final HrShift shift;

  @override
  ConsumerState<_CoverDialog> createState() => _CoverDialogState();
}

class _CoverDialogState extends ConsumerState<_CoverDialog> {
  late final Future<List<HrCoverCandidate>> _candidates;
  String? _busyId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _candidates = ref.read(hrRepositoryProvider).cover(widget.shift.id);
  }

  Future<void> _assign(HrCoverCandidate c) async {
    final l = context.hrL10n;
    final s = widget.shift;
    setState(() {
      _busyId = c.staff.id;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).createShift(HrShiftInput(
            staffId: c.staff.id,
            date: s.date,
            templateId: s.templateId,
            startTime: s.templateId == null ? s.startTime : null,
            endTime: s.templateId == null ? s.endTime : null,
            stationId: s.stationId,
            breakMinutes: s.breakMinutes,
            note: s.note,
          ));
      refreshHrRoster(ref);
      if (!mounted) return;
      showAppToast(context, l.hr_cover_assigned(c.staff.name, timeLabel(s.startTime)));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busyId = null;
          _error = hrErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final s = widget.shift;
    return PosDialogFrame(
      title: l.hr_cover_title(s.staff.name),
      subtitle: '${hrDayTitle(s.date)} · ${timeRangeLabel(s.startTime, s.endTime)}',
      width: 480,
      actions: [
        AppButton(
          key: const ValueKey('hr-cover-close'),
          label: l.hr_close,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: FutureBuilder<List<HrCoverCandidate>>(
        future: _candidates,
        builder: (context, snap) {
          if (snap.hasError) return Text(hrErrorMessage(l, snap.error!));
          if (!snap.hasData) return const SizedBox(height: 80, child: HrLoading());
          final list = snap.data!;
          if (list.isEmpty) return Text(l.hr_cover_none, key: const ValueKey('hr-cover-none'));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final c in list)
                Padding(
                  key: ValueKey('hr-cover-row-${c.staff.id}'),
                  padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                  child: Wrap(
                    spacing: t.spacing.sm,
                    runSpacing: t.spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(c.staff.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (c.weekMinutes != null)
                        Text(l.hr_cover_hours(minutesAsHours(c.weekMinutes!)), style: TextStyle(color: t.color.content.secondary)),
                      AppButton(
                        key: ValueKey('hr-cover-assign-${c.staff.id}'),
                        label: l.hr_cover_assign,
                        size: AppControlSize.sm,
                        variant: AppButtonVariant.primary,
                        loading: _busyId == c.staff.id,
                        onPressed: _busyId == null ? () => _assign(c) : null,
                      ),
                    ],
                  ),
                ),
              HrErrorLine(_error),
            ],
          );
        },
      ),
    );
  }
}
