import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/config/app_config.dart';

/// `--dart-define=QUEUE_MOCK=true` runs the public join and status pages on an
/// in-memory mock. Outlet code `PAUSED` shows the paused page and `OFF` the
/// self-join-off page.
const bool kPublicQueueMock = bool.fromEnvironment('QUEUE_MOCK');

/// GET /public/queue/:outletCode (PLAN 2.4).
class PublicQueueInfo {
  const PublicQueueInfo({
    required this.outletName,
    required this.open,
    required this.selfJoin,
    this.areas = const [],
    this.waitByGroup = const {},
  });

  final String outletName;

  /// enabled and not paused.
  final bool open;
  final bool selfJoin;
  final List<PublicQueueArea> areas;

  /// Quoted wait in minutes per party group `A` (1-2), `B` (3-4), `C` (5+).
  final Map<String, int> waitByGroup;

  /// The page shows the join form only when this is true.
  bool get canJoin => open && selfJoin;

  factory PublicQueueInfo.fromJson(Map<String, dynamic> json) {
    final wait = <String, int>{};
    final raw = json['waitByGroup'];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is num) wait[k.toString()] = v.toInt();
      });
    }
    return PublicQueueInfo(
      outletName: (json['outletName'] ?? '').toString(),
      open: json['open'] == true,
      selfJoin: json['selfJoin'] == true,
      areas: [
        for (final a in (json['areas'] as List<dynamic>? ?? const []))
          if (a is Map) PublicQueueArea(id: a['id'].toString(), name: (a['name'] ?? '').toString()),
      ],
      waitByGroup: wait,
    );
  }
}

class PublicQueueArea {
  const PublicQueueArea({required this.id, required this.name});
  final String id;
  final String name;
}

/// POST /public/queue/:outletCode/join result.
class PublicJoinResult {
  const PublicJoinResult({
    required this.publicToken,
    required this.token,
    required this.position,
    required this.etaMinutes,
  });

  final String publicToken;
  final String token;
  final int position;
  final int etaMinutes;

  factory PublicJoinResult.fromJson(Map<String, dynamic> json) => PublicJoinResult(
        publicToken: (json['publicToken'] ?? '').toString(),
        token: (json['token'] ?? '').toString(),
        position: (json['position'] as num?)?.toInt() ?? 0,
        etaMinutes: (json['etaMinutes'] as num?)?.toInt() ?? 0,
      );
}

enum PublicQueueStatus { waiting, onHold, called, seated, cancelled, noShow }

PublicQueueStatus parsePublicQueueStatus(String? wire) => switch (wire) {
      'ON_HOLD' => PublicQueueStatus.onHold,
      'CALLED' => PublicQueueStatus.called,
      'SEATED' => PublicQueueStatus.seated,
      'CANCELLED' => PublicQueueStatus.cancelled,
      'NO_SHOW' => PublicQueueStatus.noShow,
      _ => PublicQueueStatus.waiting,
    };

/// GET /public/queue/entry/:publicToken and the cancel call.
class PublicQueueEntry {
  const PublicQueueEntry({
    required this.outletName,
    required this.token,
    required this.status,
    this.position,
    this.etaMinutes,
    this.calledAt,
    this.graceUntil,
    this.partySize,
    this.joinedAt,
  });

  final String outletName;
  final int? partySize;
  final DateTime? joinedAt;
  final String token;
  final PublicQueueStatus status;
  final int? position;
  final int? etaMinutes;
  final DateTime? calledAt;
  final DateTime? graceUntil;

  /// Still in the queue: the guest can leave and the page keeps polling.
  bool get active =>
      status == PublicQueueStatus.waiting ||
      status == PublicQueueStatus.onHold ||
      status == PublicQueueStatus.called;

  factory PublicQueueEntry.fromJson(Map<String, dynamic> json) => PublicQueueEntry(
        outletName: (json['outletName'] ?? '').toString(),
        token: (json['token'] ?? '').toString(),
        status: parsePublicQueueStatus(json['status'] as String?),
        position: (json['position'] as num?)?.toInt(),
        etaMinutes: (json['etaMinutes'] as num?)?.toInt(),
        calledAt: DateTime.tryParse((json['calledAt'] ?? '').toString()),
        graceUntil: DateTime.tryParse((json['graceUntil'] ?? '').toString()),
        partySize: (json['partySize'] as num?)?.toInt(),
        joinedAt: DateTime.tryParse((json['joinedAt'] ?? '').toString()),
      );
}

/// The no-auth guest calls (PLAN 2.4). Failures are thrown as [ApiError] with
/// the server `code` (`SELF_JOIN_OFF`, `QUEUE_PAUSED`, `PHONE_INVALID`,
/// `CONSENT_REQUIRED`, `ALREADY_IN_QUEUE` with `details.publicToken`).
abstract interface class PublicQueueRepository {
  Future<PublicQueueInfo> info(String outletCode);

  Future<PublicJoinResult> join(
    String outletCode, {
    required String guestName,
    required String phone,
    required int partySize,
    String? areaId,
  });

  Future<PublicQueueEntry> entry(String publicToken);

  Future<PublicQueueEntry> cancel(String publicToken);
}

final publicQueueDioProvider = Provider<Dio>((ref) => Dio(BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    )));

class HttpPublicQueueRepository implements PublicQueueRepository {
  HttpPublicQueueRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  Map<String, dynamic> _map(dynamic data) =>
      data is Map ? Map<String, dynamic>.from(data) : const {};

  @override
  Future<PublicQueueInfo> info(String outletCode) => _guard(() async {
        final r = await _dio.get<dynamic>('/public/queue/${Uri.encodeComponent(outletCode)}');
        return PublicQueueInfo.fromJson(_map(r.data));
      });

  @override
  Future<PublicJoinResult> join(
    String outletCode, {
    required String guestName,
    required String phone,
    required int partySize,
    String? areaId,
  }) =>
      _guard(() async {
        final r = await _dio.post<dynamic>(
          '/public/queue/${Uri.encodeComponent(outletCode)}/join',
          data: {
            'guestName': guestName,
            'phone': phone,
            'partySize': partySize,
            if (areaId != null) 'areaId': areaId,
            'whatsappConsent': true,
          },
        );
        return PublicJoinResult.fromJson(_map(r.data));
      });

  @override
  Future<PublicQueueEntry> entry(String publicToken) => _guard(() async {
        final r = await _dio.get<dynamic>('/public/queue/entry/${Uri.encodeComponent(publicToken)}');
        return PublicQueueEntry.fromJson(_map(r.data));
      });

  @override
  Future<PublicQueueEntry> cancel(String publicToken) => _guard(() async {
        final r = await _dio
            .post<dynamic>('/public/queue/entry/${Uri.encodeComponent(publicToken)}/cancel');
        return PublicQueueEntry.fromJson(_map(r.data));
      });
}

/// In-memory mock. Outlet codes: `PAUSED`, `OFF`; anything else is open.
/// Joining the phone `9999999999` fails with ALREADY_IN_QUEUE.
class MockPublicQueueRepository implements PublicQueueRepository {
  MockPublicQueueRepository({PublicQueueEntry? seed}) {
    _entries['mock-token'] = seed ??
        const PublicQueueEntry(
          outletName: 'Pegs & Bottles',
          token: 'W-014',
          status: PublicQueueStatus.waiting,
          position: 3,
          etaMinutes: 25,
        );
  }

  final Map<String, PublicQueueEntry> _entries = {};

  /// Tests and the mock UI change a status through this.
  void setEntry(String publicToken, PublicQueueEntry entry) => _entries[publicToken] = entry;

  @override
  Future<PublicQueueInfo> info(String outletCode) async => PublicQueueInfo(
        outletName: 'Pegs & Bottles',
        open: outletCode != 'PAUSED',
        selfJoin: outletCode != 'OFF',
        areas: const [
          PublicQueueArea(id: 'a-roof', name: 'Rooftop'),
          PublicQueueArea(id: 'a-in', name: 'Indoor'),
        ],
        waitByGroup: const {'A': 25, 'B': 15, 'C': 35},
      );

  @override
  Future<PublicJoinResult> join(
    String outletCode, {
    required String guestName,
    required String phone,
    required int partySize,
    String? areaId,
  }) async {
    if (phone == '9999999999') {
      throw const ApiError(
        status: 409,
        code: 'ALREADY_IN_QUEUE',
        message: 'Already in the queue',
        details: {'publicToken': 'mock-token'},
      );
    }
    final token = 'W-${(14 + _entries.length).toString().padLeft(3, '0')}';
    final key = 'mock-${_entries.length}';
    _entries[key] = PublicQueueEntry(
      outletName: 'Pegs & Bottles',
      token: token,
      status: PublicQueueStatus.waiting,
      position: 3,
      etaMinutes: 25,
    );
    return PublicJoinResult(publicToken: key, token: token, position: 3, etaMinutes: 25);
  }

  @override
  Future<PublicQueueEntry> entry(String publicToken) async {
    final e = _entries[publicToken];
    if (e == null) {
      throw const ApiError(status: 404, code: 'QUEUE_ENTRY_NOT_FOUND', message: 'Not found');
    }
    return e;
  }

  @override
  Future<PublicQueueEntry> cancel(String publicToken) async {
    final e = await entry(publicToken);
    final next = PublicQueueEntry(
      outletName: e.outletName,
      token: e.token,
      status: PublicQueueStatus.cancelled,
    );
    _entries[publicToken] = next;
    return next;
  }
}

final publicQueueRepositoryProvider = Provider<PublicQueueRepository>((ref) =>
    kPublicQueueMock
        ? MockPublicQueueRepository()
        : HttpPublicQueueRepository(ref.watch(publicQueueDioProvider)));
