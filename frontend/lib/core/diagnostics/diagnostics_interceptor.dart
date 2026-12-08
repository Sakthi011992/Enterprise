import 'package:dio/dio.dart';

import 'diagnostics_event.dart';
import 'diagnostics_reporter.dart';

/// Reports failed requests (5xx and timeouts) to the [DiagnosticsReporter].
/// Calls to `/diagnostics/` itself are ignored, so a failing report can't
/// report itself. Offline errors (no response, no timeout) are not reported:
/// the offline queue and the sync banner already cover them.
class DiagnosticsInterceptor extends Interceptor {
  DiagnosticsInterceptor(this._reporter);

  final DiagnosticsReporter _reporter;

  static bool isTimeout(DioExceptionType type) =>
      type == DioExceptionType.connectionTimeout ||
      type == DioExceptionType.sendTimeout ||
      type == DioExceptionType.receiveTimeout;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final path = err.requestOptions.path;
    if (!path.contains('/diagnostics/')) {
      final status = err.response?.statusCode;
      final method = err.requestOptions.method;
      if (status != null && status >= 500) {
        _reporter.report(
          severity: DiagSeverity.error,
          code: 'HTTP_$status',
          message: '$method $path failed with $status',
          context: {'method': method, 'path': path, 'status': status},
        );
      } else if (isTimeout(err.type)) {
        _reporter.report(
          severity: DiagSeverity.error,
          code: 'HTTP_TIMEOUT',
          message: '$method $path timed out',
          context: {'method': method, 'path': path, 'type': err.type.name},
        );
      }
    }
    handler.next(err);
  }
}
