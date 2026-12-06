import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/hr_models.dart';
import '../data/hr_providers.dart';
import '../data/hr_repository.dart';
import '../domain/hr_rules.dart';
import 'hr_l10n.dart';
import 'hr_widgets.dart';

/// `/settings/hr`: every field of `HrConfigValue` (PLAN 2.2). Needs `hr.roster`; EDIT to save.
class HrSettingsScreen extends ConsumerWidget {
  const HrSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.hrL10n;
    final canView = can(ref, Perm.hrRoster, AccessLevel.view);
    final canEdit = can(ref, Perm.hrRoster, AccessLevel.edit);
    final config = ref.watch(hrConfigProvider);

    Widget body;
    if (!canView) {
      body = EmptyState(title: l.hr_set_no_access);
    } else if (config.hasError) {
      body = ErrorState(
        message: hrErrorMessage(l, config.error!),
        onRetry: () => ref.invalidate(hrConfigProvider),
      );
    } else if (config.hasValue) {
      body = HrSettingsForm(initial: config.requireValue, canEdit: canEdit);
    } else {
      body = const HrLoading();
    }
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(title: l.hr_set_title, breadcrumb: l.hr_set_breadcrumb),
              SizedBox(height: t.spacing.sm),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleRow {
  _RoleRow({this.key, required String name, required String points, required String min})
      : name = TextEditingController(text: name),
        points = TextEditingController(text: points),
        min = TextEditingController(text: min);

  /// Null for a role added in this form (its key is made from the name on save).
  final String? key;
  final TextEditingController name;
  final TextEditingController points;
  final TextEditingController min;

  void dispose() {
    name.dispose();
    points.dispose();
    min.dispose();
  }
}

class _LeaveRow {
  _LeaveRow({this.key, required String name, required String perYear, required this.paid})
      : name = TextEditingController(text: name),
        perYear = TextEditingController(text: perYear);

  final String? key;
  final TextEditingController name;
  final TextEditingController perYear;
  bool paid;

  void dispose() {
    name.dispose();
    perYear.dispose();
  }
}

/// The settings form. Public so tests can mount it with a config.
class HrSettingsForm extends ConsumerStatefulWidget {
  const HrSettingsForm({super.key, required this.initial, this.canEdit = true});

  final HrConfig initial;
  final bool canEdit;

  @override
  ConsumerState<HrSettingsForm> createState() => _HrSettingsFormState();
}

class _HrSettingsFormState extends ConsumerState<HrSettingsForm> {
  late List<_RoleRow> _roles = [
    for (final r in widget.initial.roles)
      _RoleRow(key: r.key, name: r.name, points: plainNumber(r.points), min: '${r.minPerDay}'),
  ];
  late List<_LeaveRow> _leave = [
    for (final x in widget.initial.leaveTypes)
      _LeaveRow(key: x.key, name: x.name, perYear: plainNumber(x.perYear), paid: x.paid),
  ];
  late int _yearStart = widget.initial.leaveYearStartMonth;
  late final TextEditingController _late = TextEditingController(text: '${widget.initial.lateGraceMinutes}');
  late final TextEditingController _absent = TextEditingController(text: '${widget.initial.absentAfterMinutes}');
  late final TextEditingController _daily = TextEditingController(text: '${widget.initial.dailyOvertimeAfterHours}');
  late final TextEditingController _weekly = TextEditingController(text: '${widget.initial.weeklyOvertimeAfterHours}');
  late final TextEditingController _house =
      TextEditingController(text: plainNumber(widget.initial.houseSharePercentOfService));
  late String _method = widget.initial.tipsMethod;
  late bool _cash = widget.initial.includeCashTips;
  late bool _whatsapp = widget.initial.publishViaWhatsapp;
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    for (final r in _roles) {
      r.dispose();
    }
    for (final r in _leave) {
      r.dispose();
    }
    _late.dispose();
    _absent.dispose();
    _daily.dispose();
    _weekly.dispose();
    _house.dispose();
    super.dispose();
  }

  int? _int(TextEditingController c) {
    final v = int.tryParse(c.text.trim());
    return v == null || v < 0 ? null : v;
  }

  double? _dbl(TextEditingController c) {
    final v = double.tryParse(c.text.trim());
    return v == null || v < 0 ? null : v;
  }

  bool get _valid {
    if (_roles.isEmpty) return false;
    for (final r in _roles) {
      final p = _dbl(r.points);
      if (r.name.text.trim().isEmpty || p == null || p <= 0 || _int(r.min) == null) return false;
    }
    for (final x in _leave) {
      if (x.name.text.trim().isEmpty || _dbl(x.perYear) == null) return false;
    }
    final house = _dbl(_house);
    return _int(_late) != null &&
        _int(_absent) != null &&
        _int(_daily) != null &&
        _int(_weekly) != null &&
        house != null &&
        house <= 100;
  }

  HrConfig _build() => HrConfig(
        roles: [
          for (final r in _roles)
            HrRole(
              key: r.key ?? keyFromName(r.name.text),
              name: r.name.text.trim(),
              points: _dbl(r.points)!,
              minPerDay: _int(r.min)!,
            ),
        ],
        leaveTypes: [
          for (final x in _leave)
            HrLeaveType(
              key: x.key ?? keyFromName(x.name.text),
              name: x.name.text.trim(),
              perYear: _dbl(x.perYear)!,
              paid: x.paid,
            ),
        ],
        leaveYearStartMonth: _yearStart,
        lateGraceMinutes: _int(_late)!,
        absentAfterMinutes: _int(_absent)!,
        dailyOvertimeAfterHours: _int(_daily)!,
        weeklyOvertimeAfterHours: _int(_weekly)!,
        tipsMethod: _method,
        houseSharePercentOfService: _dbl(_house)!,
        includeCashTips: _cash,
        publishViaWhatsapp: _whatsapp,
      );

  Future<void> _save() async {
    final l = context.hrL10n;
    setState(() => _tried = true);
    if (!_valid) {
      setState(() => _error = l.hr_set_err_fix);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).saveConfig(_build());
      ref.invalidate(hrConfigProvider);
      if (mounted) showAppToast(context, l.hr_set_saved);
    } catch (e) {
      if (mounted) _error = hrErrorMessage(l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _monthName(AppLocalizations l, int m) => switch (m) {
        1 => l.acc_l_month_1,
        2 => l.acc_l_month_2,
        3 => l.acc_l_month_3,
        4 => l.acc_l_month_4,
        5 => l.acc_l_month_5,
        6 => l.acc_l_month_6,
        7 => l.acc_l_month_7,
        8 => l.acc_l_month_8,
        9 => l.acc_l_month_9,
        10 => l.acc_l_month_10,
        11 => l.acc_l_month_11,
        _ => l.acc_l_month_12,
      };

  Widget _numberField(String key, String label, TextEditingController c, {bool decimal = false, String? hint}) {
    final bad = _tried && (decimal ? _dbl(c) == null : _int(c) == null);
    return HrSized(
      width: 170,
      child: AppTextField(
        key: ValueKey(key),
        label: label,
        helperText: hint,
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        errorText: bad ? context.hrL10n.hr_err_number : null,
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final edit = widget.canEdit;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: ListView(
          children: [
            HrSection(
              title: l.hr_set_roles_title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l.hr_set_roles_hint, style: TextStyle(color: t.color.content.secondary)),
                  SizedBox(height: t.spacing.sm),
                  for (var i = 0; i < _roles.length; i++)
                    Padding(
                      key: ValueKey('hr-set-role-$i'),
                      padding: EdgeInsets.only(bottom: t.spacing.sm),
                      child: Wrap(
                        spacing: t.spacing.sm,
                        runSpacing: t.spacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.end,
                        children: [
                          HrSized(
                            width: 200,
                            child: AppTextField(
                              key: ValueKey('hr-set-role-name-$i'),
                              label: l.hr_set_role_name,
                              controller: _roles[i].name,
                              errorText: _tried && _roles[i].name.text.trim().isEmpty ? l.hr_err_required : null,
                            ),
                          ),
                          _numberField('hr-set-role-points-$i', l.hr_set_role_points, _roles[i].points, decimal: true),
                          _numberField('hr-set-role-min-$i', l.hr_set_role_min, _roles[i].min),
                          if (edit && _roles[i].key == null)
                            AppButton(
                              key: ValueKey('hr-set-role-remove-$i'),
                              label: l.hr_remove,
                              variant: AppButtonVariant.danger,
                              onPressed: () => setState(() {
                                _roles.removeAt(i).dispose();
                              }),
                            ),
                        ],
                      ),
                    ),
                  if (edit)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppButton(
                        key: const ValueKey('hr-set-role-add'),
                        label: l.hr_set_role_add,
                        onPressed: () => setState(() {
                          _roles.add(_RoleRow(name: '', points: '1', min: '1'));
                        }),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: t.spacing.md),
            HrSection(
              title: l.hr_set_leave_title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < _leave.length; i++)
                    Padding(
                      key: ValueKey('hr-set-leave-$i'),
                      padding: EdgeInsets.only(bottom: t.spacing.sm),
                      child: Wrap(
                        spacing: t.spacing.sm,
                        runSpacing: t.spacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.end,
                        children: [
                          HrSized(
                            width: 200,
                            child: AppTextField(
                              key: ValueKey('hr-set-leave-name-$i'),
                              label: l.hr_set_leave_name,
                              controller: _leave[i].name,
                              errorText: _tried && _leave[i].name.text.trim().isEmpty ? l.hr_err_required : null,
                            ),
                          ),
                          _numberField('hr-set-leave-days-$i', l.hr_set_leave_days, _leave[i].perYear, decimal: true),
                          HrSized(
                            width: 170,
                            child: HrSwitchRow(
                              switchKey: ValueKey('hr-set-leave-paid-$i'),
                              label: l.hr_set_leave_paid,
                              value: _leave[i].paid,
                              onChanged: edit ? (v) => setState(() => _leave[i].paid = v) : null,
                            ),
                          ),
                          if (edit && _leave[i].key == null)
                            AppButton(
                              key: ValueKey('hr-set-leave-remove-$i'),
                              label: l.hr_remove,
                              variant: AppButtonVariant.danger,
                              onPressed: () => setState(() {
                                _leave.removeAt(i).dispose();
                              }),
                            ),
                        ],
                      ),
                    ),
                  if (edit)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppButton(
                        key: const ValueKey('hr-set-leave-add'),
                        label: l.hr_set_leave_add,
                        onPressed: () => setState(() {
                          _leave.add(_LeaveRow(name: '', perYear: '0', paid: true));
                        }),
                      ),
                    ),
                  SizedBox(height: t.spacing.md),
                  HrSized(
                    width: 240,
                    child: AppSelect<int>(
                      key: const ValueKey('hr-set-year-start'),
                      label: l.hr_set_year_start,
                      value: _yearStart,
                      items: [for (var m = 1; m <= 12; m++) AppSelectItem<int>(m, _monthName(l, m))],
                      onChanged: edit ? (v) => setState(() => _yearStart = v ?? _yearStart) : (_) {},
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: t.spacing.md),
            HrSection(
              title: l.hr_set_att_title,
              child: Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                children: [
                  _numberField('hr-set-late', l.hr_set_late, _late, hint: l.hr_set_late_hint),
                  _numberField('hr-set-absent', l.hr_set_absent, _absent, hint: l.hr_set_absent_hint),
                  _numberField('hr-set-daily', l.hr_set_daily_ot, _daily, hint: l.hr_set_daily_ot_hint),
                  _numberField('hr-set-weekly', l.hr_set_weekly_ot, _weekly, hint: l.hr_set_weekly_ot_hint),
                ],
              ),
            ),
            SizedBox(height: t.spacing.md),
            HrSection(
              title: l.hr_set_tips_title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: t.spacing.sm,
                    runSpacing: t.spacing.sm,
                    children: [
                      HrSized(
                        width: 300,
                        child: AppSelect<String>(
                          key: const ValueKey('hr-set-tips-method'),
                          label: l.hr_tips_split_by,
                          value: _method,
                          items: [for (final m in HrTipMethod.all) AppSelectItem<String>(m, hrTipMethodLabel(l, m))],
                          onChanged: edit ? (v) => setState(() => _method = v ?? _method) : (_) {},
                        ),
                      ),
                      _numberField('hr-set-house', l.hr_set_house, _house, decimal: true, hint: l.hr_set_house_hint),
                    ],
                  ),
                  SizedBox(height: t.spacing.sm),
                  HrSwitchRow(
                    switchKey: const ValueKey('hr-set-cash-tips'),
                    label: l.hr_set_cash_tips,
                    hint: l.hr_set_cash_tips_hint,
                    value: _cash,
                    onChanged: edit ? (v) => setState(() => _cash = v) : null,
                  ),
                ],
              ),
            ),
            SizedBox(height: t.spacing.md),
            HrSection(
              title: l.hr_set_publish_title,
              child: HrSwitchRow(
                switchKey: const ValueKey('hr-set-whatsapp'),
                label: l.hr_set_whatsapp,
                hint: l.hr_set_whatsapp_hint,
                value: _whatsapp,
                onChanged: edit ? (v) => setState(() => _whatsapp = v) : null,
              ),
            ),
            HrErrorLine(_error),
            SizedBox(height: t.spacing.md),
            if (edit)
              Align(
                alignment: Alignment.centerRight,
                child: AppButton(
                  key: const ValueKey('hr-set-save'),
                  label: l.hr_save,
                  variant: AppButtonVariant.primary,
                  loading: _busy,
                  onPressed: _busy ? null : _save,
                ),
              )
            else
              Text(l.hr_set_view_only, style: TextStyle(color: t.color.content.secondary)),
            SizedBox(height: t.spacing.lg),
          ],
        ),
      ),
    );
  }
}
