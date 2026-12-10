import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/api_error.dart';
import '../providers.dart';
import 'entitlements_models.dart';

/// `--dart-define=SAAS_MOCK=true` runs the Subscription, Monitoring and
/// entitlement screens on in-memory data.
const saasMockEnabled = bool.fromEnvironment('SAAS_MOCK');

/// `GET /entitlements` for the current outlet.
abstract interface class EntitlementsRepository {
  Future<Entitlements> fetch();
}

final entitlementsRepositoryProvider = Provider<EntitlementsRepository>((ref) {
  if (saasMockEnabled) return MockEntitlementsRepository.shared;
  return HttpEntitlementsRepository(ref.watch(dioProvider));
});

class HttpEntitlementsRepository implements EntitlementsRepository {
  HttpEntitlementsRepository(this._dio);

  final Dio _dio;

  /// A 404 (older backend without entitlements) allows everything. Other
  /// failures are thrown as [ApiError]; the caller keeps the last map.
  @override
  Future<Entitlements> fetch() async {
    try {
      final res = await _dio.get('/entitlements');
      final data = res.data;
      if (data is! Map) return Entitlements.allowAll;
      return Entitlements.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return Entitlements.allowAll;
      throw ApiError.fromDio(e);
    }
  }
}

/// In-memory map. Tests and `SAAS_MOCK` set [current]; [fetchCount] counts calls.
class MockEntitlementsRepository implements EntitlementsRepository {
  MockEntitlementsRepository({Entitlements? current, this.failing = false})
      : current = current ?? Entitlements.allowAll;

  /// The map every Mock-backed screen starts from: Hop House on Growth.
  static final MockEntitlementsRepository shared = MockEntitlementsRepository(current: growthTrialEntitlements());

  Entitlements current;

  /// True makes [fetch] throw a network error.
  bool failing;
  int fetchCount = 0;

  @override
  Future<Entitlements> fetch() async {
    fetchCount++;
    if (failing) throw const ApiError(status: 0, message: 'offline');
    return current;
  }
}

/// Growth plan on trial: Accounting, HR, CRM, reservations, multi-outlet and the AI assistant locked.
Entitlements growthTrialEntitlements({AppMode mode = AppMode.normal, EntitlementBanner? banner}) {
  FeatureEntitlement included() => const FeatureEntitlement(allowed: true);
  FeatureEntitlement locked(String to) => FeatureEntitlement(
        allowed: false,
        reason: FeatureReasons.notInPlan,
        inPlan: 'NONE',
        upgradeTo: to,
      );
  return Entitlements(
    status: 'TRIAL',
    mode: mode,
    banner: banner,
    features: {
      'pos': included(),
      'kds': included(),
      'qr_ordering': included(),
      'inventory': included(),
      'procurement': included(),
      'queue': included(),
      'online_ordering': included(),
      'accounting': locked('pro'),
      'hr': locked('pro'),
      'crm': locked('pro'),
      'reservations': locked('pro'),
      'multi_outlet': locked('pro'),
      'ai_assistant': locked('pro'),
    },
    limits: const {
      'users': LimitUsage(limit: 15, used: 12),
      'screens': LimitUsage(limit: 5, used: 5),
      'outlets': LimitUsage(limit: 1, used: 1),
    },
  );
}
