// Dashboard overview (GET /reports/overview), Dec 2026 redesign (Designer
// audit PR #30, Dashboard option B).

num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

/// One KPI card: value, comparison value, % change (null when there is
/// nothing to compare with) and a sparkline.
class OverviewKpi {
  const OverviewKpi({required this.value, required this.previous, this.changePct, this.spark = const []});

  final num value;
  final num previous;
  final int? changePct;
  final List<num> spark;

  factory OverviewKpi.fromJson(Map j) => OverviewKpi(
        value: _num(j['value']),
        previous: _num(j['previous']),
        changePct: j['changePct'] == null ? null : _num(j['changePct']).round(),
        spark: [for (final v in (j['spark'] as List? ?? const [])) _num(v)],
      );
}

class OverviewTopItem {
  const OverviewTopItem({required this.name, required this.quantity, required this.revenue, this.changePct});

  final String name;
  final int quantity;
  final num revenue;
  final int? changePct;

  factory OverviewTopItem.fromJson(Map j) => OverviewTopItem(
        name: '${j['name'] ?? ''}',
        quantity: _num(j['quantity']).round(),
        revenue: _num(j['revenue']),
        changePct: j['changePct'] == null ? null : _num(j['changePct']).round(),
      );
}

class OverviewPaymentRow {
  const OverviewPaymentRow({required this.method, required this.amount, required this.sharePct});

  /// UPI, Cash, Card or Other.
  final String method;
  final num amount;
  final int sharePct;

  factory OverviewPaymentRow.fromJson(Map j) => OverviewPaymentRow(
        method: '${j['method'] ?? ''}',
        amount: _num(j['amount']),
        sharePct: _num(j['sharePct']).round(),
      );
}

class OverviewRightNow {
  const OverviewRightNow({
    this.openTables = 0,
    this.totalTables = 0,
    this.openBills = 0,
    this.openBillsAmount = 0,
    this.kitchenAvgSeconds = 0,
    this.longStays = 0,
  });

  final int openTables;
  final int totalTables;
  final int openBills;
  final num openBillsAmount;
  final int kitchenAvgSeconds;
  final int longStays;

  factory OverviewRightNow.fromJson(Map j) => OverviewRightNow(
        openTables: _num(j['openTables']).round(),
        totalTables: _num(j['totalTables']).round(),
        openBills: _num(j['openBills']).round(),
        openBillsAmount: _num(j['openBillsAmount']),
        kitchenAvgSeconds: _num(j['kitchenAvgSeconds']).round(),
        longStays: _num(j['longStays']).round(),
      );
}

class Overview {
  const Overview({
    required this.period,
    required this.compareLabel,
    required this.updatedAt,
    required this.netSales,
    required this.bills,
    required this.avgBill,
    required this.guests,
    required this.bucket,
    required this.startsAt,
    this.labels = const [],
    required this.salesNow,
    required this.salesBefore,
    required this.topItems,
    required this.paymentsTotal,
    required this.payments,
    required this.rightNow,
  });

  /// today, week or month.
  final String period;
  final String compareLabel;
  final DateTime? updatedAt;
  final OverviewKpi netSales, bills, avgBill, guests;

  /// hour (today) or day (week, month).
  final String bucket;
  final DateTime? startsAt;

  /// Bucket labels from the server, in the outlet's time zone.
  final List<String> labels;
  final List<num> salesNow;
  final List<num> salesBefore;
  final List<OverviewTopItem> topItems;
  final num paymentsTotal;
  final List<OverviewPaymentRow> payments;
  final OverviewRightNow rightNow;

  factory Overview.fromJson(Map j) {
    final k = j['kpis'] as Map? ?? const {};
    final s = j['sales'] as Map? ?? const {};
    final p = j['payments'] as Map? ?? const {};
    OverviewKpi kpi(String key) => OverviewKpi.fromJson(k[key] as Map? ?? const {});
    return Overview(
      period: '${j['period'] ?? 'today'}',
      compareLabel: '${j['compareLabel'] ?? ''}',
      updatedAt: DateTime.tryParse('${j['updatedAt']}')?.toLocal(),
      netSales: kpi('netSales'),
      bills: kpi('bills'),
      avgBill: kpi('avgBill'),
      guests: kpi('guests'),
      bucket: '${s['bucket'] ?? 'hour'}',
      startsAt: DateTime.tryParse('${s['startsAt']}')?.toLocal(),
      labels: [for (final l in (s['labels'] as List? ?? const [])) '$l'],
      salesNow: [for (final v in (s['current'] as List? ?? const [])) _num(v)],
      salesBefore: [for (final v in (s['previous'] as List? ?? const [])) _num(v)],
      topItems: [for (final r in (j['topItems'] as List? ?? const [])) OverviewTopItem.fromJson(r as Map)],
      paymentsTotal: _num(p['total']),
      payments: [for (final r in (p['rows'] as List? ?? const [])) OverviewPaymentRow.fromJson(r as Map)],
      rightNow: OverviewRightNow.fromJson(j['rightNow'] as Map? ?? const {}),
    );
  }
}

/// Bar label for bucket [i]: "5pm" for hours, "Mon 14" for days.
String bucketLabel(Overview o, int i) {
  if (i < o.labels.length) return o.labels[i];
  final start = o.startsAt;
  if (start == null) return '${i + 1}';
  if (o.bucket == 'hour') {
    final h = start.add(Duration(hours: i)).hour;
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12${h < 12 ? 'am' : 'pm'}';
  }
  final d = start.add(Duration(days: i));
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${days[d.weekday - 1]} ${d.day}';
}

/// The busy part of today's hourly chart: first to last hour with sales in
/// either series, padded by one hour, so a 5 am–5 am day does not show 12
/// empty bars. Week and month keep every day.
(int, int) visibleBuckets(Overview o) {
  final n = o.salesNow.length;
  if (o.bucket != 'hour' || n == 0) return (0, n);
  int? first, last;
  for (var i = 0; i < n; i++) {
    final any = o.salesNow[i] > 0 || (i < o.salesBefore.length && o.salesBefore[i] > 0);
    if (any) {
      first ??= i;
      last = i;
    }
  }
  if (first == null) return (0, n);
  final from = (first - 1).clamp(0, n - 1);
  final to = (last! + 2).clamp(from + 1, n);
  return (from, to);
}
