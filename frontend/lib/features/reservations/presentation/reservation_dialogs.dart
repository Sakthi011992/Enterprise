import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/reservation_models.dart';
import 'reservation_l10n.dart';

/// What the host chose in the cancel / no-show dialog.
class CloseChoice {
  const CloseChoice({this.reason, this.deposit});

  final String? reason;

  /// `REFUNDED` or `FORFEITED`; null when no deposit was paid.
  final String? deposit;
}

/// Cancel or no-show confirmation. When a deposit was paid the host decides
/// what happens to it (PLAN 2.5: cancel takes `REFUNDED` or `FORFEITED`;
/// no-show defaults to `FORFEITED`). Returns null when the host backs out.
Future<CloseChoice?> showCloseReservationDialog(
  BuildContext context, {
  required Reservation reservation,
  required bool noShow,
}) =>
    showDialog<CloseChoice>(
      context: context,
      builder: (_) => _CloseDialog(reservation: reservation, noShow: noShow),
    );

class _CloseDialog extends StatefulWidget {
  const _CloseDialog({required this.reservation, required this.noShow});

  final Reservation reservation;
  final bool noShow;

  @override
  State<_CloseDialog> createState() => _CloseDialogState();
}

class _CloseDialogState extends State<_CloseDialog> {
  final _reason = TextEditingController();
  late String _deposit = widget.noShow ? 'FORFEITED' : 'REFUNDED';

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.resL10n;
    final t = context.tokens;
    final r = widget.reservation;
    final paid = r.deposit.isPaid;
    return AlertDialog(
      key: const ValueKey('res-close-dialog'),
      backgroundColor: t.color.background.raised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radius.lg),
        side: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
      ),
      title: Text(widget.noShow ? l.res_no_show_title(r.guestName) : l.res_cancel_title(r.guestName)),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.noShow ? l.res_no_show_message : l.res_cancel_message,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (paid) ...[
              SizedBox(height: t.spacing.md),
              AppSelect<String>(
                key: const ValueKey('res-close-deposit'),
                label: l.res_close_deposit_label(rupees(r.deposit.shownAmount ?? '0')),
                value: _deposit,
                items: [
                  AppSelectItem('REFUNDED', l.res_close_deposit_refund),
                  AppSelectItem('FORFEITED', l.res_close_deposit_keep),
                ],
                onChanged: (v) => setState(() => _deposit = v ?? _deposit),
              ),
            ],
            if (!widget.noShow) ...[
              SizedBox(height: t.spacing.md),
              AppTextField(
                key: const ValueKey('res-close-reason'),
                label: l.res_close_reason,
                controller: _reason,
              ),
            ],
          ],
        ),
      ),
      actions: [
        AppButton(
          key: const ValueKey('res-close-back'),
          label: l.res_close_back,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('res-close-confirm'),
          label: widget.noShow ? l.res_action_no_show : l.res_action_cancel,
          variant: AppButtonVariant.danger,
          onPressed: () => Navigator.of(context).pop(
            CloseChoice(
              reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
              deposit: paid ? _deposit : null,
            ),
          ),
        ),
      ],
    );
  }
}
