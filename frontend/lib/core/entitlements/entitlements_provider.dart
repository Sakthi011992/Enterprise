import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_controller.dart';
import '../providers.dart';
import 'entitlements_models.dart';
import 'entitlements_repository.dart';

/// "Now" for the countdown chip, banners and invoices. Tests override it.
final saasClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// How often the map is re-read while signed in. Null turns the timer off (tests).
final entitlementsRefreshIntervalProvider = Provider<Duration?>((ref) => const Duration(seconds: 60));

/// Owns the entitlement map. Starts as "everything allowed" and keeps the last
/// good map when a refresh fails.
class EntitlementsNotifier extends StateNotifier<Entitlements> {
  EntitlementsNotifier(this._repo, {required bool Function() signedIn})
      : _signedIn = signedIn,
        super(Entitlements.allowAll);

  final EntitlementsRepository _repo;
  final bool Function() _signedIn;
  Future<void>? _inflight;

  /// Re-reads `GET /entitlements`. Does nothing while signed out; calls made
  /// while a read is running share that read.
  Future<void> refresh() {
    if (!_signedIn()) return Future<void>.value();
    return _inflight ??= _load();
  }

  Future<void> _load() async {
    try {
      final next = await _repo.fetch();
      if (mounted) state = next;
    } catch (_) {
      // Unreachable API: keep what we have (allow-all when we never had a map).
    } finally {
      _inflight = null;
    }
  }

  /// Back to "everything allowed" (sign-out).
  void reset() {
    if (mounted && !identical(state, Entitlements.allowAll)) state = Entitlements.allowAll;
  }
}

final entitlementsProvider = StateNotifierProvider<EntitlementsNotifier, Entitlements>((ref) {
  final notifier = EntitlementsNotifier(
    ref.watch(entitlementsRepositoryProvider),
    signedIn: () => ref.read(sessionProvider).session != null,
  );
  // Login, outlet switch and sign-out: the user and outlet ids are the key.
  ref.listen<String?>(
    sessionProvider.select((s) {
      final session = s.session;
      return session == null ? null : '${session.user.id}|${session.outlet.id}';
    }),
    (previous, next) {
      if (next == null) {
        notifier.reset();
      } else {
        notifier.refresh();
      }
    },
    fireImmediately: true,
  );
  final interval = ref.watch(entitlementsRefreshIntervalProvider);
  Timer? timer;
  if (interval != null) {
    timer = Timer.periodic(interval, (_) => notifier.refresh());
  }
  ref.onDispose(() => timer?.cancel());
  return notifier;
});

/// False in READ_ONLY and SUSPENDED. The POS new-order buttons read this.
final canWriteProvider = Provider<bool>(
  (ref) => ref.watch(entitlementsProvider.select((e) => e.canWrite)),
);

/// True when [featureKey] is allowed at the current outlet.
final featureAllowedProvider = Provider.family<bool, String>(
  (ref, featureKey) => ref.watch(entitlementsProvider.select((e) => e.allows(featureKey))),
);

/// Error codes that mean the entitlements changed under us.
const entitlementErrorCodes = {
  'FEATURE_NOT_IN_PLAN',
  'FEATURE_OFF_AT_OUTLET',
  'SUBSCRIPTION_READ_ONLY',
  'SUBSCRIPTION_SUSPENDED',
  'LIMIT_REACHED',
};

/// Re-reads the map after a 402/403 feature error (never for `/entitlements` itself).
class EntitlementsInterceptor extends Interceptor {
  EntitlementsInterceptor(this._onFeatureError);

  final void Function() _onFeatureError;

  /// True for a response that carries one of [entitlementErrorCodes].
  static bool isFeatureError(DioException err) {
    final status = err.response?.statusCode;
    if (status != 402 && status != 403) return false;
    if (err.requestOptions.path.contains('/entitlements')) return false;
    final data = err.response?.data;
    final code = data is Map ? data['code'] : null;
    return code is String && entitlementErrorCodes.contains(code);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (isFeatureError(err)) _onFeatureError();
    handler.next(err);
  }
}

/// Adds [EntitlementsInterceptor] to the shared Dio while watched, and removes
/// it on dispose. Watched by the app (`saasLifecycleProvider`), not by tests.
final entitlementsDioHookProvider = Provider<void>((ref) {
  final dio = ref.watch(dioProvider);
  final interceptor = EntitlementsInterceptor(
    () => ref.read(entitlementsProvider.notifier).refresh(),
  );
  dio.interceptors.add(interceptor);
  ref.onDispose(() => dio.interceptors.remove(interceptor));
});
