import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/ai_models.dart';
import '../data/ai_providers.dart';
import 'ai_l10n.dart';

/// The two dashboard cards ("Yesterday at a glance" and "Next 7 days"), one after the other. Both hide silently
/// without `ai.use`, and on a 403, 404 or any other error (the feature may not be in the plan).
class AiInsightsCards extends ConsumerWidget {
  const AiInsightsCards({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!can(ref, Perm.aiUse, AccessLevel.view)) return const SizedBox.shrink();
    final t = context.tokens;
    return Column(
      key: const ValueKey('ai-insights'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: t.spacing.lg),
        const AiDailyInsightCard(),
        SizedBox(height: t.spacing.lg),
        const AiForecastCard(),
      ],
    );
  }
}

String? _outletId(WidgetRef ref) => ref.watch(sessionProvider.select((s) => s.session?.outlet.id));

/// "Yesterday at a glance": 4 to 6 plain sentences from `/ai/insights/daily`.
class AiDailyInsightCard extends ConsumerWidget {
  const AiDailyInsightCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outlet = _outletId(ref);
    if (outlet == null) return const SizedBox.shrink();
    final now = ref.watch(aiClockProvider)();
    final yesterday = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
    final insight = ref.watch(aiDailyInsightProvider((outletId: outlet, date: aiWire(yesterday))));
    final data = insight.valueOrNull;
    if (data == null || data.text.trim().isEmpty) return const SizedBox.shrink();
    final l = context.aiL10n;
    final t = context.tokens;
    return AppCard(
      key: const ValueKey('ai-daily-card'),
      title: l.ai_ins_yesterday,
      actions: [if (data.byAi) StatusBadge(label: l.ai_ins_by_ai, tone: StatusTone.info)],
      child: Text(data.text, key: const ValueKey('ai-daily-text'), style: TextStyle(color: t.color.content.primary, height: 1.4)),
    );
  }
}

/// "Next 7 days": sales and covers by day, and the top items to prep, from `/ai/insights/forecast`.
class AiForecastCard extends ConsumerWidget {
  const AiForecastCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outlet = _outletId(ref);
    if (outlet == null) return const SizedBox.shrink();
    final data = ref.watch(aiForecastProvider(outlet)).valueOrNull;
    if (data == null || (data.days.isEmpty && data.topItems.isEmpty)) return const SizedBox.shrink();
    final l = context.aiL10n;
    final t = context.tokens;
    final label = Theme.of(context).textTheme.labelSmall?.copyWith(color: t.color.content.secondary);
    return AppCard(
      key: const ValueKey('ai-forecast-card'),
      title: l.ai_ins_forecast,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(flex: 2, child: Text(l.ai_ins_day, style: label)),
            Expanded(flex: 2, child: Text(l.ai_ins_net, style: label, textAlign: TextAlign.end)),
            Expanded(flex: 1, child: Text(l.ai_ins_covers, style: label, textAlign: TextAlign.end)),
          ]),
          for (final d in data.days)
            Container(
              key: ValueKey('ai-forecast-day-${d.date}'),
              padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: t.color.border.subtle))),
              child: Row(children: [
                Expanded(flex: 2, child: Text(aiDayLabel(d.date))),
                Expanded(flex: 2, child: Text(formatRupees(d.net), textAlign: TextAlign.end)),
                Expanded(flex: 1, child: Text('${d.covers}', textAlign: TextAlign.end)),
              ]),
            ),
          if (data.topItems.isNotEmpty) ...[
            SizedBox(height: t.spacing.md),
            Text(l.ai_ins_prep, style: Theme.of(context).textTheme.titleSmall),
            SizedBox(height: t.spacing.xs),
            for (final i in data.topItems)
              Padding(
                key: ValueKey('ai-forecast-item-${i.productId}'),
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Expanded(child: Text(i.name)),
                  Text(l.ai_ins_qty(i.qty.round()), style: TextStyle(color: t.color.content.secondary)),
                ]),
              ),
          ],
        ],
      ),
    );
  }
}
