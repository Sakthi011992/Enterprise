/// Models for the public own-ordering pages (PLAN 2.7). Every `fromJson` is
/// tolerant of missing keys and of money sent as a number.
library;

import 'package:intl/intl.dart';

import '../../pos/data/pos_models.dart';

/// "₹1,195", or "₹777.50" when there are paise.
String ordMoney(Object? money) {
  final v = money is num ? money : (num.tryParse('$money') ?? 0);
  final whole = v == v.roundToDouble();
  final fmt = NumberFormat.decimalPattern('en_IN');
  fmt.minimumFractionDigits = whole ? 0 : 2;
  fmt.maximumFractionDigits = 2;
  return '₹${fmt.format(v)}';
}

/// Wire values the page sends.
abstract final class OrderModes {
  static const pickup = 'PICKUP';
  static const delivery = 'DELIVERY';
}

abstract final class OrderPayments {
  static const payAtPickup = 'PAY_AT_PICKUP';
  static const cashOnDelivery = 'CASH_ON_DELIVERY';
  static const upiOnDelivery = 'UPI_ON_DELIVERY';
}

enum FoodType { veg, nonVeg, egg, none }

FoodType parseFoodType(String? wire) => switch ((wire ?? '').toUpperCase().replaceAll('-', '_')) {
      'VEG' => FoodType.veg,
      'NON_VEG' || 'NONVEG' => FoodType.nonVeg,
      'EGG' => FoodType.egg,
      _ => FoodType.none,
    };

class OrderModOption {
  const OrderModOption({required this.id, required this.name, required this.price});

  final String id;
  final String name;
  final String price;

  factory OrderModOption.fromJson(Map<String, dynamic> j) =>
      OrderModOption(id: readString(j, 'id'), name: readString(j, 'name'), price: readMoney(j, 'price'));
}

class OrderModGroup {
  const OrderModGroup({
    required this.id,
    required this.name,
    required this.min,
    required this.max,
    required this.options,
  });

  final String id;
  final String name;
  final int min;

  /// 0 or less on the wire means "no limit"; [maxPick] resolves that.
  final int max;
  final List<OrderModOption> options;

  int get maxPick => max < 1 ? options.length : max;
  bool get single => maxPick == 1;

  factory OrderModGroup.fromJson(Map<String, dynamic> j) => OrderModGroup(
        id: readString(j, 'id'),
        name: readString(j, 'name'),
        min: readInt(j, 'min'),
        max: readInt(j, 'max'),
        options: [for (final o in asMaps(j['options'])) OrderModOption.fromJson(o)],
      );
}

class OrderVariant {
  const OrderVariant({required this.variantId, required this.name, required this.price});

  final String variantId;
  final String name;

  /// The full price of this variant (replaces the item price).
  final String price;

  factory OrderVariant.fromJson(Map<String, dynamic> j) => OrderVariant(
        variantId: readString(j, 'variantId', readString(j, 'id')),
        name: readString(j, 'name'),
        price: readMoney(j, 'price'),
      );
}

class OrderItem {
  const OrderItem({
    required this.productId,
    required this.name,
    this.description = '',
    this.foodType = FoodType.none,
    this.imageUrl,
    required this.price,
    this.variants = const [],
    this.modifierGroups = const [],
    this.available = true,
  });

  final String productId;
  final String name;
  final String description;
  final FoodType foodType;
  final String? imageUrl;
  final String price;
  final List<OrderVariant> variants;
  final List<OrderModGroup> modifierGroups;
  final bool available;

  /// Goes straight into the cart without a sheet.
  bool get simple => variants.isEmpty && modifierGroups.isEmpty;

  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
        productId: readString(j, 'productId', readString(j, 'id')),
        name: readString(j, 'name'),
        description: readString(j, 'description'),
        foodType: parseFoodType(readStringOrNull(j, 'foodType')),
        imageUrl: () {
          final u = readStringOrNull(j, 'imageUrl');
          return (u == null || u.isEmpty) ? null : u;
        }(),
        price: readMoney(j, 'price'),
        variants: [for (final v in asMaps(j['variants'])) OrderVariant.fromJson(v)],
        modifierGroups: [for (final g in asMaps(j['modifierGroups'])) OrderModGroup.fromJson(g)],
        available: readBool(j, 'available', true),
      );
}

class OrderCategory {
  const OrderCategory({required this.id, required this.name, required this.items});

  final String id;
  final String name;
  final List<OrderItem> items;

  factory OrderCategory.fromJson(Map<String, dynamic> j) => OrderCategory(
        id: readString(j, 'id'),
        name: readString(j, 'name'),
        items: [for (final i in asMaps(j['items'])) OrderItem.fromJson(i)],
      );
}

class OrderOutlet {
  const OrderOutlet({required this.name, this.code = '', this.phone = '', this.address = ''});

  final String name;
  final String code;
  final String phone;
  final String address;

  factory OrderOutlet.fromJson(Map<String, dynamic> j) => OrderOutlet(
        name: readString(j, 'name'),
        code: readString(j, 'code'),
        phone: readString(j, 'phone'),
        address: readString(j, 'address'),
      );
}

class OrderOpen {
  const OrderOpen({required this.open, this.reason, this.opensAt});

  final bool open;

  /// `PAUSED` or `CLOSED` when not open.
  final String? reason;

  /// ISO time or a clock text such as "11:00". Shown as given when it does not parse.
  final String? opensAt;

  factory OrderOpen.fromJson(Map<String, dynamic> j) => OrderOpen(
        open: readBool(j, 'open', true),
        reason: readStringOrNull(j, 'reason'),
        opensAt: readStringOrNull(j, 'opensAt'),
      );
}

/// Text for a time sent by the server: an ISO date-time becomes "8:40 pm",
/// anything else (an "HH:mm" slot) is shown as is.
String ordClockText(String raw) {
  final parsed = raw.contains('T') ? DateTime.tryParse(raw) : null;
  if (parsed != null) return DateFormat('h:mm a').format(parsed.toLocal()).toLowerCase();
  final m = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(raw);
  if (m != null) {
    final h = int.parse(m.group(1)!);
    final mm = m.group(2)!;
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:$mm ${h < 12 ? 'am' : 'pm'}';
  }
  return raw;
}

/// GET /public/order/:outletCode.
class OrderMenu {
  const OrderMenu({
    required this.outlet,
    required this.open,
    this.pickup = true,
    this.delivery = true,
    this.minOrder = '0.00',
    this.deliveryFee = '0.00',
    this.freeDeliveryAbove,
    this.packaging = '0.00',
    this.prepMinutes = 0,
    this.deliveryMinutes = 0,
    this.slots = const [],
    this.categories = const [],
  });

  final OrderOutlet outlet;
  final OrderOpen open;
  final bool pickup;
  final bool delivery;
  final String minOrder;
  final String deliveryFee;
  final String? freeDeliveryAbove;
  final String packaging;
  final int prepMinutes;
  final int deliveryMinutes;
  final List<String> slots;
  final List<OrderCategory> categories;

  factory OrderMenu.fromJson(Map<String, dynamic> j) => OrderMenu(
        outlet: OrderOutlet.fromJson(asMap(j['outlet'])),
        open: OrderOpen.fromJson(asMap(j['open'])),
        pickup: readBool(j, 'pickup', true),
        delivery: readBool(j, 'delivery', true),
        minOrder: readMoney(j, 'minOrder'),
        deliveryFee: readMoney(j, 'deliveryFee'),
        freeDeliveryAbove: readMoneyOrNull(j, 'freeDeliveryAbove'),
        packaging: readMoney(j, 'packaging'),
        prepMinutes: readInt(j, 'prepMinutes'),
        deliveryMinutes: readInt(j, 'deliveryMinutes'),
        slots: asStrings(j['slots']),
        categories: [for (final c in asMaps(j['categories'])) OrderCategory.fromJson(c)],
      );
}

/// Error codes in [OrderQuote.errors].
abstract final class QuoteErrors {
  static const minOrder = 'MIN_ORDER';
  static const pincode = 'PINCODE';
  static const deliveryOff = 'DELIVERY_OFF';
  static const pickupOff = 'PICKUP_OFF';
}

class OrderLineError {
  const OrderLineError({required this.index, required this.code});

  final int index;
  final String code;
}

/// POST /public/order/:outletCode/quote.
class OrderQuote {
  const OrderQuote({
    required this.subtotal,
    required this.packaging,
    required this.deliveryFee,
    required this.tax,
    required this.total,
    this.errors = const [],
    this.lineErrors = const [],
  });

  final String subtotal;
  final String packaging;
  final String deliveryFee;
  final String tax;
  final String total;
  final List<String> errors;
  final List<OrderLineError> lineErrors;

  factory OrderQuote.fromJson(Map<String, dynamic> j) => OrderQuote(
        subtotal: readMoney(j, 'subtotal'),
        packaging: readMoney(j, 'packaging'),
        deliveryFee: readMoney(j, 'deliveryFee'),
        tax: readMoney(j, 'tax'),
        total: readMoney(j, 'total'),
        errors: asStrings(j['errors']),
        lineErrors: [
          for (final e in asMaps(j['lineErrors']))
            OrderLineError(index: readInt(e, 'index'), code: readString(e, 'code')),
        ],
      );
}

/// One line in the cart.
class CartLine {
  const CartLine({
    required this.productId,
    required this.name,
    required this.foodType,
    this.variantId,
    this.variantName,
    this.optionIds = const [],
    this.optionNames = const [],
    required this.unitPrice,
    this.qty = 1,
  });

  final String productId;
  final String name;
  final FoodType foodType;
  final String? variantId;
  final String? variantName;
  final List<String> optionIds;
  final List<String> optionNames;

  /// Price of one, with the variant and options. Display only: the server quote decides.
  final num unitPrice;
  final int qty;

  /// Identical choices merge into one line.
  String get key {
    final ids = [...optionIds]..sort();
    return [productId, variantId ?? '', ...ids].join('_');
  }

  num get lineTotal => unitPrice * qty;

  /// Variant and options as one line of text.
  String get detail => [if (variantName != null) variantName!, ...optionNames].join(', ');

  CartLine withQty(int q) => CartLine(
        productId: productId,
        name: name,
        foodType: foodType,
        variantId: variantId,
        variantName: variantName,
        optionIds: optionIds,
        optionNames: optionNames,
        unitPrice: unitPrice,
        qty: q,
      );

  Map<String, dynamic> toRequest() => {
        'productId': productId,
        if (variantId != null) 'variantId': variantId,
        'qty': qty,
        if (optionIds.isNotEmpty) 'modifierOptionIds': optionIds,
      };
}

class PlaceOrderRequest {
  const PlaceOrderRequest({
    required this.mode,
    required this.name,
    this.line1,
    this.line2,
    this.landmark,
    this.pincode,
    this.slot,
    required this.items,
    required this.paymentMode,
    this.note,
    this.marketingConsent = false,
  });

  final String mode;
  final String name;
  final String? line1;
  final String? line2;
  final String? landmark;
  final String? pincode;
  final String? slot;
  final List<Map<String, dynamic>> items;
  final String paymentMode;
  final String? note;
  final bool marketingConsent;

  Map<String, dynamic> toJson() => {
        'mode': mode,
        'name': name,
        if (mode == OrderModes.delivery)
          'address': {
            'line1': line1 ?? '',
            if (line2 != null && line2!.isNotEmpty) 'line2': line2,
            if (landmark != null && landmark!.isNotEmpty) 'landmark': landmark,
            'pincode': pincode ?? '',
          },
        'slot': slot,
        'items': items,
        'paymentMode': paymentMode,
        if (note != null && note!.isNotEmpty) 'note': note,
        'marketingConsent': marketingConsent,
      };
}

class OrderPlaced {
  const OrderPlaced({required this.publicToken, required this.displayNumber});

  final String publicToken;
  final String displayNumber;

  factory OrderPlaced.fromJson(Map<String, dynamic> j) => OrderPlaced(
        publicToken: readString(j, 'publicToken'),
        displayNumber: readString(j, 'displayNumber'),
      );
}

/// Where an own order is, as the customer sees it.
enum TrackStatus { placed, accepted, ready, dispatched, completed, cancelled }

TrackStatus parseTrackStatus(String? wire) => switch (wire) {
      'ACKNOWLEDGED' => TrackStatus.accepted,
      'FOOD_READY' => TrackStatus.ready,
      'DISPATCHED' => TrackStatus.dispatched,
      'COMPLETED' => TrackStatus.completed,
      'CANCELLED' => TrackStatus.cancelled,
      _ => TrackStatus.placed,
    };

class TrackItem {
  const TrackItem({required this.name, required this.qty, this.total, this.detail = ''});

  final String name;
  final int qty;
  final String? total;
  final String detail;

  factory TrackItem.fromJson(Map<String, dynamic> j) {
    final mods = j['modifiers'] ?? j['options'];
    final detail = [
      if (readStringOrNull(j, 'variantName') != null) readString(j, 'variantName'),
      if (mods is List) ...[
        for (final m in mods) m is Map ? readString(asMap(m), 'name') : '$m',
      ],
    ].where((s) => s.isNotEmpty).join(', ');
    return TrackItem(
      name: readString(j, 'name'),
      qty: readInt(j, 'qty', 1),
      total: readMoneyOrNull(j, 'lineTotal') ?? readMoneyOrNull(j, 'total'),
      detail: detail,
    );
  }
}

class TrackTotals {
  const TrackTotals({
    this.subtotal = '0.00',
    this.packaging = '0.00',
    this.deliveryFee = '0.00',
    this.tax = '0.00',
    this.total = '0.00',
  });

  final String subtotal;
  final String packaging;
  final String deliveryFee;
  final String tax;
  final String total;

  factory TrackTotals.fromJson(Map<String, dynamic> j) => TrackTotals(
        subtotal: readMoney(j, 'subtotal'),
        packaging: readMoney(j, 'packaging'),
        deliveryFee: readMoney(j, 'deliveryFee'),
        tax: readMoney(j, 'tax'),
        total: readMoney(j, 'total'),
      );
}

/// GET /public/order/s/:publicToken.
class OrderTracking {
  const OrderTracking({
    required this.displayNumber,
    required this.status,
    required this.delivery,
    this.items = const [],
    this.totals = const TrackTotals(),
    this.slot,
    this.readyBy,
    this.riderName,
    this.outletName = '',
    this.outletPhone = '',
    this.cancelReason,
  });

  final String displayNumber;
  final TrackStatus status;

  /// Fulfilment is DELIVERY (otherwise pickup).
  final bool delivery;
  final List<TrackItem> items;
  final TrackTotals totals;
  final String? slot;
  final DateTime? readyBy;
  final String? riderName;
  final String outletName;
  final String outletPhone;
  final String? cancelReason;

  bool get closed => status == TrackStatus.completed || status == TrackStatus.cancelled;
  bool get canCancel => status == TrackStatus.placed;

  factory OrderTracking.fromJson(Map<String, dynamic> j) {
    final rider = j['rider'];
    final outlet = asMap(j['outlet']);
    final timeline = asMaps(j['timeline']);
    String? reason = readStringOrNull(j, 'cancelReason') ?? readStringOrNull(j, 'reason');
    if (reason == null) {
      for (final e in timeline.reversed) {
        if (readString(e, 'status') == 'CANCELLED') {
          reason = readStringOrNull(e, 'reason') ?? readStringOrNull(e, 'note');
          break;
        }
      }
    }
    return OrderTracking(
      displayNumber: readString(j, 'displayNumber'),
      status: parseTrackStatus(readStringOrNull(j, 'status')),
      delivery: readString(j, 'fulfilment', 'PICKUP') == 'DELIVERY',
      items: [for (final i in asMaps(j['items'])) TrackItem.fromJson(i)],
      totals: TrackTotals.fromJson(asMap(j['totals'])),
      slot: readStringOrNull(j, 'slot'),
      readyBy: readDate(j, 'readyBy')?.toLocal(),
      riderName: rider is Map ? readStringOrNull(asMap(rider), 'name') : null,
      outletName: readString(outlet, 'name'),
      outletPhone: readString(outlet, 'phone'),
      cancelReason: (reason == null || reason.isEmpty) ? null : reason,
    );
  }
}

/// The digits of a mobile number as typed: spaces and a `+91` / `91` / `0`
/// prefix are dropped, so "+91 98765 43210" gives "9876543210".
String ordMobileDigits(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.length == 12 && d.startsWith('91')) {
    d = d.substring(2);
  } else if (d.length == 11 && d.startsWith('0')) {
    d = d.substring(1);
  }
  return d;
}
