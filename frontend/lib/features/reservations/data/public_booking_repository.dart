import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/config/app_config.dart';
import '../../pos/data/pos_models.dart';

/// `--dart-define=RESERVATIONS_MOCK=true` runs the public booking and status
/// pages on an in-memory mock. Outlet code `OFF` shows the online-booking-off
/// page. Booking with the phone 9999999999 fails with SLOT_UNAVAILABLE once.
const bool kPublicBookingMock = bool.fromEnvironment('RESERVATIONS_MOCK');

/// An area the guest can pick.
class PublicBookingArea {
  const PublicBookingArea({required this.id, required this.name});

  final String id;
  final String name;
}

/// One time on the slot grid. Full slots are struck out.
class PublicSlot {
  const PublicSlot({required this.start, required this.available});

  final DateTime start;
  final bool available;
}

/// GET /public/reservations/:outletCode (PLAN 2.5).
class PublicBookingInfo {
  const PublicBookingInfo({
    required this.outletName,
    required this.onlineBooking,
    this.areas = const [],
    this.slots = const [],
    this.depositRequired = '0.00',
    this.freeCancelHoursBefore = 4,
    this.maxPartyOnline = 10,
    this.maxDaysAhead = 30,
  });

  final String outletName;
  final bool onlineBooking;
  final List<PublicBookingArea> areas;
  final List<PublicSlot> slots;

  /// Money text. "0.00" means no deposit.
  final String depositRequired;
  final int freeCancelHoursBefore;
  final int maxPartyOnline;
  final int maxDaysAhead;

  bool get needsDeposit => moneyValue(depositRequired) > 0;

  PublicBookingInfo copyWith({bool? onlineBooking, List<PublicSlot>? slots}) => PublicBookingInfo(
        outletName: outletName,
        onlineBooking: onlineBooking ?? this.onlineBooking,
        areas: areas,
        slots: slots ?? this.slots,
        depositRequired: depositRequired,
        freeCancelHoursBefore: freeCancelHoursBefore,
        maxPartyOnline: maxPartyOnline,
        maxDaysAhead: maxDaysAhead,
      );

  factory PublicBookingInfo.fromJson(Map<String, dynamic> j) => PublicBookingInfo(
        outletName: readString(j, 'outletName'),
        onlineBooking: readBool(j, 'onlineBooking'),
        areas: [
          for (final a in asMaps(j['areas']))
            PublicBookingArea(id: readString(a, 'id'), name: readString(a, 'name')),
        ],
        slots: [
          for (final s in asMaps(j['slots']))
            if (readDate(s, 'start') != null)
              PublicSlot(start: readDate(s, 'start')!.toLocal(), available: readBool(s, 'available')),
        ],
        depositRequired: readMoney(j, 'depositRequired'),
        freeCancelHoursBefore: readInt(j, 'freeCancelHoursBefore', 4),
        maxPartyOnline: readInt(j, 'maxPartyOnline', 10),
        maxDaysAhead: readInt(j, 'maxDaysAhead', 30),
      );
}

/// POST /public/reservations/:outletCode result.
class PublicBookingResult {
  const PublicBookingResult({
    required this.publicToken,
    required this.status,
    required this.startAt,
    this.depositRequired = '0.00',
  });

  final String publicToken;
  final String status;
  final DateTime startAt;
  final String depositRequired;

  factory PublicBookingResult.fromJson(Map<String, dynamic> j) => PublicBookingResult(
        publicToken: readString(j, 'publicToken'),
        status: readString(j, 'status', 'UNCONFIRMED'),
        startAt: readDate(j, 'startAt')?.toLocal() ?? DateTime.now(),
        depositRequired: readMoney(j, 'depositRequired'),
      );
}

/// Status of a booking as the guest sees it.
enum PublicBookingStatus { unconfirmed, confirmed, seated, completed, cancelled, noShow }

PublicBookingStatus parsePublicBookingStatus(String? wire) => switch (wire) {
      'CONFIRMED' => PublicBookingStatus.confirmed,
      'SEATED' => PublicBookingStatus.seated,
      'COMPLETED' => PublicBookingStatus.completed,
      'CANCELLED' => PublicBookingStatus.cancelled,
      'NO_SHOW' => PublicBookingStatus.noShow,
      _ => PublicBookingStatus.unconfirmed,
    };

/// GET /public/reservations/booking/:publicToken and the cancel call.
///
/// PLAN 2.5 names the endpoints but not the body. The page reads
/// `{outletName, guestName, partySize, startAt, status, area?, depositRequired?,
/// freeCancelHoursBefore?}` and tolerates missing keys.
class PublicBooking {
  const PublicBooking({
    required this.outletName,
    required this.status,
    required this.startAt,
    this.guestName = '',
    this.partySize = 0,
    this.areaName,
    this.depositRequired = '0.00',
    this.freeCancelHoursBefore,
  });

  final String outletName;
  final PublicBookingStatus status;
  final DateTime startAt;
  final String guestName;
  final int partySize;
  final String? areaName;
  final String depositRequired;
  final int? freeCancelHoursBefore;

  bool get needsDeposit => moneyValue(depositRequired) > 0;

  /// Still on the books: the guest can cancel and the page keeps polling.
  bool get active =>
      status == PublicBookingStatus.unconfirmed || status == PublicBookingStatus.confirmed;

  factory PublicBooking.fromJson(Map<String, dynamic> j) {
    final area = j['area'];
    return PublicBooking(
      outletName: readString(j, 'outletName'),
      status: parsePublicBookingStatus(readStringOrNull(j, 'status')),
      startAt: readDate(j, 'startAt')?.toLocal() ?? DateTime.now(),
      guestName: readString(j, 'guestName'),
      partySize: readInt(j, 'partySize'),
      areaName: area is Map ? readStringOrNull(asMap(area), 'name') : readStringOrNull(j, 'areaName'),
      depositRequired: readMoney(j, 'depositRequired'),
      freeCancelHoursBefore: readIntOrNull(j, 'freeCancelHoursBefore'),
    );
  }
}

/// The no-auth guest calls (PLAN 2.5). Failures are thrown as [ApiError] with
/// the server `code` (`ONLINE_BOOKING_OFF`, `SLOT_UNAVAILABLE`,
/// `PARTY_TOO_LARGE`, `TOO_FAR_AHEAD`, `PHONE_INVALID`, `CONSENT_REQUIRED`).
abstract interface class PublicBookingRepository {
  /// [date] is `YYYY-MM-DD`.
  Future<PublicBookingInfo> info(
    String outletCode, {
    required String date,
    required int partySize,
    String? areaId,
  });

  Future<PublicBookingResult> book(
    String outletCode, {
    required String guestName,
    required String phone,
    required int partySize,
    required DateTime startAt,
    String? areaId,
    String? occasion,
  });

  Future<PublicBooking> booking(String publicToken);

  Future<PublicBooking> cancel(String publicToken);
}

final publicBookingDioProvider = Provider<Dio>((ref) => Dio(BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    )));

class HttpPublicBookingRepository implements PublicBookingRepository {
  HttpPublicBookingRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<PublicBookingInfo> info(
    String outletCode, {
    required String date,
    required int partySize,
    String? areaId,
  }) =>
      _guard(() async {
        final r = await _dio.get<dynamic>(
          '/public/reservations/${Uri.encodeComponent(outletCode)}',
          queryParameters: {
            'date': date,
            'partySize': partySize,
            if (areaId != null) 'areaId': areaId,
          },
        );
        return PublicBookingInfo.fromJson(asMap(r.data));
      });

  @override
  Future<PublicBookingResult> book(
    String outletCode, {
    required String guestName,
    required String phone,
    required int partySize,
    required DateTime startAt,
    String? areaId,
    String? occasion,
  }) =>
      _guard(() async {
        final r = await _dio.post<dynamic>(
          '/public/reservations/${Uri.encodeComponent(outletCode)}',
          data: {
            'guestName': guestName,
            'phone': phone,
            'partySize': partySize,
            'startAt': startAt.toUtc().toIso8601String(),
            if (areaId != null) 'areaId': areaId,
            if (occasion != null && occasion.isNotEmpty) 'occasion': occasion,
            'whatsappConsent': true,
          },
        );
        return PublicBookingResult.fromJson(asMap(r.data));
      });

  @override
  Future<PublicBooking> booking(String publicToken) => _guard(() async {
        final r = await _dio
            .get<dynamic>('/public/reservations/booking/${Uri.encodeComponent(publicToken)}');
        return PublicBooking.fromJson(asMap(r.data));
      });

  @override
  Future<PublicBooking> cancel(String publicToken) => _guard(() async {
        final r = await _dio.post<dynamic>(
            '/public/reservations/booking/${Uri.encodeComponent(publicToken)}/cancel');
        return PublicBooking.fromJson(asMap(r.data));
      });
}

/// In-memory mock. Outlet code `OFF` has online booking off; any other code is
/// open. Slots 7:00 pm to 10:00 pm every 30 minutes, with 7:30 pm and 9:00 pm
/// full. Booking the phone `9999999999` fails once with SLOT_UNAVAILABLE.
class MockPublicBookingRepository implements PublicBookingRepository {
  MockPublicBookingRepository() {
    final t = DateTime.now().add(const Duration(days: 1));
    _bookings['mock-token'] = PublicBooking(
      outletName: 'Pegs & Bottles',
      status: PublicBookingStatus.unconfirmed,
      startAt: DateTime(t.year, t.month, t.day, 20, 0),
      guestName: 'Arjun N',
      partySize: 4,
      areaName: 'Rooftop',
    );
  }

  final Map<String, PublicBooking> _bookings = {};
  bool _failedOnce = false;

  /// Tests and the mock UI change a booking through this.
  void setBooking(String publicToken, PublicBooking booking) => _bookings[publicToken] = booking;

  @override
  Future<PublicBookingInfo> info(
    String outletCode, {
    required String date,
    required int partySize,
    String? areaId,
  }) async {
    final parts = date.split('-').map(int.parse).toList();
    return PublicBookingInfo(
      outletName: 'Pegs & Bottles',
      onlineBooking: outletCode != 'OFF',
      areas: const [
        PublicBookingArea(id: 'a-roof', name: 'Rooftop'),
        PublicBookingArea(id: 'a-in', name: 'Indoor'),
        PublicBookingArea(id: 'a-bar', name: 'Bar counter'),
      ],
      slots: [
        for (var i = 0; i < 7; i++)
          PublicSlot(
            start: DateTime(parts[0], parts[1], parts[2], 19 + i ~/ 2, (i % 2) * 30),
            available: i != 1 && i != 4,
          ),
      ],
      depositRequired: partySize >= 6 ? (partySize * 250).toStringAsFixed(2) : '0.00',
    );
  }

  @override
  Future<PublicBookingResult> book(
    String outletCode, {
    required String guestName,
    required String phone,
    required int partySize,
    required DateTime startAt,
    String? areaId,
    String? occasion,
  }) async {
    if (phone == '9999999999' && !_failedOnce) {
      _failedOnce = true;
      throw const ApiError(status: 409, code: 'SLOT_UNAVAILABLE', message: 'That time was just taken');
    }
    final key = 'mock-${_bookings.length}';
    _bookings[key] = PublicBooking(
      outletName: 'Pegs & Bottles',
      status: PublicBookingStatus.unconfirmed,
      startAt: startAt,
      guestName: guestName,
      partySize: partySize,
      depositRequired: partySize >= 6 ? (partySize * 250).toStringAsFixed(2) : '0.00',
    );
    return PublicBookingResult(
      publicToken: key,
      status: 'UNCONFIRMED',
      startAt: startAt,
      depositRequired: _bookings[key]!.depositRequired,
    );
  }

  @override
  Future<PublicBooking> booking(String publicToken) async {
    final b = _bookings[publicToken];
    if (b == null) {
      throw const ApiError(status: 404, code: 'RESERVATION_NOT_FOUND', message: 'Not found');
    }
    return b;
  }

  @override
  Future<PublicBooking> cancel(String publicToken) async {
    final b = await booking(publicToken);
    final next = PublicBooking(
      outletName: b.outletName,
      status: PublicBookingStatus.cancelled,
      startAt: b.startAt,
      guestName: b.guestName,
      partySize: b.partySize,
      areaName: b.areaName,
      depositRequired: b.depositRequired,
    );
    _bookings[publicToken] = next;
    return next;
  }
}

final publicBookingRepositoryProvider = Provider<PublicBookingRepository>((ref) =>
    kPublicBookingMock
        ? MockPublicBookingRepository()
        : HttpPublicBookingRepository(ref.watch(publicBookingDioProvider)));
