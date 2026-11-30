/// Reservation models (PLAN 2.2 `ReservationConfigValue`, 2.5 `ReservationView`
/// and the availability result). Wire values stay strings, with constants in
/// the holder classes below. Every `fromJson` is tolerant of missing keys.
library;

import '../../pos/data/pos_models.dart';

/// Wire values of `ReservationStatus`.
abstract final class ReservationStatuses {
  static const unconfirmed = 'UNCONFIRMED';
  static const confirmed = 'CONFIRMED';
  static const seated = 'SEATED';
  static const completed = 'COMPLETED';
  static const cancelled = 'CANCELLED';
  static const noShow = 'NO_SHOW';

  /// UNCONFIRMED, CONFIRMED and SEATED hold their tables.
  static const active = {unconfirmed, confirmed, seated};

  static bool isActive(String status) => active.contains(status);
}

/// Wire values of `DepositStatus`.
abstract final class DepositStatuses {
  static const none = 'NONE';
  static const needed = 'REQUIRED';
  static const paid = 'PAID';
  static const applied = 'APPLIED';
  static const refunded = 'REFUNDED';
  static const forfeited = 'FORFEITED';
}

/// Deposit methods staff can record (`POST /reservations/:id/deposit`).
abstract final class DepositMethods {
  static const cash = 'CASH';
  static const upi = 'UPI';
  static const card = 'CARD';

  static const all = [cash, upi, card];
}

/// Staff realtime event (PLAN 2.5), published to the outlet room.
abstract final class ReservationRealtimeEvents {
  static const updated = 'reservation.updated';
}

/// `{id, name}`: an area.
class ResRef {
  const ResRef({required this.id, required this.name});

  final String id;
  final String name;

  factory ResRef.fromJson(Map<String, dynamic> j) =>
      ResRef(id: readString(j, 'id'), name: readString(j, 'name'));
}

/// `{id, name, seats}`: a table assigned to a booking or suggested for a slot.
class ResTable {
  const ResTable({required this.id, required this.name, this.seats = 0});

  final String id;
  final String name;
  final int seats;

  factory ResTable.fromJson(Map<String, dynamic> j) =>
      ResTable(id: readString(j, 'id'), name: readString(j, 'name'), seats: readInt(j, 'seats'));
}

/// `deposit` of a reservation: `{status, amount, method, required}`.
class ReservationDeposit {
  const ReservationDeposit({
    this.status = DepositStatuses.none,
    this.amount,
    this.method,
    this.requiredAmount,
  });

  final String status;
  final String? amount;
  final String? method;

  /// What the config asks for at this party size (money text), if anything.
  final String? requiredAmount;

  bool get isPaid => status == DepositStatuses.paid;
  bool get isApplied => status == DepositStatuses.applied;
  bool get isNeeded => status == DepositStatuses.needed;

  /// Money (two decimals) the deposit is worth right now, or null.
  String? get shownAmount => amount ?? (isNeeded ? requiredAmount : null);

  factory ReservationDeposit.fromJson(Map<String, dynamic> j) => ReservationDeposit(
        status: readString(j, 'status', DepositStatuses.none),
        amount: readMoneyOrNull(j, 'amount'),
        method: readStringOrNull(j, 'method'),
        requiredAmount: readMoneyOrNull(j, 'required'),
      );
}

/// `lastMessage` of a booking: the latest outgoing WhatsApp.
class ReservationLastMessage {
  const ReservationLastMessage({required this.kind, required this.status});

  final String kind;
  final String status;

  factory ReservationLastMessage.fromJson(Map<String, dynamic> j) =>
      ReservationLastMessage(kind: readString(j, 'kind'), status: readString(j, 'status'));
}

/// `customer` of a booking: the linked CRM profile.
class ReservationCustomer {
  const ReservationCustomer({required this.id, required this.name, this.tier = 'MEMBER'});

  final String id;
  final String name;
  final String tier;

  factory ReservationCustomer.fromJson(Map<String, dynamic> j) => ReservationCustomer(
        id: readString(j, 'id'),
        name: readString(j, 'name'),
        tier: readString(j, 'tier', 'MEMBER'),
      );
}

const Object _keep = Object();

/// `ReservationView` (PLAN 2.5). Times are converted to local time.
class Reservation {
  const Reservation({
    required this.id,
    required this.guestName,
    this.phoneMasked = '',
    required this.partySize,
    required this.startAt,
    required this.endAt,
    this.area,
    this.tables = const [],
    this.occasion,
    this.notes,
    required this.status,
    this.source = 'HOST',
    this.deposit = const ReservationDeposit(),
    this.customer,
    this.whatsappConsent = false,
    this.lastReply,
    this.lastMessage,
    this.holdOver = false,
    this.createdAt,
  });

  final String id;
  final String guestName;
  final String phoneMasked;
  final int partySize;
  final DateTime startAt;
  final DateTime endAt;
  final ResRef? area;
  final List<ResTable> tables;
  final String? occasion;
  final String? notes;
  final String status;
  final String source;
  final ReservationDeposit deposit;
  final ReservationCustomer? customer;
  final bool whatsappConsent;
  final String? lastReply;
  final ReservationLastMessage? lastMessage;

  /// The hold time has passed and the party has not arrived.
  final bool holdOver;
  final DateTime? createdAt;

  bool get isActive => ReservationStatuses.isActive(status);
  bool get isUnconfirmed => status == ReservationStatuses.unconfirmed;
  bool get isConfirmed => status == ReservationStatuses.confirmed;
  bool get isSeated => status == ReservationStatuses.seated;

  /// A host booking saved without tables ("needs tables").
  bool get needsTables => tables.isEmpty;

  bool get hasPhone => phoneMasked.isNotEmpty;

  Set<String> get tableIds => {for (final t in tables) t.id};

  Reservation copyWith({
    String? guestName,
    int? partySize,
    DateTime? startAt,
    DateTime? endAt,
    Object? area = _keep,
    List<ResTable>? tables,
    Object? occasion = _keep,
    Object? notes = _keep,
    String? status,
    ReservationDeposit? deposit,
    bool? whatsappConsent,
    Object? lastReply = _keep,
    Object? lastMessage = _keep,
    bool? holdOver,
  }) =>
      Reservation(
        id: id,
        guestName: guestName ?? this.guestName,
        phoneMasked: phoneMasked,
        partySize: partySize ?? this.partySize,
        startAt: startAt ?? this.startAt,
        endAt: endAt ?? this.endAt,
        area: identical(area, _keep) ? this.area : area as ResRef?,
        tables: tables ?? this.tables,
        occasion: identical(occasion, _keep) ? this.occasion : occasion as String?,
        notes: identical(notes, _keep) ? this.notes : notes as String?,
        status: status ?? this.status,
        source: source,
        deposit: deposit ?? this.deposit,
        customer: customer,
        whatsappConsent: whatsappConsent ?? this.whatsappConsent,
        lastReply: identical(lastReply, _keep) ? this.lastReply : lastReply as String?,
        lastMessage:
            identical(lastMessage, _keep) ? this.lastMessage : lastMessage as ReservationLastMessage?,
        holdOver: holdOver ?? this.holdOver,
        createdAt: createdAt,
      );

  factory Reservation.fromJson(Map<String, dynamic> j) {
    final start = readDate(j, 'startAt')?.toLocal() ?? DateTime.now();
    final end = readDate(j, 'endAt')?.toLocal() ?? start.add(const Duration(hours: 2));
    final area = j['area'];
    final customer = j['customer'];
    final last = j['lastMessage'];
    final deposit = j['deposit'];
    return Reservation(
      id: readString(j, 'id'),
      guestName: readString(j, 'guestName'),
      phoneMasked: readString(j, 'phoneMasked'),
      partySize: readInt(j, 'partySize', 1),
      startAt: start,
      endAt: end,
      area: area is Map ? ResRef.fromJson(asMap(area)) : null,
      tables: [for (final t in asMaps(j['tables'])) ResTable.fromJson(t)],
      occasion: readStringOrNull(j, 'occasion'),
      notes: readStringOrNull(j, 'notes'),
      status: readString(j, 'status', ReservationStatuses.confirmed),
      source: readString(j, 'source', 'HOST'),
      deposit: deposit is Map
          ? ReservationDeposit.fromJson(asMap(deposit))
          : const ReservationDeposit(),
      customer: customer is Map ? ReservationCustomer.fromJson(asMap(customer)) : null,
      whatsappConsent: readBool(j, 'whatsappConsent'),
      lastReply: readStringOrNull(j, 'lastReply'),
      lastMessage: last is Map ? ReservationLastMessage.fromJson(asMap(last)) : null,
      holdOver: readBool(j, 'holdOver'),
      createdAt: readDate(j, 'createdAt')?.toLocal(),
    );
  }
}

/// One slot of `GET /reservations/availability`.
class AvailabilitySlot {
  const AvailabilitySlot({
    required this.start,
    required this.available,
    this.suggestedTables = const [],
  });

  final DateTime start;
  final bool available;
  final List<ResTable> suggestedTables;

  factory AvailabilitySlot.fromJson(Map<String, dynamic> j) => AvailabilitySlot(
        start: readDate(j, 'start')?.toLocal() ?? DateTime.now(),
        available: readBool(j, 'available'),
        suggestedTables: [for (final t in asMaps(j['suggestedTables'])) ResTable.fromJson(t)],
      );
}

/// `{slots, depositRequired}`.
class Availability {
  const Availability({this.slots = const [], this.depositRequired = '0.00'});

  final List<AvailabilitySlot> slots;

  /// Money text; "0.00" when no deposit is asked for.
  final String depositRequired;

  bool get needsDeposit => moneyValue(depositRequired) > 0;

  factory Availability.fromJson(Map<String, dynamic> j) => Availability(
        slots: [for (final s in asMaps(j['slots'])) AvailabilitySlot.fromJson(s)],
        depositRequired: readMoney(j, 'depositRequired'),
      );
}

/// Deposit part of a new booking.
class DepositInput {
  const DepositInput({required this.amount, required this.method, this.reference});

  final String amount;
  final String method;
  final String? reference;

  Map<String, dynamic> toJson() => {
        'amount': amount,
        'method': method,
        if (reference != null && reference!.isNotEmpty) 'reference': reference,
      };
}

/// Body of `POST /reservations`.
class ReservationDraft {
  const ReservationDraft({
    required this.guestName,
    this.phone,
    required this.partySize,
    required this.startAt,
    this.areaId,
    this.tableIds,
    this.occasion,
    this.notes,
    this.whatsappConsent = false,
    this.deposit,
    this.status,
  });

  final String guestName;
  final String? phone;
  final int partySize;
  final DateTime startAt;
  final String? areaId;

  /// Null lets the server pick with `fitTables`. An empty list is never sent.
  final List<String>? tableIds;
  final String? occasion;
  final String? notes;
  final bool whatsappConsent;
  final DepositInput? deposit;
  final String? status;

  Map<String, dynamic> toJson() => {
        'guestName': guestName,
        if (phone != null && phone!.isNotEmpty) 'phone': phone,
        'partySize': partySize,
        'startAt': startAt.toUtc().toIso8601String(),
        if (areaId != null) 'areaId': areaId,
        if (tableIds != null && tableIds!.isNotEmpty) 'tableIds': tableIds,
        if (occasion != null && occasion!.isNotEmpty) 'occasion': occasion,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
        'whatsappConsent': whatsappConsent,
        if (deposit != null) 'deposit': deposit!.toJson(),
        if (status != null) 'status': status,
      };
}

/// `GET /orders/:id/reservation-deposit` (R-D reads this for the pay dialog).
class OrderReservationDeposit {
  const OrderReservationDeposit({this.reservationId, this.amount});

  final String? reservationId;
  final String? amount;

  bool get available => reservationId != null;

  factory OrderReservationDeposit.fromJson(Map<String, dynamic> j) => OrderReservationDeposit(
        reservationId: readStringOrNull(j, 'reservationId'),
        amount: readMoneyOrNull(j, 'amount'),
      );
}

// --- config (PLAN 2.2) ---------------------------------------------------------

/// One weekday of `openingHours`. `day` is 0 (Sunday) to 6. `close` earlier
/// than `open` means after midnight.
class OpeningHours {
  const OpeningHours({required this.day, required this.open, required this.close});

  final int day;
  final String open;
  final String close;

  bool get afterMidnight => close.compareTo(open) < 0;

  OpeningHours copyWith({String? open, String? close}) =>
      OpeningHours(day: day, open: open ?? this.open, close: close ?? this.close);

  Map<String, dynamic> toJson() => {'day': day, 'open': open, 'close': close};

  factory OpeningHours.fromJson(Map<String, dynamic> j) => OpeningHours(
        day: readInt(j, 'day'),
        open: readString(j, 'open', '18:00'),
        close: readString(j, 'close', '01:00'),
      );
}

/// `ReservationConfigValue` (PLAN 2.2) with the contract defaults.
class ReservationConfig {
  const ReservationConfig({
    this.enabled = true,
    this.onlineBooking = false,
    this.slotMinutes = 30,
    this.durationMinutes = 120,
    this.holdMinutes = 15,
    this.autoNoShowAfterMinutes = 30,
    this.reserveTableBeforeMinutes = 30,
    this.protectForWalkInMinutes = 60,
    this.openingHours = defaultOpeningHours,
    this.lastBookingBeforeCloseMinutes = 60,
    this.maxPartyOnline = 10,
    this.maxDaysAhead = 30,
    this.depositFromParty = 6,
    this.depositPerPerson = 250,
    this.reminderHoursBefore = 3,
    this.freeCancelHoursBefore = 4,
  });

  final bool enabled;
  final bool onlineBooking;
  final int slotMinutes;
  final int durationMinutes;
  final int holdMinutes;
  final int autoNoShowAfterMinutes;
  final int reserveTableBeforeMinutes;
  final int protectForWalkInMinutes;
  final List<OpeningHours> openingHours;
  final int lastBookingBeforeCloseMinutes;
  final int maxPartyOnline;
  final int maxDaysAhead;
  final int depositFromParty;
  final int depositPerPerson;
  final int reminderHoursBefore;
  final int freeCancelHoursBefore;

  /// Every day 18:00 to 01:00 (the contract default).
  static const List<OpeningHours> defaultOpeningHours = [
    OpeningHours(day: 0, open: '18:00', close: '01:00'),
    OpeningHours(day: 1, open: '18:00', close: '01:00'),
    OpeningHours(day: 2, open: '18:00', close: '01:00'),
    OpeningHours(day: 3, open: '18:00', close: '01:00'),
    OpeningHours(day: 4, open: '18:00', close: '01:00'),
    OpeningHours(day: 5, open: '18:00', close: '01:00'),
    OpeningHours(day: 6, open: '18:00', close: '01:00'),
  ];

  ReservationConfig copyWith({
    bool? enabled,
    bool? onlineBooking,
    int? slotMinutes,
    int? durationMinutes,
    int? holdMinutes,
    int? autoNoShowAfterMinutes,
    int? reserveTableBeforeMinutes,
    int? protectForWalkInMinutes,
    List<OpeningHours>? openingHours,
    int? lastBookingBeforeCloseMinutes,
    int? maxPartyOnline,
    int? maxDaysAhead,
    int? depositFromParty,
    int? depositPerPerson,
    int? reminderHoursBefore,
    int? freeCancelHoursBefore,
  }) =>
      ReservationConfig(
        enabled: enabled ?? this.enabled,
        onlineBooking: onlineBooking ?? this.onlineBooking,
        slotMinutes: slotMinutes ?? this.slotMinutes,
        durationMinutes: durationMinutes ?? this.durationMinutes,
        holdMinutes: holdMinutes ?? this.holdMinutes,
        autoNoShowAfterMinutes: autoNoShowAfterMinutes ?? this.autoNoShowAfterMinutes,
        reserveTableBeforeMinutes: reserveTableBeforeMinutes ?? this.reserveTableBeforeMinutes,
        protectForWalkInMinutes: protectForWalkInMinutes ?? this.protectForWalkInMinutes,
        openingHours: openingHours ?? this.openingHours,
        lastBookingBeforeCloseMinutes:
            lastBookingBeforeCloseMinutes ?? this.lastBookingBeforeCloseMinutes,
        maxPartyOnline: maxPartyOnline ?? this.maxPartyOnline,
        maxDaysAhead: maxDaysAhead ?? this.maxDaysAhead,
        depositFromParty: depositFromParty ?? this.depositFromParty,
        depositPerPerson: depositPerPerson ?? this.depositPerPerson,
        reminderHoursBefore: reminderHoursBefore ?? this.reminderHoursBefore,
        freeCancelHoursBefore: freeCancelHoursBefore ?? this.freeCancelHoursBefore,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'onlineBooking': onlineBooking,
        'slotMinutes': slotMinutes,
        'durationMinutes': durationMinutes,
        'holdMinutes': holdMinutes,
        'autoNoShowAfterMinutes': autoNoShowAfterMinutes,
        'reserveTableBeforeMinutes': reserveTableBeforeMinutes,
        'protectForWalkInMinutes': protectForWalkInMinutes,
        'openingHours': [for (final h in openingHours) h.toJson()],
        'lastBookingBeforeCloseMinutes': lastBookingBeforeCloseMinutes,
        'maxPartyOnline': maxPartyOnline,
        'maxDaysAhead': maxDaysAhead,
        'depositFromParty': depositFromParty,
        'depositPerPerson': depositPerPerson,
        'reminderHoursBefore': reminderHoursBefore,
        'freeCancelHoursBefore': freeCancelHoursBefore,
      };

  factory ReservationConfig.fromJson(Map<String, dynamic> j) {
    const d = ReservationConfig();
    final hours = j['openingHours'];
    return ReservationConfig(
      enabled: readBool(j, 'enabled', d.enabled),
      onlineBooking: readBool(j, 'onlineBooking', d.onlineBooking),
      slotMinutes: readInt(j, 'slotMinutes', d.slotMinutes),
      durationMinutes: readInt(j, 'durationMinutes', d.durationMinutes),
      holdMinutes: readInt(j, 'holdMinutes', d.holdMinutes),
      autoNoShowAfterMinutes: readInt(j, 'autoNoShowAfterMinutes', d.autoNoShowAfterMinutes),
      reserveTableBeforeMinutes:
          readInt(j, 'reserveTableBeforeMinutes', d.reserveTableBeforeMinutes),
      protectForWalkInMinutes: readInt(j, 'protectForWalkInMinutes', d.protectForWalkInMinutes),
      openingHours: hours is List
          ? [for (final h in asMaps(hours)) OpeningHours.fromJson(h)]
          : d.openingHours,
      lastBookingBeforeCloseMinutes:
          readInt(j, 'lastBookingBeforeCloseMinutes', d.lastBookingBeforeCloseMinutes),
      maxPartyOnline: readInt(j, 'maxPartyOnline', d.maxPartyOnline),
      maxDaysAhead: readInt(j, 'maxDaysAhead', d.maxDaysAhead),
      depositFromParty: readInt(j, 'depositFromParty', d.depositFromParty),
      depositPerPerson: readInt(j, 'depositPerPerson', d.depositPerPerson),
      reminderHoursBefore: readInt(j, 'reminderHoursBefore', d.reminderHoursBefore),
      freeCancelHoursBefore: readInt(j, 'freeCancelHoursBefore', d.freeCancelHoursBefore),
    );
  }
}
