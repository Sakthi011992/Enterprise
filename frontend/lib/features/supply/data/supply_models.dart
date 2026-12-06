/// Models of the Supply screen (PLAN 2.5): indents, the dispatch board and
/// production. Quantities (3 dp, base units) and money arrive as strings and
/// stay strings; the `...Num` getters are for display and previews only.
library;

import '../../inventory/data/json_read.dart';

/// Indent statuses as the API names them.
abstract final class IndentStatus {
  static const draft = 'DRAFT';
  static const submitted = 'SUBMITTED';
  static const accepted = 'ACCEPTED';
  static const dispatched = 'DISPATCHED';
  static const received = 'RECEIVED';
  static const rejected = 'REJECTED';
  static const cancelled = 'CANCELLED';
}

/// Reasons for a short line on receipt.
const supShortReasons = ['DAMAGED', 'SHORT_SHIPPED', 'EXPIRED', 'OTHER'];

/// Outlet kinds and ownership as `GET /outlets` names them (PLAN 2.4).
abstract final class SupOutletKind {
  static const outlet = 'OUTLET';
  static const centralKitchen = 'CENTRAL_KITCHEN';
}

abstract final class SupOwnership {
  static const companyOwned = 'COMPANY_OWNED';
  static const franchise = 'FRANCHISE';
}

/// An outlet as the supply, franchise and book screens need it.
class SupOutlet {
  const SupOutlet({
    required this.id,
    required this.name,
    required this.code,
    this.kind = SupOutletKind.outlet,
    this.ownership = SupOwnership.companyOwned,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String code;
  final String kind;
  final String ownership;
  final bool isActive;

  bool get isCentralKitchen => kind == SupOutletKind.centralKitchen;
  bool get isFranchise => ownership == SupOwnership.franchise;

  factory SupOutlet.fromJson(Map<String, dynamic> j) => SupOutlet(
        id: jsonStr(j, 'id'),
        name: jsonStr(j, 'name'),
        code: jsonStr(j, 'code'),
        kind: jsonStr(j, 'kind', SupOutletKind.outlet),
        ownership: jsonStr(j, 'ownership', SupOwnership.companyOwned),
        isActive: j['isActive'] != false,
      );
}

/// A stock location of the current outlet (`GET /stock/locations`).
class SupLocation {
  const SupLocation({required this.id, required this.name});

  final String id;
  final String name;

  factory SupLocation.fromJson(Map<String, dynamic> j) =>
      SupLocation(id: jsonStr(j, 'id'), name: jsonStr(j, 'name'));
}

/// A stock item (`GET /stock/items`), base units.
class SupStockItem {
  const SupStockItem({
    required this.id,
    required this.name,
    required this.unit,
    this.onHand = '0.000',
    this.parLevel = '0.000',
    this.avgCost = '0.000000',
    this.isLiquor = false,
  });

  final String id;
  final String name;

  /// Base unit, as the server sends it (`G`, `ML`, `PC`).
  final String unit;
  final String onHand;
  final String parLevel;
  final String avgCost;
  final bool isLiquor;

  num get onHandNum => decimalValue(onHand);
  num get avgCostNum => decimalValue(avgCost);

  factory SupStockItem.fromJson(Map<String, dynamic> j) => SupStockItem(
        id: jsonStr(j, 'id'),
        name: jsonStr(j, 'name'),
        unit: jsonStr(j, 'baseUnit', jsonStr(j, 'unit', 'PC')),
        onHand: jsonDecimal(j, 'onHand', '0.000'),
        parLevel: jsonDecimal(j, 'parLevel', '0.000'),
        avgCost: jsonDecimal(j, 'avgCost', '0.000000'),
        isLiquor: jsonBool(j, 'isLiquor'),
      );
}

/// One line of "Suggest from par".
class SuggestLine {
  const SuggestLine({
    required this.stockItemId,
    required this.name,
    required this.unit,
    required this.onHand,
    required this.par,
    required this.qty,
  });

  final String stockItemId;
  final String name;
  final String unit;
  final String onHand;
  final String par;
  final String qty;

  factory SuggestLine.fromJson(Map<String, dynamic> j) => SuggestLine(
        stockItemId: jsonStr(j, 'stockItemId'),
        name: jsonStr(j, 'name'),
        unit: jsonStr(j, 'unit', 'PC'),
        onHand: jsonDecimal(j, 'onHand'),
        par: jsonDecimal(j, 'par'),
        qty: jsonDecimal(j, 'qty'),
      );
}

class IndentLine {
  const IndentLine({
    required this.id,
    required this.stockItemId,
    required this.name,
    required this.unit,
    required this.qtyRequested,
    this.qtyApproved,
    this.qtyDispatched,
    this.qtyReceived,
    this.unitCost,
    this.unitPrice,
    this.gstPercent,
    this.shortReason,
    this.note,
    this.onHandFrom,
    this.onHandTo,
  });

  final String id;
  final String stockItemId;
  final String name;
  final String unit;
  final String qtyRequested;
  final String? qtyApproved;
  final String? qtyDispatched;
  final String? qtyReceived;
  final String? unitCost;
  final String? unitPrice;
  final String? gstPercent;
  final String? shortReason;
  final String? note;

  /// On hand at the supplier's and the requester's location (when sent).
  final String? onHandFrom;
  final String? onHandTo;

  num get requestedNum => decimalValue(qtyRequested);
  num get approvedNum => decimalValue(qtyApproved);
  num get dispatchedNum => decimalValue(qtyDispatched);
  num get receivedNum => decimalValue(qtyReceived);

  IndentLine copyWith({
    String? qtyApproved,
    String? qtyDispatched,
    String? qtyReceived,
    String? unitCost,
    String? unitPrice,
    String? gstPercent,
    String? shortReason,
    String? note,
  }) =>
      IndentLine(
        id: id,
        stockItemId: stockItemId,
        name: name,
        unit: unit,
        qtyRequested: qtyRequested,
        qtyApproved: qtyApproved ?? this.qtyApproved,
        qtyDispatched: qtyDispatched ?? this.qtyDispatched,
        qtyReceived: qtyReceived ?? this.qtyReceived,
        unitCost: unitCost ?? this.unitCost,
        unitPrice: unitPrice ?? this.unitPrice,
        gstPercent: gstPercent ?? this.gstPercent,
        shortReason: shortReason ?? this.shortReason,
        note: note ?? this.note,
        onHandFrom: onHandFrom,
        onHandTo: onHandTo,
      );

  factory IndentLine.fromJson(Map<String, dynamic> j) => IndentLine(
        id: jsonStr(j, 'id'),
        stockItemId: jsonStr(j, 'stockItemId'),
        name: jsonStr(j, 'name', jsonStr(j, 'stockItemName')),
        unit: jsonStr(j, 'unit', 'PC'),
        qtyRequested: jsonDecimal(j, 'qtyRequested'),
        qtyApproved: jsonDecimalOrNull(j, 'qtyApproved'),
        qtyDispatched: jsonDecimalOrNull(j, 'qtyDispatched'),
        qtyReceived: jsonDecimalOrNull(j, 'qtyReceived'),
        unitCost: jsonDecimalOrNull(j, 'unitCost'),
        unitPrice: jsonDecimalOrNull(j, 'unitPrice'),
        gstPercent: jsonDecimalOrNull(j, 'gstPercent'),
        shortReason: jsonStrOrNull(j, 'shortReason'),
        note: jsonStrOrNull(j, 'note'),
        onHandFrom: jsonDecimalOrNull(j, 'onHandFrom'),
        onHandTo: jsonDecimalOrNull(j, 'onHandTo'),
      );
}

/// An indent. The list endpoints send it without [lines] (`IndentSummary`);
/// `GET /supply/indents/:id` sends it with them (`IndentDetail`).
class Indent {
  const Indent({
    required this.id,
    required this.number,
    required this.status,
    required this.fromOutletId,
    required this.fromOutletName,
    required this.toOutletId,
    required this.toOutletName,
    required this.toLocationId,
    required this.neededBy,
    this.fromLocationId,
    this.note,
    this.rejectReason,
    this.isFranchise = false,
    this.lineCount = 0,
    this.supplyInvoiceNo,
    this.subtotal,
    this.cgst,
    this.sgst,
    this.igst,
    this.total,
    this.createdAt,
    this.lines = const [],
  });

  final String id;
  final String number;
  final String status;
  final String fromOutletId;
  final String fromOutletName;
  final String toOutletId;
  final String toOutletName;
  final String toLocationId;
  final String? fromLocationId;

  /// `YYYY-MM-DD`.
  final String neededBy;
  final String? note;
  final String? rejectReason;
  final bool isFranchise;
  final int lineCount;
  final String? supplyInvoiceNo;
  final String? subtotal;
  final String? cgst;
  final String? sgst;
  final String? igst;
  final String? total;
  final String? createdAt;
  final List<IndentLine> lines;

  int get itemCount => lines.isNotEmpty ? lines.length : lineCount;

  Indent copyWith({
    String? status,
    String? fromLocationId,
    String? rejectReason,
    String? supplyInvoiceNo,
    String? subtotal,
    String? cgst,
    String? sgst,
    String? igst,
    String? total,
    String? neededBy,
    String? note,
    String? toLocationId,
    String? fromOutletId,
    String? fromOutletName,
    List<IndentLine>? lines,
  }) =>
      Indent(
        id: id,
        number: number,
        status: status ?? this.status,
        fromOutletId: fromOutletId ?? this.fromOutletId,
        fromOutletName: fromOutletName ?? this.fromOutletName,
        toOutletId: toOutletId,
        toOutletName: toOutletName,
        toLocationId: toLocationId ?? this.toLocationId,
        fromLocationId: fromLocationId ?? this.fromLocationId,
        neededBy: neededBy ?? this.neededBy,
        note: note ?? this.note,
        rejectReason: rejectReason ?? this.rejectReason,
        isFranchise: isFranchise,
        lineCount: (lines ?? this.lines).isNotEmpty ? (lines ?? this.lines).length : lineCount,
        supplyInvoiceNo: supplyInvoiceNo ?? this.supplyInvoiceNo,
        subtotal: subtotal ?? this.subtotal,
        cgst: cgst ?? this.cgst,
        sgst: sgst ?? this.sgst,
        igst: igst ?? this.igst,
        total: total ?? this.total,
        createdAt: createdAt,
        lines: lines ?? this.lines,
      );

  factory Indent.fromJson(Map<String, dynamic> j) {
    final lines = [for (final l in jsonMaps(j['lines'])) IndentLine.fromJson(l)];
    // M-C sends nested refs; the flat names are kept as a fallback.
    Map<String, dynamic> ref(String k) => j[k] is Map ? Map<String, dynamic>.from(j[k] as Map) : const {};
    final fromO = ref('fromOutlet');
    final toO = ref('toOutlet');
    final toL = ref('toLocation');
    final fromL = ref('fromLocation');
    return Indent(
      id: jsonStr(j, 'id'),
      number: jsonStr(j, 'number'),
      status: jsonStr(j, 'status', IndentStatus.draft),
      fromOutletId: jsonStr(fromO, 'id', jsonStr(j, 'fromOutletId')),
      fromOutletName: jsonStr(fromO, 'name', jsonStr(j, 'fromOutletName')),
      toOutletId: jsonStr(toO, 'id', jsonStr(j, 'toOutletId')),
      toOutletName: jsonStr(toO, 'name', jsonStr(j, 'toOutletName')),
      toLocationId: jsonStr(toL, 'id', jsonStr(j, 'toLocationId')),
      fromLocationId: jsonStrOrNull(fromL, 'id') ?? jsonStrOrNull(j, 'fromLocationId'),
      neededBy: jsonStr(j, 'neededBy').length >= 10 ? jsonStr(j, 'neededBy').substring(0, 10) : jsonStr(j, 'neededBy'),
      note: jsonStrOrNull(j, 'note'),
      rejectReason: jsonStrOrNull(j, 'rejectReason'),
      isFranchise: jsonBool(j, 'isFranchise'),
      lineCount: j.containsKey('lineCount') ? jsonInt(j, 'lineCount') : lines.length,
      supplyInvoiceNo: jsonStrOrNull(j, 'supplyInvoiceNo'),
      subtotal: jsonDecimalOrNull(j, 'subtotal'),
      cgst: jsonDecimalOrNull(j, 'cgst'),
      sgst: jsonDecimalOrNull(j, 'sgst'),
      igst: jsonDecimalOrNull(j, 'igst'),
      total: jsonDecimalOrNull(j, 'total'),
      createdAt: jsonStrOrNull(j, 'createdAt'),
      lines: lines,
    );
  }
}

typedef IndentSummary = Indent;
typedef IndentDetail = Indent;

/// One row of the board's pick list.
class PickLine {
  const PickLine({
    required this.stockItemId,
    required this.name,
    required this.unit,
    required this.qty,
    required this.onHand,
    required this.indents,
  });

  final String stockItemId;
  final String name;
  final String unit;
  final String qty;
  final String onHand;
  final int indents;

  num get qtyNum => decimalValue(qty);
  num get onHandNum => decimalValue(onHand);

  factory PickLine.fromJson(Map<String, dynamic> j) => PickLine(
        stockItemId: jsonStr(j, 'stockItemId'),
        name: jsonStr(j, 'name'),
        unit: jsonStr(j, 'unit', 'PC'),
        qty: jsonDecimal(j, 'qty'),
        onHand: jsonDecimal(j, 'onHand'),
        indents: jsonInt(j, 'indents'),
      );
}

class SupplyBoard {
  const SupplyBoard({required this.indents, required this.pickList});

  final List<Indent> indents;
  final List<PickLine> pickList;

  factory SupplyBoard.fromJson(Map<String, dynamic> j) => SupplyBoard(
        indents: [for (final i in jsonMaps(j['indents'])) Indent.fromJson(i)],
        pickList: [for (final p in jsonMaps(j['pickList'])) PickLine.fromJson(p)],
      );
}

// --- production -------------------------------------------------------------

class RecipeLine {
  const RecipeLine({
    required this.stockItemId,
    required this.name,
    required this.unit,
    required this.qty,
  });

  final String stockItemId;
  final String name;
  final String unit;

  /// Base units per batch.
  final String qty;

  num get qtyNum => decimalValue(qty);

  factory RecipeLine.fromJson(Map<String, dynamic> j) => RecipeLine(
        stockItemId: jsonStr(j, 'stockItemId'),
        name: jsonStr(j, 'name', jsonStr(j, 'stockItemName')),
        unit: jsonStr(j, 'unit', 'PC'),
        qty: jsonDecimal(j, 'qty'),
      );
}

class ProdRecipe {
  const ProdRecipe({
    required this.id,
    required this.outputStockItemId,
    required this.outputName,
    required this.outputUnit,
    required this.outputQty,
    this.note,
    this.active = true,
    this.lines = const [],
  });

  final String id;
  final String outputStockItemId;
  final String outputName;
  final String outputUnit;

  /// Base units made by one batch.
  final String outputQty;
  final String? note;
  final bool active;
  final List<RecipeLine> lines;

  num get outputQtyNum => decimalValue(outputQty);

  factory ProdRecipe.fromJson(Map<String, dynamic> j) => ProdRecipe(
        id: jsonStr(j, 'id'),
        outputStockItemId: jsonStr(j, 'outputStockItemId'),
        outputName: jsonStr(j, 'outputName', jsonStr(j, 'outputStockItemName')),
        outputUnit: jsonStr(j, 'outputUnit', jsonStr(j, 'unit', 'PC')),
        outputQty: jsonDecimal(j, 'outputQty'),
        note: jsonStrOrNull(j, 'note'),
        active: j['active'] != false,
        lines: [for (final l in jsonMaps(j['lines'])) RecipeLine.fromJson(l)],
      );
}

class BatchInput {
  const BatchInput({
    required this.stockItemId,
    required this.name,
    required this.qty,
    required this.unitCost,
    required this.cost,
  });

  final String stockItemId;
  final String name;
  final String qty;
  final String unitCost;
  final String cost;

  factory BatchInput.fromJson(Map<String, dynamic> j) => BatchInput(
        stockItemId: jsonStr(j, 'stockItemId'),
        name: jsonStr(j, 'name'),
        qty: jsonDecimal(j, 'qty'),
        unitCost: jsonDecimal(j, 'unitCost'),
        cost: jsonDecimal(j, 'cost', '0.00'),
      );
}

class ProdBatch {
  const ProdBatch({
    required this.id,
    required this.number,
    required this.recipeId,
    required this.outputName,
    required this.outputUnit,
    required this.multiplier,
    required this.outputQty,
    required this.totalCost,
    required this.unitCost,
    this.note,
    this.createdAt,
    this.createdByName,
    this.inputs = const [],
  });

  final String id;
  final String number;
  final String recipeId;
  final String outputName;
  final String outputUnit;
  final String multiplier;
  final String outputQty;
  final String totalCost;

  /// Per base unit, 6 dp.
  final String unitCost;
  final String? note;
  final String? createdAt;
  final String? createdByName;
  final List<BatchInput> inputs;

  factory ProdBatch.fromJson(Map<String, dynamic> j) => ProdBatch(
        id: jsonStr(j, 'id'),
        number: jsonStr(j, 'number'),
        recipeId: jsonStr(j, 'recipeId'),
        outputName: jsonStr(j, 'outputName', jsonStr(j, 'recipeName')),
        outputUnit: jsonStr(j, 'outputUnit', jsonStr(j, 'unit', 'PC')),
        multiplier: jsonDecimal(j, 'multiplier', '1'),
        outputQty: jsonDecimal(j, 'outputQty'),
        totalCost: jsonDecimal(j, 'totalCost', '0.00'),
        unitCost: jsonDecimal(j, 'unitCost', '0.000000'),
        note: jsonStrOrNull(j, 'note'),
        createdAt: jsonStrOrNull(j, 'createdAt'),
        createdByName: (j['createdBy'] is Map ? jsonStrOrNull(Map<String, dynamic>.from(j['createdBy'] as Map), 'name') : null) ??
            jsonStrOrNull(j, 'createdByName'),
        inputs: [for (final i in jsonMaps(j['inputs'])) BatchInput.fromJson(i)],
      );
}

// --- request bodies ---------------------------------------------------------

class IndentLineInput {
  const IndentLineInput({required this.stockItemId, required this.qty});

  final String stockItemId;

  /// Base units, 3 dp text.
  final String qty;

  Map<String, dynamic> toJson() => {'stockItemId': stockItemId, 'qty': qty};
}

class IndentInput {
  const IndentInput({
    required this.fromOutletId,
    required this.toLocationId,
    required this.neededBy,
    this.note,
    required this.lines,
  });

  final String fromOutletId;
  final String toLocationId;
  final String neededBy;
  final String? note;
  final List<IndentLineInput> lines;

  Map<String, dynamic> toJson() => {
        'fromOutletId': fromOutletId,
        'toLocationId': toLocationId,
        'neededBy': neededBy,
        if (note != null) 'note': note,
        'lines': [for (final l in lines) l.toJson()],
      };
}

class ReceiveLineInput {
  const ReceiveLineInput({required this.lineId, required this.qtyReceived, this.shortReason, this.note});

  final String lineId;
  final String qtyReceived;
  final String? shortReason;
  final String? note;

  Map<String, dynamic> toJson() => {
        'lineId': lineId,
        'qtyReceived': qtyReceived,
        if (shortReason != null) 'shortReason': shortReason,
        if (note != null) 'note': note,
      };
}

class RecipeInput {
  const RecipeInput({
    required this.outputStockItemId,
    required this.outputQty,
    this.note,
    required this.lines,
  });

  final String outputStockItemId;
  final String outputQty;
  final String? note;
  final List<IndentLineInput> lines;

  Map<String, dynamic> toJson() => {
        'outputStockItemId': outputStockItemId,
        'outputQty': outputQty,
        if (note != null) 'note': note,
        'lines': [for (final l in lines) l.toJson()],
      };
}

class BatchRequest {
  const BatchRequest({
    required this.recipeId,
    required this.locationId,
    required this.multiplier,
    this.inputs,
    this.note,
  });

  final String recipeId;
  final String locationId;
  final String multiplier;

  /// Actual quantities; null means the recipe times the multiplier.
  final List<IndentLineInput>? inputs;
  final String? note;

  Map<String, dynamic> toJson() => {
        'recipeId': recipeId,
        'locationId': locationId,
        'multiplier': multiplier,
        if (inputs != null) 'inputs': [for (final i in inputs!) i.toJson()],
        if (note != null) 'note': note,
      };
}
