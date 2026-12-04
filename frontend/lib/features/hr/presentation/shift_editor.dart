import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../accounting/data/accounting_models.dart' show dateToWire;
import '../data/hr_models.dart';
import '../data/hr_providers.dart';
import '../data/hr_repository.dart';
import '../domain/hr_rules.dart';
import 'hr_l10n.dart';
import 'hr_widgets.dart';

/// The custom-times entry in the shift select.
const _customShift = '';

/// The "Edit shift" drawer (or "Add shift") of the Roster tab: staff, date, template or custom
/// times, station, break, a note for the staff member, Delete, Cancel and Save. A weekly hours
/// refusal offers "Save anyway" (a forced, audited save).
class ShiftEditor extends ConsumerWidget {
  const ShiftEditor({super.key, required this.target, required this.weekStart, required this.onClose});

  final HrShiftTarget target;

  /// The week on screen; a new shift defaults to today when it falls in it, else to the Monday.
  final String weekStart;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(hrStaffProvider);
    final templates = ref.watch(hrTemplatesProvider);
    final stations = ref.watch(hrStationsProvider);
    final config = ref.watch(hrConfigProvider);
    final error = staff.error ?? templates.error ?? stations.error;
    if (error != null) {
      return ErrorState(
        message: hrErrorMessage(context.hrL10n, error),
        onRetry: () {
          ref.invalidate(hrStaffProvider);
          ref.invalidate(hrTemplatesProvider);
          ref.invalidate(hrStationsProvider);
        },
      );
    }
    if (!staff.hasValue || !templates.hasValue || !stations.hasValue) return const HrLoading();
    return _ShiftForm(
      target: target,
      weekStart: weekStart,
      staff: staff.requireValue,
      templates: templates.requireValue,
      stations: stations.requireValue,
      overtimeAfter: config.valueOrNull?.dailyOvertimeAfterHours ?? 9,
      onClose: onClose,
    );
  }
}

class _ShiftForm extends ConsumerStatefulWidget {
  const _ShiftForm({
    required this.target,
    required this.weekStart,
    required this.staff,
    required this.templates,
    required this.stations,
    required this.overtimeAfter,
    required this.onClose,
  });

  final HrShiftTarget target;
  final String weekStart;
  final List<HrStaffProfile> staff;
  final List<HrShiftTemplate> templates;
  final List<HrStation> stations;
  final int overtimeAfter;
  final VoidCallback onClose;

  @override
  ConsumerState<_ShiftForm> createState() => _ShiftFormState();
}

class _ShiftFormState extends ConsumerState<_ShiftForm> {
  final _date = TextEditingController();
  final _start = TextEditingController();
  final _end = TextEditingController();
  final _note = TextEditingController();
  String? _staffId;
  String _template = _customShift;
  String _station = '';
  int _break = 30;
  bool _busy = false;
  bool _tried = false;
  String? _error;
  bool _canForce = false;

  HrShift? get _existing => widget.target.shift;

  List<HrShiftTemplate> get _activeTemplates => [for (final t in widget.templates) if (t.active) t];

  @override
  void initState() {
    super.initState();
    final s = _existing;
    if (s != null) {
      _staffId = s.staff.id;
      _date.text = s.date;
      _template = s.templateId ?? _customShift;
      _start.text = s.startTime;
      _end.text = s.endTime;
      _station = s.stationId ?? '';
      _break = s.breakMinutes;
      _note.text = s.note ?? '';
    } else {
      _staffId = widget.target.staffId;
      final week = weekDatesOf(widget.weekStart);
      final today = dateToWire(ref.read(hrClockProvider)());
      _date.text = widget.target.date ?? (week.contains(today) ? today : widget.weekStart);
      final tpls = _activeTemplates;
      if (tpls.isNotEmpty) {
        _template = tpls.first.id;
        _break = tpls.first.breakMinutes;
        _start.text = tpls.first.startTime;
        _end.text = tpls.first.endTime;
      }
    }
  }

  @override
  void dispose() {
    _date.dispose();
    _start.dispose();
    _end.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _custom => _template == _customShift;

  String? get _staffError => _tried && _staffId == null ? context.hrL10n.hr_shift_err_staff : null;

  String? get _dateError => _tried && hrRangeProblem(_date.text.trim(), _date.text.trim()) != null
      ? context.hrL10n.hr_err_date_invalid
      : null;

  String? _timeError(TextEditingController c) =>
      _tried && _custom && parseHhmm(c.text) == null ? context.hrL10n.hr_shift_err_time : null;

  HrShiftInput _input({bool force = false}) {
    final note = _note.text.trim();
    return HrShiftInput(
      staffId: _staffId!,
      date: _date.text.trim(),
      templateId: _custom ? null : _template,
      startTime: _custom ? normaliseHhmm(_start.text) : null,
      endTime: _custom ? normaliseHhmm(_end.text) : null,
      stationId: _station.isEmpty ? null : _station,
      breakMinutes: _break,
      note: note.isEmpty ? null : note,
      force: force,
    );
  }

  Future<void> _save({bool force = false}) async {
    final l = context.hrL10n;
    setState(() => _tried = true);
    final ok = _staffId != null &&
        hrRangeProblem(_date.text.trim(), _date.text.trim()) == null &&
        (!_custom || (parseHhmm(_start.text) != null && parseHhmm(_end.text) != null));
    if (!ok) return;
    setState(() {
      _busy = true;
      _error = null;
      _canForce = false;
    });
    try {
      final repo = ref.read(hrRepositoryProvider);
      final input = _input(force: force);
      final existing = _existing;
      if (existing == null) {
        await repo.createShift(input);
      } else {
        await repo.updateShift(existing.id, input);
      }
      refreshHrRoster(ref);
      if (!mounted) return;
      showAppToast(context, l.hr_shift_saved);
      widget.onClose();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = hrErrorMessage(l, e);
        _canForce = hrIsCode(e, 'OVER_WEEKLY_HOURS');
      });
    }
  }

  Future<void> _delete() async {
    final l = context.hrL10n;
    final existing = _existing;
    if (existing == null) return;
    final ok = await showConfirmDialog(
      context,
      title: l.hr_shift_delete_title,
      message: l.hr_shift_delete_message(existing.staff.name, hrDayTitle(existing.date)),
      confirmLabel: l.hr_shift_delete_confirm,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).deleteShift(existing.id);
      refreshHrRoster(ref);
      if (!mounted) return;
      showAppToast(context, l.hr_shift_deleted);
      widget.onClose();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = hrErrorMessage(l, e);
        });
      }
    }
  }

  void _pickTemplate(String? id) {
    if (id == null) return;
    setState(() {
      _template = id;
      for (final t in widget.templates) {
        if (t.id == id) {
          _break = t.breakMinutes;
          _start.text = t.startTime;
          _end.text = t.endTime;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final existing = _existing;
    final staffItems = [
      for (final p in widget.staff)
        if (p.active || p.id == _staffId) AppSelectItem<String>(p.id, p.name),
    ];
    final breaks = {0, 15, 30, 45, 60, _break}.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(existing == null ? l.hr_shift_add_title : l.hr_shift_edit_title, style: Theme.of(context).textTheme.titleMedium),
        SizedBox(height: t.spacing.md),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            HrSized(
              width: 150,
              child: AppSelect<String>(
                key: const ValueKey('hr-shift-staff'),
                label: l.hr_shift_staff,
                value: _staffId,
                errorText: _staffError,
                items: staffItems,
                onChanged: _busy ? (_) {} : (v) => setState(() => _staffId = v),
              ),
            ),
            HrSized(
              width: 150,
              child: HrDateField(
                key: const ValueKey('hr-shift-date'),
                label: l.hr_shift_date,
                controller: _date,
                errorText: _dateError,
              ),
            ),
            HrSized(
              width: 150,
              child: AppSelect<String>(
                key: const ValueKey('hr-shift-template'),
                label: l.hr_shift_template,
                value: _template,
                items: [
                  for (final x in widget.templates)
                    if (x.active || x.id == _template)
                      AppSelectItem<String>(x.id, '${x.name} ${timeRangeLabel(x.startTime, x.endTime)}'),
                  AppSelectItem<String>(_customShift, l.hr_shift_custom),
                ],
                onChanged: _busy ? (_) {} : _pickTemplate,
              ),
            ),
            HrSized(
              width: 150,
              child: AppSelect<String>(
                key: const ValueKey('hr-shift-station'),
                label: l.hr_shift_station,
                value: _station,
                items: [
                  AppSelectItem<String>('', l.hr_shift_no_station),
                  for (final s in widget.stations)
                    if (s.active || s.id == _station) AppSelectItem<String>(s.id, s.name),
                ],
                onChanged: _busy ? (_) {} : (v) => setState(() => _station = v ?? ''),
              ),
            ),
            if (_custom) ...[
              HrSized(
                width: 150,
                child: AppTextField(
                  key: const ValueKey('hr-shift-start'),
                  label: l.hr_shift_start,
                  controller: _start,
                  hint: 'HH:mm',
                  errorText: _timeError(_start),
                ),
              ),
              HrSized(
                width: 150,
                child: AppTextField(
                  key: const ValueKey('hr-shift-end'),
                  label: l.hr_shift_end,
                  controller: _end,
                  hint: 'HH:mm',
                  errorText: _timeError(_end),
                ),
              ),
            ],
            HrSized(
              width: 150,
              child: AppSelect<int>(
                key: const ValueKey('hr-shift-break'),
                label: l.hr_shift_break,
                value: _break,
                items: [for (final b in breaks) AppSelectItem<int>(b, l.hr_shift_break_minutes(b))],
                onChanged: _busy ? (_) {} : (v) => setState(() => _break = v ?? _break),
              ),
            ),
            HrSized(
              width: 150,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.hr_shift_overtime, style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 4),
                  Text(
                    l.hr_shift_overtime_hours(widget.overtimeAfter),
                    key: const ValueKey('hr-shift-overtime'),
                  ),
                  Text(l.hr_shift_overtime_hint, style: TextStyle(fontSize: 12, color: t.color.content.secondary)),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        AppTextField(
          key: const ValueKey('hr-shift-note'),
          label: l.hr_shift_note,
          controller: _note,
          hint: l.hr_shift_note_hint,
        ),
        HrErrorLine(_error),
        if (_canForce) ...[
          SizedBox(height: t.spacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('hr-shift-force'),
              label: l.hr_shift_save_anyway,
              loading: _busy,
              onPressed: _busy ? null : () => _save(force: true),
            ),
          ),
        ],
        SizedBox(height: t.spacing.md),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            if (existing != null)
              AppButton(
                key: const ValueKey('hr-shift-delete'),
                label: l.hr_shift_delete,
                variant: AppButtonVariant.danger,
                onPressed: _busy ? null : _delete,
              ),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                AppButton(
                  key: const ValueKey('hr-shift-cancel'),
                  label: l.hr_cancel,
                  onPressed: _busy ? null : widget.onClose,
                ),
                AppButton(
                  key: const ValueKey('hr-shift-save'),
                  label: l.hr_save,
                  variant: AppButtonVariant.primary,
                  loading: _busy && !_canForce,
                  onPressed: _busy ? null : () => _save(),
                ),
              ],
            ),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        Text(l.hr_shift_footer, style: TextStyle(fontSize: 13, color: t.color.content.secondary)),
      ],
    );
  }
}
