/// CRM data models (PLAN 2.2 and 2.4). Every `fromJson` tolerates missing
/// optional keys. Money keeps the wire form (a string with two decimals).
library;

import '../../pos/data/pos_models.dart'
    show asMap, asMaps, readBool, readDate, readInt, readMoney, readString, readStringOrNull;

/// Tier keys the default config ships with.
abstract final class CrmTierKeys {
  static const member = 'MEMBER';
  static const silver = 'SILVER';
  static const gold = 'GOLD';
}

/// `?segment=` values of GET /crm/customers.
abstract final class CrmSegments {
  static const all = '';
  static const birthdayWeek = 'birthday_week';
  static const lapsed = 'lapsed';
}

/// `LoyaltyEntryType` wire values.
abstract final class LoyaltyEntryTypes {
  static const earn = 'EARN';
  static const redeem = 'REDEEM';
  static const adjust = 'ADJUST';
  static const reverse = 'REVERSE';
}

class CrmTierRef {
  const CrmTierRef({required this.key, required this.name});

  final String key;
  final String name;

  factory CrmTierRef.fromJson(Map<String, dynamic> j) =>
      CrmTierRef(key: readString(j, 'key', CrmTierKeys.member), name: readString(j, 'name'));
}

class CrmConsent {
  const CrmConsent({this.whatsapp = false, this.sms = false, this.email = false});

  final bool whatsapp;
  final bool sms;
  final bool email;

  CrmConsent copyWith({bool? whatsapp, bool? sms, bool? email}) =>
      CrmConsent(whatsapp: whatsapp ?? this.whatsapp, sms: sms ?? this.sms, email: email ?? this.email);

  Map<String, dynamic> toJson() => {'whatsapp': whatsapp, 'sms': sms, 'email': email};

  factory CrmConsent.fromJson(Map<String, dynamic> j) => CrmConsent(
        whatsapp: readBool(j, 'whatsapp'),
        sms: readBool(j, 'sms'),
        email: readBool(j, 'email'),
      );
}

/// `CustomerView` (PLAN 2.4). The full phone is never returned.
class CrmCustomer {
  const CrmCustomer({
    required this.id,
    required this.name,
    this.phoneMasked,
    this.email,
    this.birthday,
    this.notes,
    required this.tier,
    this.pointsBalance = 0,
    this.visits = 0,
    this.lifetimeSpend = '0.00',
    this.lastVisitAt,
    this.consent = const CrmConsent(),
    this.source = 'STAFF',
    this.erased = false,
    this.createdAt,
  });

  final String id;
  final String name;
  final String? phoneMasked;
  final String? email;

  /// `YYYY-MM-DD`. The year is 2000 when unknown.
  final String? birthday;
  final String? notes;
  final CrmTierRef tier;
  final int pointsBalance;
  final int visits;
  final String lifetimeSpend;
  final DateTime? lastVisitAt;
  final CrmConsent consent;
  final String source;
  final bool erased;
  final DateTime? createdAt;

  num get lifetimeSpendValue => num.tryParse(lifetimeSpend) ?? 0;

  factory CrmCustomer.fromJson(Map<String, dynamic> j) => CrmCustomer(
        id: readString(j, 'id'),
        name: readString(j, 'name'),
        phoneMasked: readStringOrNull(j, 'phoneMasked'),
        email: readStringOrNull(j, 'email'),
        birthday: readStringOrNull(j, 'birthday'),
        notes: readStringOrNull(j, 'notes'),
        tier: CrmTierRef.fromJson(asMap(j['tier'])),
        pointsBalance: readInt(j, 'pointsBalance'),
        visits: readInt(j, 'visits'),
        lifetimeSpend: readMoney(j, 'lifetimeSpend'),
        lastVisitAt: readDate(j, 'lastVisitAt'),
        consent: CrmConsent.fromJson(asMap(j['consent'])),
        source: readString(j, 'source', 'STAFF'),
        erased: readBool(j, 'erased'),
        createdAt: readDate(j, 'createdAt'),
      );
}

/// One row of `visitsRecent` in GET /crm/customers/:id.
class CrmVisit {
  const CrmVisit({
    required this.orderId,
    this.invoiceNumber,
    this.paidAt,
    this.total = '0.00',
    this.pointsEarned = 0,
    this.pointsRedeemed = 0,
  });

  final String orderId;
  final String? invoiceNumber;
  final DateTime? paidAt;
  final String total;
  final int pointsEarned;
  final int pointsRedeemed;

  factory CrmVisit.fromJson(Map<String, dynamic> j) => CrmVisit(
        orderId: readString(j, 'orderId'),
        invoiceNumber: readStringOrNull(j, 'invoiceNumber'),
        paidAt: readDate(j, 'paidAt'),
        total: readMoney(j, 'total'),
        pointsEarned: readInt(j, 'pointsEarned'),
        pointsRedeemed: readInt(j, 'pointsRedeemed'),
      );
}

/// The few `ReservationView` fields the customer page shows.
class CrmUpcomingReservation {
  const CrmUpcomingReservation({
    required this.id,
    required this.startAt,
    required this.partySize,
    required this.status,
    this.tableNames = const [],
  });

  final String id;
  final DateTime? startAt;
  final int partySize;
  final String status;
  final List<String> tableNames;

  factory CrmUpcomingReservation.fromJson(Map<String, dynamic> j) => CrmUpcomingReservation(
        id: readString(j, 'id'),
        startAt: readDate(j, 'startAt'),
        partySize: readInt(j, 'partySize'),
        status: readString(j, 'status'),
        tableNames: [for (final t in asMaps(j['tables'])) readString(t, 'name')],
      );
}

/// GET /crm/customers/:id.
class CrmCustomerDetail {
  const CrmCustomerDetail({
    required this.customer,
    this.visits = const [],
    this.upcoming = const [],
  });

  final CrmCustomer customer;
  final List<CrmVisit> visits;
  final List<CrmUpcomingReservation> upcoming;

  factory CrmCustomerDetail.fromJson(Map<String, dynamic> j) => CrmCustomerDetail(
        customer: CrmCustomer.fromJson(j),
        visits: [for (final v in asMaps(j['visitsRecent'])) CrmVisit.fromJson(v)],
        upcoming: [
          for (final r in asMaps(j['reservationsUpcoming'])) CrmUpcomingReservation.fromJson(r),
        ],
      );
}

/// One ledger line of GET /crm/customers/:id/ledger.
class CrmLedgerEntry {
  const CrmLedgerEntry({
    required this.id,
    required this.type,
    required this.points,
    this.orderId,
    this.reason,
    this.createdAt,
    this.createdBy,
  });

  final String id;
  final String type;

  /// Signed.
  final int points;
  final String? orderId;
  final String? reason;
  final DateTime? createdAt;
  final String? createdBy;

  factory CrmLedgerEntry.fromJson(Map<String, dynamic> j) {
    final by = j['createdBy'];
    return CrmLedgerEntry(
      id: readString(j, 'id'),
      type: readString(j, 'type'),
      points: readInt(j, 'points'),
      orderId: readStringOrNull(j, 'orderId'),
      reason: readStringOrNull(j, 'reason'),
      createdAt: readDate(j, 'createdAt'),
      createdBy: by is Map
          ? (readStringOrNull(asMap(by), 'name') ?? readStringOrNull(asMap(by), 'displayName'))
          : (by == null ? null : by.toString()),
    );
  }
}

/// `{data, total}` of GET /crm/customers.
class CrmCustomerPage {
  const CrmCustomerPage({this.data = const [], this.total = 0});

  final List<CrmCustomer> data;
  final int total;

  factory CrmCustomerPage.fromJson(Map<String, dynamic> j) => CrmCustomerPage(
        data: [for (final c in asMaps(j['data'])) CrmCustomer.fromJson(c)],
        total: readInt(j, 'total'),
      );
}

/// Query of the customers list. Value equality so it can key a provider.
class CrmCustomerQuery {
  const CrmCustomerQuery({
    this.q = '',
    this.tier = '',
    this.segment = CrmSegments.all,
    this.page = 1,
    this.pageSize = 25,
  });

  final String q;
  final String tier;
  final String segment;
  final int page;
  final int pageSize;

  CrmCustomerQuery copyWith({String? q, String? tier, String? segment, int? page}) => CrmCustomerQuery(
        q: q ?? this.q,
        tier: tier ?? this.tier,
        segment: segment ?? this.segment,
        page: page ?? this.page,
        pageSize: pageSize,
      );

  Map<String, dynamic> toQuery() => {
        if (q.trim().isNotEmpty) 'q': q.trim(),
        if (tier.isNotEmpty) 'tier': tier,
        if (segment.isNotEmpty) 'segment': segment,
        'page': page,
        'pageSize': pageSize,
      };

  @override
  bool operator ==(Object other) =>
      other is CrmCustomerQuery &&
      other.q == q &&
      other.tier == tier &&
      other.segment == segment &&
      other.page == page &&
      other.pageSize == pageSize;

  @override
  int get hashCode => Object.hash(q, tier, segment, page, pageSize);
}

/// Body of POST /crm/customers and PATCH /crm/customers/:id. Only the fields
/// set are sent, so a PATCH leaves the others alone.
class CrmCustomerInput {
  const CrmCustomerInput({
    this.name,
    this.phone,
    this.email,
    this.birthday,
    this.notes,
    this.consent,
  });

  final String? name;
  final String? phone;
  final String? email;
  final String? birthday;
  final String? notes;
  final CrmConsent? consent;

  Map<String, dynamic> toJson() => {
        if (name != null) 'name': name,
        if (phone != null) 'phone': phone,
        if (email != null) 'email': email,
        if (birthday != null) 'birthday': birthday,
        if (notes != null) 'notes': notes,
        if (consent != null) 'consent': consent!.toJson(),
      };
}

class CrmImportError {
  const CrmImportError({required this.row, required this.code});

  final int row;
  final String code;

  factory CrmImportError.fromJson(Map<String, dynamic> j) =>
      CrmImportError(row: readInt(j, 'row'), code: readString(j, 'code'));
}

/// `{created, updated, errors}` of POST /crm/customers/import.
class CrmImportResult {
  const CrmImportResult({this.created = 0, this.updated = 0, this.errors = const []});

  final int created;
  final int updated;
  final List<CrmImportError> errors;

  factory CrmImportResult.fromJson(Map<String, dynamic> j) => CrmImportResult(
        created: readInt(j, 'created'),
        updated: readInt(j, 'updated'),
        errors: [for (final e in asMaps(j['errors'])) CrmImportError.fromJson(e)],
      );
}

class CrmLoyaltyTier {
  const CrmLoyaltyTier({
    required this.key,
    required this.name,
    required this.minLifetimeSpend,
    required this.multiplier,
  });

  final String key;
  final String name;
  final num minLifetimeSpend;
  final num multiplier;

  CrmLoyaltyTier copyWith({String? name, num? minLifetimeSpend, num? multiplier}) => CrmLoyaltyTier(
        key: key,
        name: name ?? this.name,
        minLifetimeSpend: minLifetimeSpend ?? this.minLifetimeSpend,
        multiplier: multiplier ?? this.multiplier,
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'name': name,
        'minLifetimeSpend': minLifetimeSpend,
        'multiplier': multiplier,
      };

  factory CrmLoyaltyTier.fromJson(Map<String, dynamic> j) => CrmLoyaltyTier(
        key: readString(j, 'key'),
        name: readString(j, 'name'),
        minLifetimeSpend: _num(j['minLifetimeSpend']),
        multiplier: _num(j['multiplier'], 1),
      );
}

num _num(Object? v, [num fallback = 0]) {
  if (v is num) return v;
  if (v is String) return num.tryParse(v) ?? fallback;
  return fallback;
}

/// `CrmConfigValue` (PLAN 2.2).
class CrmConfig {
  const CrmConfig({
    this.enabled = true,
    this.earnPointsPer100 = 2,
    this.earnOnLiquor = false,
    this.pointValue = 0.25,
    this.minRedeemPoints = 20,
    this.maxRedeemPercent = 50,
    this.tiers = defaultTiers,
    this.lapsedDays = 60,
  });

  static const defaultTiers = [
    CrmLoyaltyTier(key: 'MEMBER', name: 'Member', minLifetimeSpend: 0, multiplier: 1),
    CrmLoyaltyTier(key: 'SILVER', name: 'Silver', minLifetimeSpend: 50000, multiplier: 1.25),
    CrmLoyaltyTier(key: 'GOLD', name: 'Gold', minLifetimeSpend: 150000, multiplier: 1.5),
  ];

  final bool enabled;
  final num earnPointsPer100;
  final bool earnOnLiquor;
  final num pointValue;
  final int minRedeemPoints;
  final num maxRedeemPercent;
  final List<CrmLoyaltyTier> tiers;
  final int lapsedDays;

  CrmConfig copyWith({
    bool? enabled,
    num? earnPointsPer100,
    bool? earnOnLiquor,
    num? pointValue,
    int? minRedeemPoints,
    num? maxRedeemPercent,
    List<CrmLoyaltyTier>? tiers,
    int? lapsedDays,
  }) =>
      CrmConfig(
        enabled: enabled ?? this.enabled,
        earnPointsPer100: earnPointsPer100 ?? this.earnPointsPer100,
        earnOnLiquor: earnOnLiquor ?? this.earnOnLiquor,
        pointValue: pointValue ?? this.pointValue,
        minRedeemPoints: minRedeemPoints ?? this.minRedeemPoints,
        maxRedeemPercent: maxRedeemPercent ?? this.maxRedeemPercent,
        tiers: tiers ?? this.tiers,
        lapsedDays: lapsedDays ?? this.lapsedDays,
      );

  Map<String, dynamic> toJson() => {
        'loyalty': {
          'enabled': enabled,
          'earnPointsPer100': earnPointsPer100,
          'earnOnLiquor': earnOnLiquor,
          'pointValue': pointValue,
          'minRedeemPoints': minRedeemPoints,
          'maxRedeemPercent': maxRedeemPercent,
          'tiers': [for (final t in tiers) t.toJson()],
        },
        'segments': {'lapsedDays': lapsedDays},
      };

  factory CrmConfig.fromJson(Map<String, dynamic> j) {
    final l = asMap(j['loyalty']);
    final tiers = [for (final t in asMaps(l['tiers'])) CrmLoyaltyTier.fromJson(t)];
    return CrmConfig(
      enabled: readBool(l, 'enabled', true),
      earnPointsPer100: _num(l['earnPointsPer100'], 2),
      earnOnLiquor: readBool(l, 'earnOnLiquor'),
      pointValue: _num(l['pointValue'], 0.25),
      minRedeemPoints: readInt(l, 'minRedeemPoints', 20),
      maxRedeemPercent: _num(l['maxRedeemPercent'], 50),
      tiers: tiers.isEmpty ? defaultTiers : tiers,
      lapsedDays: readInt(asMap(j['segments']), 'lapsedDays', 60),
    );
  }
}

/// GET /orders/:id/loyalty.
class OrderLoyalty {
  const OrderLoyalty({
    this.customerId,
    this.balance = 0,
    this.redeemablePoints = 0,
    this.redeemableValue = '0.00',
    this.pointValue = 0.25,
  });

  /// Null when the order has no customer.
  final String? customerId;
  final int balance;
  final int redeemablePoints;
  final String redeemableValue;
  final num pointValue;

  bool get hasCustomer => customerId != null;

  factory OrderLoyalty.fromJson(Map<String, dynamic> j) {
    final r = asMap(j['redeemable']);
    return OrderLoyalty(
      customerId: readStringOrNull(j, 'customerId'),
      balance: readInt(j, 'balance'),
      redeemablePoints: readInt(r, 'points'),
      redeemableValue: readMoney(r, 'value'),
      pointValue: _num(j['pointValue'], 0.25),
    );
  }
}

/// GET /orders/:id/reservation-deposit.
class ReservationDeposit {
  const ReservationDeposit({this.reservationId, this.amount = '0.00', this.method = 'CASH'});

  /// Null when there is no paid deposit for this order.
  final String? reservationId;
  final String amount;

  /// Method the deposit was taken with. The contract does not list it; it
  /// falls back to CASH when the API leaves it out.
  final String method;

  bool get available => reservationId != null && (num.tryParse(amount) ?? 0) > 0;

  factory ReservationDeposit.fromJson(Map<String, dynamic> j) => ReservationDeposit(
        reservationId: readStringOrNull(j, 'reservationId'),
        amount: readMoney(j, 'amount'),
        method: readString(j, 'method', 'CASH'),
      );
}
