import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import 'platform_session_store.dart';

/// Bumped when the platform refresh token is rejected and the console session is cleared. The platform session
/// controller listens and drops back to the sign-in screen. Separate from the venue `sessionExpiredSignal`.
final ValueNotifier<int> platformSessionExpiredSignal = ValueNotifier<int>(0);

/// Endpoints where a 401 means "wrong credentials or code", not "token expired".
const _noRefreshPaths = [
  '/platform/auth/login',
  '/platform/auth/verify',
  '/platform/auth/refresh',
];

/// A Dio for `/platform/**`: same base URL as the venue app, but it sends the platform access token and the
/// `X-Platform-Trust` header, and refreshes through `/platform/auth/refresh`. It never touches the venue session.
Dio createPlatformDio(PlatformSessionStore store, {String? baseUrl, ValueNotifier<int>? expiredSignal}) {
  final dio = Dio(BaseOptions(
    baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
  ));
  final signal = expiredSignal ?? platformSessionExpiredSignal;
  Future<bool>? inflight;

  Future<bool> tryRefresh() async {
    final refresh = store.refreshToken;
    if (refresh == null) {
      await store.clear();
      signal.value++;
      return false;
    }
    try {
      final res = await Dio(BaseOptions(baseUrl: baseUrl ?? AppConfig.apiBaseUrl))
          .post('/platform/auth/refresh', data: {'refreshToken': refresh});
      final data = res.data;
      final token = data is Map ? data['accessToken'] as String? : null;
      if (token != null) {
        await store.setAccessToken(token);
        return true;
      }
      await store.clear();
      signal.value++;
      return false;
    } on DioException catch (e) {
      // Offline: keep the session. Anything the server answered ends it.
      if (e.response?.statusCode == null) return false;
      await store.clear();
      signal.value++;
      return false;
    } catch (_) {
      return false;
    }
  }

  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) {
      if (baseUrl == null) options.baseUrl = AppConfig.apiBaseUrl; // follow a changed server address
      final token = store.accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
      final trust = store.trustToken;
      if (trust != null) options.headers['X-Platform-Trust'] = trust;
      handler.next(options);
    },
    onError: (err, handler) async {
      final path = err.requestOptions.path;
      final isAuthCall = _noRefreshPaths.any((p) => path.contains(p));
      if (err.response?.statusCode == 401 && !isAuthCall) {
        final refreshed = await (inflight ??= tryRefresh());
        inflight = null;
        if (refreshed) {
          final req = err.requestOptions;
          req.headers['Authorization'] = 'Bearer ${store.accessToken}';
          try {
            return handler.resolve(await dio.fetch(req));
          } catch (_) {/* fall through */}
        }
      }
      handler.next(err);
    },
  ));
  return dio;
}
