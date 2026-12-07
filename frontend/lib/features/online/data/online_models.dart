/// Models of the Online channels screens (Phase 10 PLAN 2.4 to 2.6). Money
/// arrives as strings and stays strings; the `...Num` getters are for display
/// and previews only.
library;

import '../../inventory/data/json_read.dart';

/// Channel kinds as the API names them.
abstract final class ChannelKinds {
  static const swiggy = 'SWIGGY';
  static const zomato = 'ZOMATO';
  static const own = 'OWN';

  /// Platforms that relay orders through a provider.
  static const aggregators = [swiggy, zomato];

  static bool isAggregator(String kind) => kind == swiggy || kind == zomato;
}

abstract final class ChannelProviders {
  static const urbanpiper = 'URBANPIPER';
  static const mock = 'MOCK';
  static const none = 'NONE';
}

abstract final class OnlineStatus {
  static const placed = 'PLACED';
  static const acknowledged = 'ACKNOWLEDGED';
  static const foodReady = 'FOOD_READY';
  static const dispatched = 'DISPATCHED';
  static const completed = 'COMPLETED';
  static const cancelled = 'CANCELLED';

  static bool isDone(String s) => s == completed || s == cancelled;
}

abstract final class OnlineFulfilmentKinds {
  static const delivery = 'DELIVERY';
  static const pickup = 'PICKUP';
}

abstract final class OnlineDeliveredByKinds {
  static const partner = 'PARTNER';
  static const self = 'SELF';
}

abstract final class OnlinePaymentModes {
  static const prepaidPlatform = 'PREPAID_PLATFORM';
  static const payAtPickup = 'PAY_AT_PICKUP';
  static const cashOnDelivery = 'CASH_ON_DELIVERY';
  static const upiOnDelivery = 'UPI_ON_DELIVERY';
}

abstract final class SyncStatus {
  static const pending = 'PENDING';
  static const sent = 'SENT';
  static const confirmed = 'CONFIRMED';
  static const failed = 'FAILED';
}

abstract final class SettlementStatuses {
  static const draft = 'DRAFT';
  static const posted = 'POSTED';
  static const voided = 'VOID';
}

/// Cancel and reject reason codes (PLAN 2.3).
const onlineCancelReasons = [
  'item_out_of_stock',
  'store_closed',
  'store_busy',
  'rider_not_available',
  'out_of_delivery_radius',
  'connectivity_issue',
  'total_mismatch',
  'invalid_item',
  'option_out_of_stock',
  'invalid_option',
  'unspecified',
];

const channelRoundings = ['NONE', 'NEAREST_1', 'NEAREST_5', 'NEAREST_10'];

/// One opening window: `day` 0 = Sunday .. 6 = Saturday, outlet-local "HH:MM".
class OpeningHour {
  const OpeningHour({required this.day, required this.open, required this.close});

  final int day;
  final String open;
  final String close;

  factory OpeningHour.fromJson(Map<String, dynamic> j) =>
      OpeningHour(day: jsonInt(j, 'day'), open: jsonStr(j, 'open', '11:00'), close: jsonStr(j, 'close', '23:00'));

  Map<String, dynamic> toJson() => {'day': day, 'open': open, 'close': close};
}

/// `GET /online/channels` row: the `OnlineChannel` model, camelCase, money as strings.
class OnlineChannel {
  const OnlineChannel({
    required this.id,
    required this.kind,
    this.provider = ChannelProviders.mock,
    this.enabled = false,
    this.storeRefId,
    this.autoAccept = false,
    this.autoAcceptUserId,
    this.acceptWithinSec = 180,
    this.prepMinutes = 20,
    this.autoReadyOnBump = true,
    this.priceMarkupPercent = '0.00',
    this.priceRounding = 'NONE',
    this.hours,
    this.pausedUntil,
    this.pickupEnabled = true,
    this.deliveryEnabled = false,
    this.deliveryPincodes = const [],
    this.deliveryFee = '0.00',
    this.freeDeliveryAbove,
    this.minOrder = '0.00',
    this.packagingCharge = '0.00',
    this.deliveryMinutes = 30,
    this.scheduleDays = 0,
    this.lastMenuPublishAt,
  });

  final String id;
  final String kind;
  final String provider;
  final bool enabled;
  final String? storeRefId;
  final bool autoAccept;
  final String? autoAcceptUserId;
  final int acceptWithinSec;
  final int prepMinutes;
  final bool autoReadyOnBump;
  final String priceMarkupPercent;
  final String priceRounding;

  /// Null = always open.
  final List<OpeningHour>? hours;
  final DateTime? pausedUntil;
  final bool pickupEnabled;
  final bool deliveryEnabled;
  final List<String> deliveryPincodes;
  final String deliveryFee;
  final String? freeDeliveryAbove;
  final String minOrder;
  final String packagingCharge;
  final int deliveryMinutes;
  final int scheduleDays;
  final DateTime? lastMenuPublishAt;

  bool get isOwn => kind == ChannelKinds.own;
  bool get isMock => provider == ChannelProviders.mock;

  /// True while a pause is running at [now].
  bool pausedAt(DateTime now) => pausedUntil != null && pausedUntil!.isAfter(now);

  factory OnlineChannel.fromJson(Map<String, dynamic> j) {
    final rawHours = j['hours'];
    return OnlineChannel(
      id: jsonStr(j, 'id'),
      kind: jsonStr(j, 'kind', ChannelKinds.swiggy),
      provider: jsonStr(j, 'provider', ChannelProviders.mock),
      enabled: jsonBool(j, 'enabled'),
      storeRefId: jsonStrOrNull(j, 'storeRefId'),
      autoAccept: jsonBool(j, 'autoAccept'),
      autoAcceptUserId: jsonStrOrNull(j, 'autoAcceptUserId'),
      acceptWithinSec: jsonInt(j, 'acceptWithinSec', 180),
      prepMinutes: jsonInt(j, 'prepMinutes', 20),
      autoReadyOnBump: jsonBool(j, 'autoReadyOnBump', true),
      priceMarkupPercent: jsonDecimal(j, 'priceMarkupPercent', '0.00'),
      priceRounding: jsonStr(j, 'priceRounding', 'NONE'),
      hours: rawHours is List ? [for (final h in jsonMaps(rawHours)) OpeningHour.fromJson(h)] : null,
      pausedUntil: jsonDate(j, 'pausedUntil'),
      pickupEnabled: jsonBool(j, 'pickupEnabled', true),
      deliveryEnabled: jsonBool(j, 'deliveryEnabled'),
      deliveryPincodes: jsonStrings(j['deliveryPincodes']),
      deliveryFee: jsonDecimal(j, 'deliveryFee', '0.00'),
      freeDeliveryAbove: jsonDecimalOrNull(j, 'freeDeliveryAbove'),
      minOrder: jsonDecimal(j, 'minOrder', '0.00'),
      packagingCharge: jsonDecimal(j, 'packagingCharge', '0.00'),
      deliveryMinutes: jsonInt(j, 'deliveryMinutes', 30),
      scheduleDays: jsonInt(j, 'scheduleDays'),
      lastMenuPublishAt: jsonDate(j, 'lastMenuPublishAt'),
    );
  }
}

/// `GET /online/credentials/:provider`. The API key is write-only: only [hasApiKey] comes back.
class OnlineCredentials {
  const OnlineCredentials({
    required this.provider,
    this.username,
    this.bizId,
    this.hasApiKey = false,
    this.webhookUrl = '',
  });

  final String provider;
  final String? username;
  final String? bizId;
  final bool hasApiKey;
  final String webhookUrl;

  factory OnlineCredentials.fromJson(Map<String, dynamic> j) => OnlineCredentials(
        provider: jsonStr(j, 'provider', ChannelProviders.urbanpiper),
        username: jsonStrOrNull(j, 'username'),
        bizId: jsonStrOrNull(j, 'bizId'),
        hasApiKey: jsonBool(j, 'hasApiKey'),
        webhookUrl: jsonStr(j, 'webhookUrl'),
      );
}

/// A cashier the channel can record on auto-accepted orders.
class OnlineUserRef {
  const OnlineUserRef({required this.id, required this.label});

  final String id;
  final String label;

  factory OnlineUserRef.fromJson(Map<String, dynamic> j) {
    final display = jsonStr(j, 'displayName').trim();
    return OnlineUserRef(id: jsonStr(j, 'id'), label: display.isEmpty ? jsonStr(j, 'username') : display);
  }
}

/// `OnlineOrderSummary` (PLAN 2.5). [receivedAt] is when the figures were read:
/// the countdown runs from [secondsLeftToAccept] at that moment.
class OnlineOrderSummary {
  const OnlineOrderSummary({
    required this.id,
    required this.kind,
    required this.displayNumber,
    required this.status,
    this.fulfilment = OnlineFulfilmentKinds.delivery,
    this.deliveredBy = OnlineDeliveredByKinds.partner,
    this.paymentMode = OnlinePaymentModes.prepaidPlatform,
    this.customerName,
    this.total = '0.00',
    this.itemsCount = 0,
    this.needsAttention = false,
    this.createdAt,
    this.secondsLeftToAccept = 0,
    this.readyBy,
    this.riderStatus,
    this.orderId,
    required this.receivedAt,
  });

  final String id;
  final String kind;
  final String displayNumber;
  final String status;
  final String fulfilment;
  final String deliveredBy;
  final String paymentMode;
  final String? customerName;
  final String total;
  final int itemsCount;
  final bool needsAttention;
  final DateTime? createdAt;
  final int secondsLeftToAccept;
  final DateTime? readyBy;
  final String? riderStatus;
  final String? orderId;
  final DateTime receivedAt;

  bool get isOwn => kind == ChannelKinds.own;
  bool get isPickup => fulfilment == OnlineFulfilmentKinds.pickup;
  bool get isSelfDelivered => deliveredBy == OnlineDeliveredByKinds.self;

  /// Seconds left to accept at [now], never below zero.
  int secondsLeftAt(DateTime now) {
    final left = secondsLeftToAccept - now.difference(receivedAt).inSeconds;
    return left < 0 ? 0 : left;
  }

  factory OnlineOrderSummary.fromJson(Map<String, dynamic> j, {DateTime? now}) => OnlineOrderSummary(
        id: jsonStr(j, 'id'),
        kind: jsonStr(j, 'kind', ChannelKinds.swiggy),
        displayNumber: jsonStr(j, 'displayNumber'),
        status: jsonStr(j, 'status', OnlineStatus.placed),
        fulfilment: jsonStr(j, 'fulfilment', OnlineFulfilmentKinds.delivery),
        deliveredBy: jsonStr(j, 'deliveredBy', OnlineDeliveredByKinds.partner),
        paymentMode: jsonStr(j, 'paymentMode', OnlinePaymentModes.prepaidPlatform),
        customerName: jsonStrOrNull(j, 'customerName'),
        total: jsonDecimal(j, 'total', '0.00'),
        itemsCount: jsonInt(j, 'itemsCount'),
        needsAttention: jsonBool(j, 'needsAttention'),
        createdAt: jsonDate(j, 'createdAt'),
        secondsLeftToAccept: jsonInt(j, 'secondsLeftToAccept'),
        readyBy: jsonDate(j, 'readyBy'),
        riderStatus: jsonStrOrNull(j, 'riderStatus'),
        orderId: jsonStrOrNull(j, 'orderId'),
        receivedAt: now ?? DateTime.now(),
      );
}

class OnlineLineModifier {
  const OnlineLineModifier({required this.name, this.price = '0.00', this.qty = 1, this.matched = true});

  final String name;
  final String price;
  final int qty;
  final bool matched;

  factory OnlineLineModifier.fromJson(Map<String, dynamic> j) => OnlineLineModifier(
        name: jsonStr(j, 'name'),
        price: jsonDecimal(j, 'price', '0.00'),
        qty: jsonInt(j, 'qty', 1),
        matched: j['modifierOptionId'] != null,
      );
}

/// One `OnlineLine` (PLAN 2.2). [unmatchedReason] is non-null while the line is not mapped.
class OnlineLine {
  const OnlineLine({
    required this.ref,
    this.productId,
    this.variantId,
    required this.name,
    this.qty = 1,
    this.unitPrice = '0.00',
    this.total = '0.00',
    this.modifiers = const [],
    this.note,
    this.unmatchedReason,
  });

  final String ref;
  final String? productId;
  final String? variantId;
  final String name;
  final int qty;
  final String unitPrice;
  final String total;
  final List<OnlineLineModifier> modifiers;
  final String? note;
  final String? unmatchedReason;

  bool get unmatched => unmatchedReason != null;

  factory OnlineLine.fromJson(Map<String, dynamic> j) => OnlineLine(
        ref: jsonStr(j, 'ref'),
        productId: jsonStrOrNull(j, 'productId'),
        variantId: jsonStrOrNull(j, 'variantId'),
        name: jsonStr(j, 'name'),
        qty: jsonInt(j, 'qty', 1),
        unitPrice: jsonDecimal(j, 'unitPrice', '0.00'),
        total: jsonDecimal(j, 'total', '0.00'),
        modifiers: [for (final m in jsonMaps(j['modifiers'])) OnlineLineModifier.fromJson(m)],
        note: jsonStrOrNull(j, 'note'),
        unmatchedReason: jsonStrOrNull(j, 'unmatchedReason'),
      );
}

class OnlineOrderEvent {
  const OnlineOrderEvent({required this.kind, this.fromStatus, this.toStatus, this.message, this.createdAt});

  final String kind;
  final String? fromStatus;
  final String? toStatus;
  final String? message;
  final DateTime? createdAt;

  factory OnlineOrderEvent.fromJson(Map<String, dynamic> j) => OnlineOrderEvent(
        kind: jsonStr(j, 'kind'),
        fromStatus: jsonStrOrNull(j, 'fromStatus'),
        toStatus: jsonStrOrNull(j, 'toStatus'),
        message: jsonStrOrNull(j, 'message'),
        createdAt: jsonDate(j, 'createdAt'),
      );
}

/// `GET /online/orders/:id`.
class OnlineOrderDetail {
  const OnlineOrderDetail({
    required this.summary,
    this.lines = const [],
    this.address,
    this.instructions,
    this.customerPhone,
    this.packaging = '0.00',
    this.deliveryFee = '0.00',
    this.discount = '0.00',
    this.platformDiscount = '0.00',
    this.tax = '0.00',
    this.subtotal = '0.00',
    this.otp,
    this.riderName,
    this.riderPhone,
    this.events = const [],
    this.ecoTax = false,
  });

  final OnlineOrderSummary summary;
  final List<OnlineLine> lines;

  /// Address as one display line.
  final String? address;
  final String? instructions;
  final String? customerPhone;
  final String packaging;
  final String deliveryFee;
  final String discount;
  final String platformDiscount;
  final String tax;
  final String subtotal;
  final String? otp;
  final String? riderName;
  final String? riderPhone;
  final List<OnlineOrderEvent> events;
  final bool ecoTax;

  String get id => summary.id;
  int get unmatchedCount => lines.where((l) => l.unmatched).length;

  static String? _addressText(Object? raw) {
    if (raw is String) return raw.isEmpty ? null : raw;
    if (raw is! Map) return null;
    final m = jsonMap(raw);
    final parts = [
      for (final k in const ['line1', 'line2', 'landmark', 'city', 'pincode'])
        if (jsonStr(m, k).isNotEmpty) jsonStr(m, k),
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }

  factory OnlineOrderDetail.fromJson(Map<String, dynamic> j, {DateTime? now}) {
    final rider = j['rider'] is Map ? jsonMap(j['rider']) : const <String, dynamic>{};
    return OnlineOrderDetail(
      summary: OnlineOrderSummary.fromJson(j, now: now),
      lines: [for (final l in jsonMaps(j['lines'])) OnlineLine.fromJson(l)],
      address: _addressText(j['address']),
      instructions: jsonStrOrNull(j, 'instructions'),
      customerPhone: jsonStrOrNull(j, 'customerPhone'),
      packaging: jsonDecimal(j, 'packaging', '0.00'),
      deliveryFee: jsonDecimal(j, 'deliveryFee', '0.00'),
      discount: jsonDecimal(j, 'discount', '0.00'),
      platformDiscount: jsonDecimal(j, 'platformDiscount', '0.00'),
      tax: jsonDecimal(j, 'tax', '0.00'),
      subtotal: jsonDecimal(j, 'subtotal', '0.00'),
      otp: jsonStrOrNull(j, 'otp'),
      riderName: jsonStrOrNull(rider, 'name') ?? jsonStrOrNull(j, 'riderName'),
      riderPhone: jsonStrOrNull(rider, 'phone') ?? jsonStrOrNull(j, 'riderPhone'),
      events: [for (final e in jsonMaps(j['events'])) OnlineOrderEvent.fromJson(e)],
      ecoTax: jsonBool(j, 'ecoTax'),
    );
  }
}

/// `GET /online/orders/alerts`.
class OnlineAlerts {
  const OnlineAlerts({this.placed = 0, this.oldestSecondsLeft = 0, this.needsAttention = 0, required this.receivedAt});

  final int placed;
  final int oldestSecondsLeft;
  final int needsAttention;
  final DateTime receivedAt;

  int secondsLeftAt(DateTime now) {
    final left = oldestSecondsLeft - now.difference(receivedAt).inSeconds;
    return left < 0 ? 0 : left;
  }

  factory OnlineAlerts.fromJson(Map<String, dynamic> j, {DateTime? now}) => OnlineAlerts(
        placed: jsonInt(j, 'placed'),
        oldestSecondsLeft: jsonInt(j, 'oldestSecondsLeft'),
        needsAttention: jsonInt(j, 'needsAttention'),
        receivedAt: now ?? DateTime.now(),
      );
}

/// A product the "Map item" picker can choose.
class OnlineProductRef {
  const OnlineProductRef({required this.id, required this.name, this.variants = const []});

  final String id;
  final String name;
  final List<({String id, String name})> variants;

  factory OnlineProductRef.fromJson(Map<String, dynamic> j) => OnlineProductRef(
        id: jsonStr(j, 'id'),
        name: jsonStr(j, 'name'),
        variants: [
          for (final v in jsonMaps(j['variants']))
            if (v['id'] != null) (id: jsonStr(v, 'id'), name: jsonStr(v, 'name')),
        ],
      );
}

/// Menu problem codes (PLAN 2.4).
abstract final class MenuProblems {
  static const noImage = 'NO_IMAGE';
  static const noFoodType = 'NO_FOOD_TYPE';
  static const noCategory = 'NO_CATEGORY';
  static const liquor = 'LIQUOR';
}

/// One row of `GET /online/channels/:id/menu`.
class ChannelMenuItem {
  const ChannelMenuItem({
    required this.productId,
    this.variantId = '',
    required this.name,
    this.category = '',
    this.outletPrice = '0.00',
    this.channelPrice = '0.00',
    this.override,
    this.listed = true,
    this.foodType,
    this.hasImage = true,
    this.problems = const [],
  });

  final String productId;

  /// "" = the product itself.
  final String variantId;
  final String name;
  final String category;
  final String outletPrice;
  final String channelPrice;
  final String? override;
  final bool listed;
  final String? foodType;
  final bool hasImage;
  final List<String> problems;

  String get key => '$productId:$variantId';

  factory ChannelMenuItem.fromJson(Map<String, dynamic> j) => ChannelMenuItem(
        productId: jsonStr(j, 'productId'),
        variantId: jsonStr(j, 'variantId'),
        name: jsonStr(j, 'name'),
        category: jsonStr(j, 'category'),
        outletPrice: jsonDecimal(j, 'outletPrice', '0.00'),
        channelPrice: jsonDecimal(j, 'channelPrice', '0.00'),
        override: jsonDecimalOrNull(j, 'override'),
        listed: jsonBool(j, 'listed', true),
        foodType: jsonStrOrNull(j, 'foodType'),
        hasImage: jsonBool(j, 'hasImage', true),
        problems: jsonStrings(j['problems']),
      );
}

class ChannelMenu {
  const ChannelMenu({this.items = const [], this.listed = 0, this.problems = 0});

  final List<ChannelMenuItem> items;
  final int listed;
  final int problems;

  factory ChannelMenu.fromJson(Map<String, dynamic> j) {
    final summary = jsonMap(j['summary']);
    return ChannelMenu(
      items: [for (final i in jsonMaps(j['items'])) ChannelMenuItem.fromJson(i)],
      listed: jsonInt(summary, 'listed'),
      problems: jsonInt(summary, 'problems'),
    );
  }
}

/// One edit of `PUT /online/channels/:id/menu`. [clearPrice] sends `price: null`.
class ChannelMenuChange {
  const ChannelMenuChange({required this.productId, this.variantId = '', this.price, this.clearPrice = false, this.listed});

  final String productId;
  final String variantId;
  final String? price;
  final bool clearPrice;
  final bool? listed;

  Map<String, dynamic> toJson() => {
        'productId': productId,
        if (variantId.isNotEmpty) 'variantId': variantId,
        if (price != null || clearPrice) 'price': price,
        if (listed != null) 'listed': listed,
      };
}

/// One row of `GET /online/sync-jobs`.
class SyncJob {
  const SyncJob({
    required this.id,
    required this.kind,
    required this.status,
    this.attempts = 0,
    this.lastError,
    this.createdAt,
    this.updatedAt,
    this.orderNumber,
  });

  final String id;
  final String kind;
  final String status;
  final int attempts;
  final String? lastError;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? orderNumber;

  factory SyncJob.fromJson(Map<String, dynamic> j) => SyncJob(
        id: jsonStr(j, 'id'),
        kind: jsonStr(j, 'kind'),
        status: jsonStr(j, 'status'),
        attempts: jsonInt(j, 'attempts'),
        lastError: jsonStrOrNull(j, 'lastError'),
        createdAt: jsonDate(j, 'createdAt'),
        updatedAt: jsonDate(j, 'updatedAt'),
        orderNumber: j['onlineOrder'] is Map ? jsonStrOrNull(jsonMap(j['onlineOrder']), 'displayNumber') : null,
      );
}

/// `AggregatorSettlement`.
class OnlineSettlement {
  const OnlineSettlement({
    required this.id,
    required this.channelId,
    this.number = '',
    this.periodFrom = '',
    this.periodTo = '',
    this.payoutDate = '',
    this.reference,
    this.ordersCount = 0,
    this.expected = '0.00',
    this.commission = '0.00',
    this.commissionGst = '0.00',
    this.tds = '0.00',
    this.otherDeductions = '0.00',
    this.otherNote,
    this.adjustments = '0.00',
    this.payout = '0.00',
    this.difference = '0.00',
    this.status = SettlementStatuses.draft,
  });

  final String id;
  final String channelId;
  final String number;
  final String periodFrom;
  final String periodTo;
  final String payoutDate;
  final String? reference;
  final int ordersCount;
  final String expected;
  final String commission;
  final String commissionGst;
  final String tds;
  final String otherDeductions;
  final String? otherNote;
  final String adjustments;
  final String payout;
  final String difference;
  final String status;

  static String _day(Map<String, dynamic> j, String key) {
    final v = jsonStr(j, key);
    return v.length >= 10 ? v.substring(0, 10) : v;
  }

  factory OnlineSettlement.fromJson(Map<String, dynamic> j) => OnlineSettlement(
        id: jsonStr(j, 'id'),
        channelId: jsonStr(j, 'channelId'),
        number: jsonStr(j, 'number'),
        periodFrom: _day(j, 'periodFrom'),
        periodTo: _day(j, 'periodTo'),
        payoutDate: _day(j, 'payoutDate'),
        reference: jsonStrOrNull(j, 'reference'),
        ordersCount: jsonInt(j, 'ordersCount'),
        expected: jsonDecimal(j, 'expected', '0.00'),
        commission: jsonDecimal(j, 'commission', '0.00'),
        commissionGst: jsonDecimal(j, 'commissionGst', '0.00'),
        tds: jsonDecimal(j, 'tds', '0.00'),
        otherDeductions: jsonDecimal(j, 'otherDeductions', '0.00'),
        otherNote: jsonStrOrNull(j, 'otherNote'),
        adjustments: jsonDecimal(j, 'adjustments', '0.00'),
        payout: jsonDecimal(j, 'payout', '0.00'),
        difference: jsonDecimal(j, 'difference', '0.00'),
        status: jsonStr(j, 'status', SettlementStatuses.draft),
      );
}

class SettlementPreviewOrder {
  const SettlementPreviewOrder({required this.displayNumber, this.completedAt, this.total = '0.00'});

  final String displayNumber;
  final DateTime? completedAt;
  final String total;

  factory SettlementPreviewOrder.fromJson(Map<String, dynamic> j) => SettlementPreviewOrder(
        displayNumber: jsonStr(j, 'displayNumber'),
        completedAt: jsonDate(j, 'completedAt'),
        total: jsonDecimal(j, 'total', '0.00'),
      );
}

class SettlementPreview {
  const SettlementPreview({this.ordersCount = 0, this.expected = '0.00', this.orders = const []});

  final int ordersCount;
  final String expected;
  final List<SettlementPreviewOrder> orders;

  factory SettlementPreview.fromJson(Map<String, dynamic> j) => SettlementPreview(
        ordersCount: jsonInt(j, 'ordersCount'),
        expected: jsonDecimal(j, 'expected', '0.00'),
        orders: [for (final o in jsonMaps(j['orders'])) SettlementPreviewOrder.fromJson(o)],
      );
}

/// The amounts entered from the platform's payout statement.
class SettlementInput {
  const SettlementInput({
    required this.channelId,
    required this.periodFrom,
    required this.periodTo,
    required this.payoutDate,
    this.reference,
    this.commission = '0.00',
    this.commissionGst = '0.00',
    this.tds = '0.00',
    this.otherDeductions = '0.00',
    this.otherNote,
    this.adjustments = '0.00',
    this.payout = '0.00',
  });

  final String channelId;
  final String periodFrom;
  final String periodTo;
  final String payoutDate;
  final String? reference;
  final String commission;
  final String commissionGst;
  final String tds;
  final String otherDeductions;
  final String? otherNote;
  final String adjustments;
  final String payout;

  Map<String, dynamic> toJson() => {
        'channelId': channelId,
        'periodFrom': periodFrom,
        'periodTo': periodTo,
        'payoutDate': payoutDate,
        if (reference != null && reference!.isNotEmpty) 'reference': reference,
        'commission': commission,
        'commissionGst': commissionGst,
        'tds': tds,
        'otherDeductions': otherDeductions,
        if (otherNote != null && otherNote!.isNotEmpty) 'otherNote': otherNote,
        'adjustments': adjustments,
        'payout': payout,
      };
}

/// One row of `GET /reports/channels`.
class ChannelReportRow {
  const ChannelReportRow({
    required this.channel,
    this.orders = 0,
    this.net = '0.00',
    this.avg = '0.00',
    this.cancelled = 0,
    this.cancelledValue = '0.00',
    this.commission,
    this.deductions,
    this.commissionPercent,
    this.realisationPercent,
  });

  final String channel;
  final int orders;
  final String net;
  final String avg;
  final int cancelled;
  final String cancelledValue;
  final String? commission;
  final String? deductions;
  final String? commissionPercent;
  final String? realisationPercent;

  factory ChannelReportRow.fromJson(Map<String, dynamic> j) => ChannelReportRow(
        channel: jsonStr(j, 'channel'),
        orders: jsonInt(j, 'orders'),
        net: jsonDecimal(j, 'net', '0.00'),
        avg: jsonDecimal(j, 'avg', '0.00'),
        cancelled: jsonInt(j, 'cancelled'),
        cancelledValue: jsonDecimal(j, 'cancelledValue', '0.00'),
        commission: jsonDecimalOrNull(j, 'commission'),
        deductions: jsonDecimalOrNull(j, 'deductions'),
        commissionPercent: jsonDecimalOrNull(j, 'commissionPercent'),
        realisationPercent: jsonDecimalOrNull(j, 'realisationPercent'),
      );
}

class ChannelsReport {
  const ChannelsReport({this.rows = const [], this.totals});

  final List<ChannelReportRow> rows;
  final ChannelReportRow? totals;

  factory ChannelsReport.fromJson(Map<String, dynamic> j) => ChannelsReport(
        rows: [for (final r in jsonMaps(j['data'])) ChannelReportRow.fromJson(r)],
        totals: j['totals'] is Map ? ChannelReportRow.fromJson({'channel': 'TOTAL', ...jsonMap(j['totals'])}) : null,
      );
}

/// Input of the simulator's order call (PLAN 2.4).
class SimulateOrderInput {
  const SimulateOrderInput({
    required this.channelId,
    this.items,
    this.instructions,
    this.deliveredBy,
  });

  final String channelId;

  /// Null = the server's exit-test basket.
  final List<({String ref, int qty, String? price})>? items;
  final String? instructions;
  final String? deliveredBy;

  Map<String, dynamic> toJson() => {
        'channelId': channelId,
        if (items != null)
          'items': [
            for (final i in items!) {'ref': i.ref, 'qty': i.qty, if (i.price != null) 'price': i.price},
          ],
        if (instructions != null && instructions!.isNotEmpty) 'instructions': instructions,
        if (deliveredBy != null) 'deliveredBy': deliveredBy,
      };
}
