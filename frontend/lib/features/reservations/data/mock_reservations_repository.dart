import '../../../core/auth/api_error.dart';
import '../../floor/data/floor_repository.dart';
import 'reservation_models.dart';
import 'reservations_repository.dart';

/// In-memory staff repository for `RESERVATIONS_MOCK=true` and the widget
/// tests. Holds the Customers board's three bookings for the day of [now]:
/// 20:00 Birthday - Kavya 12 on R7+R8 (Rs 5,000 paid, Seated), 21:30 Arjun N 6
/// on R9 (Rs 1,000 paid, Confirmed), 22:00 Match night group 8 Indoor (no
/// deposit, no table, Unconfirmed).
class MockReservationsRepository implements ReservationsRepository {
  MockReservationsRepository({DateTime? now, ReservationConfig? config})
      : _config = config ?? const ReservationConfig(onlineBooking: true) {
    final today = now ?? DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    DateTime at(int h, int m) => DateTime(day.year, day.month, day.day, h, m);
    _rows.addAll([
      Reservation(
        id: 'res-1',
        guestName: 'Kavya',
        phoneMasked: '98•••••10',
        partySize: 12,
        startAt: at(20, 0),
        endAt: at(22, 0),
        area: _rooftop,
        tables: [_tableRef('t-r7'), _tableRef('t-r8')],
        occasion: 'Birthday',
        status: ReservationStatuses.seated,
        deposit: const ReservationDeposit(
          status: DepositStatuses.paid,
          amount: '5000.00',
          method: DepositMethods.cash,
          requiredAmount: '3000.00',
        ),
        whatsappConsent: true,
        lastMessage: const ReservationLastMessage(kind: 'RES_CONFIRMED', status: 'READ'),
      ),
      Reservation(
        id: 'res-2',
        guestName: 'Arjun N',
        phoneMasked: '98•••••30',
        partySize: 6,
        startAt: at(21, 30),
        endAt: at(23, 30),
        area: _rooftop,
        tables: [_tableRef('t-r9')],
        status: ReservationStatuses.confirmed,
        deposit: const ReservationDeposit(
          status: DepositStatuses.paid,
          amount: '1000.00',
          method: DepositMethods.upi,
          requiredAmount: '1500.00',
        ),
        whatsappConsent: true,
        lastMessage: const ReservationLastMessage(kind: 'RES_CONFIRMED', status: 'DELIVERED'),
      ),
      Reservation(
        id: 'res-3',
        guestName: 'Match night group',
        phoneMasked: '99•••••77',
        partySize: 8,
        startAt: at(22, 0),
        endAt: at(0, 0).add(const Duration(days: 1)),
        area: _indoor,
        status: ReservationStatuses.unconfirmed,
        source: 'ONLINE',
        deposit: const ReservationDeposit(requiredAmount: '2000.00'),
        whatsappConsent: true,
      ),
    ]);
  }

  static const _rooftop = ResRef(id: 'a-roof', name: 'Rooftop');
  static const _indoor = ResRef(id: 'a-in', name: 'Indoor');
  static const _bar = ResRef(id: 'a-bar', name: 'Bar counter');

  static FloorTable _t(String id, String name, String areaId, int seats, {String status = 'FREE'}) =>
      FloorTable(
        id: id,
        name: name,
        areaId: areaId,
        seats: seats,
        shape: 'SQUARE',
        posX: 0,
        posY: 0,
        status: status,
      );

  final List<FloorTable> _tables = [
    _t('t-r5', 'R5', 'a-roof', 4),
    _t('t-r7', 'R7', 'a-roof', 6, status: 'OCCUPIED'),
    _t('t-r8', 'R8', 'a-roof', 6, status: 'OCCUPIED'),
    _t('t-r9', 'R9', 'a-roof', 6, status: 'RESERVED'),
    _t('t-i1', 'I1', 'a-in', 4),
    _t('t-i2', 'I2', 'a-in', 4),
    _t('t-i3', 'I3', 'a-in', 8),
    _t('t-b1', 'B1', 'a-bar', 2),
  ];

  ResTable _tableRef(String id) {
    final t = _tables.firstWhere((t) => t.id == id);
    return ResTable(id: t.id, name: t.name, seats: t.seats);
  }

  final List<Reservation> _rows = [];
  ReservationConfig _config;
  int _next = 4;

  /// Calls made, for example `seat:res-2`, `cancel:res-3`.
  final List<String> log = [];
  ReservationDraft? lastCreate;
  Map<String, dynamic>? lastUpdate;
  List<String>? lastSeatTableIds;
  DepositInput? lastDeposit;
  String? lastCancelDeposit;
  String? lastNoShowDeposit;
  ReservationConfig? lastSavedConfig;

  /// The next call throws this once.
  ApiError? failNext;

  /// The next [create] and [update] throw this once.
  ApiError? failNextSave;

  void _maybeFail() {
    final e = failNext;
    if (e != null) {
      failNext = null;
      throw e;
    }
  }

  Reservation _find(String id) => _rows.firstWhere(
        (r) => r.id == id,
        orElse: () => throw const ApiError(
          status: 404,
          code: 'RESERVATION_NOT_FOUND',
          message: 'Reservation not found',
        ),
      );

  Reservation _put(Reservation r) {
    final i = _rows.indexWhere((x) => x.id == r.id);
    _rows[i] = r;
    return r;
  }

  static String dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<List<Reservation>> list({required String date}) async {
    _maybeFail();
    final rows = [for (final r in _rows) if (dateKey(r.startAt) == date) r];
    rows.sort((a, b) => a.startAt.compareTo(b.startAt));
    return rows;
  }

  @override
  Future<Availability> availability({
    required String date,
    required int partySize,
    String? areaId,
  }) async {
    _maybeFail();
    final parts = date.split('-').map(int.parse).toList();
    final slots = <AvailabilitySlot>[];
    for (var i = 0; i < 12; i++) {
      final start = DateTime(parts[0], parts[1], parts[2], 18 + i ~/ 2, (i % 2) * 30);
      final end = start.add(Duration(minutes: _config.durationMinutes));
      final busy = <String>{
        for (final r in _rows)
          if (r.isActive && r.startAt.isBefore(end) && r.endAt.isAfter(start)) ...r.tableIds,
      };
      final fits = [
        for (final t in _tables)
          if (t.seats >= partySize && !busy.contains(t.id) && (areaId == null || t.areaId == areaId)) t,
      ]..sort((a, b) => a.seats.compareTo(b.seats));
      slots.add(AvailabilitySlot(
        start: start,
        available: fits.isNotEmpty,
        suggestedTables: fits.isEmpty
            ? const []
            : [ResTable(id: fits.first.id, name: fits.first.name, seats: fits.first.seats)],
      ));
    }
    final deposit = partySize >= _config.depositFromParty && _config.depositFromParty > 0
        ? partySize * _config.depositPerPerson
        : 0;
    return Availability(slots: slots, depositRequired: deposit.toStringAsFixed(2));
  }

  @override
  Future<Reservation> create(ReservationDraft draft) async {
    _maybeFail();
    final e = failNextSave;
    if (e != null) {
      failNextSave = null;
      throw e;
    }
    lastCreate = draft;
    log.add('create');
    final tables = [for (final id in draft.tableIds ?? const <String>[]) _tableRef(id)];
    final area = [_rooftop, _indoor, _bar].where((a) => a.id == draft.areaId);
    final deposit = draft.deposit;
    final created = Reservation(
      id: 'res-${_next++}',
      guestName: draft.guestName,
      phoneMasked: (draft.phone ?? '').length >= 4 ? '98•••••${draft.phone!.substring(draft.phone!.length - 2)}' : '',
      partySize: draft.partySize,
      startAt: draft.startAt,
      endAt: draft.startAt.add(Duration(minutes: _config.durationMinutes)),
      area: area.isEmpty ? null : area.first,
      tables: tables,
      occasion: draft.occasion,
      notes: draft.notes,
      status: draft.status ?? ReservationStatuses.confirmed,
      deposit: deposit == null
          ? const ReservationDeposit()
          : ReservationDeposit(
              status: DepositStatuses.paid,
              amount: deposit.amount,
              method: deposit.method,
            ),
      whatsappConsent: draft.whatsappConsent,
    );
    _rows.add(created);
    return created;
  }

  @override
  Future<Reservation> update(String id, Map<String, dynamic> changes) async {
    _maybeFail();
    final e = failNextSave;
    if (e != null) {
      failNextSave = null;
      throw e;
    }
    lastUpdate = changes;
    log.add('update:$id');
    var r = _find(id);
    if (changes['guestName'] is String) r = r.copyWith(guestName: changes['guestName'] as String);
    if (changes['partySize'] is int) r = r.copyWith(partySize: changes['partySize'] as int);
    if (changes['startAt'] is String) {
      final start = DateTime.parse(changes['startAt'] as String).toLocal();
      r = r.copyWith(startAt: start, endAt: start.add(Duration(minutes: _config.durationMinutes)));
    }
    if (changes['tableIds'] is List) {
      r = r.copyWith(tables: [for (final t in changes['tableIds'] as List) _tableRef(t as String)]);
    }
    if (changes.containsKey('occasion')) r = r.copyWith(occasion: changes['occasion'] as String?);
    if (changes.containsKey('notes')) r = r.copyWith(notes: changes['notes'] as String?);
    return _put(r);
  }

  @override
  Future<Reservation> confirm(String id) async {
    _maybeFail();
    log.add('confirm:$id');
    return _put(_find(id).copyWith(status: ReservationStatuses.confirmed));
  }

  @override
  Future<Reservation> seat(String id, {List<String>? tableIds}) async {
    _maybeFail();
    log.add('seat:$id');
    lastSeatTableIds = tableIds;
    return _put(_find(id).copyWith(status: ReservationStatuses.seated));
  }

  @override
  Future<Reservation> complete(String id) async {
    _maybeFail();
    log.add('complete:$id');
    return _put(_find(id).copyWith(status: ReservationStatuses.completed));
  }

  @override
  Future<Reservation> cancel(String id, {String? reason, String? deposit}) async {
    _maybeFail();
    log.add('cancel:$id');
    lastCancelDeposit = deposit;
    return _put(_find(id).copyWith(status: ReservationStatuses.cancelled));
  }

  @override
  Future<Reservation> noShow(String id, {String? deposit}) async {
    _maybeFail();
    log.add('no-show:$id');
    lastNoShowDeposit = deposit;
    return _put(_find(id).copyWith(status: ReservationStatuses.noShow));
  }

  @override
  Future<Reservation> recordDeposit(String id, DepositInput deposit) async {
    _maybeFail();
    log.add('deposit:$id');
    lastDeposit = deposit;
    return _put(_find(id).copyWith(
      deposit: ReservationDeposit(
        status: DepositStatuses.paid,
        amount: deposit.amount,
        method: deposit.method,
      ),
    ));
  }

  @override
  Future<Reservation> remind(String id) async {
    _maybeFail();
    log.add('remind:$id');
    return _put(_find(id).copyWith(
      lastMessage: const ReservationLastMessage(kind: 'RES_REMINDER', status: 'QUEUED'),
    ));
  }

  @override
  Future<ReservationConfig> config() async {
    _maybeFail();
    return _config;
  }

  @override
  Future<ReservationConfig> saveConfig(ReservationConfig config) async {
    _maybeFail();
    log.add('save-config');
    lastSavedConfig = config;
    return _config = config;
  }

  @override
  Future<List<FloorArea>> areas() async => const [
        FloorArea(id: 'a-roof', name: 'Rooftop'),
        FloorArea(id: 'a-in', name: 'Indoor'),
        FloorArea(id: 'a-bar', name: 'Bar counter'),
      ];

  @override
  Future<List<FloorTable>> tables() async => List.of(_tables);

  @override
  Future<OrderReservationDeposit> depositForOrder(String orderId) async =>
      orderId == 'order-r9'
          ? const OrderReservationDeposit(reservationId: 'res-2', amount: '1000.00')
          : const OrderReservationDeposit();
}
