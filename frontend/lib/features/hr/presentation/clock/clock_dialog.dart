import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../pos/presentation/dialogs/dialog_frame.dart';
import '../../../pos/presentation/pos_format.dart';
import '../../data/my_hr_repository.dart';
import '../me/hr_me_l10n.dart';
import '../me/my_hr_rules.dart';

/// Opens the Clock in / out dialog and, when something was recorded, shows the
/// result toast ("On time" or "Late 14 min", worked time on clock out) on the
/// screen it was opened from. Returns the result, or null when closed.
Future<ClockResult?> showClockDialog(BuildContext context) async {
  final l = context.hrMeL10n;
  final result = await showDialog<ClockResult>(
    context: context,
    builder: (_) => const ClockDialog(),
  );
  if (result != null && context.mounted) {
    // The newest clock action wins; two taps in a row don't queue toasts.
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    showAppToast(context, hrMeClockToast(l, result));
  }
  return result;
}

/// Clock in, break and clock out. A signed-in staff member acts for themselves
/// (actions follow their state). On a shared POS device, "Someone else" takes a
/// colleague's PIN and the server picks the person.
class ClockDialog extends ConsumerStatefulWidget {
  const ClockDialog({super.key});

  @override
  ConsumerState<ClockDialog> createState() => _ClockDialogState();
}

class _ClockDialogState extends ConsumerState<ClockDialog> {
  bool? _forOther; // null until the user picks; follows whether a profile exists
  String? _pickedAction;
  bool _busy = false;
  bool _needAction = false;
  Object? _error;

  /// Set when the PIN matched several people: pick one, then the same action
  /// and PIN are sent again with that person's id.
  List<Colleague>? _candidates;
  String? _pendingPin;
  Timer? _ticker;
  DateTime? _lockedUntil;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _submit(String action, {String? pin, String? staffId}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(myHrRepositoryProvider).clock(action, pin: pin, staffId: staffId);
      ref.invalidate(myHrProvider);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      if (hrMeIsPinAmbiguous(e) && pin != null && staffId == null) {
        final found = hrMeCandidates(e);
        if (found.isNotEmpty) {
          setState(() {
            _busy = false;
            _candidates = found;
            _pendingPin = pin;
          });
          return;
        }
      }
      setState(() {
        _busy = false;
        _error = e;
      });
      if (hrMeIsPinLocked(e)) _startLockTicker(e);
    }
  }

  void _startLockTicker(Object e) {
    final found = hrMeLockedUntil(e);
    final raw = (found != null && found.isAfter(DateTime.now())) ? found : null;
    _lockedUntil = raw;
    _ticker?.cancel();
    if (raw == null) return;
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      if (!DateTime.now().isBefore(raw)) {
        _ticker?.cancel();
        setState(() {
          _lockedUntil = null;
          _error = null;
        });
      } else {
        setState(() {});
      }
    });
  }

  bool get _locked => _error != null && hrMeIsPinLocked(_error!) && _lockedUntil != null;

  @override
  Widget build(BuildContext context) {
    final l = context.hrMeL10n;
    final t = context.tokens;
    final me = ref.watch(myHrProvider);
    final canSelf = me.hasValue;
    final forOther = _forOther ?? !canSelf;
    final waiting = me.isLoading && _forOther == null;

    Widget body;
    if (waiting) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canSelf) ...[
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                PosChoiceChip(
                  key: const ValueKey('hr-clock-mode-me'),
                  label: l.hr_me_clock_for_me,
                  selected: !forOther,
                  minHeight: 44,
                  onTap: () => setState(() {
                    _forOther = false;
                    _error = null;
                  }),
                ),
                PosChoiceChip(
                  key: const ValueKey('hr-clock-mode-other'),
                  label: l.hr_me_clock_for_other,
                  selected: forOther,
                  minHeight: 44,
                  onTap: () => setState(() {
                    _forOther = true;
                    _error = null;
                  }),
                ),
              ],
            ),
            SizedBox(height: t.spacing.md),
          ],
          if (forOther) _pinBody(context, l, t) else _selfBody(context, l, t, me.requireValue),
        ],
      );
    }

    return PosDialogFrame(
      width: 440,
      title: l.hr_me_clock_title,
      actions: [
        AppButton(
          key: const ValueKey('hr-clock-close'),
          label: l.hr_me_clock_close,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
      ],
      child: body,
    );
  }

  Widget _selfBody(BuildContext context, AppLocalizations l, ThemeTokens t, MyHr me) {
    final phase = clockPhaseOf(me.today);
    final since = me.today.clockedInAt;
    final stateText = switch (phase) {
      ClockPhase.notIn => l.hr_me_clock_state_notin,
      ClockPhase.working => since == null ? '' : l.hr_me_clock_state_in(formatClock(since)),
      ClockPhase.onBreak => l.hr_me_clock_state_break,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(stateText, key: const ValueKey('hr-clock-state'), style: Theme.of(context).textTheme.titleMedium),
        SizedBox(height: t.spacing.md),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (final action in clockActionsFor(phase))
              AppButton(
                key: ValueKey('hr-clock-act-$action'),
                label: hrMeActionLabel(l, action),
                variant: action == ClockAction.clockOut ? AppButtonVariant.secondary : AppButtonVariant.primary,
                loading: _busy,
                onPressed: _busy ? null : () => _submit(action),
              ),
          ],
        ),
        if (_error != null) ...[
          SizedBox(height: t.spacing.md),
          InlineAlert(key: const ValueKey('hr-clock-error'), message: hrMeErrorMessage(l, _error!)),
        ],
      ],
    );
  }

  Widget _pickBody(AppLocalizations l, ThemeTokens t, List<Colleague> candidates) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.hr_me_clock_ambiguous,
          key: const ValueKey('hr-clock-ambiguous'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        SizedBox(height: t.spacing.md),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (final c in candidates)
              AppButton(
                key: ValueKey('hr-clock-cand-${c.id}'),
                label: c.name,
                variant: AppButtonVariant.secondary,
                loading: _busy,
                onPressed: _busy ? null : () => _submit(_pickedAction ?? ClockAction.clockIn, pin: _pendingPin, staffId: c.id),
              ),
          ],
        ),
        if (_error != null) ...[
          SizedBox(height: t.spacing.md),
          InlineAlert(key: const ValueKey('hr-clock-error'), message: hrMeErrorMessage(l, _error!)),
        ],
        SizedBox(height: t.spacing.md),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            key: const ValueKey('hr-clock-ambiguous-back'),
            label: l.hr_me_clock_ambiguous_back,
            variant: AppButtonVariant.ghost,
            onPressed: _busy
                ? null
                : () => setState(() {
                      _candidates = null;
                      _pendingPin = null;
                      _error = null;
                    }),
          ),
        ),
      ],
    );
  }

  Widget _pinBody(BuildContext context, AppLocalizations l, ThemeTokens t) {
    final pinError = _error != null && hrMeIsPinError(_error!);
    final locked = _locked;
    final candidates = _candidates;
    if (candidates != null) return _pickBody(l, t, candidates);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.hr_me_clock_pin_prompt, style: TextStyle(color: t.color.content.secondary)),
        SizedBox(height: t.spacing.md),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (final action in ClockAction.all)
              PosChoiceChip(
                key: ValueKey('hr-clock-pick-$action'),
                label: hrMeActionLabel(l, action),
                selected: _pickedAction == action,
                minHeight: 44,
                onTap: _busy
                    ? null
                    : () => setState(() {
                          _pickedAction = action;
                          _needAction = false;
                        }),
              ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        if (_needAction) ...[
          InlineAlert(
            key: const ValueKey('hr-clock-need-action'),
            message: l.hr_me_clock_pick_first,
            tone: StatusTone.warning,
          ),
          SizedBox(height: t.spacing.md),
        ],
        if (_error != null && !pinError) ...[
          InlineAlert(key: const ValueKey('hr-clock-error'), message: hrMeErrorMessage(l, _error!)),
          SizedBox(height: t.spacing.md),
        ],
        Center(
          child: PinPad(
            key: const ValueKey('hr-clock-pin'),
            length: 4,
            enabled: !_busy && !locked,
            errorText: pinError ? hrMeErrorMessage(l, _error!) : null,
            onCompleted: (pin) {
              final action = _pickedAction;
              if (action == null) {
                setState(() => _needAction = true);
                return;
              }
              _submit(action, pin: pin);
            },
          ),
        ),
      ],
    );
  }
}
