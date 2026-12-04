import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../../pos/presentation/dialogs/dialog_frame.dart';
import '../../data/my_hr_repository.dart';
import 'hr_me_l10n.dart';

/// Opens the Swap a shift sheet. Returns the colleague's name when an offer
/// was sent, else null. [initialShiftId] preselects a shift.
Future<String?> showSwapShiftSheet(BuildContext context, MyHr me, {String? initialShiftId}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => SwapShiftSheet(me: me, initialShiftId: initialShiftId),
  );
}

/// Pick a shift, a colleague and an optional note. The colleague accepts, then
/// a manager approves (D-9).
class SwapShiftSheet extends ConsumerStatefulWidget {
  const SwapShiftSheet({super.key, required this.me, this.initialShiftId});

  final MyHr me;
  final String? initialShiftId;

  @override
  ConsumerState<SwapShiftSheet> createState() => _SwapShiftSheetState();
}

class _SwapShiftSheetState extends ConsumerState<SwapShiftSheet> {
  final _note = TextEditingController();
  String? _shiftId;
  String? _colleagueId;
  bool _busy = false;
  bool _tried = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _shiftId = widget.initialShiftId;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// Shifts that can still be offered: none of them already has an open swap.
  List<MyShift> get _offerable => [
        for (final s in widget.me.upcoming)
          if (widget.me.openSwapFor(s.id) == null) s,
      ];

  Future<void> _send(List<Colleague> colleagues) async {
    setState(() {
      _tried = true;
      _error = null;
    });
    if (_shiftId == null || _colleagueId == null) return;
    final note = _note.text.trim();
    setState(() => _busy = true);
    try {
      await ref.read(myHrRepositoryProvider).offerSwap(SwapInput(
            shiftId: _shiftId!,
            toStaffId: _colleagueId!,
            note: note.length > 140 ? note.substring(0, 140) : note,
          ));
      ref.invalidate(myHrProvider);
      final name = colleagues.where((c) => c.id == _colleagueId).firstOrNull?.name ?? '';
      if (mounted) Navigator.of(context).pop(name);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.hrMeL10n;
    final t = context.tokens;
    final shifts = _offerable;
    final colleagues = ref.watch(myColleaguesProvider);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(t.spacing.lg, 0, t.spacing.lg, t.spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.hr_me_swap_sheet_title, style: Theme.of(context).textTheme.titleLarge),
            SizedBox(height: t.spacing.md),
            Text(l.hr_me_swap_pick_shift, style: Theme.of(context).textTheme.titleSmall),
            SizedBox(height: t.spacing.sm),
            if (shifts.isEmpty)
              Text(
                l.hr_me_swap_no_shifts,
                key: const ValueKey('hr-me-swap-none'),
                style: TextStyle(color: t.color.content.secondary),
              )
            else
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                children: [
                  for (final s in shifts)
                    PosChoiceChip(
                      key: ValueKey('hr-me-swap-shift-${s.id}'),
                      label: '${hrMeDayShift(l, s)} · ${hrMeShiftRange(l, s)}',
                      selected: _shiftId == s.id,
                      onTap: () => setState(() => _shiftId = s.id),
                    ),
                ],
              ),
            if (_tried && _shiftId == null)
              Padding(
                padding: EdgeInsets.only(top: t.spacing.xs),
                child: Text(
                  l.hr_me_swap_err_shift,
                  key: const ValueKey('hr-me-swap-err-shift'),
                  style: TextStyle(color: t.color.content.danger),
                ),
              ),
            SizedBox(height: t.spacing.md),
            colleagues.when(
              loading: () => const SkeletonBox(height: 44),
              error: (e, _) => InlineAlert(message: hrMeErrorMessage(l, e)),
              data: (list) => AppSelect<String>(
                key: const ValueKey('hr-me-swap-colleague'),
                label: l.hr_me_swap_pick_colleague,
                value: _colleagueId,
                errorText: (_tried && _colleagueId == null) ? l.hr_me_swap_err_colleague : null,
                items: [for (final c in list) AppSelectItem(c.id, c.name)],
                onChanged: (v) => setState(() => _colleagueId = v),
              ),
            ),
            SizedBox(height: t.spacing.md),
            AppTextField(
              key: const ValueKey('hr-me-swap-note'),
              label: l.hr_me_swap_note,
              controller: _note,
            ),
            if (_error != null) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(key: const ValueKey('hr-me-swap-error'), message: hrMeErrorMessage(l, _error!)),
            ],
            SizedBox(height: t.spacing.lg),
            AppButton(
              key: const ValueKey('hr-me-swap-submit'),
              label: l.hr_me_swap_send,
              variant: AppButtonVariant.primary,
              loading: _busy,
              onPressed: (_busy || !colleagues.hasValue) ? null : () => _send(colleagues.requireValue),
            ),
          ],
        ),
      ),
    );
  }
}
