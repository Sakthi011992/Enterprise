// Owner dashboard body, Dec 2026 redesign (Designer audit PR #30, Dashboard
// option B): period bar, four KPI cards with change and sparkline, sales by
// hour (or day) against the comparison window, Right now, payment mix and top
// items. Data: GET /reports/overview.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../ai/presentation/insights_cards.dart';
import '../../kds/domain/kds_rules.dart' show formatTicketAge;
import '../../online/presentation/channels_report_card.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/overview_models.dart';

/// Today, Week or Month on the dashboard.
final dashboardPeriodProvider = StateProvider<String>((ref) => 'today');

/// GET /reports/overview for a period. Public so tests can override it.
final dashboardOverviewProvider = FutureProvider.family<Overview, String>((ref, period) async {
  final res = await ref.watch(dioProvider).get('/reports/overview', queryParameters: {'period': period});
  return Overview.fromJson(res.data as Map);
});

class DashboardOverview extends ConsumerWidget {
  const DashboardOverview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final period = ref.watch(dashboardPeriodProvider);
    final data = ref.watch(dashboardOverviewProvider(period));
    return LayoutBuilder(builder: (context, c) {
      final pad = c.maxWidth < DashTokens.phoneBreakpoint ? t.spacing.sm : t.spacing.md;
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, t.spacing.sm, pad, t.spacing.lg),
        children: [
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: AppSegmentedBar(segments: [
                  for (final (id, label) in [('today', 'Today'), ('week', 'Week'), ('month', 'Month')])
                    AppSegment(
                      key: ValueKey('dash-period-$id'),
                      label: label,
                      selected: period == id,
                      onTap: () => ref.read(dashboardPeriodProvider.notifier).state = id,
                    ),
                ]),
              ),
              if (data.valueOrNull case final o?)
                Text(
                  'Compared with ${o.compareLabel}'
                  '${o.updatedAt == null ? '' : ' · updated ${formatClock(o.updatedAt!)}'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.secondary),
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          data.when(
            loading: () => const DelayedSkeleton(child: SkeletonList()),
            error: (e, _) => ErrorState(
              message: ApiError.from(e).message,
              onRetry: () => ref.invalidate(dashboardOverviewProvider(period)),
            ),
            data: (o) => _Body(overview: o, wide: c.maxWidth >= DashTokens.wideBreakpoint),
          ),
          // phase 11 S-H: yesterday at a glance and the 7-day forecast (hidden without ai.use).
          const AiInsightsCards(),
          // phase 10 N-F: channel sales (hidden without online.orders).
          SizedBox(height: t.spacing.md),
          const ChannelsReportCard(),
        ],
      );
    });
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.overview, required this.wide});

  final Overview overview;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final o = overview;
    final gap = t.spacing.md;
    final kpis = [
      _KpiCard(key: const ValueKey('dash-kpi-net'), icon: Icons.payments_outlined, label: 'Net sales', kpi: o.netSales, money: true, onTap: () => context.go('/accounting')),
      _KpiCard(key: const ValueKey('dash-kpi-bills'), icon: Icons.receipt_long_outlined, label: 'Bills', kpi: o.bills, onTap: () => context.go('/orders')),
      _KpiCard(key: const ValueKey('dash-kpi-avg'), icon: Icons.request_quote_outlined, label: 'Avg bill', kpi: o.avgBill, money: true, onTap: () => context.go('/orders')),
      _KpiCard(key: const ValueKey('dash-kpi-guests'), icon: Icons.groups_outlined, label: 'Guests', kpi: o.guests, onTap: () => context.go('/floor')),
    ];
    final kpiStrip = LayoutBuilder(builder: (context, c) {
      final perRow = (c.maxWidth / DashTokens.kpiMinWidth).floor().clamp(2, 4);
      final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
      return Wrap(spacing: gap, runSpacing: gap, children: [for (final k in kpis) SizedBox(width: w, child: k)]);
    });
    final chart = _Card(child: _SalesChart(overview: o));
    final top = _Card(child: _TopItems(overview: o));
    final side = [
      _Card(child: _RightNow(now: o.rightNow)),
      SizedBox(height: gap),
      _Card(child: _Payments(overview: o)),
    ];

    if (!wide) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        kpiStrip,
        SizedBox(height: gap),
        ...side,
        SizedBox(height: gap),
        chart,
        SizedBox(height: gap),
        top,
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      kpiStrip,
      SizedBox(height: gap),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(children: [chart, SizedBox(height: gap), top])),
        SizedBox(width: gap),
        SizedBox(width: DashTokens.sideColumn, child: Column(children: side)),
      ]),
    ]);
  }
}

/// Solid card (glass stays on the navigation only).
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
        boxShadow: context.ext.cardShadow,
      ),
      child: child,
    );
  }
}

TextStyle? _cardTitle(BuildContext context) =>
    Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);

/// "↗ 12% vs before" in success, "↘ 3%" in danger, with an arrow icon so the
/// direction never relies on colour.
class _Change extends StatelessWidget {
  const _Change({required this.pct, this.short = false});

  final int? pct;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = pct;
    final style = Theme.of(context).textTheme.labelSmall;
    if (p == null) {
      return Text(short ? 'new' : 'no earlier data',
          maxLines: 1, overflow: TextOverflow.ellipsis, style: style?.copyWith(color: t.color.content.muted));
    }
    final up = p >= 0;
    final color = p == 0 ? t.color.content.secondary : (up ? context.ext.onSuccessSubtle : context.ext.onDangerSubtle);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(p == 0 ? Icons.trending_flat : (up ? Icons.trending_up : Icons.trending_down), size: 16, color: color),
      SizedBox(width: t.spacing.xs),
      Flexible(
        child: Text('${up ? '+' : ''}$p%${short ? '' : ' vs before'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(color: color, fontWeight: FontWeight.w700)),
      ),
    ]);
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({super.key, required this.icon, required this.label, required this.kpi, this.money = false, this.onTap});

  final IconData icon;
  final String label;
  final OverviewKpi kpi;
  final bool money;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final value = money ? formatRupees(kpi.value.round()) : '${kpi.value.round()}';
    final p = kpi.changePct;
    final sparkColor = p == null || p == 0
        ? t.color.content.muted
        : (p > 0 ? context.ext.onSuccessSubtle : context.ext.onDangerSubtle);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radius.lg),
        onTap: onTap,
        child: _Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 18, color: t.color.content.secondary),
              SizedBox(width: t.spacing.xs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: t.color.content.secondary),
                ),
              ),
            ]),
            SizedBox(height: t.spacing.xs),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFamily: t.typography.displayFamily,
                          fontFeatures: kTabularFigures,
                        ),
                  ),
                ),
              ),
              SizedBox(width: t.spacing.xs),
              SizedBox(
                width: DashTokens.sparkWidth,
                height: DashTokens.sparkHeight,
                child: CustomPaint(painter: _SparkPainter(kpi.spark, sparkColor)),
              ),
            ]),
            SizedBox(height: t.spacing.xs),
            _Change(pct: p),
          ]),
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color);

  final List<num> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxV = values.fold<num>(0, (m, v) => math.max(m, v)).toDouble();
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = maxV == 0 ? size.height : size.height - (values[i] / maxV) * (size.height - 2) - 1;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = ChartTokens.lineWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values || old.color != color;
}

/// Sales by hour (or day): bars for now, a dashed line for the comparison.
/// Tap or hover a bar for its values; a screen reader gets a summary.
class _SalesChart extends StatefulWidget {
  const _SalesChart({required this.overview});

  final Overview overview;

  @override
  State<_SalesChart> createState() => _SalesChartState();
}

class _SalesChartState extends State<_SalesChart> {
  int? _hover;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final o = widget.overview;
    final (from, to) = visibleBuckets(o);
    final now = o.salesNow.sublist(from, to);
    final before = [for (var i = from; i < to; i++) i < o.salesBefore.length ? o.salesBefore[i] : 0];
    final labels = [for (var i = from; i < to; i++) bucketLabel(o, i)];
    final bar = t.color.background.accent;
    final line = t.color.content.secondary;
    final peak = now.isEmpty ? -1 : now.indexOf(now.reduce(math.max));
    final h = _hover;
    final total = now.fold<num>(0, (s, v) => s + v);

    Widget legend(Widget mark, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
          mark,
          SizedBox(width: t.spacing.xs),
          Text(text, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: t.color.content.secondary)),
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(o.bucket == 'hour' ? 'Sales by hour' : 'Sales by day', style: _cardTitle(context))),
        legend(Container(width: 10, height: 10, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(2))),
            o.period == 'today' ? 'Today' : 'This period'),
        SizedBox(width: t.spacing.md),
        legend(SizedBox(width: 16, height: 10, child: CustomPaint(painter: _DashPainter(line))), 'Before'),
      ]),
      SizedBox(height: t.spacing.xs),
      Text(
        h == null
            ? (total == 0 ? 'No sales yet in this period.' : 'Busiest: ${labels[peak]} · ${formatRupees(now[peak].round())}')
            : '${labels[h]} · ${formatRupees(now[h].round())} · before ${formatRupees(before[h].round())}',
        key: const ValueKey('dash-chart-readout'),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.secondary, fontFeatures: kTabularFigures),
      ),
      SizedBox(height: t.spacing.sm),
      Semantics(
        label: 'Sales chart. ${[for (var i = 0; i < now.length; i++) '${labels[i]} ${formatRupees(now[i].round())}'].join(', ')}',
        excludeSemantics: true,
        child: SizedBox(
          height: DashTokens.chartHeight,
          child: LayoutBuilder(builder: (context, c) {
            final n = math.max(1, now.length);
            void pick(Offset p) => setState(() => _hover = (p.dx / c.maxWidth * n).floor().clamp(0, n - 1));
            return MouseRegion(
              onHover: (e) => pick(e.localPosition),
              onExit: (_) => setState(() => _hover = null),
              child: GestureDetector(
                onTapDown: (d) => pick(d.localPosition),
                onHorizontalDragUpdate: (d) => pick(d.localPosition),
                child: CustomPaint(
                  size: Size(c.maxWidth, DashTokens.chartHeight),
                  painter: _BarsPainter(
                    now: now,
                    before: before,
                    labels: labels,
                    bar: bar,
                    barMuted: bar.withValues(alpha: 0.35),
                    line: line,
                    axis: t.color.border.standard,
                    labelStyle: Theme.of(context).textTheme.labelSmall!.copyWith(color: t.color.content.muted),
                    hover: _hover,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    ]);
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = ChartTokens.lineWidth;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(math.min(x + 3, size.width), size.height / 2), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.now,
    required this.before,
    required this.labels,
    required this.bar,
    required this.barMuted,
    required this.line,
    required this.axis,
    required this.labelStyle,
    required this.hover,
  });

  final List<num> now, before;
  final List<String> labels;
  final Color bar, barMuted, line, axis;
  final TextStyle labelStyle;
  final int? hover;

  @override
  void paint(Canvas canvas, Size size) {
    if (now.isEmpty) return;
    const labelBand = 18.0;
    final plotH = size.height - labelBand;
    final maxV = [...now, ...before].fold<num>(0, (m, v) => math.max(m, v)).toDouble();
    final n = now.length;
    final slot = size.width / n;
    final barW = math.max(2.0, slot - ChartTokens.fillGap * 2 - math.min(12.0, slot * 0.3));
    double y(num v) => maxV == 0 ? plotH : plotH - (v / maxV) * (plotH - 4);

    // Baseline only; no gridlines.
    canvas.drawLine(Offset(0, plotH), Offset(size.width, plotH), Paint()..color = axis..strokeWidth = 1);

    for (var i = 0; i < n; i++) {
      final cx = slot * i + slot / 2;
      final top = y(now[i]);
      if (now[i] > 0) {
        final r = RRect.fromRectAndCorners(
          Rect.fromLTRB(cx - barW / 2, top, cx + barW / 2, plotH),
          topLeft: const Radius.circular(ChartTokens.barEndRadius),
          topRight: const Radius.circular(ChartTokens.barEndRadius),
        );
        canvas.drawRRect(r, Paint()..color = hover == null || hover == i ? bar : barMuted);
      }
      // Every label when there is room, else every second or third.
      final every = slot >= 40 ? 1 : (slot >= 22 ? 2 : 3);
      if (i % every == 0) {
        final tp = TextPainter(text: TextSpan(text: labels[i], style: labelStyle), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(cx - tp.width / 2, plotH + 4));
      }
    }

    // Comparison as a dashed line through the bar centres.
    final pts = [for (var i = 0; i < n; i++) Offset(slot * i + slot / 2, y(before[i]))];
    final dash = Paint()
      ..color = line
      ..strokeWidth = ChartTokens.lineWidth
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i], b = pts[i + 1];
      final len = (b - a).distance;
      for (double d = 0; d < len; d += 7) {
        final s = a + (b - a) * (d / len);
        final e = a + (b - a) * (math.min(d + 3.5, len) / len);
        canvas.drawLine(s, e, dash);
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.now != now || old.before != before || old.hover != hover || old.bar != bar;
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.icon, this.alert = false, super.key});

  final String label;
  final String value;
  final IconData? icon;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Row(children: [
        if (icon != null) ...[Icon(icon, size: 16, color: alert ? t.color.content.danger : t.color.content.secondary), SizedBox(width: t.spacing.xs)],
        Expanded(child: Text(label, style: text.bodyMedium)),
        Text(value,
            style: text.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: alert ? t.color.content.danger : null,
              fontFeatures: kTabularFigures,
            )),
      ]),
    );
  }
}

class _RightNow extends StatelessWidget {
  const _RightNow({required this.now});

  final OverviewRightNow now;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.bolt, size: 18, color: t.color.border.accent),
        SizedBox(width: t.spacing.xs),
        Text('Right now', style: _cardTitle(context)),
      ]),
      SizedBox(height: t.spacing.xs),
      _Line(key: const ValueKey('dash-now-tables'), label: 'Open tables', value: '${now.openTables} of ${now.totalTables}'),
      _Line(
          key: const ValueKey('dash-now-bills'),
          label: 'Open bills · ${now.openBills}',
          value: formatRupees(now.openBillsAmount.round())),
      _Line(
          label: 'Kitchen avg',
          value: now.kitchenAvgSeconds == 0 ? '—' : formatTicketAge(Duration(seconds: now.kitchenAvgSeconds))),
      _Line(label: 'Long stays (90 min+)', value: '${now.longStays}', icon: Icons.alarm, alert: now.longStays > 0),
    ]);
  }
}

class _Payments extends StatelessWidget {
  const _Payments({required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final series = dark ? ChartTokens.seriesDark : ChartTokens.seriesLight;
    Color colorOf(String m) => switch (m) {
          'UPI' => Color(series[0]),
          'Cash' => Color(series[1]),
          'Card' => Color(series[2]),
          _ => t.color.content.muted,
        };
    IconData iconOf(String m) => switch (m) {
          'UPI' => Icons.qr_code_2,
          'Cash' => Icons.payments_outlined,
          'Card' => Icons.credit_card,
          _ => Icons.more_horiz,
        };
    final rows = overview.payments;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Payments', style: _cardTitle(context)),
      SizedBox(height: t.spacing.sm),
      if (rows.isEmpty)
        Text('No payments yet.', style: TextStyle(color: t.color.content.muted))
      else ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(t.radius.pill),
          child: SizedBox(
            height: DashTokens.mixBarHeight,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, r) in rows.indexed) ...[
                if (i > 0) SizedBox(width: ChartTokens.fillGap),
                Expanded(flex: math.max(1, r.sharePct), child: ColoredBox(color: colorOf(r.method))),
              ],
            ]),
          ),
        ),
        SizedBox(height: t.spacing.sm),
        for (final r in rows)
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: colorOf(r.method), borderRadius: BorderRadius.circular(2))),
              SizedBox(width: t.spacing.xs),
              Icon(iconOf(r.method), size: 16, color: t.color.content.secondary),
              SizedBox(width: t.spacing.xs),
              Expanded(child: Text(r.method)),
              Text('${r.sharePct}% · ${formatRupees(r.amount.round())}',
                  key: ValueKey('dash-pay-${r.method}'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: kTabularFigures)),
            ]),
          ),
      ],
    ]);
  }
}

class _TopItems extends StatelessWidget {
  const _TopItems({required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final rows = overview.topItems;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(overview.period == 'today' ? 'Top items today' : 'Top items', style: _cardTitle(context)),
      SizedBox(height: t.spacing.xs),
      if (rows.isEmpty)
        Text('Nothing sold yet.', style: TextStyle(color: t.color.content.muted))
      else
        for (final r in rows)
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
            child: Row(children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: r.name, style: text.bodyMedium),
                  TextSpan(text: ' · ${r.quantity} sold', style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
                ])),
              ),
              Text(formatRupees(r.revenue.round()),
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700, fontFeatures: kTabularFigures)),
              SizedBox(width: t.spacing.sm),
              SizedBox(width: 64, child: Align(alignment: Alignment.centerRight, child: _Change(pct: r.changePct, short: true))),
            ]),
          ),
    ]);
  }
}
