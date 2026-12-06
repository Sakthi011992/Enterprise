import 'outlet_prices_models.dart';
import 'outlet_prices_repository.dart';

/// In-memory matrix: Main outlet, Rooftop bar and Pollachi; cocktails, starters,
/// spirits (with sizes), mains and one combo. Pollachi does not list liquor and
/// Chicken Wings is 86'd at Rooftop, as in the Phase 9 exit test. `save` and
/// `bulk` change the data, so a reload shows the result.
class MockOutletPricesRepository implements OutletPricesRepository {
  MockOutletPricesRepository() {
    for (final p in _products) {
      for (final o in _outlets) {
        _cells['p|${p.id}|${o.id}'] = _State(listed: !(o.code == 'POL' && p.liquor), is86: o.code == 'ROOF' && p.id == 'p-wings');
      }
      for (final v in p.variants) {
        for (final o in _outlets) {
          _cells['v|${v.id}|${o.id}'] = _State();
        }
      }
    }
    for (final c in _combos) {
      for (final o in _outlets) {
        _cells['c|${c.id}|${o.id}'] = _State();
      }
    }
  }

  static const _outlets = [
    OpOutlet(id: 'o-main', name: 'Main outlet', code: 'MAIN'),
    OpOutlet(id: 'o-roof', name: 'Rooftop bar', code: 'ROOF'),
    OpOutlet(id: 'o-pol', name: 'Pollachi', code: 'POL'),
  ];

  static const _products = [
    _Prod('p-mojito', 'Classic Mojito', 'cat-cocktails', 'Cocktails', 350, liquor: true),
    _Prod('p-old', 'Old Fashioned', 'cat-cocktails', 'Cocktails', 420, liquor: true),
    _Prod('p-wings', 'Chicken Wings', 'cat-starters', 'Starters', 320),
    _Prod('p-paneer', 'Paneer Tikka', 'cat-starters', 'Starters', 260),
    _Prod('p-whisky', 'House Whisky', 'cat-spirits', 'Spirits', 250, liquor: true, variants: [
      _Var('v-w30', '30 ml', 250),
      _Var('v-w60', '60 ml', 480),
    ]),
    _Prod('p-biryani', 'Chicken Biryani', 'cat-mains', 'Mains', 280),
  ];

  static const _combos = [_Combo('c-happy', 'Happy hour combo', 599)];

  final Map<String, _State> _cells = {};

  /// What the tests check.
  List<OpChange>? lastSaved;
  int saveCalls = 0;
  OpBulkRequest? lastBulk;

  static String _money(num v) => v.toStringAsFixed(2);

  OpCell _cell(String key, String outletId) {
    final s = _cells[key]!;
    return OpCell(outletId: outletId, price: s.price, listed: s.listed, is86: s.is86);
  }

  @override
  Future<OpMatrix> matrix({List<String> outletIds = const []}) async {
    final outlets = [for (final o in _outlets) if (outletIds.isEmpty || outletIds.contains(o.id)) o];
    return OpMatrix(
      outlets: outlets,
      rows: [
        for (final p in _products)
          OpProductRow(
            productId: p.id,
            name: p.name,
            categoryId: p.catId,
            categoryName: p.catName,
            basePrice: _money(p.base),
            cells: [for (final o in outlets) _cell('p|${p.id}|${o.id}', o.id)],
            variants: [
              for (final v in p.variants)
                OpVariantRow(
                  variantId: v.id,
                  name: v.name,
                  basePrice: _money(v.base),
                  cells: [for (final o in outlets) _cell('v|${v.id}|${o.id}', o.id)],
                ),
            ],
          ),
      ],
      combos: [
        for (final c in _combos)
          OpComboRow(
            comboId: c.id,
            name: c.name,
            basePrice: _money(c.base),
            cells: [for (final o in outlets) _cell('c|${c.id}|${o.id}', o.id)],
          ),
      ],
    );
  }

  @override
  Future<int> save(List<OpChange> changes) async {
    saveCalls++;
    lastSaved = changes;
    for (final c in changes) {
      final key = c.productId != null
          ? 'p|${c.productId}|${c.outletId}'
          : c.variantId != null
              ? 'v|${c.variantId}|${c.outletId}'
              : 'c|${c.comboId}|${c.outletId}';
      final s = _cells[key];
      if (s == null) continue;
      if (c.priceSet) s.price = c.price;
      if (c.listed != null) s.listed = c.listed!;
    }
    return changes.length;
  }

  /// Half-up to the step; never below 0.
  static double roundTo(double v, String rounding) {
    final step = switch (rounding) {
      'NEAREST_1' => 1.0,
      'NEAREST_5' => 5.0,
      'NEAREST_10' => 10.0,
      _ => 0.0,
    };
    if (step == 0) return v < 0 ? 0 : (v * 100).round() / 100;
    final r = ((v / step) + 0.5).floor() * step;
    return r < 0 ? 0 : r;
  }

  @override
  Future<List<OpBulkChange>> bulk(OpBulkRequest request) async {
    lastBulk = request;
    final percent = double.tryParse(request.percent ?? '') ?? 0;
    final out = <OpBulkChange>[];
    for (final p in _products) {
      final inScope = request.productIds.contains(p.id) || request.categoryIds.contains(p.catId);
      if (!inScope) continue;
      final targets = <(String, String?, String, double)>[
        if (p.variants.isEmpty) (p.id, null, p.name, p.base),
        for (final v in p.variants) (p.id, v.id, '${p.name} · ${v.name}', v.base),
      ];
      for (final (pid, vid, name, base) in targets) {
        final key = vid == null ? 'p|$pid|${request.outletId}' : 'v|$vid|${request.outletId}';
        final current = _cells[key]!.price;
        final from = current == null ? base : double.parse(current);
        final String? to = request.mode == 'CLEAR' ? null : _money(roundTo(base * (1 + percent / 100), request.rounding));
        out.add(OpBulkChange(productId: pid, variantId: vid, name: name, from: _money(from), to: to));
        if (!request.dryRun) _cells[key]!.price = to;
      }
    }
    return out;
  }
}

class _State {
  _State({this.price, this.listed = true, this.is86 = false});

  String? price;
  bool listed;
  bool is86;
}

class _Var {
  const _Var(this.id, this.name, this.base);
  final String id;
  final String name;
  final double base;
}

class _Prod {
  const _Prod(this.id, this.name, this.catId, this.catName, this.base, {this.liquor = false, this.variants = const []});
  final String id;
  final String name;
  final String catId;
  final String catName;
  final double base;
  final bool liquor;
  final List<_Var> variants;
}

class _Combo {
  const _Combo(this.id, this.name, this.base);
  final String id;
  final String name;
  final double base;
}
