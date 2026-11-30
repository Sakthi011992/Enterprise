import '../../../core/auth/api_error.dart';
import '../../pos/data/pos_models.dart';
import '../domain/crm_rules.dart';
import 'crm_models.dart';
import 'crm_repository.dart';

/// In-memory CRM API with the design board's customers (Vikram S Gold,
/// Anita P Silver, Rahul S Member and an erased profile). Used by
/// `--dart-define=CRM_MOCK=true` and by widget tests. It records what the
/// screens sent so tests can check it.
class MockCrmRepository implements CrmRepository {
  MockCrmRepository({
    DateTime? now,
    List<CrmCustomer>? customers,
    Map<String, String>? phones,
    CrmConfig? config,
    this.loyalty = const OrderLoyalty(),
    this.deposit = const ReservationDeposit(),
    this.unconfirmed = 1,
  }) {
    _now = now ?? DateTime.now();
    // Copies: the screens replace rows, so the lists must be growable.
    _customers = List.of(customers ?? demoCustomers(_now));
    _phones = Map.of(phones ?? demoPhones);
    _config = config ?? const CrmConfig();
    _seq = 100;
  }

  late DateTime _now;
  late List<CrmCustomer> _customers;

  /// Full E.164 phones, which the API never returns. Keyed by customer id.
  late Map<String, String> _phones;
  late CrmConfig _config;
  late int _seq;

  /// Answer of [orderLoyalty] and [reservationDeposit].
  OrderLoyalty loyalty;
  ReservationDeposit deposit;
  int unconfirmed;

  /// What the screens asked for, in order, for example `adjust:c-vikram:100`.
  final List<String> log = [];
  CrmCustomerInput? lastCreate;
  CrmCustomerInput? lastUpdate;
  CrmCustomerQuery? lastQuery;
  String? lastImportText;
  ({String orderId, String? customerId})? lastOrderCustomer;
  ({String id, int points, String reason})? lastAdjust;

  /// Customer ids the POS chip attached, by order id.
  final Map<String, String?> orderCustomers = {};

  /// When set, the next call throws it once (to test error messages).
  Object? failNext;

  static const demoPhones = {
    'c-vikram': '+919876547720',
    'c-anita': '+919845073302',
    'c-rahul': '+919812341184',
  };

  static List<CrmCustomer> demoCustomers(DateTime now) => [
        CrmCustomer(
          id: 'c-vikram',
          name: 'Vikram S',
          phoneMasked: '98•••••20',
          birthday: '2000-12-14',
          notes: 'Single malt neat · rooftop · bottle locker',
          tier: const CrmTierRef(key: CrmTierKeys.gold, name: 'Gold'),
          pointsBalance: 4820,
          visits: 38,
          lifetimeSpend: '214600.00',
          lastVisitAt: now,
          consent: const CrmConsent(whatsapp: true, email: true),
          source: 'STAFF',
          createdAt: now.subtract(const Duration(days: 400)),
        ),
        CrmCustomer(
          id: 'c-anita',
          name: 'Anita P',
          phoneMasked: '98•••••02',
          birthday: '2000-11-22',
          tier: const CrmTierRef(key: CrmTierKeys.silver, name: 'Silver'),
          pointsBalance: 1240,
          visits: 14,
          lifetimeSpend: '62300.00',
          lastVisitAt: DateTime(now.year, 11, 2),
          consent: const CrmConsent(whatsapp: true),
          source: 'POS',
          createdAt: now.subtract(const Duration(days: 200)),
        ),
        CrmCustomer(
          id: 'c-rahul',
          name: 'Rahul S',
          phoneMasked: '98•••••84',
          tier: const CrmTierRef(key: CrmTierKeys.member, name: 'Member'),
          pointsBalance: 320,
          visits: 3,
          lifetimeSpend: '9800.00',
          lastVisitAt: now,
          source: 'RESERVATION',
          createdAt: now.subtract(const Duration(days: 40)),
        ),
        CrmCustomer(
          id: 'c-erased',
          name: 'Erased customer',
          tier: const CrmTierRef(key: CrmTierKeys.member, name: 'Member'),
          pointsBalance: 0,
          visits: 6,
          lifetimeSpend: '18400.00',
          lastVisitAt: now.subtract(const Duration(days: 90)),
          source: 'QUEUE',
          erased: true,
          createdAt: now.subtract(const Duration(days: 300)),
        ),
      ];

  void _maybeFail() {
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

  int _indexOf(String id) {
    final i = _customers.indexWhere((c) => c.id == id);
    if (i < 0) throw const ApiError(status: 404, code: 'CUSTOMER_NOT_FOUND', message: 'Customer not found.');
    return i;
  }

  CrmTierRef _tierFor(num spend) {
    var best = _config.tiers.first;
    for (final t in _config.tiers) {
      if (t.minLifetimeSpend <= spend) best = t;
    }
    return CrmTierRef(key: best.key, name: best.name);
  }

  static String _mask(String e164) {
    final digits = e164.replaceAll(RegExp(r'\D'), '');
    final local = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    return '${local.substring(0, 2)}•••••${local.substring(local.length - 2)}';
  }

  bool _inBirthdayWeek(String? birthday) {
    final parts = RegExp(r'^\d{4}-(\d{2})-(\d{2})').firstMatch(birthday ?? '');
    if (parts == null) return false;
    final today = DateTime(_now.year, _now.month, _now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    for (var i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      if (d.month == int.parse(parts.group(1)!) && d.day == int.parse(parts.group(2)!)) return true;
    }
    return false;
  }

  @override
  Future<CrmCustomerPage> customers(CrmCustomerQuery query) async {
    _maybeFail();
    log.add('list');
    lastQuery = query;
    final q = query.q.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'\D'), '');
    var rows = [
      for (final c in _customers)
        if ((q.isEmpty ||
                c.name.toLowerCase().contains(q) ||
                (digits.length >= 4 && (_phones[c.id] ?? '').endsWith(digits))) &&
            (query.tier.isEmpty || c.tier.key == query.tier) &&
            (query.segment != CrmSegments.birthdayWeek || _inBirthdayWeek(c.birthday)) &&
            (query.segment != CrmSegments.lapsed ||
                (c.lastVisitAt != null &&
                    _now.difference(c.lastVisitAt!).inDays >= _config.lapsedDays)))
          c,
    ];
    rows.sort((a, b) {
      final x = a.lastVisitAt, y = b.lastVisitAt;
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return y.compareTo(x);
    });
    final total = rows.length;
    final start = (query.page - 1) * query.pageSize;
    rows = start >= rows.length ? [] : rows.skip(start).take(query.pageSize).toList();
    return CrmCustomerPage(data: rows, total: total);
  }

  @override
  Future<CrmCustomer?> lookup(String phone) async {
    _maybeFail();
    log.add('lookup:$phone');
    final e164 = crmNormalisePhone(phone);
    if (e164 == null) {
      throw const ApiError(status: 400, code: 'PHONE_INVALID', message: 'Enter a valid mobile number.');
    }
    for (final c in _customers) {
      if (_phones[c.id] == e164) return c;
    }
    return null;
  }

  @override
  Future<CrmCustomer> create(CrmCustomerInput input) async {
    _maybeFail();
    log.add('create');
    lastCreate = input;
    final name = (input.name ?? '').trim();
    if (name.isEmpty) {
      throw const ApiError(status: 400, code: 'NAME_REQUIRED', message: 'Name is required.');
    }
    String? e164;
    final phone = input.phone;
    if (phone != null && phone.trim().isNotEmpty) {
      e164 = crmNormalisePhone(phone);
      if (e164 == null) {
        throw const ApiError(status: 400, code: 'PHONE_INVALID', message: 'Enter a valid mobile number.');
      }
      for (final c in _customers) {
        if (_phones[c.id] == e164) {
          throw ApiError(
            status: 409,
            code: 'CUSTOMER_EXISTS',
            message: 'A customer with this number exists.',
            details: {'id': c.id},
          );
        }
      }
    }
    final id = 'c-${_seq++}';
    final created = CrmCustomer(
      id: id,
      name: name,
      phoneMasked: e164 == null ? null : _mask(e164),
      email: input.email,
      birthday: input.birthday,
      notes: input.notes,
      tier: _tierFor(0),
      consent: input.consent ?? const CrmConsent(),
      source: 'STAFF',
      createdAt: _now,
    );
    if (e164 != null) _phones[id] = e164;
    _customers.insert(0, created);
    return created;
  }

  @override
  Future<CrmCustomer> update(String id, CrmCustomerInput input) async {
    _maybeFail();
    log.add('update:$id');
    lastUpdate = input;
    final i = _indexOf(id);
    final c = _customers[i];
    if (c.erased) {
      throw const ApiError(status: 409, code: 'CUSTOMER_ERASED', message: 'This customer was erased.');
    }
    final phone = input.phone;
    if (phone != null && phone.trim().isNotEmpty) {
      final e164 = crmNormalisePhone(phone);
      if (e164 == null) {
        throw const ApiError(status: 400, code: 'PHONE_INVALID', message: 'Enter a valid mobile number.');
      }
      _phones[id] = e164;
    }
    final updated = CrmCustomer(
      id: c.id,
      name: input.name ?? c.name,
      phoneMasked: _phones[id] == null ? c.phoneMasked : _mask(_phones[id]!),
      email: input.email ?? c.email,
      birthday: input.birthday ?? c.birthday,
      notes: input.notes ?? c.notes,
      tier: c.tier,
      pointsBalance: c.pointsBalance,
      visits: c.visits,
      lifetimeSpend: c.lifetimeSpend,
      lastVisitAt: c.lastVisitAt,
      consent: input.consent ?? c.consent,
      source: c.source,
      erased: false,
      createdAt: c.createdAt,
    );
    _customers[i] = updated;
    return updated;
  }

  @override
  Future<CrmCustomerDetail> detail(String id) async {
    _maybeFail();
    log.add('detail:$id');
    final c = _customers[_indexOf(id)];
    return CrmCustomerDetail(
      customer: c,
      visits: c.visits == 0
          ? const []
          : [
              CrmVisit(
                orderId: 'o-1',
                invoiceNumber: 'INV-2041',
                paidAt: c.lastVisitAt,
                total: '3400.00',
                pointsEarned: 54,
                pointsRedeemed: 0,
              ),
              CrmVisit(
                orderId: 'o-2',
                invoiceNumber: 'INV-1987',
                paidAt: c.lastVisitAt?.subtract(const Duration(days: 12)),
                total: '1000.00',
                pointsEarned: 19,
                pointsRedeemed: 40,
              ),
            ],
      upcoming: c.id == 'c-vikram'
          ? [
              CrmUpcomingReservation(
                id: 'r-1',
                startAt: _now.add(const Duration(days: 2)),
                partySize: 6,
                status: 'CONFIRMED',
                tableNames: const ['R9'],
              ),
            ]
          : const [],
    );
  }

  @override
  Future<List<CrmLedgerEntry>> ledger(String id) async {
    _maybeFail();
    log.add('ledger:$id');
    _indexOf(id);
    return [
      CrmLedgerEntry(
        id: 'l-3',
        type: LoyaltyEntryTypes.adjust,
        points: 100,
        reason: 'Complaint goodwill',
        createdAt: _now,
        createdBy: 'Admin',
      ),
      CrmLedgerEntry(
        id: 'l-2',
        type: LoyaltyEntryTypes.redeem,
        points: -40,
        orderId: 'o-2',
        createdAt: _now.subtract(const Duration(days: 12)),
      ),
      CrmLedgerEntry(
        id: 'l-1',
        type: LoyaltyEntryTypes.earn,
        points: 48,
        orderId: 'o-1',
        createdAt: _now.subtract(const Duration(days: 30)),
      ),
    ];
  }

  @override
  Future<CrmCustomer> adjustPoints(String id, {required int points, required String reason}) async {
    _maybeFail();
    log.add('adjust:$id:$points');
    lastAdjust = (id: id, points: points, reason: reason);
    final i = _indexOf(id);
    final c = _customers[i];
    if (c.pointsBalance + points < 0) {
      throw const ApiError(
        status: 409,
        code: 'POINTS_NEGATIVE_BALANCE',
        message: 'That would take the balance below zero.',
      );
    }
    final updated = _copy(c, pointsBalance: c.pointsBalance + points);
    _customers[i] = updated;
    return updated;
  }

  @override
  Future<CrmCustomer> erase(String id) async {
    _maybeFail();
    log.add('erase:$id');
    final i = _indexOf(id);
    final c = _customers[i];
    final erased = CrmCustomer(
      id: c.id,
      name: 'Erased customer',
      tier: c.tier,
      pointsBalance: c.pointsBalance,
      visits: c.visits,
      lifetimeSpend: c.lifetimeSpend,
      lastVisitAt: c.lastVisitAt,
      source: c.source,
      erased: true,
      createdAt: c.createdAt,
    );
    _phones.remove(id);
    _customers[i] = erased;
    return erased;
  }

  /// Reads the pasted CSV: the header row is skipped, a row without a valid
  /// mobile is an error. Names and numbers only; enough for the dialog tests.
  @override
  Future<CrmImportResult> importCsv(List<int> bytes, {String filename = 'customers.csv'}) async {
    _maybeFail();
    log.add('import');
    final text = String.fromCharCodes(bytes);
    lastImportText = text;
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    var created = 0;
    var updated = 0;
    final errors = <CrmImportError>[];
    for (var i = 1; i < lines.length; i++) {
      final cols = lines[i].split(',');
      final name = cols.isEmpty ? '' : cols[0].trim();
      final e164 = cols.length > 1 ? crmNormalisePhone(cols[1]) : null;
      if (name.isEmpty || e164 == null) {
        errors.add(CrmImportError(row: i + 1, code: 'PHONE_INVALID'));
        continue;
      }
      if (_phones.containsValue(e164)) {
        updated++;
        continue;
      }
      final id = 'c-${_seq++}';
      _phones[id] = e164;
      _customers.add(CrmCustomer(
        id: id,
        name: name,
        phoneMasked: _mask(e164),
        tier: _tierFor(0),
        source: 'IMPORT',
        createdAt: _now,
      ));
      created++;
    }
    return CrmImportResult(created: created, updated: updated, errors: errors);
  }

  @override
  Future<CrmConfig> config() async {
    _maybeFail();
    return _config;
  }

  @override
  Future<CrmConfig> saveConfig(CrmConfig config) async {
    _maybeFail();
    log.add('saveConfig');
    _config = config;
    return config;
  }

  @override
  Future<OrderView> setOrderCustomer(String orderId, String? customerId) async {
    _maybeFail();
    log.add('order-customer:$orderId:${customerId ?? 'none'}');
    lastOrderCustomer = (orderId: orderId, customerId: customerId);
    orderCustomers[orderId] = customerId;
    OrderCustomerInfo? info;
    if (customerId != null) {
      final c = _customers[_indexOf(customerId)];
      info = OrderCustomerInfo(
        id: c.id,
        name: c.name,
        tier: c.tier.name,
        pointsBalance: c.pointsBalance,
      );
    }
    return OrderView(
      id: orderId,
      orderNumber: 'A-1',
      type: OrderTypes.dineIn,
      status: OrderStatuses.open,
      totals: const OrderTotals(),
      customer: info,
    );
  }

  @override
  Future<OrderLoyalty> orderLoyalty(String orderId) async {
    _maybeFail();
    return loyalty;
  }

  @override
  Future<ReservationDeposit> reservationDeposit(String orderId) async {
    _maybeFail();
    return deposit;
  }

  @override
  Future<int> unconfirmedToday() async {
    _maybeFail();
    return unconfirmed;
  }

  CrmCustomer _copy(CrmCustomer c, {int? pointsBalance}) => CrmCustomer(
        id: c.id,
        name: c.name,
        phoneMasked: c.phoneMasked,
        email: c.email,
        birthday: c.birthday,
        notes: c.notes,
        tier: c.tier,
        pointsBalance: pointsBalance ?? c.pointsBalance,
        visits: c.visits,
        lifetimeSpend: c.lifetimeSpend,
        lastVisitAt: c.lastVisitAt,
        consent: c.consent,
        source: c.source,
        erased: c.erased,
        createdAt: c.createdAt,
      );
}
