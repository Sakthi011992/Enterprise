import '../../../core/auth/api_error.dart';
import '../domain/online_rules.dart';
import 'online_models.dart';
import 'online_repository.dart';

/// Ids of the mock's channels.
const mockSwiggyId = 'ch-swg';
const mockZomatoId = 'ch-zom';
const mockOwnId = 'ch-own';

/// Ids of the mock's orders.
const mockOrderSwiggyNew = 'on-swg-new';
const mockOrderZomatoUnmatched = 'on-zom-new';
const mockOrderSwiggyPreparing = 'on-swg-prep';
const mockOrderOwnReady = 'on-own-ready';
const mockOrderOwnPickup = 'on-own-pickup';
const mockOrderSwiggySelfReady = 'on-swg-self';
const mockOrderOwnOut = 'on-own-out';
const mockOrderSwiggyDone = 'on-swg-done';

class _Rec {
  _Rec(this.detail);

  OnlineOrderDetail detail;
  OnlineOrderSummary get s => detail.summary;
}

class _Product {
  const _Product(this.id, this.name, this.category, this.price, this.foodType, {this.image = true});

  final String id;
  final String name;
  final String category;
  final int price; // whole rupees
  final String foodType;
  final bool image;
}

const _products = [
  _Product('p-biryani', 'Chicken Biryani', 'Mains', 380, 'NON_VEG'),
  _Product('p-paneer', 'Paneer Butter Masala', 'Mains', 340, 'VEG'),
  _Product('p-wings', 'Chicken Wings (8 pc)', 'Starters', 320, 'NON_VEG'),
  _Product('p-peanuts', 'Masala Peanuts', 'Starters', 120, 'VEG'),
  _Product('p-tikka', 'Paneer Tikka', 'Starters', 300, 'VEG'),
  _Product('p-brownie', 'Chocolate Brownie', 'Desserts', 180, 'EGG', image: false),
];

/// In-memory Online channels backend with the exit test's data: Swiggy and
/// Zomato on the Mock provider, own ordering, a Swiggy order waiting to be
/// accepted and a Zomato order with an unknown item. It enforces the server's
/// rules (needs attention, rider, tender) so the screens and tests behave as
/// against the real API. [calls] records every write as `verb:id[:detail]`.
class MockOnlineRepository implements OnlineRepository {
  MockOnlineRepository({DateTime? now, this.seedOrders = true}) : _now = now ?? DateTime(2026, 12, 7, 12) {
    _seed();
  }

  /// The instance of `--dart-define=ONLINE_MOCK=true`.
  static final MockOnlineRepository shared = MockOnlineRepository();

  final bool seedOrders;
  DateTime _now;

  /// Moves the mock's clock (tests).
  set now(DateTime v) => _now = v;

  final calls = <String>[];
  final _channels = <OnlineChannel>[];
  final _orders = <_Rec>[];
  final _overrides = <String, Map<String, String?>>{}; // channel -> item key -> override
  final _unlisted = <String, Set<String>>{};
  final _jobs = <SyncJob>[];
  final _settlements = <OnlineSettlement>[];
  final _credentials = <String, OnlineCredentials>{};
  var _orderSeq = 4830;
  var _jobSeq = 0;
  var _settleSeq = 0;
  var _webhookSeq = 1;

  /// Options the pickers need.
  var mockUsers = const [OnlineUserRef(id: 'u-1', label: 'Owner'), OnlineUserRef(id: 'u-2', label: 'Cashier Priya')];

  OnlineOrderSummary _summary({
    required String id,
    required String kind,
    required String number,
    required String status,
    String fulfilment = OnlineFulfilmentKinds.delivery,
    String deliveredBy = OnlineDeliveredByKinds.partner,
    String payment = OnlinePaymentModes.prepaidPlatform,
    String customer = 'Anita',
    String total = '1195.00',
    int items = 3,
    bool attention = false,
    int secondsLeft = 0,
    String? rider,
    String? orderId,
  }) =>
      OnlineOrderSummary(
        id: id,
        kind: kind,
        displayNumber: number,
        status: status,
        fulfilment: fulfilment,
        deliveredBy: deliveredBy,
        paymentMode: payment,
        customerName: customer,
        total: total,
        itemsCount: items,
        needsAttention: attention,
        createdAt: _now.subtract(const Duration(minutes: 1)),
        secondsLeftToAccept: secondsLeft,
        riderStatus: rider,
        orderId: orderId,
        receivedAt: _now,
      );

  void _seed() {
    _channels.addAll([
      const OnlineChannel(
        id: mockSwiggyId,
        kind: ChannelKinds.swiggy,
        enabled: true,
        storeRefId: 'MAIN',
        priceMarkupPercent: '10.00',
        priceRounding: 'NEAREST_5',
      ),
      const OnlineChannel(id: mockZomatoId, kind: ChannelKinds.zomato, enabled: true, storeRefId: 'MAIN'),
      OnlineChannel(
        id: mockOwnId,
        kind: ChannelKinds.own,
        provider: ChannelProviders.none,
        enabled: true,
        pickupEnabled: true,
        deliveryEnabled: true,
        deliveryPincodes: const ['641002', '641004'],
        deliveryFee: '40.00',
        freeDeliveryAbove: '1000.00',
        minOrder: '200.00',
        packagingCharge: '20.00',
        deliveryMinutes: 30,
        hours: [for (var d = 0; d < 7; d++) OpeningHour(day: d, open: '11:00', close: '23:30')],
      ),
    ]);
    _credentials[ChannelProviders.urbanpiper] = const OnlineCredentials(
      provider: ChannelProviders.urbanpiper,
      username: 'biz-main',
      bizId: '1234',
      hasApiKey: true,
      webhookUrl: 'https://api.example.com/webhooks/channels/urbanpiper/abc123',
    );
    _jobs.add(SyncJob(
      id: 'job-failed',
      kind: 'ITEM_TOGGLE',
      status: SyncStatus.failed,
      attempts: 5,
      lastError: 'Swiggy: 503 Service Unavailable',
      createdAt: _now.subtract(const Duration(hours: 1)),
    ));
    _jobs.add(SyncJob(
      id: 'job-sent',
      kind: 'MENU_PUBLISH',
      status: SyncStatus.sent,
      attempts: 1,
      createdAt: _now.subtract(const Duration(hours: 2)),
    ));
    if (!seedOrders) return;

    OnlineLine line(String ref, String name, int qty, String unit, {String? reason}) => OnlineLine(
          ref: ref,
          productId: reason == null ? ref : null,
          name: name,
          qty: qty,
          unitPrice: unit,
          total: paiseText(qty * (paise(unit) ?? 0)),
          unmatchedReason: reason,
        );
    OnlineOrderDetail detail(OnlineOrderSummary s, List<OnlineLine> lines, {String? instructions, String? phone, String? otp}) =>
        OnlineOrderDetail(
          summary: s,
          lines: lines,
          instructions: instructions,
          customerPhone: phone ?? '98xxxxxx10',
          address: s.isPickup ? null : '12 Race Course Road, Coimbatore, 641002',
          packaging: '30.00',
          discount: '50.00',
          subtotal: '1215.00',
          otp: otp,
          ecoTax: !s.isOwn,
          events: [OnlineOrderEvent(kind: 'PLACED', toStatus: OnlineStatus.placed, createdAt: _now)],
        );

    _orders.addAll([
      _Rec(detail(
        _summary(id: mockOrderSwiggyNew, kind: ChannelKinds.swiggy, number: 'SWG-4821', status: OnlineStatus.placed, secondsLeft: 125),
        [
          line('p-biryani', 'Chicken Biryani', 2, '420.00'),
          line('p-paneer', 'Paneer Butter Masala', 1, '375.00'),
        ],
        instructions: 'less spicy',
        otp: '4821',
      )),
      _Rec(detail(
        _summary(
          id: mockOrderZomatoUnmatched,
          kind: ChannelKinds.zomato,
          number: 'ZOM-7712',
          status: OnlineStatus.placed,
          total: '320.00',
          items: 1,
          attention: true,
          secondsLeft: 40,
          customer: 'Ravi',
        ),
        [line('zz-unknown', 'Garlic Naan Combo', 1, '320.00', reason: 'UNKNOWN_ITEM')],
      )),
      _Rec(detail(
        _summary(
          id: mockOrderSwiggyPreparing,
          kind: ChannelKinds.swiggy,
          number: 'SWG-4799',
          status: OnlineStatus.acknowledged,
          total: '640.00',
          items: 2,
          orderId: 'ord-1',
        ),
        [line('p-wings', 'Chicken Wings (8 pc)', 2, '350.00')],
      )),
      _Rec(detail(
        _summary(
          id: mockOrderOwnReady,
          kind: ChannelKinds.own,
          number: 'W-0012',
          status: OnlineStatus.foodReady,
          deliveredBy: OnlineDeliveredByKinds.self,
          payment: OnlinePaymentModes.cashOnDelivery,
          total: '777.00',
          items: 2,
          orderId: 'ord-2',
        ),
        [line('p-paneer', 'Paneer Butter Masala', 2, '340.00')],
      )),
      _Rec(detail(
        _summary(
          id: mockOrderOwnPickup,
          kind: ChannelKinds.own,
          number: 'W-0013',
          status: OnlineStatus.foodReady,
          fulfilment: OnlineFulfilmentKinds.pickup,
          deliveredBy: OnlineDeliveredByKinds.self,
          payment: OnlinePaymentModes.payAtPickup,
          total: '350.00',
          items: 1,
          orderId: 'ord-3',
        ),
        [line('p-tikka', 'Paneer Tikka', 1, '300.00')],
      )),
      _Rec(detail(
        _summary(
          id: mockOrderSwiggySelfReady,
          kind: ChannelKinds.swiggy,
          number: 'SWG-4803',
          status: OnlineStatus.foodReady,
          deliveredBy: OnlineDeliveredByKinds.self,
          total: '420.00',
          items: 1,
          orderId: 'ord-4',
        ),
        [line('p-biryani', 'Chicken Biryani', 1, '420.00')],
      )),
      _Rec(detail(
        _summary(
          id: mockOrderOwnOut,
          kind: ChannelKinds.own,
          number: 'W-0011',
          status: OnlineStatus.dispatched,
          deliveredBy: OnlineDeliveredByKinds.self,
          payment: OnlinePaymentModes.upiOnDelivery,
          total: '420.00',
          items: 1,
          orderId: 'ord-5',
        ),
        [line('p-biryani', 'Chicken Biryani', 1, '380.00')],
      )),
      _Rec(detail(
        _summary(
          id: mockOrderSwiggyDone,
          kind: ChannelKinds.swiggy,
          number: 'SWG-4790',
          status: OnlineStatus.completed,
          total: '900.00',
          items: 2,
          orderId: 'ord-6',
        ),
        [line('p-biryani', 'Chicken Biryani', 2, '420.00')],
      )),
    ]);
  }

  // --- helpers ----------------------------------------------------------------

  _Rec _rec(String id) => _orders.firstWhere(
        (o) => o.s.id == id,
        orElse: () => throw const ApiError(status: 404, code: 'ONLINE_ORDER_NOT_FOUND', message: 'Order not found'),
      );

  int _channelIndex(String id) {
    final i = _channels.indexWhere((c) => c.id == id);
    if (i < 0) throw const ApiError(status: 404, code: 'CHANNEL_NOT_FOUND', message: 'Channel not found');
    return i;
  }

  void _setStatus(_Rec r, String status, {String? message, String? rider, String? riderName, String? riderPhone}) {
    final old = r.s;
    final s = OnlineOrderSummary(
      id: old.id,
      kind: old.kind,
      displayNumber: old.displayNumber,
      status: status,
      fulfilment: old.fulfilment,
      deliveredBy: old.deliveredBy,
      paymentMode: old.paymentMode,
      customerName: old.customerName,
      total: old.total,
      itemsCount: old.itemsCount,
      needsAttention: old.needsAttention,
      createdAt: old.createdAt,
      secondsLeftToAccept: 0,
      readyBy: old.readyBy,
      riderStatus: rider ?? old.riderStatus,
      orderId: old.orderId ?? (status == OnlineStatus.acknowledged ? 'ord-${_orders.indexOf(r) + 1}' : null),
      receivedAt: _now,
    );
    final d = r.detail;
    r.detail = OnlineOrderDetail(
      summary: s,
      lines: d.lines,
      address: d.address,
      instructions: d.instructions,
      customerPhone: d.customerPhone,
      packaging: d.packaging,
      deliveryFee: d.deliveryFee,
      discount: d.discount,
      platformDiscount: d.platformDiscount,
      tax: d.tax,
      subtotal: d.subtotal,
      otp: d.otp,
      riderName: riderName ?? d.riderName,
      riderPhone: riderPhone ?? d.riderPhone,
      ecoTax: d.ecoTax,
      events: [
        ...d.events,
        OnlineOrderEvent(kind: 'STATUS', fromStatus: old.status, toStatus: status, message: message, createdAt: _now),
      ],
    );
  }

  void _addJob(String kind, {String? orderNumber, String status = SyncStatus.sent}) {
    _jobs.insert(
      0,
      SyncJob(id: 'job-${++_jobSeq}', kind: kind, status: status, attempts: 1, createdAt: _now, orderNumber: orderNumber),
    );
  }

  void _requireState(_Rec r, String expected) {
    if (r.s.status != expected) {
      throw ApiError(status: 409, code: 'ONLINE_INVALID_TRANSITION', message: 'Not allowed from ${r.s.status}');
    }
  }

  // --- channels and credentials -----------------------------------------------

  @override
  Future<List<OnlineChannel>> channels() async => List.of(_channels);

  @override
  Future<OnlineChannel> createChannel({required String kind, required String provider}) async {
    calls.add('create-channel:$kind:$provider');
    if (_channels.any((c) => c.kind == kind)) {
      throw const ApiError(status: 409, code: 'CHANNEL_EXISTS', message: 'Channel exists');
    }
    final c = OnlineChannel(id: 'ch-${kind.toLowerCase()}', kind: kind, provider: provider);
    _channels.add(c);
    return c;
  }

  @override
  Future<OnlineChannel> updateChannel(String id, Map<String, dynamic> patch) async {
    calls.add('update-channel:$id');
    lastPatch = Map.of(patch);
    final i = _channelIndex(id);
    final c = _channels[i];
    if (patch['autoAccept'] == true && (patch['autoAcceptUserId'] ?? c.autoAcceptUserId) == null) {
      throw const ApiError(status: 400, code: 'AUTO_ACCEPT_USER_REQUIRED', message: 'Pick a cashier');
    }
    List<String> pins() => [for (final p in (patch['deliveryPincodes'] as List? ?? c.deliveryPincodes)) p.toString()];
    _channels[i] = OnlineChannel(
      id: c.id,
      kind: c.kind,
      provider: (patch['provider'] ?? c.provider) as String,
      enabled: (patch['enabled'] ?? c.enabled) as bool,
      storeRefId: patch.containsKey('storeRefId') ? patch['storeRefId'] as String? : c.storeRefId,
      autoAccept: (patch['autoAccept'] ?? c.autoAccept) as bool,
      autoAcceptUserId: patch.containsKey('autoAcceptUserId') ? patch['autoAcceptUserId'] as String? : c.autoAcceptUserId,
      acceptWithinSec: (patch['acceptWithinSec'] ?? c.acceptWithinSec) as int,
      prepMinutes: (patch['prepMinutes'] ?? c.prepMinutes) as int,
      autoReadyOnBump: (patch['autoReadyOnBump'] ?? c.autoReadyOnBump) as bool,
      priceMarkupPercent: (patch['priceMarkupPercent'] ?? c.priceMarkupPercent) as String,
      priceRounding: (patch['priceRounding'] ?? c.priceRounding) as String,
      hours: patch.containsKey('hours')
          ? [for (final h in (patch['hours'] as List? ?? const [])) OpeningHour.fromJson(Map<String, dynamic>.from(h as Map))]
          : c.hours,
      pausedUntil: c.pausedUntil,
      pickupEnabled: (patch['pickupEnabled'] ?? c.pickupEnabled) as bool,
      deliveryEnabled: (patch['deliveryEnabled'] ?? c.deliveryEnabled) as bool,
      deliveryPincodes: pins(),
      deliveryFee: (patch['deliveryFee'] ?? c.deliveryFee) as String,
      freeDeliveryAbove: patch.containsKey('freeDeliveryAbove') ? patch['freeDeliveryAbove'] as String? : c.freeDeliveryAbove,
      minOrder: (patch['minOrder'] ?? c.minOrder) as String,
      packagingCharge: (patch['packagingCharge'] ?? c.packagingCharge) as String,
      deliveryMinutes: (patch['deliveryMinutes'] ?? c.deliveryMinutes) as int,
      scheduleDays: (patch['scheduleDays'] ?? c.scheduleDays) as int,
      lastMenuPublishAt: c.lastMenuPublishAt,
    );
    return _channels[i];
  }

  /// The body of the last [updateChannel] call (tests).
  Map<String, dynamic>? lastPatch;

  @override
  Future<void> pause(String id, int minutes) async {
    calls.add('pause:$id:$minutes');
    final i = _channelIndex(id);
    final c = _channels[i];
    _channels[i] = OnlineChannel(
      id: c.id,
      kind: c.kind,
      provider: c.provider,
      enabled: c.enabled,
      storeRefId: c.storeRefId,
      pausedUntil: _now.add(Duration(minutes: minutes)),
      priceMarkupPercent: c.priceMarkupPercent,
      priceRounding: c.priceRounding,
    );
    _addJob('STORE_TOGGLE');
  }

  @override
  Future<void> resume(String id) async {
    calls.add('resume:$id');
    final i = _channelIndex(id);
    final c = _channels[i];
    _channels[i] = OnlineChannel(
      id: c.id,
      kind: c.kind,
      provider: c.provider,
      enabled: c.enabled,
      storeRefId: c.storeRefId,
      priceMarkupPercent: c.priceMarkupPercent,
      priceRounding: c.priceRounding,
    );
  }

  @override
  Future<OnlineCredentials> credentials(String provider) async =>
      _credentials[provider] ?? OnlineCredentials(provider: provider, webhookUrl: 'https://api.example.com/webhooks/channels/$provider/new');

  /// The last `saveCredentials` arguments (tests).
  ({String? username, String? apiKey, String? bizId})? lastCredentials;

  @override
  Future<OnlineCredentials> saveCredentials(String provider, {String? username, String? apiKey, String? bizId}) async {
    calls.add('save-credentials:$provider');
    lastCredentials = (username: username, apiKey: apiKey, bizId: bizId);
    final old = await credentials(provider);
    final next = OnlineCredentials(
      provider: provider,
      username: username,
      bizId: bizId,
      hasApiKey: old.hasApiKey || (apiKey != null && apiKey.isNotEmpty),
      webhookUrl: old.webhookUrl,
    );
    _credentials[provider] = next;
    return next;
  }

  @override
  Future<OnlineCredentials> rotateWebhook(String provider) async {
    calls.add('rotate:$provider');
    final old = await credentials(provider);
    final next = OnlineCredentials(
      provider: provider,
      username: old.username,
      bizId: old.bizId,
      hasApiKey: old.hasApiKey,
      webhookUrl: 'https://api.example.com/webhooks/channels/urbanpiper/rotated${_webhookSeq++}',
    );
    _credentials[provider] = next;
    return next;
  }

  @override
  Future<List<OnlineUserRef>> users() async => mockUsers;

  // --- orders -------------------------------------------------------------------

  @override
  Future<List<OnlineOrderSummary>> orders({String? status, String? from, String? to, String? kind}) async => [
        for (final o in _orders.reversed)
          if ((status == null || status.isEmpty || o.s.status == status) && (kind == null || kind.isEmpty || o.s.kind == kind)) o.s,
      ];

  @override
  Future<OnlineOrderDetail> order(String id) async => _rec(id).detail;

  @override
  Future<OnlineAlerts> alerts() async {
    final placed = [for (final o in _orders) if (o.s.status == OnlineStatus.placed) o.s];
    var oldest = 0;
    for (final s in placed) {
      if (oldest == 0 || s.secondsLeftToAccept < oldest) oldest = s.secondsLeftToAccept;
    }
    return OnlineAlerts(
      placed: placed.length,
      oldestSecondsLeft: oldest,
      needsAttention: placed.where((s) => s.needsAttention).length,
      receivedAt: _now,
    );
  }

  @override
  Future<void> mapLine(String id, {required int index, required String productId, String? variantId}) async {
    calls.add('map:$id:$index:$productId${variantId == null ? '' : ':$variantId'}');
    final r = _rec(id);
    final d = r.detail;
    final lines = [...d.lines];
    final l = lines[index];
    lines[index] = OnlineLine(
      ref: l.ref,
      productId: productId,
      variantId: variantId,
      name: l.name,
      qty: l.qty,
      unitPrice: l.unitPrice,
      total: l.total,
    );
    final attention = lines.any((x) => x.unmatched);
    final s = d.summary;
    r.detail = OnlineOrderDetail(
      summary: OnlineOrderSummary(
        id: s.id,
        kind: s.kind,
        displayNumber: s.displayNumber,
        status: s.status,
        fulfilment: s.fulfilment,
        deliveredBy: s.deliveredBy,
        paymentMode: s.paymentMode,
        customerName: s.customerName,
        total: s.total,
        itemsCount: s.itemsCount,
        needsAttention: attention,
        createdAt: s.createdAt,
        secondsLeftToAccept: s.secondsLeftToAccept,
        receivedAt: s.receivedAt,
      ),
      lines: lines,
      instructions: d.instructions,
      customerPhone: d.customerPhone,
      address: d.address,
      events: d.events,
      ecoTax: d.ecoTax,
    );
  }

  @override
  Future<void> accept(String id, {int? prepMinutes}) async {
    calls.add('accept:$id:${prepMinutes ?? ''}');
    final r = _rec(id);
    _requireState(r, OnlineStatus.placed);
    if (r.s.needsAttention) {
      throw const ApiError(status: 409, code: 'ORDER_NEEDS_ATTENTION', message: 'Map every item first');
    }
    _setStatus(r, OnlineStatus.acknowledged, message: prepMinutes == null ? null : 'Prep $prepMinutes min');
    _addJob('ORDER_STATUS', orderNumber: r.s.displayNumber);
  }

  @override
  Future<void> reject(String id, {required String reasonCode, String? message}) async {
    calls.add('reject:$id:$reasonCode');
    final r = _rec(id);
    _requireState(r, OnlineStatus.placed);
    _setStatus(r, OnlineStatus.cancelled, message: reasonCode);
    _addJob('ORDER_STATUS', orderNumber: r.s.displayNumber);
  }

  @override
  Future<void> ready(String id) async {
    calls.add('ready:$id');
    final r = _rec(id);
    _requireState(r, OnlineStatus.acknowledged);
    _setStatus(r, OnlineStatus.foodReady);
  }

  @override
  Future<void> dispatch(String id, {String? riderName, String? riderPhone}) async {
    calls.add('dispatch:$id:${riderName ?? ''}:${riderPhone ?? ''}');
    final r = _rec(id);
    _requireState(r, OnlineStatus.foodReady);
    final self = r.s.isOwn || r.s.isSelfDelivered;
    if (self && ((riderName ?? '').trim().isEmpty || (riderPhone ?? '').trim().isEmpty)) {
      throw const ApiError(status: 400, code: 'RIDER_REQUIRED', message: 'Rider name and phone are required');
    }
    _setStatus(r, OnlineStatus.dispatched, riderName: riderName, riderPhone: riderPhone);
  }

  @override
  Future<void> complete(String id, {String? tender}) async {
    calls.add('complete:$id:${tender ?? ''}');
    final r = _rec(id);
    if (r.s.status != OnlineStatus.dispatched && !(r.s.status == OnlineStatus.foodReady && r.s.isPickup)) {
      throw ApiError(status: 409, code: 'ONLINE_INVALID_TRANSITION', message: 'Not allowed from ${r.s.status}');
    }
    if (r.s.isOwn && tender == null) {
      throw const ApiError(status: 400, code: 'TENDER_REQUIRED', message: 'Pick how it was paid');
    }
    _setStatus(r, OnlineStatus.completed);
  }

  @override
  Future<void> cancel(String id, {required String reasonCode, String? message}) async {
    calls.add('cancel:$id:$reasonCode');
    final r = _rec(id);
    if (OnlineStatus.isDone(r.s.status) || r.s.status == OnlineStatus.placed) {
      throw ApiError(status: 409, code: 'ONLINE_INVALID_TRANSITION', message: 'Not allowed from ${r.s.status}');
    }
    _setStatus(r, OnlineStatus.cancelled, message: reasonCode);
  }

  @override
  Future<List<OnlineProductRef>> products() async => [
        for (final p in _products) OnlineProductRef(id: p.id, name: p.name),
      ];

  // --- simulator ----------------------------------------------------------------

  @override
  Future<void> simulateOrder(SimulateOrderInput input) async {
    final i = _channelIndex(input.channelId);
    final c = _channels[i];
    if (c.provider != ChannelProviders.mock) {
      throw const ApiError(status: 403, code: 'SIMULATOR_DISABLED', message: 'The simulator needs the Mock provider');
    }
    calls.add('simulate-order:${c.kind}:${input.items == null ? 'default' : input.items!.map((e) => e.ref).join(',')}');
    final unknown = input.items != null;
    final n = _orderSeq++;
    final prefix = c.kind == ChannelKinds.swiggy ? 'SWG' : 'ZOM';
    final lines = unknown
        ? [
            for (final it in input.items!)
              OnlineLine(
                ref: it.ref,
                name: it.ref,
                qty: it.qty,
                unitPrice: it.price ?? '100.00',
                total: paiseText(it.qty * (paise(it.price ?? '100.00') ?? 0)),
                unmatchedReason: 'UNKNOWN_ITEM',
              ),
          ]
        : [
            const OnlineLine(ref: 'p-biryani', productId: 'p-biryani', name: 'Chicken Biryani', qty: 2, unitPrice: '420.00', total: '840.00'),
            const OnlineLine(ref: 'p-paneer', productId: 'p-paneer', name: 'Paneer Butter Masala', qty: 1, unitPrice: '375.00', total: '375.00'),
          ];
    final s = _summary(
      id: 'on-sim-$n',
      kind: c.kind,
      number: '$prefix-$n',
      status: OnlineStatus.placed,
      total: unknown ? '100.00' : '1195.00',
      items: lines.fold<int>(0, (a, l) => a + l.qty),
      attention: unknown,
      secondsLeft: c.acceptWithinSec,
      deliveredBy: input.deliveredBy ?? OnlineDeliveredByKinds.partner,
    );
    _orders.add(_Rec(OnlineOrderDetail(
      summary: s,
      lines: lines,
      instructions: input.instructions ?? (unknown ? null : 'less spicy'),
      customerPhone: '98xxxxxx10',
      address: '12 Race Course Road, Coimbatore, 641002',
      ecoTax: true,
      events: [OnlineOrderEvent(kind: 'PLACED', toStatus: OnlineStatus.placed, createdAt: _now)],
    )));
  }

  @override
  Future<void> simulateStatus(String onlineOrderId, {required String status, String? riderStatus, String? riderName}) async {
    calls.add('simulate-status:$onlineOrderId:$status');
    final r = _rec(onlineOrderId);
    switch (status) {
      case 'Dispatched':
        _setStatus(r, OnlineStatus.dispatched, rider: riderStatus, riderName: riderName);
      case 'Completed':
        _setStatus(r, OnlineStatus.completed);
      default:
        _setStatus(r, OnlineStatus.cancelled, message: status);
    }
  }

  // --- channel menu and sync log --------------------------------------------------

  int _channelPrice(int outlet, OnlineChannel c, String? override) {
    if (override != null) return paise(override) ?? outlet * 100;
    final markup = double.tryParse(c.priceMarkupPercent) ?? 0;
    final raw = outlet * (1 + markup / 100);
    final step = switch (c.priceRounding) {
      'NEAREST_1' => 1,
      'NEAREST_5' => 5,
      'NEAREST_10' => 10,
      _ => 0,
    };
    final rounded = step == 0 ? raw : (raw / step).round() * step;
    return (rounded * 100).round();
  }

  @override
  Future<ChannelMenu> menu(String channelId) async {
    final c = _channels[_channelIndex(channelId)];
    final overrides = _overrides[channelId] ?? const {};
    final unlisted = _unlisted[channelId] ?? const {};
    final items = [
      for (final p in _products)
        ChannelMenuItem(
          productId: p.id,
          name: p.name,
          category: p.category,
          outletPrice: '${p.price}.00',
          channelPrice: paiseText(_channelPrice(p.price, c, overrides['${p.id}:'])),
          override: overrides['${p.id}:'],
          listed: !unlisted.contains('${p.id}:'),
          foodType: p.foodType,
          hasImage: p.image,
          problems: [if (!p.image) MenuProblems.noImage],
        ),
    ];
    return ChannelMenu(
      items: items,
      listed: items.where((i) => i.listed).length,
      problems: items.where((i) => i.problems.isNotEmpty).length,
    );
  }

  @override
  Future<void> saveMenu(String channelId, List<ChannelMenuChange> changes) async {
    calls.add('save-menu:$channelId:${changes.length}');
    lastMenuChanges = [for (final c in changes) c.toJson()];
    final overrides = _overrides.putIfAbsent(channelId, () => {});
    final unlisted = _unlisted.putIfAbsent(channelId, () => {});
    for (final c in changes) {
      final key = '${c.productId}:${c.variantId}';
      if (c.clearPrice) overrides.remove(key);
      if (c.price != null) overrides[key] = c.price;
      if (c.listed != null) {
        if (c.listed!) {
          unlisted.remove(key);
        } else {
          unlisted.add(key);
        }
      }
    }
  }

  /// The JSON of the last [saveMenu] call (tests).
  List<Map<String, dynamic>>? lastMenuChanges;

  @override
  Future<void> publish(String channelId, {bool force = false}) async {
    calls.add('publish:$channelId:$force');
    final menu = await this.menu(channelId);
    final bad = [for (final i in menu.items) if (i.listed && i.problems.isNotEmpty) i];
    if (bad.isNotEmpty && !force) {
      throw ApiError(
        status: 409,
        code: 'MENU_HAS_PROBLEMS',
        message: 'Some items have problems',
        details: {
          'items': [
            for (final i in bad) {'productId': i.productId, 'name': i.name, 'problems': i.problems},
          ],
        },
      );
    }
    _addJob('MENU_PUBLISH');
  }

  @override
  Future<List<SyncJob>> syncJobs({String? channelId, String? status, String? from}) async => [
        for (final j in _jobs)
          if (status == null || status.isEmpty || j.status == status) j,
      ];

  @override
  Future<void> retryJob(String id) async {
    calls.add('retry:$id');
    final i = _jobs.indexWhere((j) => j.id == id);
    if (i < 0) throw const ApiError(status: 404, code: 'SYNC_JOB_NOT_FOUND', message: 'Job not found');
    final j = _jobs[i];
    _jobs[i] = SyncJob(
      id: j.id,
      kind: j.kind,
      status: SyncStatus.pending,
      attempts: j.attempts,
      createdAt: j.createdAt,
      orderNumber: j.orderNumber,
    );
  }

  // --- settlements and report -----------------------------------------------------

  @override
  Future<List<OnlineSettlement>> settlements({String? channelId, String? status}) async => [
        for (final s in _settlements.reversed)
          if ((channelId == null || channelId.isEmpty || s.channelId == channelId) && (status == null || status.isEmpty || s.status == status)) s,
      ];

  @override
  Future<SettlementPreview> previewSettlement({required String channelId, required String periodFrom, required String periodTo}) async {
    calls.add('preview:$channelId:$periodFrom:$periodTo');
    final c = _channels[_channelIndex(channelId)];
    if (c.kind == ChannelKinds.swiggy) {
      return SettlementPreview(
        ordersCount: 1,
        expected: '1195.00',
        orders: [SettlementPreviewOrder(displayNumber: 'SWG-4821', completedAt: _now, total: '1195.00')],
      );
    }
    return const SettlementPreview();
  }

  OnlineSettlement _build(String id, String number, SettlementInput i, String status, SettlementPreview p) {
    final diff = settlementDifferencePaise(
      expected: paiseOrZero(p.expected),
      commission: paiseOrZero(i.commission),
      commissionGst: paiseOrZero(i.commissionGst),
      tds: paiseOrZero(i.tds),
      otherDeductions: paiseOrZero(i.otherDeductions),
      adjustments: paiseOrZero(i.adjustments),
      payout: paiseOrZero(i.payout),
    );
    return OnlineSettlement(
      id: id,
      channelId: i.channelId,
      number: number,
      periodFrom: i.periodFrom,
      periodTo: i.periodTo,
      payoutDate: i.payoutDate,
      reference: i.reference,
      ordersCount: p.ordersCount,
      expected: p.expected,
      commission: i.commission,
      commissionGst: i.commissionGst,
      tds: i.tds,
      otherDeductions: i.otherDeductions,
      otherNote: i.otherNote,
      adjustments: i.adjustments,
      payout: i.payout,
      difference: paiseText(diff),
      status: status,
    );
  }

  /// The last settlement body sent (tests).
  Map<String, dynamic>? lastSettlementBody;

  @override
  Future<OnlineSettlement> createSettlement(SettlementInput input) async {
    calls.add('create-settlement:${input.channelId}');
    lastSettlementBody = input.toJson();
    for (final s in _settlements) {
      if (s.channelId == input.channelId &&
          s.status != SettlementStatuses.voided &&
          s.periodFrom.compareTo(input.periodTo) <= 0 &&
          s.periodTo.compareTo(input.periodFrom) >= 0) {
        throw const ApiError(status: 409, code: 'SETTLEMENT_OVERLAP', message: 'Overlaps another settlement');
      }
    }
    final p = await previewSettlement(channelId: input.channelId, periodFrom: input.periodFrom, periodTo: input.periodTo);
    final n = ++_settleSeq;
    final s = _build('st-$n', 'AST-${n.toString().padLeft(4, '0')}', input, SettlementStatuses.draft, p);
    _settlements.add(s);
    return s;
  }

  @override
  Future<OnlineSettlement> updateSettlement(String id, SettlementInput input) async {
    calls.add('update-settlement:$id');
    final i = _settlements.indexWhere((s) => s.id == id);
    final p = await previewSettlement(channelId: input.channelId, periodFrom: input.periodFrom, periodTo: input.periodTo);
    _settlements[i] = _build(id, _settlements[i].number, input, _settlements[i].status, p);
    return _settlements[i];
  }

  OnlineSettlement _withStatus(String id, String status) {
    final i = _settlements.indexWhere((s) => s.id == id);
    final s = _settlements[i];
    _settlements[i] = OnlineSettlement(
      id: s.id,
      channelId: s.channelId,
      number: s.number,
      periodFrom: s.periodFrom,
      periodTo: s.periodTo,
      payoutDate: s.payoutDate,
      reference: s.reference,
      ordersCount: s.ordersCount,
      expected: s.expected,
      commission: s.commission,
      commissionGst: s.commissionGst,
      tds: s.tds,
      otherDeductions: s.otherDeductions,
      otherNote: s.otherNote,
      adjustments: s.adjustments,
      payout: s.payout,
      difference: s.difference,
      status: status,
    );
    return _settlements[i];
  }

  @override
  Future<OnlineSettlement> postSettlement(String id) async {
    calls.add('post-settlement:$id');
    return _withStatus(id, SettlementStatuses.posted);
  }

  @override
  Future<OnlineSettlement> voidSettlement(String id) async {
    calls.add('void-settlement:$id');
    return _withStatus(id, SettlementStatuses.voided);
  }

  @override
  Future<ChannelsReport> channelsReport({required String from, required String to}) async => const ChannelsReport(
        rows: [
          ChannelReportRow(channel: 'SWIGGY', orders: 1, net: '1195.00', avg: '1195.00', commission: '263.00', deductions: '59.34', commissionPercent: '22.0', realisationPercent: '73.0'),
          ChannelReportRow(channel: 'OWN', orders: 1, net: '777.00', avg: '777.00'),
          ChannelReportRow(channel: 'POS', orders: 12, net: '9800.00', avg: '816.67', cancelled: 1, cancelledValue: '250.00'),
        ],
        totals: ChannelReportRow(channel: 'TOTAL', orders: 14, net: '11772.00', avg: '840.86'),
      );
}
