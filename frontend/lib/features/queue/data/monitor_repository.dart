import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/config/app_config.dart';
import '../../../core/providers.dart' show sessionStoreProvider;

/// `--dart-define=QUEUE_MOCK=true` runs the waiting-area monitor on fixtures.
const bool kMonitorMock = bool.fromEnvironment('QUEUE_MOCK');

/// One party on the monitor. Names arrive already shortened ("Rahul S.").
class MonitorEntry {
  const MonitorEntry({
    required this.token,
    required this.name,
    this.partySize,
    this.status = 'WAITING',
    this.etaMinutes,
  });

  final String token;
  final String name;
  final int? partySize;

  /// `WAITING` or `ON_HOLD` (only set for the waiting list).
  final String status;
  final int? etaMinutes;

  bool get onHold => status == 'ON_HOLD';

  factory MonitorEntry.fromJson(Map<String, dynamic> json) => MonitorEntry(
        token: (json['token'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        partySize: (json['partySize'] as num?)?.toInt(),
        status: (json['status'] ?? 'WAITING').toString(),
        etaMinutes: (json['etaMinutes'] as num?)?.toInt(),
      );
}

/// GET /queue/monitor (PLAN 2.7).
class MonitorView {
  const MonitorView({
    required this.outletName,
    required this.now,
    this.languages = const ['en'],
    this.nowCalling = const [],
    this.waiting = const [],
    this.upNext = const [],
    this.promo = const [],
    this.selfJoinUrl,
    this.minAge = 25,
  });

  final String outletName;
  final DateTime now;

  /// Language codes the monitor rotates through, every 15 s.
  final List<String> languages;
  final List<MonitorEntry> nowCalling;
  final List<MonitorEntry> waiting;
  final List<MonitorEntry> upNext;
  final List<String> promo;

  /// Null when self-join is off: the QR code is hidden.
  final String? selfJoinUrl;

  /// Legal drinking age for the footer (the outlet's guest ordering setting).
  final int minAge;

  factory MonitorView.fromJson(Map<String, dynamic> json) {
    List<MonitorEntry> entries(String key) => [
          for (final e in (json[key] as List<dynamic>? ?? const []))
            if (e is Map) MonitorEntry.fromJson(Map<String, dynamic>.from(e)),
        ];
    final langs = [
      for (final l in (json['languages'] as List<dynamic>? ?? const [])) l.toString(),
    ];
    return MonitorView(
      outletName: (json['outletName'] ?? '').toString(),
      now: DateTime.tryParse((json['now'] ?? '').toString()) ?? DateTime.now(),
      languages: langs.isEmpty ? const ['en'] : langs,
      nowCalling: entries('nowCalling'),
      waiting: entries('waiting'),
      upNext: entries('upNext'),
      promo: [
        for (final p in (json['promo'] as List<dynamic>? ?? const [])) p.toString(),
      ],
      selfJoinUrl: json['selfJoinUrl'] as String?,
      minAge: (json['minAge'] as num?)?.toInt() ?? 25,
    );
  }
}

abstract interface class MonitorRepository {
  /// GET /queue/monitor with the TV device key (or a staff JWT).
  /// Throws [ApiError]; status 0 means offline, `DEVICE_INVALID` means the
  /// device key is missing or wrong.
  Future<MonitorView> fetch();
}

/// Dio for the TV: sends the stored device key (the same one the PIN screen
/// saves for the kiosk) as `X-Device-Key`. When there is no key but a staff
/// session exists (a manager previewing the screen) it sends the bearer token.
/// It never runs the refresh flow, so a TV never bounces to the login screen.
final monitorDioProvider = Provider<Dio>((ref) {
  final dio = Dio(BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
  ));
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    try {
      final session = ref.read(sessionStoreProvider);
      final key = session.deviceKey;
      if (key != null) {
        options.headers['X-Device-Key'] = key;
      } else if (session.accessToken != null) {
        options.headers['Authorization'] = 'Bearer ${session.accessToken}';
      }
    } catch (_) {
      // Session store not wired (tests): send the request without credentials.
    }
    handler.next(options);
  }));
  return dio;
});

class HttpMonitorRepository implements MonitorRepository {
  HttpMonitorRepository(this._dio);

  final Dio _dio;

  @override
  Future<MonitorView> fetch() async {
    try {
      final r = await _dio.get<dynamic>('/queue/monitor');
      final data = r.data;
      return MonitorView.fromJson(data is Map ? Map<String, dynamic>.from(data) : const {});
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }
}

/// Fixture from the QueueMonitor board.
class MockMonitorRepository implements MonitorRepository {
  MockMonitorRepository({this.selfJoinUrl = 'http://localhost:8080/q/PB01'});

  final String? selfJoinUrl;

  @override
  Future<MonitorView> fetch() async => MonitorView(
        outletName: 'Pegs & Bottles',
        now: DateTime.now(),
        languages: const ['en', 'ta', 'hi'],
        nowCalling: const [MonitorEntry(token: 'W-008', name: 'Rahul S.')],
        waiting: const [
          MonitorEntry(token: 'W-011', name: 'Vikram', partySize: 3, status: 'ON_HOLD'),
          MonitorEntry(token: 'W-012', name: 'Ananya', partySize: 2, etaMinutes: 20),
          MonitorEntry(token: 'W-013', name: 'Group', partySize: 8, etaMinutes: 35),
          MonitorEntry(token: 'W-014', name: 'Deepa', partySize: 2, etaMinutes: 25),
        ],
        upNext: const [
          MonitorEntry(token: 'W-009', name: 'Sana K.', partySize: 6),
          MonitorEntry(token: 'W-010', name: 'Priya M.', partySize: 2),
        ],
        promo: const [
          'Happy hour at the bar until 8 pm',
          "Start a bar tab. It moves to your table when you're seated.",
        ],
        selfJoinUrl: selfJoinUrl,
      );
}

final monitorRepositoryProvider = Provider<MonitorRepository>((ref) =>
    kMonitorMock ? MockMonitorRepository() : HttpMonitorRepository(ref.watch(monitorDioProvider)));
