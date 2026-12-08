import 'package:dio/dio.dart';

import 'diagnostics_event.dart';
import 'diagnostics_reporter.dart';

/// `POST /diagnostics/client-events` and `GET /diagnostics/consent` (PLAN 2.6).
class HttpDiagnosticsTransport implements DiagnosticsTransport {
  HttpDiagnosticsTransport(this._dio);

  final Dio _dio;

  @override
  Future<void> send(Map<String, dynamic> payload) async {
    await _dio.post('/diagnostics/client-events', data: payload);
  }

  @override
  Future<DiagConsent?> consent() async {
    final res = await _dio.get('/diagnostics/consent');
    final data = res.data;
    return data is Map ? DiagConsent.fromJson(Map<String, dynamic>.from(data)) : null;
  }
}
