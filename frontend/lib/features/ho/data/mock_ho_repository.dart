import '../../../core/auth/api_error.dart';
import '../../outlets/data/outlets_models.dart' show OutletOwnership;
import 'ho_models.dart';
import 'ho_repository.dart';

/// In-memory head office with three outlets (Main, Rooftop, Pollachi), the
/// numbers of the Phase 9 exit test, a void request raised at Rooftop and a
/// discount at Main. Totals are the sum of the selected outlets, so the outlet
/// filter works.
class MockHoRepository implements HoRepository {
  MockHoRepository({List<HoApproval>? approvals}) : _approvals = [...(approvals ?? _seedApprovals())];

  final List<HoApproval> _approvals;

  /// What the tests check: `(id, decision)` pairs in order, and the last query.
  final List<(String, String)> decisions = [];
  String? lastSummaryFrom;
  String? lastSummaryTo;
  List<String> lastSummaryOutletIds = const [];
  int exportCount = 0;

  /// Set to make [decideApproval] fail with this code.
  String? decideErrorCode;

  static final _rows = <_Row>[
    _Row('o-main', 'Main outlet', 'MAIN', 84200, 142, 310, 2, 640, 52000, 18000, 10200, 4000, '24.5', 78000),
    _Row('o-roof', 'Rooftop bar', 'ROOF', 61500, 98, 160, 1, 385, 21000, 33000, 5500, 2000, '28.0', 52400),
    _Row('o-pol', 'Pollachi', 'POL', 29800, 61, 120, 0, 0, 24000, 0, 4000, 1800, null, 31000, franchise: true),
  ];

  static List<HoApproval> _seedApprovals() => const [
        HoApproval(
          id: 'ap-1',
          outletId: 'o-roof',
          outletName: 'Rooftop bar',
          type: 'VOID',
          orderId: 'ord-roof-17',
          reason: 'Guest left before the order was served',
          payload: {'itemIds': 'order', 'amount': '1240.00'},
          requestedByName: 'Arjun',
          createdAt: '2026-11-20T19:42:00Z',
        ),
        HoApproval(
          id: 'ap-2',
          outletId: 'o-main',
          outletName: 'Main outlet',
          type: 'DISCOUNT',
          orderId: 'ord-main-88',
          reason: 'Regular guest, birthday',
          payload: {'type': 'PERCENT', 'value': '15'},
          requestedByName: 'Meera',
          createdAt: '2026-11-20T20:05:00Z',
        ),
      ];

  List<_Row> _pick(List<String> ids) => ids.isEmpty ? _rows : [for (final r in _rows) if (ids.contains(r.id)) r];

  static String _money(num v) => v.toStringAsFixed(2);

  static String? _change(num cur, num prev) => prev == 0 ? null : ((cur - prev) / prev * 100).toStringAsFixed(1);

  HoMetrics _metrics(List<_Row> rows) {
    num sum(num Function(_Row r) f) => rows.fold<num>(0, (a, r) => a + f(r));
    final net = sum((r) => r.net);
    final covers = sum((r) => r.covers).toInt();
    final prev = sum((r) => r.prev);
    return HoMetrics(
      netSales: _money(net),
      grossSales: _money(net * 1.12),
      tax: _money(net * 0.12),
      discounts: _money(net * 0.02),
      orders: sum((r) => r.orders).toInt(),
      covers: covers,
      perCover: covers == 0 ? '0.00' : _money(net / covers),
      voidCount: sum((r) => r.voids).toInt(),
      voidAmount: _money(sum((r) => r.voidAmount)),
      foodSales: _money(sum((r) => r.food)),
      liquorSales: _money(sum((r) => r.liquor)),
      beverageSales: _money(sum((r) => r.beverage)),
      otherSales: _money(sum((r) => r.other)),
      labourPercent: rows.length == 1 ? rows.first.labour : '25.9',
      prevNetSales: _money(prev),
      changePercent: _change(net, prev),
    );
  }

  @override
  Future<List<HoOutletLive>> outlets() async => [
        for (final r in _rows)
          HoOutletLive(
            id: r.id,
            name: r.name,
            code: r.code,
            ownership: r.franchise ? OutletOwnership.franchise : OutletOwnership.companyOwned,
            businessDate: '2026-11-20',
            dayStatus: r.code == 'POL' ? 'NOT_STARTED' : 'OPEN',
            openOrders: r.code == 'MAIN' ? 6 : 3,
            occupiedTables: r.code == 'MAIN' ? 22 : 8,
            netSalesToday: _money(r.net / 7),
          ),
      ];

  @override
  Future<HoSummary> summary({required String from, required String to, List<String> outletIds = const []}) async {
    lastSummaryFrom = from;
    lastSummaryTo = to;
    lastSummaryOutletIds = outletIds;
    final rows = _pick(outletIds);
    return HoSummary(
      from: from,
      to: to,
      compareFrom: from,
      compareTo: to,
      totals: _metrics(rows),
      outlets: [
        for (final r in rows)
          HoOutletMetrics(
            outletId: r.id,
            name: r.name,
            code: r.code,
            ownership: r.franchise ? OutletOwnership.franchise : OutletOwnership.companyOwned,
            metrics: _metrics([r]),
          ),
      ],
    );
  }

  @override
  Future<HoSalesByHour> salesByHour({required String date, List<String> outletIds = const []}) async {
    final rows = _pick(outletIds);
    // Lunch bump at 13h, evening peak around 20h.
    const shape = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 5, 8, 10, 6, 3, 3, 5, 8, 12, 15, 13, 8, 3];
    return HoSalesByHour(series: [
      for (final r in rows)
        HoHourSeries(
          outletId: r.id,
          name: r.name,
          values: [for (final s in shape) _money(s * r.net / 100)],
        ),
    ]);
  }

  @override
  Future<List<HoTopProduct>> topProducts({
    required String from,
    required String to,
    List<String> outletIds = const [],
    int limit = 10,
  }) async {
    final rows = _pick(outletIds);
    HoTopProduct product(String id, String name, String cat, Map<String, num> qtyByCode, num price) {
      final by = [
        for (final r in rows)
          if ((qtyByCode[r.code] ?? 0) > 0)
            HoProductOutlet(outletId: r.id, qty: qtyByCode[r.code]!, revenue: _money(qtyByCode[r.code]! * price)),
      ];
      final qty = by.fold<num>(0, (a, b) => a + b.qty);
      return HoTopProduct(
        productId: id,
        name: name,
        categoryName: cat,
        qty: qty,
        revenue: _money(qty * price),
        byOutlet: by,
      );
    }

    final all = [
      product('p-mojito', 'Classic Mojito', 'Cocktails', {'MAIN': 20, 'ROOF': 64}, 350),
      product('p-wings', 'Chicken Wings', 'Starters', {'MAIN': 48, 'ROOF': 31, 'POL': 22}, 320),
      product('p-biryani', 'Chicken Biryani', 'Mains', {'MAIN': 60, 'POL': 41}, 280),
      product('p-paneer', 'Paneer Tikka', 'Starters', {'MAIN': 33, 'ROOF': 12, 'POL': 18}, 260),
    ].where((p) => p.qty > 0).toList()
      ..sort((a, b) => double.parse(b.revenue).compareTo(double.parse(a.revenue)));
    return all.take(limit).toList();
  }

  @override
  Future<List<HoDayClose>> dayClose({required String date, List<String> outletIds = const []}) async => [
        for (final r in _pick(outletIds))
          HoDayClose(
            outletId: r.id,
            name: r.name,
            status: r.code == 'MAIN' ? 'LOCKED' : (r.code == 'ROOF' ? 'OPEN' : 'NOT_STARTED'),
            cashVariance: r.code == 'MAIN' ? '-40.00' : null,
            lockedAt: r.code == 'MAIN' ? '2026-11-19T23:58:00Z' : null,
            lockedBy: r.code == 'MAIN' ? 'Priya' : null,
          ),
      ];

  @override
  Future<List<HoAlert>> alerts({List<String> outletIds = const []}) async => [
        for (final a in const [
          HoAlert(
              outletId: 'o-roof',
              outletName: 'Rooftop bar',
              kind: 'STOCK',
              text: 'Gravy base is below par (2 kg of 8 kg)'),
          HoAlert(
              outletId: 'o-roof',
              outletName: 'Rooftop bar',
              kind: 'INDENT',
              text: 'Indent IND-0001 is waiting for the central kitchen'),
          HoAlert(outletId: 'o-main', outletName: 'Main outlet', kind: 'DAY', text: "Yesterday's day is not locked"),
        ])
          if (outletIds.isEmpty || outletIds.contains(a.outletId)) a,
      ];

  @override
  Future<List<HoApproval>> approvals({List<String> outletIds = const []}) async => [
        for (final a in _approvals)
          if (outletIds.isEmpty || outletIds.contains(a.outletId)) a,
      ];

  @override
  Future<void> decideApproval(String id, {required String decision}) async {
    final code = decideErrorCode;
    if (code != null) {
      throw ApiError(status: 403, code: code, message: 'You cannot decide this request');
    }
    final i = _approvals.indexWhere((a) => a.id == id);
    if (i < 0) throw const ApiError(status: 404, code: 'APPROVAL_NOT_FOUND', message: 'Approval not found');
    decisions.add((id, decision));
    _approvals.removeAt(i);
  }

  @override
  Future<HoFile> export({required String from, required String to, List<String> outletIds = const []}) async {
    exportCount++;
    return HoFile(filename: 'head-office-$from-to-$to.xlsx', bytes: const [80, 75, 3, 4]);
  }
}

class _Row {
  const _Row(
    this.id,
    this.name,
    this.code,
    this.net,
    this.orders,
    this.covers,
    this.voids,
    this.voidAmount,
    this.food,
    this.liquor,
    this.beverage,
    this.other,
    this.labour,
    this.prev, {
    this.franchise = false,
  });

  final String id;
  final String name;
  final String code;
  final num net;
  final int orders;
  final int covers;
  final int voids;
  final num voidAmount;
  final num food;
  final num liquor;
  final num beverage;
  final num other;
  final String? labour;
  final num prev;
  final bool franchise;
}
