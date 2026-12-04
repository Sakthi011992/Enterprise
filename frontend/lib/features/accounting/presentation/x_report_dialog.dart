import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../reports/data/day_close_repository.dart';
import '../data/accounting_providers.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';

/// X-report (shift): the live totals for the business date, saved nowhere.
Future<void> showXReportDialog(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const XReportDialog(),
    );

class XReportDialog extends ConsumerWidget {
  const XReportDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.accL10n;
    final t = context.tokens;
    final report = ref.watch(xReportViewProvider);
    return PosDialogFrame(
      width: 560,
      title: l.acc_x_title,
      subtitle: l.acc_x_subtitle,
      actions: [
        AppButton(
          key: const ValueKey('acc-x-refresh'),
          label: l.acc_refresh,
          icon: Icons.refresh,
          variant: AppButtonVariant.ghost,
          onPressed: () => ref.invalidate(xReportViewProvider),
        ),
        AppButton(
          key: const ValueKey('acc-x-close'),
          label: l.acc_close,
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: report.when(
        loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => ErrorState(
          message: accErrorMessage(l, e),
          onRetry: () => ref.invalidate(xReportViewProvider),
        ),
        data: (x) => Column(
          key: const ValueKey('acc-x-body'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.acc_x_date(accDayTitle(x.businessDate)),
              style: TextStyle(color: t.color.content.secondary),
            ),
            SizedBox(height: t.spacing.sm),
            AccKeyValue(label: l.acc_x_orders, value: l.acc_x_orders_value(x.paid, x.openCount)),
            AccKeyValue(label: l.acc_x_gross, value: accWire(x.gross, paise: true)),
            AccKeyValue(label: l.acc_x_discounts, value: accRupees(-(double.tryParse(x.discounts) ?? 0), paise: true)),
            AccKeyValue(label: l.acc_x_net, value: accWire(x.net, paise: true), strong: true),
            AccKeyValue(label: l.acc_x_tips, value: accWire(x.tips, paise: true)),
            const Divider(),
            Text(l.acc_x_by_payment, style: const TextStyle(fontWeight: FontWeight.w600)),
            for (final p in x.byPayment)
              AccKeyValue(
                label: l.acc_x_payment_row(accMethodLabel(l, p.label), p.count),
                value: accWire(p.amount, paise: true),
              ),
            const Divider(),
            AccKeyValue(
              label: l.acc_x_cash_expected,
              value: accWire(x.cashExpected, paise: true),
              strong: true,
              valueKey: const ValueKey('acc-x-cash-expected'),
            ),
            AccKeyValue(label: l.acc_x_voids(x.voids.count), value: accWire(x.voids.amount, paise: true)),
            AccKeyValue(label: l.acc_x_refunds(x.refunds.count), value: accWire(x.refunds.amount, paise: true)),
          ],
        ),
      ),
    );
  }
}
