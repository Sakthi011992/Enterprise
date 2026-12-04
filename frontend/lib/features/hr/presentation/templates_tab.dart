import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/hr_models.dart';
import '../data/hr_providers.dart';
import '../data/hr_repository.dart';
import '../domain/hr_rules.dart';
import 'hr_l10n.dart';
import 'hr_widgets.dart';
import 'roster_tab.dart' show hrPillColors;

/// Template colour tokens a manager can pick.
const hrTemplateColors = ['neutral', 'accent', 'info', 'success', 'warning', 'danger', 'brass'];

/// The Shift templates tab: shift templates, stations and staff profiles, each with add and edit.
class ShiftTemplatesTab extends ConsumerWidget {
  const ShiftTemplatesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        const _TemplatesSection(),
        SizedBox(height: t.spacing.md),
        const _StationsSection(),
        SizedBox(height: t.spacing.md),
        const _StaffSection(),
      ],
    );
  }
}

// --- templates ----------------------------------------------------------------

class _TemplatesSection extends ConsumerWidget {
  const _TemplatesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrL10n;
    final canEdit = can(ref, Perm.hrRoster, AccessLevel.edit);
    final templates = ref.watch(hrTemplatesProvider);
    return HrSection(
      title: l.hr_tpl_title,
      trailing: canEdit
          ? AppButton(
              key: const ValueKey('hr-tpl-add'),
              label: l.hr_tpl_add,
              size: AppControlSize.sm,
              onPressed: () => showDialog<void>(context: context, builder: (_) => const _TemplateDialog()),
            )
          : null,
      child: templates.when(
        loading: () => const HrLoading(),
        error: (e, _) => ErrorState(message: hrErrorMessage(l, e), onRetry: () => ref.invalidate(hrTemplatesProvider)),
        data: (list) => list.isEmpty
            ? EmptyState(title: l.hr_tpl_empty)
            : HrTable(
                lastIsActions: true,
                flex: const [2, 2, 1, 2, 1, 3],
                headers: [l.hr_tpl_col_name, l.hr_tpl_col_times, l.hr_tpl_col_break, l.hr_tpl_col_colour, l.hr_col_status, l.hr_col_actions],
                rowKeys: [for (final x in list) ValueKey('hr-tpl-row-${x.id}')],
                rows: [
                  for (final x in list)
                    [
                      Text(x.name),
                      Text(
                        timeRangeLabel(x.startTime, x.endTime) + (isOvernight(x.startTime, x.endTime) ? ' ${l.hr_tpl_next_day}' : ''),
                      ),
                      Text(l.hr_minutes_short(x.breakMinutes)),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _ColorDot(color: x.color),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: StatusBadge(label: x.active ? l.hr_active : l.hr_inactive, tone: x.active ? StatusTone.success : StatusTone.neutral),
                      ),
                      canEdit
                          ? Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AppButton(
                                  key: ValueKey('hr-tpl-edit-${x.id}'),
                                  label: l.hr_edit,
                                  size: AppControlSize.sm,
                                  onPressed: () => showDialog<void>(context: context, builder: (_) => _TemplateDialog(existing: x)),
                                ),
                                AppButton(
                                  key: ValueKey('hr-tpl-toggle-${x.id}'),
                                  label: x.active ? l.hr_deactivate : l.hr_activate,
                                  size: AppControlSize.sm,
                                  onPressed: () async {
                                    try {
                                      await ref.read(hrRepositoryProvider).updateTemplate(
                                            x.id,
                                            HrTemplateInput(
                                              name: x.name,
                                              startTime: x.startTime,
                                              endTime: x.endTime,
                                              breakMinutes: x.breakMinutes,
                                              color: x.color,
                                              active: !x.active,
                                            ),
                                          );
                                      ref.invalidate(hrTemplatesProvider);
                                    } catch (e) {
                                      if (context.mounted) showAppToast(context, hrErrorMessage(l, e));
                                    }
                                  },
                                ),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ],
                ],
              ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color});

  final String? color;

  @override
  Widget build(BuildContext context) {
    final c = hrPillColors(context, color);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 16, height: 16, decoration: BoxDecoration(color: c.bg, shape: BoxShape.circle, border: Border.all(color: context.tokens.color.border.strong))),
        const SizedBox(width: 6),
        Text(color ?? 'neutral'),
      ],
    );
  }
}

class _TemplateDialog extends ConsumerStatefulWidget {
  const _TemplateDialog({this.existing});

  final HrShiftTemplate? existing;

  @override
  ConsumerState<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends ConsumerState<_TemplateDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _start = TextEditingController(text: widget.existing?.startTime ?? '');
  late final TextEditingController _end = TextEditingController(text: widget.existing?.endTime ?? '');
  late final TextEditingController _break = TextEditingController(text: '${widget.existing?.breakMinutes ?? 30}');
  late String _color = widget.existing?.color ?? 'neutral';
  late bool _active = widget.existing?.active ?? true;
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _start.dispose();
    _end.dispose();
    _break.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.hrL10n;
    setState(() => _tried = true);
    final brk = int.tryParse(_break.text.trim());
    if (_name.text.trim().isEmpty || parseHhmm(_start.text) == null || parseHhmm(_end.text) == null || brk == null || brk < 0) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final input = HrTemplateInput(
      name: _name.text.trim(),
      startTime: normaliseHhmm(_start.text)!,
      endTime: normaliseHhmm(_end.text)!,
      breakMinutes: brk,
      color: _color == 'neutral' ? null : _color,
      active: _active,
    );
    try {
      final repo = ref.read(hrRepositoryProvider);
      final e = widget.existing;
      if (e == null) {
        await repo.createTemplate(input);
      } else {
        await repo.updateTemplate(e.id, input);
      }
      ref.invalidate(hrTemplatesProvider);
      if (!mounted) return;
      showAppToast(context, l.hr_tpl_saved);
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
    final t = context.tokens;
    final brk = int.tryParse(_break.text.trim());
    return PosDialogFrame(
      title: widget.existing == null ? l.hr_tpl_add : l.hr_tpl_edit,
      width: 480,
      actions: [
        AppButton(
          key: const ValueKey('hr-tpl-cancel'),
          label: l.hr_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('hr-tpl-save'),
          label: l.hr_save,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('hr-tpl-name'),
            label: l.hr_tpl_col_name,
            controller: _name,
            errorText: _tried && _name.text.trim().isEmpty ? l.hr_err_required : null,
          ),
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              HrSized(
                width: 130,
                child: AppTextField(
                  key: const ValueKey('hr-tpl-start'),
                  label: l.hr_shift_start,
                  controller: _start,
                  hint: 'HH:mm',
                  errorText: _tried && parseHhmm(_start.text) == null ? l.hr_shift_err_time : null,
                ),
              ),
              HrSized(
                width: 130,
                child: AppTextField(
                  key: const ValueKey('hr-tpl-end'),
                  label: l.hr_shift_end,
                  controller: _end,
                  hint: 'HH:mm',
                  errorText: _tried && parseHhmm(_end.text) == null ? l.hr_shift_err_time : null,
                ),
              ),
              HrSized(
                width: 130,
                child: AppTextField(
                  key: const ValueKey('hr-tpl-break'),
                  label: l.hr_tpl_col_break,
                  controller: _break,
                  keyboardType: TextInputType.number,
                  errorText: _tried && (brk == null || brk < 0) ? l.hr_err_number : null,
                ),
              ),
            ],
          ),
          if (parseHhmm(_start.text) != null && parseHhmm(_end.text) != null && isOvernight(_start.text.trim(), _end.text.trim()))
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs),
              child: Text(l.hr_tpl_overnight_hint, style: TextStyle(fontSize: 13, color: t.color.content.secondary)),
            ),
          SizedBox(height: t.spacing.sm),
          AppSelect<String>(
            key: const ValueKey('hr-tpl-colour'),
            label: l.hr_tpl_col_colour,
            value: _color,
            items: [
              for (final c in hrTemplateColors) AppSelectItem<String>(c, c),
              if (!hrTemplateColors.contains(_color)) AppSelectItem<String>(_color, _color),
            ],
            onChanged: (v) => setState(() => _color = v ?? _color),
          ),
          if (widget.existing != null) ...[
            SizedBox(height: t.spacing.sm),
            HrSwitchRow(
              switchKey: const ValueKey('hr-tpl-active'),
              label: l.hr_active,
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
          ],
          HrErrorLine(_error),
        ],
      ),
    );
  }
}

// --- stations -----------------------------------------------------------------

class _StationsSection extends ConsumerStatefulWidget {
  const _StationsSection();

  @override
  ConsumerState<_StationsSection> createState() => _StationsSectionState();
}

class _StationsSectionState extends ConsumerState<_StationsSection> {
  final _name = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final l = context.hrL10n;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = l.hr_err_required);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).createStation(name);
      ref.invalidate(hrStationsProvider);
      _name.clear();
    } catch (e) {
      if (mounted) _error = hrErrorMessage(l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(HrStation s) async {
    final l = context.hrL10n;
    try {
      await ref.read(hrRepositoryProvider).updateStation(s.id, active: !s.active);
      ref.invalidate(hrStationsProvider);
    } catch (e) {
      if (mounted) showAppToast(context, hrErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.hrRoster, AccessLevel.edit);
    final stations = ref.watch(hrStationsProvider);
    return HrSection(
      title: l.hr_station_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          stations.when(
            loading: () => const HrLoading(),
            error: (e, _) => ErrorState(message: hrErrorMessage(l, e), onRetry: () => ref.invalidate(hrStationsProvider)),
            data: (list) => list.isEmpty
                ? Text(l.hr_station_empty)
                : Wrap(
                    spacing: t.spacing.sm,
                    runSpacing: t.spacing.sm,
                    children: [
                      for (final s in list)
                        Container(
                          key: ValueKey('hr-station-${s.id}'),
                          padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(t.radius.pill),
                            border: Border.all(color: t.color.border.standard),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(s.name, style: TextStyle(color: s.active ? t.color.content.primary : t.color.content.muted)),
                              if (!s.active) ...[
                                SizedBox(width: t.spacing.xs),
                                Text(l.hr_inactive, style: TextStyle(fontSize: 12, color: t.color.content.muted)),
                              ],
                              if (canEdit) ...[
                                SizedBox(width: t.spacing.xs),
                                AppButton(
                                  key: ValueKey('hr-station-toggle-${s.id}'),
                                  label: s.active ? l.hr_deactivate : l.hr_activate,
                                  variant: AppButtonVariant.ghost,
                                  size: AppControlSize.sm,
                                  onPressed: () => _toggle(s),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          if (canEdit) ...[
            SizedBox(height: t.spacing.md),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                HrSized(
                  width: 240,
                  child: AppTextField(
                    key: const ValueKey('hr-station-name'),
                    label: l.hr_station_new,
                    controller: _name,
                    errorText: _error,
                    onSubmitted: (_) => _add(),
                  ),
                ),
                AppButton(
                  key: const ValueKey('hr-station-add'),
                  label: l.hr_station_add,
                  loading: _busy,
                  onPressed: _add,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// --- staff profiles -----------------------------------------------------------

class _StaffSection extends ConsumerWidget {
  const _StaffSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrL10n;
    final canEdit = can(ref, Perm.hrRoster, AccessLevel.edit);
    final staff = ref.watch(hrStaffProvider);
    final config = ref.watch(hrConfigProvider).valueOrNull;
    final stations = ref.watch(hrStationsProvider).valueOrNull ?? const <HrStation>[];
    String stationName(String? id) {
      for (final s in stations) {
        if (s.id == id) return s.name;
      }
      return '—';
    }

    return HrSection(
      title: l.hr_staff_title,
      trailing: canEdit
          ? AppButton(
              key: const ValueKey('hr-staff-add'),
              label: l.hr_staff_add,
              size: AppControlSize.sm,
              onPressed: () => showDialog<void>(context: context, builder: (_) => const _StaffDialog()),
            )
          : null,
      child: staff.when(
        loading: () => const HrLoading(),
        error: (e, _) => ErrorState(message: hrErrorMessage(l, e), onRetry: () => ref.invalidate(hrStaffProvider)),
        data: (list) => list.isEmpty
            ? EmptyState(title: l.hr_staff_empty)
            : HrTable(
                lastIsActions: true,
                flex: const [2, 2, 2, 2, 1, 2, 1, 2],
                headers: [
                  l.hr_staff_col_name,
                  l.hr_staff_col_role,
                  l.hr_staff_col_station,
                  l.hr_staff_col_cost,
                  l.hr_staff_col_max,
                  l.hr_staff_col_whatsapp,
                  l.hr_col_status,
                  l.hr_col_actions,
                ],
                rowKeys: [for (final p in list) ValueKey('hr-staff-row-${p.id}')],
                rows: [
                  for (final p in list)
                    [
                      Text(p.name),
                      Text(p.designation?.isNotEmpty == true ? p.designation! : roleName(config, p.roleKey)),
                      Text(stationName(p.defaultStationId)),
                      Text(p.hourlyCost == null ? '—' : hrWire(p.hourlyCost, paise: true)),
                      Text('${p.maxWeeklyHours}'),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: StatusBadge(
                          label: p.whatsappConsent ? l.hr_staff_consent_yes : l.hr_staff_consent_no,
                          tone: p.whatsappConsent ? StatusTone.success : StatusTone.neutral,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: StatusBadge(label: p.active ? l.hr_active : l.hr_inactive, tone: p.active ? StatusTone.success : StatusTone.neutral),
                      ),
                      canEdit
                          ? Wrap(children: [
                              AppButton(
                                key: ValueKey('hr-staff-edit-${p.id}'),
                                label: l.hr_edit,
                                size: AppControlSize.sm,
                                onPressed: () => showDialog<void>(context: context, builder: (_) => _StaffDialog(existing: p)),
                              ),
                            ])
                          : const SizedBox.shrink(),
                    ],
                ],
              ),
      ),
    );
  }
}

class _StaffDialog extends ConsumerStatefulWidget {
  const _StaffDialog({this.existing});

  final HrStaffProfile? existing;

  @override
  ConsumerState<_StaffDialog> createState() => _StaffDialogState();
}

class _StaffDialogState extends ConsumerState<_StaffDialog> {
  late String? _userId = widget.existing?.userId;
  late String? _role = widget.existing?.roleKey;
  late String _station = widget.existing?.defaultStationId ?? '';
  late final TextEditingController _designation = TextEditingController(text: widget.existing?.designation ?? '');
  late final TextEditingController _cost = TextEditingController(text: widget.existing?.hourlyCost ?? '');
  late final TextEditingController _max = TextEditingController(text: '${widget.existing?.maxWeeklyHours ?? 48}');
  late final TextEditingController _joined = TextEditingController(text: widget.existing?.joinedOn ?? '');
  late bool _consent = widget.existing?.whatsappConsent ?? false;
  late bool _active = widget.existing?.active ?? true;
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    _designation.dispose();
    _cost.dispose();
    _max.dispose();
    _joined.dispose();
    super.dispose();
  }

  bool get _costOk => _cost.text.trim().isEmpty || double.tryParse(_cost.text.trim()) != null;
  bool get _joinedOk => _joined.text.trim().isEmpty || hrRangeProblem(_joined.text.trim(), _joined.text.trim()) == null;

  Future<void> _save() async {
    final l = context.hrL10n;
    setState(() => _tried = true);
    final max = int.tryParse(_max.text.trim());
    final adding = widget.existing == null;
    if ((adding && _userId == null) || _role == null || max == null || max <= 0 || !_costOk || !_joinedOk) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final cost = double.tryParse(_cost.text.trim());
    final input = HrStaffInput(
      userId: adding ? _userId : null,
      roleKey: _role!,
      designation: _designation.text.trim().isEmpty ? null : _designation.text.trim(),
      defaultStationId: _station.isEmpty ? null : _station,
      hourlyCost: cost?.toStringAsFixed(2),
      maxWeeklyHours: max,
      joinedOn: _joined.text.trim().isEmpty ? null : _joined.text.trim(),
      whatsappConsent: _consent,
      active: _active,
    );
    try {
      final repo = ref.read(hrRepositoryProvider);
      if (adding) {
        await repo.createStaff(input);
      } else {
        await repo.updateStaff(widget.existing!.id, input);
      }
      ref.invalidate(hrStaffProvider);
      ref.invalidate(hrRosterProvider);
      if (!mounted) return;
      showAppToast(context, l.hr_staff_saved);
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
    final t = context.tokens;
    final adding = widget.existing == null;
    final users = ref.watch(hrUsersProvider).valueOrNull ?? const <HrUserOption>[];
    final staff = ref.watch(hrStaffProvider).valueOrNull ?? const <HrStaffProfile>[];
    final stations = ref.watch(hrStationsProvider).valueOrNull ?? const <HrStation>[];
    final config = ref.watch(hrConfigProvider).valueOrNull;
    final taken = {for (final s in staff) s.userId};
    final free = [for (final u in users) if (!taken.contains(u.id)) u];
    final roles = config?.roles ?? const <HrRole>[];
    final max = int.tryParse(_max.text.trim());
    return PosDialogFrame(
      title: adding ? l.hr_staff_add : l.hr_staff_edit,
      subtitle: widget.existing?.name,
      width: 520,
      actions: [
        AppButton(
          key: const ValueKey('hr-staff-cancel'),
          label: l.hr_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('hr-staff-save'),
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
              key: const ValueKey('hr-staff-user'),
              label: l.hr_staff_user,
              value: _userId,
              errorText: _tried && _userId == null ? l.hr_err_required : null,
              items: [for (final u in free) AppSelectItem<String>(u.id, u.name)],
              onChanged: (v) => setState(() => _userId = v),
            ),
            SizedBox(height: t.spacing.sm),
          ],
          AppSelect<String>(
            key: const ValueKey('hr-staff-role'),
            label: l.hr_staff_col_role,
            value: _role,
            errorText: _tried && _role == null ? l.hr_err_required : null,
            items: [
              for (final r in roles) AppSelectItem<String>(r.key, r.name),
              if (_role != null && !roles.any((r) => r.key == _role)) AppSelectItem<String>(_role!, _role!),
            ],
            onChanged: (v) => setState(() => _role = v),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('hr-staff-designation'),
            label: l.hr_staff_designation,
            controller: _designation,
          ),
          SizedBox(height: t.spacing.sm),
          AppSelect<String>(
            key: const ValueKey('hr-staff-station'),
            label: l.hr_staff_col_station,
            value: _station,
            items: [
              AppSelectItem<String>('', l.hr_shift_no_station),
              for (final s in stations) AppSelectItem<String>(s.id, s.name),
              if (_station.isNotEmpty && !stations.any((s) => s.id == _station))
                AppSelectItem<String>(_station, _station),
            ],
            onChanged: (v) => setState(() => _station = v ?? ''),
          ),
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              HrSized(
                width: 150,
                child: AppTextField(
                  key: const ValueKey('hr-staff-cost'),
                  label: l.hr_staff_col_cost,
                  helperText: l.hr_staff_cost_hint,
                  controller: _cost,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  errorText: _tried && !_costOk ? l.hr_err_number : null,
                ),
              ),
              HrSized(
                width: 150,
                child: AppTextField(
                  key: const ValueKey('hr-staff-max'),
                  label: l.hr_staff_col_max,
                  controller: _max,
                  keyboardType: TextInputType.number,
                  errorText: _tried && (max == null || max <= 0) ? l.hr_err_number : null,
                ),
              ),
              HrSized(
                width: 150,
                child: HrDateField(
                  key: const ValueKey('hr-staff-joined'),
                  label: l.hr_staff_joined,
                  controller: _joined,
                  errorText: _tried && !_joinedOk ? l.hr_err_date_invalid : null,
                ),
              ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          HrSwitchRow(
            switchKey: const ValueKey('hr-staff-consent'),
            label: l.hr_staff_whatsapp,
            hint: l.hr_staff_whatsapp_hint,
            value: _consent,
            onChanged: (v) => setState(() => _consent = v),
          ),
          if (!adding)
            HrSwitchRow(
              switchKey: const ValueKey('hr-staff-active'),
              label: l.hr_active,
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
          HrErrorLine(_error),
        ],
      ),
    );
  }
}
