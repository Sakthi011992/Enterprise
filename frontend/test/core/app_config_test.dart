import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/config/app_config.dart';

void main() {
  group('normalizeApiBaseUrl', () {
    test('adds https and /api/v1 to a bare host', () {
      expect(AppConfig.normalizeApiBaseUrl(' enterprise-pos-demo.onrender.com/ '),
          'https://enterprise-pos-demo.onrender.com/api/v1');
    });

    test('uses http for a LAN address with a port', () {
      expect(AppConfig.normalizeApiBaseUrl('192.168.1.20:3000'), 'http://192.168.1.20:3000/api/v1');
    });

    test('keeps a full address and drops a trailing slash', () {
      expect(AppConfig.normalizeApiBaseUrl('https://x.example.in/api/v1/'), 'https://x.example.in/api/v1');
    });

    test('empty stays empty', () {
      expect(AppConfig.normalizeApiBaseUrl('  '), '');
    });
  });
}
