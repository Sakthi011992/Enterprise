import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/theme_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;
import '../../pos/presentation/pos_format.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../domain/online_rules.dart';
import 'online_l10n.dart';

/// The "Channels" card of the reports (PLAN 2.8): per channel orders, net sales, average, cancellations,
/// commission and net realisation, for today, 7 or 30 days. Hidden without `online.orders`.
class ChannelsReportCard extends ConsumerStatefulWidget {
  const ChannelsReportCard({super.key});

  @override
  ConsumerState<ChannelsReportCard> createState() => _ChannelsReportCardState();
}

class _ChannelsReportCardState extends ConsumerState<ChannelsReportCard> {
  int _days = 1;

  static String _percent(String? v) => v == null ? '–' : '$v%';

  @override
  Widget build(BuildContext context) {
    if (!can(ref, Perm.onlineOrders, AccessLevel.view)) return const SizedBox.shrink();
    final l = context.onlL10n;
    final t = context.tokens;
    final now = ref.watch(onlineClockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final range = (from: dayWire(today.subtract(Duration(days: _days - 1))), to: dayWire(today));
    final report = ref.watch(channelsReportProvider(range));

    return AppCard(
      key: const ValueKey('onl-report-card'),
      title: l.onl_report_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              for (final (days, label) in [(1, l.onl_report_today), (7, l.onl_report_7d), (30, l.onl_report_30d)])
                PosChoiceChip(
                  key: ValueKey('onl-report-range-$days'),
                  label: label,
                  selected: _days == days,
                  onTap: () => setState(() => _days = days),
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          report.when(
            skipLoadingOnReload: true,
            loading: () => const SizedBox(height: 80, child: Center(child: CircularProgressIndicator())),
            error: (e, _) => ErrorState(message: onlErrorMessage(l, e), onRetry: () => ref.invalidate(channelsReportProvider(range))),
            data: (r) {
              if (r.rows.isEmpty) return Text(l.onl_report_empty, key: const ValueKey('onl-report-empty'));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final row in [...r.rows, if (r.totals != null) r.totals!]) _row(l, t, row),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _row(AppLocalizations l, ThemeTokens t, ChannelReportRow row) {
    final c = row.channel;
    final isTotal = c == 'TOTAL';
    final weight = isTotal ? FontWeight.w700 : FontWeight.w500;
    return Container(
      key: ValueKey('onl-report-row-$c'),
      padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.color.border.subtle, width: t.borderWidth.hairline))),
      child: Wrap(
        spacing: t.spacing.lg,
        runSpacing: t.spacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(width: 110, child: Text(onlReportChannelLabel(l, c), style: TextStyle(fontWeight: FontWeight.w700, color: t.color.content.primary))),
          Text(l.onl_report_orders(row.orders), key: ValueKey('onl-report-orders-$c'), style: TextStyle(fontWeight: weight)),
          Text(l.onl_report_net(formatWire(row.net, alwaysPaise: true)), key: ValueKey('onl-report-net-$c'), style: TextStyle(fontWeight: weight)),
          Text(l.onl_report_avg(formatWire(row.avg, alwaysPaise: true))),
          if (row.cancelled > 0)
            Text(l.onl_report_cancelled(row.cancelled, formatWire(row.cancelledValue, alwaysPaise: true)), style: TextStyle(color: t.color.content.danger)),
          if (row.commissionPercent != null)
            Text(
              l.onl_report_commission(_percent(row.commissionPercent)),
              key: ValueKey('onl-report-commission-$c'),
            ),
          if (row.realisationPercent != null)
            Text(
              l.onl_report_realisation(_percent(row.realisationPercent)),
              key: ValueKey('onl-report-realisation-$c'),
            ),
        ],
      ),
    );
  }
}
