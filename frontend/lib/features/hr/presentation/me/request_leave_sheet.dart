import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../pos/presentation/dialogs/dialog_frame.dart';
import '../../data/my_hr_repository.dart';
import 'hr_me_l10n.dart';
import 'my_hr_rules.dart';

/// Opens the Request leave sheet. True when a request was sent.
Future<bool> showRequestLeaveSheet(BuildContext context, MyHr me) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => RequestLeaveSheet(me: me),
  );
  return sent ?? false;
}

/// Request leave: type, dates, half day, reason, with the balance shown and
/// checked before sending. The server's INSUFFICIENT_BALANCE and LEAVE_OVERLAP
/// answers show as plain lines.
class RequestLeaveSheet extends ConsumerStatefulWidget {
  const RequestLeaveSheet({super.key, required this.me});

  final MyHr me;

  @override
  ConsumerState<RequestLeaveSheet> createState() => _RequestLeaveSheetState();
}

class _RequestLeaveSheetState extends ConsumerState<RequestLeaveSheet> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _reason = TextEditingController();
  String? _type;
  bool _half = false;
  bool _busy = false;
  bool _tried = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final balances = widget.me.balances;
    if (balances.length == 1) _type = balances.first.typeKey;
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _reason.dispose();
    super.dispose();
  }

  LeaveProblem? get _problem => validateLeave(
        typeKey: _type,
        fromText: _from.text,
        toText: _to.text,
        halfDay: _half,
        balances: widget.me.balances,
      );

  Future<void> _pick(TextEditingController c) async {
    final clock = ref.read(myHrClockProvider)();
    final today = DateTime(clock.year, clock.month, clock.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: parseStrictDate(c.text) ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 366)),
    );
    if (picked == null || !mounted) return;
    setState(() => c.text = hrDateToWire(picked));
  }

  Future<void> _send() async {
    setState(() {
      _tried = true;
      _error = null;
    });
    if (_problem != null) return;
    final from = _from.text.trim();
    final to = _to.text.trim().isEmpty ? from : _to.text.trim();
    setState(() => _busy = true);
    try {
      await ref.read(myHrRepositoryProvider).requestLeave(LeaveInput(
            typeKey: _type!,
            fromDate: from,
            toDate: to,
            halfDay: _half,
            reason: _reason.text.trim(),
          ));
      ref.invalidate(myHrProvider);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  String? _problemText(AppLocalizations l, LeaveProblem? p) {
    switch (p) {
      case null:
        return null;
      case LeaveProblem.typeMissing:
        return l.hr_me_leave_err_type;
      case LeaveProblem.fromMissing:
        return l.hr_me_leave_err_from;
      case LeaveProblem.invalidDate:
        return l.hr_me_leave_err_date;
      case LeaveProblem.rangeInvalid:
        return l.hr_me_leave_err_range;
      case LeaveProblem.halfDayRange:
        return l.hr_me_leave_err_half;
      case LeaveProblem.insufficient:
        final b = widget.me.balanceOf(_type ?? '');
        return l.hr_me_leave_err_balance(hrMeDays(l, b?.available ?? 0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrMeL10n;
    final t = context.tokens;
    final p = _problem;
    final balance = widget.me.balanceOf(_type ?? '');
    final from = parseStrictDate(_from.text);
    final to = _to.text.trim().isEmpty ? from : parseStrictDate(_to.text);
    final days = (from != null && to != null && !to.isBefore(from)) ? leaveDaysOf(from, to, halfDay: _half) : null;

    // Each field reports its own problem once the user has tried to send.
    String? typeError;
    String? fromError;
    String? toError;
    if (_tried) {
      if (_type == null) typeError = l.hr_me_leave_err_type;
      if (_from.text.trim().isEmpty) {
        fromError = l.hr_me_leave_err_from;
      } else if (from == null) {
        fromError = l.hr_me_leave_err_date;
      }
      if (_to.text.trim().isNotEmpty && to == null) {
        toError = l.hr_me_leave_err_date;
      } else if (from != null && to != null) {
        if (to.isBefore(from)) {
          toError = l.hr_me_leave_err_range;
        } else if (_half && to != from) {
          toError = l.hr_me_leave_err_half;
        }
      }
    }
    // The balance problem shows as soon as it can be worked out.
    final balanceError = p == LeaveProblem.insufficient ? _problemText(l, p) : null;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(t.spacing.lg, 0, t.spacing.lg, t.spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.hr_me_leave_sheet_title, style: Theme.of(context).textTheme.titleLarge),
            SizedBox(height: t.spacing.md),
            AppSelect<String>(
              key: const ValueKey('hr-me-leave-type'),
              label: l.hr_me_leave_type,
              value: _type,
              errorText: typeError,
              items: [
                for (final b in widget.me.balances)
                  AppSelectItem(b.typeKey, hrMeLeaveTypeLabel(b, b.typeKey)),
              ],
              onChanged: (v) => setState(() => _type = v),
            ),
            SizedBox(height: t.spacing.md),
            AppTextField(
              key: const ValueKey('hr-me-leave-from'),
              label: l.hr_me_leave_from,
              controller: _from,
              keyboardType: TextInputType.datetime,
              errorText: fromError,
              suffix: AppIconButton(
                key: const ValueKey('hr-me-leave-from-pick'),
                icon: Icons.calendar_today_outlined,
                tooltip: l.hr_me_leave_pick_date,
                onPressed: () => _pick(_from),
              ),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: t.spacing.md),
            AppTextField(
              key: const ValueKey('hr-me-leave-to'),
              label: l.hr_me_leave_to,
              hint: l.hr_me_leave_to_hint,
              controller: _to,
              keyboardType: TextInputType.datetime,
              errorText: toError,
              suffix: AppIconButton(
                key: const ValueKey('hr-me-leave-to-pick'),
                icon: Icons.calendar_today_outlined,
                tooltip: l.hr_me_leave_pick_date,
                onPressed: () => _pick(_to),
              ),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: t.spacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: PosChoiceChip(
                key: const ValueKey('hr-me-leave-half'),
                label: l.hr_me_leave_half,
                selected: _half,
                onTap: () => setState(() => _half = !_half),
              ),
            ),
            SizedBox(height: t.spacing.md),
            AppTextField(
              key: const ValueKey('hr-me-leave-reason'),
              label: l.hr_me_leave_reason,
              controller: _reason,
            ),
            if (balance != null) ...[
              SizedBox(height: t.spacing.md),
              Text(
                l.hr_me_leave_balance_line(hrMeDays(l, balance.available)),
                key: const ValueKey('hr-me-leave-balance'),
                style: TextStyle(color: t.color.content.secondary),
              ),
              if (days != null)
                Padding(
                  padding: EdgeInsets.only(top: t.spacing.xs),
                  child: Text(
                    l.hr_me_leave_calc(
                      hrMeDays(l, days),
                      balance.paid ? hrMeDays(l, balance.available - days < 0 ? 0 : balance.available - days) : '–',
                    ),
                    key: const ValueKey('hr-me-leave-calc'),
                    style: TextStyle(color: t.color.content.secondary),
                  ),
                ),
            ],
            if (balanceError != null) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(key: const ValueKey('hr-me-leave-balance-error'), message: balanceError),
            ],
            if (_error != null) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(key: const ValueKey('hr-me-leave-error'), message: hrMeErrorMessage(l, _error!)),
            ],
            SizedBox(height: t.spacing.lg),
            AppButton(
              key: const ValueKey('hr-me-leave-submit'),
              label: l.hr_me_leave_send,
              variant: AppButtonVariant.primary,
              loading: _busy,
              onPressed: _busy ? null : _send,
            ),
          ],
        ),
      ),
    );
  }
}
