import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/config/app_config.dart';
import 'online_order_models.dart';

/// `--dart-define=ONLINE_MOCK=true` runs the own-ordering pages on an
/// in-memory mock. Outlet code `OFF` has ordering off, `CLOSED` is closed.
/// Phone 9999999999 gets RATE_LIMITED on the OTP call. The OTP is 123456.
const bool kOnlineOrderMock = bool.fromEnvironment('ONLINE_MOCK');

/// The no-auth customer calls (PLAN 2.7). Failures are thrown as [ApiError]
/// with the server `code` (`ONLINE_ORDERING_OFF`, `ONLINE_ORDERING_CLOSED`,
/// `RATE_LIMITED`, `QUOTE_INVALID`).
abstract interface class OnlineOrderRepository {
  Future<OrderMenu> menu(String outletCode);

  Future<OrderQuote> quote(
    String outletCode, {
    required String mode,
    String? pincode,
    required List<Map<String, dynamic>> items,
  });

  /// Sends the OTP. Returns its lifetime in seconds.
  Future<int> otpStart(String outletCode, String phone);

  /// Returns the `orderToken` for [placeOrder].
  Future<String> otpVerify(String outletCode, String phone, String code);

  Future<OrderPlaced> placeOrder(String outletCode, String orderToken, PlaceOrderRequest request);

  Future<OrderTracking> tracking(String publicToken);

  Future<void> cancel(String publicToken);
}

final onlineOrderDioProvider = Provider<Dio>((ref) => Dio(BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    )));

class HttpOnlineOrderRepository implements OnlineOrderRepository {
  HttpOnlineOrderRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  String _base(String outletCode) => '/public/order/${Uri.encodeComponent(outletCode)}';

  @override
  Future<OrderMenu> menu(String outletCode) => _guard(() async {
        final r = await _dio.get<dynamic>(_base(outletCode));
        return OrderMenu.fromJson(_map(r.data));
      });

  @override
  Future<OrderQuote> quote(
    String outletCode, {
    required String mode,
    String? pincode,
    required List<Map<String, dynamic>> items,
  }) =>
      _guard(() async {
        final r = await _dio.post<dynamic>('${_base(outletCode)}/quote', data: {
          'mode': mode,
          if (pincode != null && pincode.isNotEmpty) 'pincode': pincode,
          'items': items,
        });
        return OrderQuote.fromJson(_map(r.data));
      });

  @override
  Future<int> otpStart(String outletCode, String phone) => _guard(() async {
        final r = await _dio.post<dynamic>('${_base(outletCode)}/otp/start', data: {'phone': phone});
        final ttl = _map(r.data)['ttlSec'];
        return ttl is num ? ttl.toInt() : 300;
      });

  @override
  Future<String> otpVerify(String outletCode, String phone, String code) => _guard(() async {
        final r = await _dio
            .post<dynamic>('${_base(outletCode)}/otp/verify', data: {'phone': phone, 'code': code});
        return '${_map(r.data)['orderToken'] ?? ''}';
      });

  @override
  Future<OrderPlaced> placeOrder(String outletCode, String orderToken, PlaceOrderRequest request) =>
      _guard(() async {
        final r = await _dio.post<dynamic>(
          _base(outletCode),
          data: request.toJson(),
          options: Options(headers: {'Authorization': 'Bearer $orderToken'}),
        );
        return OrderPlaced.fromJson(_map(r.data));
      });

  @override
  Future<OrderTracking> tracking(String publicToken) => _guard(() async {
        final r = await _dio.get<dynamic>('/public/order/s/${Uri.encodeComponent(publicToken)}');
        return OrderTracking.fromJson(_map(r.data));
      });

  @override
  Future<void> cancel(String publicToken) => _guard(() async {
        await _dio.post<dynamic>('/public/order/s/${Uri.encodeComponent(publicToken)}/cancel');
      });

  static Map<String, dynamic> _map(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
}

/// In-memory mock. Prices follow the exit test: 2 x Paneer Butter Masala
/// (340) = 680, packaging 20, delivery 40 under 1,000, GST 5 % of the sum.
class MockOnlineOrderRepository implements OnlineOrderRepository {
  MockOnlineOrderRepository({this.minOrder = 200, this.closed = false});

  final int minOrder;

  /// When true every menu says the outlet is closed.
  final bool closed;

  /// Pincodes the mock delivers to. Anything else gets the PINCODE error.
  final Set<String> servedPincodes = {'641004', '641001', '641002'};

  final Map<String, OrderTracking> _orders = {};
  final List<PlaceOrderRequest> placed = [];
  final List<String> otpPhones = [];
  int trackingCalls = 0;
  int quoteCalls = 0;
  int _seq = 0;

  OrderMenu _menu(String outletCode) => OrderMenu(
        outlet: const OrderOutlet(
          name: 'Pegs & Bottles',
          code: 'MAIN',
          phone: '+919876500010',
          address: 'RS Puram, Coimbatore',
        ),
        open: (closed || outletCode == 'CLOSED')
            ? const OrderOpen(open: false, reason: 'CLOSED', opensAt: '11:00')
            : const OrderOpen(open: true),
        minOrder: '$minOrder.00',
        deliveryFee: '40.00',
        freeDeliveryAbove: '1000.00',
        packaging: '20.00',
        prepMinutes: 20,
        deliveryMinutes: 30,
        slots: const ['ASAP', '19:30', '19:45', '20:00'],
        categories: const [
          OrderCategory(id: 'c-main', name: 'Main course', items: [
            OrderItem(
              productId: 'p-pbm',
              name: 'Paneer Butter Masala',
              description: 'Creamy tomato gravy',
              foodType: FoodType.veg,
              price: '340.00',
              modifierGroups: [
                OrderModGroup(id: 'g-spice', name: 'Spice level', min: 1, max: 1, options: [
                  OrderModOption(id: 'o-mild', name: 'Mild', price: '0.00'),
                  OrderModOption(id: 'o-hot', name: 'Hot', price: '0.00'),
                ]),
                OrderModGroup(id: 'g-extra', name: 'Extras', min: 0, max: 2, options: [
                  OrderModOption(id: 'o-cheese', name: 'Extra cheese', price: '30.00'),
                  OrderModOption(id: 'o-butter', name: 'Extra butter', price: '20.00'),
                  OrderModOption(id: 'o-naan', name: 'Butter naan', price: '45.00'),
                ]),
              ],
            ),
            OrderItem(
              productId: 'p-chk',
              name: 'Chicken Biryani',
              foodType: FoodType.nonVeg,
              price: '280.00',
              variants: [
                OrderVariant(variantId: 'v-half', name: 'Half', price: '280.00'),
                OrderVariant(variantId: 'v-full', name: 'Full', price: '480.00'),
              ],
            ),
            OrderItem(
              productId: 'p-dal',
              name: 'Dal Tadka',
              foodType: FoodType.veg,
              price: '180.00',
              available: false,
            ),
          ]),
          OrderCategory(id: 'c-start', name: 'Starters', items: [
            OrderItem(productId: 'p-egg', name: 'Egg Bhurji', foodType: FoodType.egg, price: '120.00'),
            OrderItem(productId: 'p-fries', name: 'French Fries', foodType: FoodType.veg, price: '90.00'),
          ]),
        ],
      );

  @override
  Future<OrderMenu> menu(String outletCode) async {
    if (outletCode == 'OFF') {
      throw const ApiError(status: 404, code: 'ONLINE_ORDERING_OFF', message: 'Ordering is off');
    }
    return _menu(outletCode);
  }

  num _price(OrderMenu m, Map<String, dynamic> line) {
    OrderItem? item;
    for (final c in m.categories) {
      for (final i in c.items) {
        if (i.productId == line['productId']) item = i;
      }
    }
    if (item == null) return 0;
    var unit = num.parse(item.price);
    for (final v in item.variants) {
      if (v.variantId == line['variantId']) unit = num.parse(v.price);
    }
    final ids = (line['modifierOptionIds'] as List?)?.cast<String>() ?? const <String>[];
    for (final g in item.modifierGroups) {
      for (final o in g.options) {
        if (ids.contains(o.id)) unit += num.parse(o.price);
      }
    }
    return unit * (line['qty'] as int);
  }

  @override
  Future<OrderQuote> quote(
    String outletCode, {
    required String mode,
    String? pincode,
    required List<Map<String, dynamic>> items,
  }) async {
    quoteCalls++;
    final m = _menu(outletCode);
    var sub = 0.0;
    final lineErrors = <OrderLineError>[];
    for (var i = 0; i < items.length; i++) {
      final id = items[i]['productId'];
      final unavailable = m.categories.any((c) => c.items.any((x) => x.productId == id && !x.available));
      if (unavailable) lineErrors.add(OrderLineError(index: i, code: 'ITEM_UNAVAILABLE'));
      sub += _price(m, items[i]).toDouble();
    }
    final delivery = mode == OrderModes.delivery;
    final packaging = items.isEmpty ? 0.0 : 20.0;
    final fee = delivery && sub < 1000 && items.isNotEmpty ? 40.0 : 0.0;
    final taxable = sub + packaging + fee;
    // Half-up to the paisa.
    final tax = (taxable * 5 + 0.5).floorToDouble() / 100;
    final errors = <String>[
      if (sub < minOrder) QuoteErrors.minOrder,
      if (delivery && pincode != null && pincode.isNotEmpty && !servedPincodes.contains(pincode))
        QuoteErrors.pincode,
    ];
    return OrderQuote(
      subtotal: sub.toStringAsFixed(2),
      packaging: packaging.toStringAsFixed(2),
      deliveryFee: fee.toStringAsFixed(2),
      tax: tax.toStringAsFixed(2),
      total: (taxable + tax).toStringAsFixed(2),
      errors: errors,
      lineErrors: lineErrors,
    );
  }

  @override
  Future<int> otpStart(String outletCode, String phone) async {
    if (phone == '9999999999') {
      throw const ApiError(status: 429, code: 'RATE_LIMITED', message: 'Too many tries');
    }
    otpPhones.add(phone);
    return 300;
  }

  @override
  Future<String> otpVerify(String outletCode, String phone, String code) async {
    if (code != '123456') {
      throw const ApiError(status: 400, code: 'OTP_INVALID', message: 'Wrong code');
    }
    return 'mock-order-token';
  }

  @override
  Future<OrderPlaced> placeOrder(String outletCode, String orderToken, PlaceOrderRequest request) async {
    final q = await quote(
      outletCode,
      mode: request.mode,
      pincode: request.pincode,
      items: request.items,
    );
    if (q.errors.isNotEmpty) {
      throw ApiError(
        status: 422,
        code: 'QUOTE_INVALID',
        message: 'Quote invalid',
        details: {'errors': q.errors},
      );
    }
    placed.add(request);
    _seq++;
    final token = 'mock-track-$_seq';
    final number = 'W-${(1000 + _seq).toString()}';
    final m = _menu(outletCode);
    _orders[token] = OrderTracking(
      displayNumber: number,
      status: TrackStatus.placed,
      delivery: request.mode == OrderModes.delivery,
      items: [
        for (final l in request.items)
          TrackItem(
            name: _name(m, '${l['productId']}'),
            qty: l['qty'] as int,
            total: _price(m, l).toStringAsFixed(2),
          ),
      ],
      totals: TrackTotals(
        subtotal: q.subtotal,
        packaging: q.packaging,
        deliveryFee: q.deliveryFee,
        tax: q.tax,
        total: q.total,
      ),
      outletName: m.outlet.name,
      outletPhone: m.outlet.phone,
    );
    return OrderPlaced(publicToken: token, displayNumber: number);
  }

  String _name(OrderMenu m, String id) {
    for (final c in m.categories) {
      for (final i in c.items) {
        if (i.productId == id) return i.name;
      }
    }
    return id;
  }

  /// Tests and the mock UI move an order along through this.
  void setTracking(String publicToken, OrderTracking tracking) => _orders[publicToken] = tracking;

  @override
  Future<OrderTracking> tracking(String publicToken) async {
    trackingCalls++;
    final o = _orders[publicToken];
    if (o == null) {
      throw const ApiError(status: 404, code: 'ORDER_NOT_FOUND', message: 'Not found');
    }
    return o;
  }

  @override
  Future<void> cancel(String publicToken) async {
    final o = await tracking(publicToken);
    _orders[publicToken] = OrderTracking(
      displayNumber: o.displayNumber,
      status: TrackStatus.cancelled,
      delivery: o.delivery,
      items: o.items,
      totals: o.totals,
      outletName: o.outletName,
      outletPhone: o.outletPhone,
      cancelReason: 'Cancelled by you',
    );
  }
}

final onlineOrderRepositoryProvider = Provider<OnlineOrderRepository>((ref) => kOnlineOrderMock
    ? MockOnlineOrderRepository()
    : HttpOnlineOrderRepository(ref.watch(onlineOrderDioProvider)));
