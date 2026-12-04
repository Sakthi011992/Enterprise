import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/hr_models.dart';
import '../data/hr_providers.dart';
import '../data/hr_repository.dart';
import '../domain/hr_rules.dart';
import 'attendance_tab.dart' show showFindCoverDialog;
import 'hr_l10n.dart';
import 'hr_widgets.dart';

/// The Leave tab: requests with the balance after and a clash warning, approve or decline,
/// balances with a manual adjustment, and the shift swaps waiting for a manager.
class LeaveTab extends ConsumerStatefulWidget {
  const LeaveTab({super.key});

  @override
  ConsumerState<LeaveTab> createState() => _LeaveTabState();
}

class _LeaveTabState extends ConsumerState<LeaveTab> {
  String _status = HrLeaveStatus.pending;
  String? _busyId;

  Future<void> _decide(HrLeaveRequest r, {required bool approve}) async {
    final l = context.hrL10n;
    setState(() => _busyId = r.id);
    try {
      final repo = ref.read(hrRepositoryProvider);
      if (approve) {
        final decision = await repo.approveLeave(r.id);
        ref.invalidate(hrLeaveProvider);
        ref.invalidate(hrBalancesProvider);
        ref.invalidate(hrRosterProvider);
        if (!mounted) return;
        if (decision.cancelledShifts.isEmpty) {
          showAppToast(context, l.hr_leave_approved(r.staff.name));
        } else {
          await showDialog<void>(
            context: context,
            builder: (_) => _ApprovedDialog(name: r.staff.name, shifts: decision.cancelledShifts),
          );
        }
      } else {
        await repo.declineLeave(r.id);
        ref.invalidate(hrLeaveProvider);
        if (mounted) showAppToast(context, l.hr_leave_declined(r.staff.name));
      }
    } catch (e) {
      if (mounted) showAppToast(context, hrErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.hrLeave, AccessLevel.edit);
    final requests = ref.watch(hrLeaveProvider(_status));
    final config = ref.watch(hrConfigProvider).valueOrNull;
    final filters = [
      (HrLeaveStatus.pending, l.hr_leave_filter_pending),
      (HrLeaveStatus.approved, l.hr_leave_filter_approved),
      (HrLeaveStatus.declined, l.hr_leave_filter_declined),
      ('', l.hr_leave_filter_all),
    ];
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        HrSection(
          title: _status == HrLeaveStatus.pending && requests.hasValue
              ? l.hr_leave_title_waiting(requests.requireValue.length)
              : l.hr_leave_title,
          trailing: AppButton(
            key: const ValueKey('hr-leave-policy'),
            label: l.hr_leave_policy,
            size: AppControlSize.sm,
            onPressed: () => context.go('/settings/hr'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                children: [
                  for (final (value, label) in filters)
                    PosChoiceChip(
                      key: ValueKey('hr-leave-filter-${value.isEmpty ? 'all' : value.toLowerCase()}'),
                      label: label,
                      selected: _status == value,
                      onTap: () => setState(() => _status = value),
                    ),
                ],
              ),
              SizedBox(height: t.spacing.md),
              requests.when(
                loading: () => const HrLoading(),
                error: (e, _) => ErrorState(
                  message: hrErrorMessage(l, e),
                  onRetry: () => ref.invalidate(hrLeaveProvider),
                ),
                data: (list) => list.isEmpty
                    ? EmptyState(title: l.hr_leave_empty)
                    : HrTable(
                        lastIsActions: true,
                        flex: const [3, 2, 2, 1, 2, 4, 3],
                        headers: [
                          l.hr_col_staff,
                          l.hr_leave_col_type,
                          l.hr_leave_col_dates,
                          l.hr_leave_col_days,
                          l.hr_leave_col_balance,
                          l.hr_leave_col_clash,
                          l.hr_col_actions,
                        ],
                        rowKeys: [for (final r in list) ValueKey('hr-leave-row-${r.id}')],
                        rows: [for (final r in list) _requestCells(context, r, config, canEdit)],
                      ),
              ),
            ],
          ),
        ),
        SizedBox(height: t.spacing.md),
        const _BalancesSection(),
        SizedBox(height: t.spacing.md),
        const _SwapsSection(),
      ],
    );
  }

  List<Widget> _requestCells(BuildContext context, HrLeaveRequest r, HrConfig? config, bool canEdit) {
    final l = context.hrL10n;
    final Widget clash;
    if (r.clash != null) {
      clash = StatusBadge(
        key: ValueKey('hr-leave-clash-${r.id}'),
        label: hrClashLabel(l, r.clash!, config),
        tone: StatusTone.danger,
      );
    } else if (r.cover.isNotEmpty) {
      clash = StatusBadge(
        key: ValueKey('hr-leave-clash-${r.id}'),
        label: l.hr_leave_cover_found(r.cover.join(', ')),
        tone: StatusTone.success,
      );
    } else {
      clash = StatusBadge(key: ValueKey('hr-leave-clash-${r.id}'), label: l.hr_leave_no_clash);
    }
    final Widget actions;
    if (r.status != HrLeaveStatus.pending) {
      actions = StatusBadge(
        key: ValueKey('hr-leave-state-${r.id}'),
        label: r.status == HrLeaveStatus.approved ? l.hr_leave_filter_approved : l.hr_leave_filter_declined,
        tone: r.status == HrLeaveStatus.approved ? StatusTone.success : StatusTone.neutral,
      );
    } else if (!canEdit) {
      actions = const SizedBox.shrink();
    } else {
      final busy = _busyId == r.id;
      actions = Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          AppButton(
            key: ValueKey('hr-leave-decline-${r.id}'),
            label: l.hr_leave_decline,
            size: AppControlSize.sm,
            onPressed: _busyId == null ? () => _decide(r, approve: false) : null,
          ),
          AppButton(
            key: ValueKey('hr-leave-approve-${r.id}'),
            label: l.hr_leave_approve,
            size: AppControlSize.sm,
            variant: AppButtonVariant.primary,
            loading: busy,
            onPressed: _busyId == null ? () => _decide(r, approve: true) : null,
          ),
        ],
      );
    }
    return [
      Text(r.staff.label),
      Text(hrLeaveTypeName(config, r.typeKey)),
      Text(hrDateRange(r.fromDate, r.toDate)),
      Text(plainNumber(r.days)),
      Text(r.balanceAfter == null ? '—' : plainNumber(r.balanceAfter!), key: ValueKey('hr-leave-balance-${r.id}')),
      Align(alignment: Alignment.centerLeft, child: clash),
      actions,
    ];
  }
}

/// After approving leave that cancelled shifts: offer cover for each.
class _ApprovedDialog extends StatelessWidget {
  const _ApprovedDialog({required this.name, required this.shifts});

  final String name;
  final List<HrShift> shifts;

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    return PosDialogFrame(
      title: l.hr_leave_approved(name),
      subtitle: l.hr_leave_cancelled_shifts(shifts.length),
      actions: [
        AppButton(
          key: const ValueKey('hr-leave-done'),
          label: l.hr_close,
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in shifts)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
              child: Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${hrDayTitle(s.date)} · ${timeRangeLabel(s.startTime, s.endTime)}'),
                  AppButton(
                    key: ValueKey('hr-leave-cover-${s.id}'),
                    label: l.hr_att_find_cover,
                    size: AppControlSize.sm,
                    onPressed: () => showFindCoverDialog(context, shift: s),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BalancesSection extends ConsumerWidget {
  const _BalancesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrL10n;
    final canEdit = can(ref, Perm.hrLeave, AccessLevel.edit);
    final balances = ref.watch(hrBalancesProvider);
    final config = ref.watch(hrConfigProvider).valueOrNull;
    return HrSection(
      title: l.hr_bal_title,
      child: balances.when(
        loading: () => const HrLoading(),
        error: (e, _) => ErrorState(
          message: hrErrorMessage(l, e),
          onRetry: () => ref.invalidate(hrBalancesProvider),
        ),
        data: (list) {
          if (list.isEmpty) return EmptyState(title: l.hr_bal_empty);
          final types = <String>[];
          for (final b in list) {
            if (!types.contains(b.typeKey)) types.add(b.typeKey);
          }
          final staff = <String, HrStaffRef>{};
          for (final b in list) {
            staff.putIfAbsent(b.staff.id, () => b.staff);
          }
          HrLeaveBalance? find(String staffId, String type) {
            for (final b in list) {
              if (b.staff.id == staffId && b.typeKey == type) return b;
            }
            return null;
          }

          return HrTable(
            lastIsActions: true,
            flex: [3, for (final _ in types) 2, 2],
            headers: [l.hr_col_staff, for (final x in types) hrLeaveTypeName(config, x), l.hr_col_actions],
            rowKeys: [for (final s in staff.values) ValueKey('hr-bal-row-${s.id}')],
            rows: [
              for (final s in staff.values)
                [
                  Text(s.label),
                  for (final x in types)
                    Builder(builder: (_) {
                      final b = find(s.id, x);
                      return Text(
                        b == null ? '—' : l.hr_bal_cell(plainNumber(b.available), plainNumber(b.entitled + b.adjusted)),
                        key: ValueKey('hr-bal-${s.id}-$x'),
                      );
                    }),
                  canEdit
                      ? Wrap(children: [
                          AppButton(
                            key: ValueKey('hr-bal-adjust-${s.id}'),
                            label: l.hr_bal_adjust,
                            size: AppControlSize.sm,
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => _AdjustDialog(
                                staff: s,
                                balances: [for (final b in list) if (b.staff.id == s.id) b],
                                config: config,
                              ),
                            ),
                          ),
                        ])
                      : const SizedBox.shrink(),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _AdjustDialog extends ConsumerStatefulWidget {
  const _AdjustDialog({required this.staff, required this.balances, required this.config});

  final HrStaffRef staff;
  final List<HrLeaveBalance> balances;
  final HrConfig? config;

  @override
  ConsumerState<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends ConsumerState<_AdjustDialog> {
  late String _type = widget.balances.isEmpty ? '' : widget.balances.first.typeKey;
  late final TextEditingController _amount = TextEditingController(text: _current());
  final _reason = TextEditingController();
  bool _busy = false;
  bool _tried = false;
  String? _error;

  String _current() {
    for (final b in widget.balances) {
      if (b.typeKey == _type) return plainNumber(b.adjusted);
    }
    return '0';
  }

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  double? get _value => double.tryParse(_amount.text.trim().replaceAll('−', '-'));

  Future<void> _save() async {
    final l = context.hrL10n;
    setState(() => _tried = true);
    final v = _value;
    if (v == null || _reason.text.trim().isEmpty || _type.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).adjustBalance(
            widget.staff.id,
            typeKey: _type,
            adjusted: v,
            reason: _reason.text.trim(),
          );
      ref.invalidate(hrBalancesProvider);
      ref.invalidate(hrLeaveProvider);
      if (!mounted) return;
      showAppToast(context, l.hr_bal_saved(widget.staff.name));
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
    return PosDialogFrame(
      title: l.hr_bal_adjust_title(widget.staff.name),
      width: 460,
      actions: [
        AppButton(
          key: const ValueKey('hr-adjust-cancel'),
          label: l.hr_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('hr-adjust-save'),
          label: l.hr_save,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('hr-adjust-type'),
            label: l.hr_leave_col_type,
            value: _type.isEmpty ? null : _type,
            items: [for (final b in widget.balances) AppSelectItem<String>(b.typeKey, hrLeaveTypeName(widget.config, b.typeKey))],
            onChanged: (v) => setState(() {
              _type = v ?? _type;
              _amount.text = _current();
            }),
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('hr-adjust-amount'),
            label: l.hr_bal_adjust_amount,
            helperText: l.hr_bal_adjust_hint,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            errorText: _tried && _value == null ? l.hr_err_number : null,
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('hr-adjust-reason'),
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

class _SwapsSection extends ConsumerStatefulWidget {
  const _SwapsSection();

  @override
  ConsumerState<_SwapsSection> createState() => _SwapsSectionState();
}

class _SwapsSectionState extends ConsumerState<_SwapsSection> {
  String? _busyId;

  Future<void> _decide(HrSwap s, {required bool approve}) async {
    final l = context.hrL10n;
    setState(() => _busyId = s.id);
    try {
      final repo = ref.read(hrRepositoryProvider);
      if (approve) {
        await repo.approveSwap(s.id);
      } else {
        await repo.declineSwap(s.id);
      }
      ref.invalidate(hrSwapsProvider);
      ref.invalidate(hrRosterProvider);
      if (mounted) showAppToast(context, approve ? l.hr_swap_approved : l.hr_swap_declined);
    } catch (e) {
      if (mounted) showAppToast(context, hrErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.hrRoster, AccessLevel.edit);
    final swaps = ref.watch(hrSwapsProvider);
    return HrSection(
      title: l.hr_swap_title,
      child: swaps.when(
        loading: () => const HrLoading(),
        error: (e, _) => ErrorState(
          message: hrErrorMessage(l, e),
          onRetry: () => ref.invalidate(hrSwapsProvider),
        ),
        data: (all) {
          final open = [for (final s in all) if (s.status == 'ACCEPTED' || s.status == 'OFFERED') s];
          if (open.isEmpty) return Text(l.hr_swap_empty, key: const ValueKey('hr-swap-empty'));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final s in open)
                HrCardRow(
                  child: Column(
                    key: ValueKey('hr-swap-row-${s.id}'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l.hr_swap_line(
                          s.fromName,
                          s.toName,
                          s.shift == null
                              ? ''
                              : '${hrDayTitle(s.shift!.date)} ${s.shift!.templateName ?? timeRangeLabel(s.shift!.startTime, s.shift!.endTime)}',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        s.status == 'ACCEPTED' ? l.hr_swap_accepted : l.hr_swap_offered,
                        style: TextStyle(color: t.color.content.secondary),
                      ),
                      if (canEdit && s.status == 'ACCEPTED') ...[
                        SizedBox(height: t.spacing.sm),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            AppButton(
                              key: ValueKey('hr-swap-decline-${s.id}'),
                              label: l.hr_leave_decline,
                              size: AppControlSize.sm,
                              onPressed: _busyId == null ? () => _decide(s, approve: false) : null,
                            ),
                            AppButton(
                              key: ValueKey('hr-swap-approve-${s.id}'),
                              label: l.hr_leave_approve,
                              size: AppControlSize.sm,
                              variant: AppButtonVariant.primary,
                              loading: _busyId == s.id,
                              onPressed: _busyId == null ? () => _decide(s, approve: true) : null,
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
