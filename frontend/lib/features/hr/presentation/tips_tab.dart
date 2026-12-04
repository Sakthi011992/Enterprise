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

/// The Tips & service charge tab: pick a week, see the pool (tips, service charge, the house's
/// share), change the split rule, adjust a line with a reason, and lock the week into payroll.
class TipsTab extends ConsumerStatefulWidget {
  const TipsTab({super.key});

  @override
  ConsumerState<TipsTab> createState() => _TipsTabState();
}

class _TipsTabState extends ConsumerState<TipsTab> {
  String? _week;
  bool _busy = false;
  String? _error;

  String get _effective => _week ?? mondayOfWire(ref.read(hrClockProvider)());

  void _go(String week) => setState(() {
        _week = week;
        _error = null;
      });

  Future<void> _setMethod(String? method) async {
    if (method == null) return;
    final l = context.hrL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).saveTips(_effective, method: method);
      ref.invalidate(hrTipsProvider);
    } catch (e) {
      if (mounted) _error = hrErrorMessage(l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _lock(HrTipPool pool) async {
    final l = context.hrL10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => PosDialogFrame(
        title: l.hr_tips_lock_title(weekRangeLabel(pool.weekStart)),
        actions: [
          AppButton(
            key: const ValueKey('hr-tips-lock-cancel'),
            label: l.hr_cancel,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            key: const ValueKey('hr-tips-lock-confirm'),
            label: l.hr_tips_lock,
            variant: AppButtonVariant.primary,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
        child: Text(l.hr_tips_lock_message(hrWire(pool.pool, paise: true))),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).lockTips(pool.weekStart);
      ref.invalidate(hrTipsProvider);
      ref.invalidate(hrPayrollProvider);
      if (mounted) showAppToast(context, l.hr_tips_locked_toast);
    } catch (e) {
      if (mounted) _error = hrErrorMessage(l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.hrTips, AccessLevel.edit);
    final week = _effective;
    final pool = ref.watch(hrTipsProvider(week));
    final current = mondayOfWire(ref.watch(hrClockProvider)());
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppIconButton(
              key: const ValueKey('hr-tips-prev'),
              icon: Icons.chevron_left,
              tooltip: l.hr_week_prev,
              onPressed: () => _go(addDaysWire(week, -7)),
            ),
            Text(
              l.hr_tips_week(weekRangeLabel(week)),
              key: const ValueKey('hr-tips-week'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            AppIconButton(
              key: const ValueKey('hr-tips-next'),
              icon: Icons.chevron_right,
              tooltip: l.hr_week_next,
              onPressed: () => _go(addDaysWire(week, 7)),
            ),
            if (week != current)
              AppButton(
                key: const ValueKey('hr-tips-today'),
                label: l.hr_week_this,
                size: AppControlSize.sm,
                onPressed: () => _go(current),
              ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        pool.when(
          loading: () => const HrLoading(),
          error: (e, _) => ErrorState(
            message: hrErrorMessage(l, e),
            onRetry: () => ref.invalidate(hrTipsProvider),
          ),
          data: (p) => _PoolBody(
            pool: p,
            canEdit: canEdit,
            busy: _busy,
            error: _error,
            onMethod: _setMethod,
            onLock: () => _lock(p),
          ),
        ),
      ],
    );
  }
}

class _PoolBody extends ConsumerWidget {
  const _PoolBody({
    required this.pool,
    required this.canEdit,
    required this.busy,
    required this.error,
    required this.onMethod,
    required this.onLock,
  });

  final HrTipPool pool;
  final bool canEdit;
  final bool busy;
  final String? error;
  final ValueChanged<String?> onMethod;
  final VoidCallback onLock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.hrL10n;
    final t = context.tokens;
    final locked = pool.locked;
    return HrSection(
      title: l.hr_tips_title(weekRangeLabel(pool.weekStart)),
      trailing: StatusBadge(
        key: const ValueKey('hr-tips-status'),
        label: locked ? l.hr_tips_status_locked : l.hr_tips_status_draft,
        tone: locked ? StatusTone.success : StatusTone.warning,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.sm,
            children: [
              HrSized(width: 200, child: HrStatTile(label: l.hr_tips_pool, value: hrWire(pool.pool, paise: true), valueKey: const ValueKey('hr-tips-pool'))),
              HrSized(width: 200, child: HrStatTile(label: l.hr_tips_tips, value: hrWire(pool.tips, paise: true), valueKey: const ValueKey('hr-tips-tips'))),
              HrSized(width: 200, child: HrStatTile(label: l.hr_tips_service, value: hrWire(pool.serviceCharge, paise: true), valueKey: const ValueKey('hr-tips-service'))),
              HrSized(width: 200, child: HrStatTile(label: l.hr_tips_house, value: hrWire(pool.houseShare, paise: true), valueKey: const ValueKey('hr-tips-house'))),
            ],
          ),
          SizedBox(height: t.spacing.md),
          HrSized(
            width: 320,
            child: AppSelect<String>(
              key: const ValueKey('hr-tips-method'),
              label: l.hr_tips_split_by,
              value: pool.method,
              items: [for (final m in HrTipMethod.all) AppSelectItem<String>(m, hrTipMethodLabel(l, m))],
              onChanged: (canEdit && !locked && !busy) ? onMethod : (_) {},
            ),
          ),
          SizedBox(height: t.spacing.md),
          if (pool.lines.isEmpty)
            EmptyState(title: l.hr_tips_empty)
          else
            HrTable(
              lastIsActions: true,
              flex: const [3, 1, 1, 1, 2, 2, 2],
              headers: [
                l.hr_col_staff,
                l.hr_tips_col_points,
                l.hr_col_hours,
                l.hr_tips_col_share,
                l.hr_tips_col_amount,
                l.hr_tips_col_adjust,
                l.hr_col_actions,
              ],
              rowKeys: [for (final x in pool.lines) ValueKey('hr-tips-row-${x.staffId}')],
              rows: [
                for (final x in pool.lines)
                  [
                    Text(x.name),
                    Text(plainNumber(x.points)),
                    Text(hoursText(x.hours)),
                    Text('${(x.share * 100).toStringAsFixed(1)}%'),
                    Text(hrWire(x.amount), key: ValueKey('hr-tips-amount-${x.staffId}')),
                    Text(
                      (num.tryParse(x.adjustment) ?? 0) == 0
                          ? '—'
                          : '${(num.tryParse(x.adjustment) ?? 0) > 0 ? '+' : ''}${hrWire(x.adjustment)}',
                      key: ValueKey('hr-tips-adjustment-${x.staffId}'),
                    ),
                    (canEdit && !locked)
                        ? Wrap(children: [
                            AppButton(
                              key: ValueKey('hr-tips-adjust-${x.staffId}'),
                              label: l.hr_tips_adjust,
                              size: AppControlSize.sm,
                              onPressed: busy
                                  ? null
                                  : () async {
                                      final saved = await showDialog<bool>(
                                        context: context,
                                        builder: (_) => _AdjustTipDialog(weekStart: pool.weekStart, line: x),
                                      );
                                      if (saved == true) ref.invalidate(hrTipsProvider);
                                    },
                            ),
                          ])
                        : const SizedBox.shrink(),
                  ],
              ],
            ),
          HrErrorLine(error),
          SizedBox(height: t.spacing.md),
          if (locked)
            Text(l.hr_tips_locked_note, key: const ValueKey('hr-tips-locked-note'), style: TextStyle(color: t.color.content.secondary))
          else if (canEdit)
            Align(
              alignment: Alignment.centerRight,
              child: AppButton(
                key: const ValueKey('hr-tips-lock'),
                label: l.hr_tips_lock,
                variant: AppButtonVariant.primary,
                loading: busy,
                onPressed: busy ? null : onLock,
              ),
            ),
        ],
      ),
    );
  }
}

class _AdjustTipDialog extends ConsumerStatefulWidget {
  const _AdjustTipDialog({required this.weekStart, required this.line});

  final String weekStart;
  final HrTipLine line;

  @override
  ConsumerState<_AdjustTipDialog> createState() => _AdjustTipDialogState();
}

class _AdjustTipDialogState extends ConsumerState<_AdjustTipDialog> {
  late final TextEditingController _amount = TextEditingController(
    text: (num.tryParse(widget.line.adjustment) ?? 0) == 0 ? '' : widget.line.adjustment,
  );
  late final TextEditingController _note = TextEditingController(text: widget.line.adjustNote ?? '');
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _value => double.tryParse(_amount.text.trim().replaceAll('−', '-').replaceAll('₹', ''));

  Future<void> _save() async {
    final l = context.hrL10n;
    setState(() => _tried = true);
    final v = _value;
    if (v == null || _note.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(hrRepositoryProvider).saveTips(widget.weekStart, adjustments: [
        HrTipAdjustment(staffId: widget.line.staffId, adjustment: v.toStringAsFixed(2), note: _note.text.trim()),
      ]);
      if (!mounted) return;
      showAppToast(context, l.hr_tips_adjusted(widget.line.name));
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
    return PosDialogFrame(
      title: l.hr_tips_adjust_title(widget.line.name),
      width: 460,
      actions: [
        AppButton(
          key: const ValueKey('hr-tipadj-cancel'),
          label: l.hr_cancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('hr-tipadj-save'),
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
            key: const ValueKey('hr-tipadj-amount'),
            label: l.hr_tips_adjust_amount,
            helperText: l.hr_tips_adjust_hint,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            errorText: _tried && _value == null ? l.hr_err_number : null,
          ),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('hr-tipadj-note'),
            label: l.hr_event_reason,
            controller: _note,
            errorText: _tried && _note.text.trim().isEmpty ? l.hr_err_reason_required : null,
            onChanged: (_) => setState(() {}),
          ),
          HrErrorLine(_error),
        ],
      ),
    );
  }
}
