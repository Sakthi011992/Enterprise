import '../../pos/data/pos_models.dart';

/// Outlet prices matrix models (PLAN 2.4, `/menu/outlet-prices`). Prices stay
/// as wire strings; null means "base price".

class OpOutlet {
  const OpOutlet({required this.id, required this.name, required this.code});

  final String id;
  final String name;
  final String code;

  factory OpOutlet.fromJson(Map<String, dynamic> j) =>
      OpOutlet(id: readString(j, 'id'), name: readString(j, 'name'), code: readString(j, 'code'));
}

/// One product's (or variant's, or combo's) state at one outlet.
class OpCell {
  const OpCell({required this.outletId, this.price, this.listed = true, this.is86 = false});

  final String outletId;

  /// The outlet's own price; null means the base price.
  final String? price;
  final bool listed;
  final bool is86;

  factory OpCell.fromJson(Map<String, dynamic> j) => OpCell(
        outletId: readString(j, 'outletId'),
        price: readStringOrNull(j, 'price'),
        listed: j['listed'] != false,
        is86: j['is86'] == true,
      );
}

OpCell? _cellFor(List<OpCell> cells, String outletId) {
  for (final c in cells) {
    if (c.outletId == outletId) return c;
  }
  return null;
}

class OpVariantRow {
  const OpVariantRow({
    required this.variantId,
    required this.name,
    required this.basePrice,
    this.cells = const [],
  });

  final String variantId;
  final String name;
  final String basePrice;
  final List<OpCell> cells;

  OpCell? cell(String outletId) => _cellFor(cells, outletId);

  factory OpVariantRow.fromJson(Map<String, dynamic> j) => OpVariantRow(
        variantId: readString(j, 'variantId'),
        name: readString(j, 'name'),
        basePrice: readString(j, 'basePrice', '0.00'),
        cells: [for (final c in asMaps(j['cells'])) OpCell.fromJson(c)],
      );
}

class OpProductRow {
  const OpProductRow({
    required this.productId,
    required this.name,
    this.categoryId,
    this.categoryName,
    required this.basePrice,
    this.cells = const [],
    this.variants = const [],
  });

  final String productId;
  final String name;
  final String? categoryId;
  final String? categoryName;
  final String basePrice;
  final List<OpCell> cells;
  final List<OpVariantRow> variants;

  OpCell? cell(String outletId) => _cellFor(cells, outletId);

  factory OpProductRow.fromJson(Map<String, dynamic> j) => OpProductRow(
        productId: readString(j, 'productId'),
        name: readString(j, 'name'),
        categoryId: readStringOrNull(j, 'categoryId'),
        categoryName: readStringOrNull(j, 'categoryName'),
        basePrice: readString(j, 'basePrice', '0.00'),
        cells: [for (final c in asMaps(j['cells'])) OpCell.fromJson(c)],
        variants: [for (final v in asMaps(j['variants'])) OpVariantRow.fromJson(v)],
      );
}

class OpComboRow {
  const OpComboRow({required this.comboId, required this.name, required this.basePrice, this.cells = const []});

  final String comboId;
  final String name;
  final String basePrice;
  final List<OpCell> cells;

  OpCell? cell(String outletId) => _cellFor(cells, outletId);

  factory OpComboRow.fromJson(Map<String, dynamic> j) => OpComboRow(
        comboId: readString(j, 'comboId'),
        name: readString(j, 'name'),
        basePrice: readString(j, 'basePrice', '0.00'),
        cells: [for (final c in asMaps(j['cells'])) OpCell.fromJson(c)],
      );
}

class OpMatrix {
  const OpMatrix({this.outlets = const [], this.rows = const [], this.combos = const []});

  final List<OpOutlet> outlets;
  final List<OpProductRow> rows;
  final List<OpComboRow> combos;

  /// Categories present in [rows], in first-seen order, as `(id, name)`.
  List<(String, String)> get categories {
    final seen = <String>{};
    final out = <(String, String)>[];
    for (final r in rows) {
      final id = r.categoryId;
      if (id != null && seen.add(id)) out.add((id, r.categoryName ?? id));
    }
    return out;
  }

  factory OpMatrix.fromJson(Map<String, dynamic> j) => OpMatrix(
        outlets: [for (final o in asMaps(j['outlets'])) OpOutlet.fromJson(o)],
        rows: [for (final r in asMaps(j['rows'])) OpProductRow.fromJson(r)],
        combos: [for (final c in asMaps(j['combos'])) OpComboRow.fromJson(c)],
      );
}

/// One entry of `PUT /menu/outlet-prices`. [priceSet] false leaves the price alone;
/// true with a null [price] clears the override.
class OpChange {
  const OpChange({
    required this.outletId,
    this.productId,
    this.variantId,
    this.comboId,
    this.priceSet = false,
    this.price,
    this.listed,
  });

  final String outletId;
  final String? productId;
  final String? variantId;
  final String? comboId;
  final bool priceSet;
  final String? price;
  final bool? listed;

  OpChange copyWith({bool? priceSet, String? price, bool? listed, bool clearPrice = false}) => OpChange(
        outletId: outletId,
        productId: productId,
        variantId: variantId,
        comboId: comboId,
        priceSet: priceSet ?? this.priceSet,
        price: clearPrice ? null : (price ?? this.price),
        listed: listed ?? this.listed,
      );

  Map<String, dynamic> toJson() => {
        'outletId': outletId,
        if (productId != null) 'productId': productId,
        if (variantId != null) 'variantId': variantId,
        if (comboId != null) 'comboId': comboId,
        if (priceSet) 'price': price,
        if (listed != null) 'listed': listed,
      };
}

/// `POST /menu/outlet-prices/bulk` body.
class OpBulkRequest {
  const OpBulkRequest({
    required this.outletId,
    this.categoryIds = const [],
    this.productIds = const [],
    required this.mode,
    this.percent,
    this.rounding = 'NONE',
    required this.dryRun,
  });

  final String outletId;
  final List<String> categoryIds;
  final List<String> productIds;

  /// `PERCENT` or `CLEAR`.
  final String mode;
  final String? percent;

  /// `NONE`, `NEAREST_1`, `NEAREST_5` or `NEAREST_10`.
  final String rounding;
  final bool dryRun;

  Map<String, dynamic> toJson() => {
        'outletId': outletId,
        if (categoryIds.isNotEmpty) 'categoryIds': categoryIds,
        if (productIds.isNotEmpty) 'productIds': productIds,
        'mode': mode,
        if (mode == 'PERCENT' && percent != null) 'percent': percent,
        if (mode == 'PERCENT') 'rounding': rounding,
        'dryRun': dryRun,
      };
}

class OpBulkChange {
  const OpBulkChange({required this.productId, this.variantId, required this.name, required this.from, this.to});

  final String productId;
  final String? variantId;
  final String name;
  final String from;

  /// Null when the override is cleared (back to base).
  final String? to;

  factory OpBulkChange.fromJson(Map<String, dynamic> j) => OpBulkChange(
        productId: readString(j, 'productId'),
        variantId: readStringOrNull(j, 'variantId'),
        name: readString(j, 'name'),
        from: readString(j, 'from', '0.00'),
        to: readStringOrNull(j, 'to'),
      );
}
