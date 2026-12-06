import '../../outlets/data/outlets_models.dart' show OutletKind, OutletOwnership;
import '../../pos/data/pos_models.dart';

/// Head office models (PLAN 2.6). Money and percentages stay as wire strings.

String? _opt(Map<String, dynamic> j, String key) => readStringOrNull(j, key);

/// One row of `GET /ho/outlets`: the live line shown on the outlet picker and
/// in the day-close strip.
class HoOutletLive {
  const HoOutletLive({
    required this.id,
    required this.name,
    required this.code,
    this.kind = OutletKind.outlet,
    this.ownership = OutletOwnership.companyOwned,
    this.timezone = 'Asia/Kolkata',
    this.businessDate = '',
    this.dayStatus = 'NOT_STARTED',
    this.openOrders = 0,
    this.occupiedTables = 0,
    this.netSalesToday = '0.00',
  });

  final String id;
  final String name;
  final String code;
  final OutletKind kind;
  final OutletOwnership ownership;
  final String timezone;
  final String businessDate;

  /// `NOT_STARTED`, `OPEN` or `LOCKED`.
  final String dayStatus;
  final int openOrders;
  final int occupiedTables;
  final String netSalesToday;

  factory HoOutletLive.fromJson(Map<String, dynamic> j) => HoOutletLive(
        id: readString(j, 'id'),
        name: readString(j, 'name'),
        code: readString(j, 'code'),
        kind: OutletKind.fromWire(j['kind']),
        ownership: OutletOwnership.fromWire(j['ownership']),
        timezone: readString(j, 'timezone', 'Asia/Kolkata'),
        businessDate: readString(j, 'businessDate'),
        dayStatus: readString(j, 'dayStatus', 'NOT_STARTED'),
        openOrders: readInt(j, 'openOrders'),
        occupiedTables: readInt(j, 'occupiedTables'),
        netSalesToday: readString(j, 'netSalesToday', '0.00'),
      );
}

/// The `Metrics` object of `GET /ho/summary`.
class HoMetrics {
  const HoMetrics({
    this.netSales = '0.00',
    this.grossSales = '0.00',
    this.tax = '0.00',
    this.discounts = '0.00',
    this.serviceCharge = '0.00',
    this.orders = 0,
    this.covers = 0,
    this.perCover = '0.00',
    this.voidCount = 0,
    this.voidAmount = '0.00',
    this.foodSales = '0.00',
    this.liquorSales = '0.00',
    this.beverageSales = '0.00',
    this.otherSales = '0.00',
    this.labourPercent,
    this.prevNetSales = '0.00',
    this.changePercent,
  });

  final String netSales;
  final String grossSales;
  final String tax;
  final String discounts;
  final String serviceCharge;
  final int orders;
  final int covers;
  final String perCover;
  final int voidCount;
  final String voidAmount;
  final String foodSales;
  final String liquorSales;
  final String beverageSales;
  final String otherSales;

  /// Null without HR data.
  final String? labourPercent;
  final String prevNetSales;

  /// Null when the previous period had no sales.
  final String? changePercent;

  factory HoMetrics.fromJson(Map<String, dynamic> j) => HoMetrics(
        netSales: readString(j, 'netSales', '0.00'),
        grossSales: readString(j, 'grossSales', '0.00'),
        tax: readString(j, 'tax', '0.00'),
        discounts: readString(j, 'discounts', '0.00'),
        serviceCharge: readString(j, 'serviceCharge', '0.00'),
        orders: readInt(j, 'orders'),
        covers: readInt(j, 'covers'),
        perCover: readString(j, 'perCover', '0.00'),
        voidCount: readInt(j, 'voidCount'),
        voidAmount: readString(j, 'voidAmount', '0.00'),
        foodSales: readString(j, 'foodSales', '0.00'),
        liquorSales: readString(j, 'liquorSales', '0.00'),
        beverageSales: readString(j, 'beverageSales', '0.00'),
        otherSales: readString(j, 'otherSales', '0.00'),
        labourPercent: _opt(j, 'labourPercent'),
        prevNetSales: readString(j, 'prevNetSales', '0.00'),
        changePercent: _opt(j, 'changePercent'),
      );
}

class HoOutletMetrics {
  const HoOutletMetrics({
    required this.outletId,
    required this.name,
    required this.code,
    this.kind = OutletKind.outlet,
    this.ownership = OutletOwnership.companyOwned,
    required this.metrics,
  });

  final String outletId;
  final String name;
  final String code;
  final OutletKind kind;
  final OutletOwnership ownership;
  final HoMetrics metrics;

  factory HoOutletMetrics.fromJson(Map<String, dynamic> j) => HoOutletMetrics(
        outletId: readString(j, 'outletId'),
        name: readString(j, 'name'),
        code: readString(j, 'code'),
        kind: OutletKind.fromWire(j['kind']),
        ownership: OutletOwnership.fromWire(j['ownership']),
        metrics: HoMetrics.fromJson(j),
      );
}

class HoSummary {
  const HoSummary({
    required this.from,
    required this.to,
    this.compareFrom = '',
    this.compareTo = '',
    required this.totals,
    this.outlets = const [],
  });

  final String from;
  final String to;
  final String compareFrom;
  final String compareTo;
  final HoMetrics totals;
  final List<HoOutletMetrics> outlets;

  factory HoSummary.fromJson(Map<String, dynamic> j) => HoSummary(
        from: readString(j, 'from'),
        to: readString(j, 'to'),
        compareFrom: readString(j, 'compareFrom'),
        compareTo: readString(j, 'compareTo'),
        totals: HoMetrics.fromJson(asMap(j['totals'])),
        outlets: [for (final o in asMaps(j['outlets'])) HoOutletMetrics.fromJson(o)],
      );
}

class HoHourSeries {
  const HoHourSeries({required this.outletId, required this.name, required this.values});

  final String outletId;
  final String name;

  /// 24 money strings, outlet-local hours 0..23.
  final List<String> values;

  List<double> get numbers => [for (final v in values) double.tryParse(v) ?? 0];

  factory HoHourSeries.fromJson(Map<String, dynamic> j) => HoHourSeries(
        outletId: readString(j, 'outletId'),
        name: readString(j, 'name'),
        values: asStrings(j['values']),
      );
}

class HoSalesByHour {
  const HoSalesByHour({this.series = const []});

  final List<HoHourSeries> series;

  factory HoSalesByHour.fromJson(Map<String, dynamic> j) =>
      HoSalesByHour(series: [for (final s in asMaps(j['series'])) HoHourSeries.fromJson(s)]);
}

class HoProductOutlet {
  const HoProductOutlet({required this.outletId, required this.qty, required this.revenue});

  final String outletId;
  final num qty;
  final String revenue;

  factory HoProductOutlet.fromJson(Map<String, dynamic> j) => HoProductOutlet(
        outletId: readString(j, 'outletId'),
        qty: (j['qty'] is num) ? j['qty'] as num : (num.tryParse(readString(j, 'qty')) ?? 0),
        revenue: readString(j, 'revenue', '0.00'),
      );
}

class HoTopProduct {
  const HoTopProduct({
    required this.productId,
    required this.name,
    this.categoryName,
    required this.qty,
    required this.revenue,
    this.byOutlet = const [],
  });

  final String productId;
  final String name;
  final String? categoryName;
  final num qty;
  final String revenue;
  final List<HoProductOutlet> byOutlet;

  factory HoTopProduct.fromJson(Map<String, dynamic> j) => HoTopProduct(
        productId: readString(j, 'productId'),
        name: readString(j, 'name'),
        categoryName: _opt(j, 'categoryName'),
        qty: (j['qty'] is num) ? j['qty'] as num : (num.tryParse(readString(j, 'qty')) ?? 0),
        revenue: readString(j, 'revenue', '0.00'),
        byOutlet: [for (final o in asMaps(j['byOutlet'])) HoProductOutlet.fromJson(o)],
      );
}

class HoDayClose {
  const HoDayClose({
    required this.outletId,
    required this.name,
    required this.status,
    this.cashVariance,
    this.lockedAt,
    this.lockedBy,
  });

  final String outletId;
  final String name;

  /// `NOT_STARTED`, `OPEN` or `LOCKED`.
  final String status;
  final String? cashVariance;
  final String? lockedAt;
  final String? lockedBy;

  factory HoDayClose.fromJson(Map<String, dynamic> j) => HoDayClose(
        outletId: readString(j, 'outletId'),
        name: readString(j, 'name'),
        status: readString(j, 'status', 'NOT_STARTED'),
        cashVariance: _opt(j, 'cashVariance'),
        lockedAt: _opt(j, 'lockedAt'),
        lockedBy: _opt(j, 'lockedBy'),
      );
}

class HoAlert {
  const HoAlert({required this.outletId, required this.outletName, required this.kind, required this.text, this.ref});

  final String outletId;
  final String outletName;

  /// `STOCK`, `DEVICE`, `APPROVAL`, `INDENT` or `DAY`.
  final String kind;
  final String text;
  final String? ref;

  factory HoAlert.fromJson(Map<String, dynamic> j) => HoAlert(
        outletId: readString(j, 'outletId'),
        outletName: readString(j, 'outletName'),
        kind: readString(j, 'kind'),
        text: readString(j, 'text'),
        ref: _opt(j, 'ref'),
      );
}

/// A pending approval of any outlet (`GET /ho/approvals`): today's approval
/// fields plus `outletId` and `outletName`.
class HoApproval {
  const HoApproval({
    required this.id,
    required this.outletId,
    required this.outletName,
    required this.type,
    this.status = 'PENDING',
    this.orderId,
    this.reason = '',
    this.payload = const {},
    this.requestedByName,
    this.createdAt,
  });

  final String id;
  final String outletId;
  final String outletName;

  /// `DISCOUNT`, `VOID`, `REFUND` or `NO_SALE`.
  final String type;
  final String status;
  final String? orderId;
  final String reason;
  final Map<String, dynamic> payload;
  final String? requestedByName;
  final String? createdAt;

  /// The amount, when the payload carries one (refund amount or discount value).
  String? get amount {
    final a = payload['amount'] ?? payload['value'];
    return a?.toString();
  }

  factory HoApproval.fromJson(Map<String, dynamic> j) => HoApproval(
        id: readString(j, 'id'),
        outletId: readString(j, 'outletId'),
        outletName: readString(j, 'outletName'),
        type: readString(j, 'type'),
        status: readString(j, 'status', 'PENDING'),
        orderId: _opt(j, 'orderId'),
        reason: readString(j, 'reason'),
        payload: asMap(j['payload']),
        requestedByName: _opt(j, 'requestedByName'),
        createdAt: _opt(j, 'createdAt'),
      );
}

/// A downloaded file (the Excel export).
class HoFile {
  const HoFile({required this.filename, required this.bytes});

  final String filename;
  final List<int> bytes;
}
