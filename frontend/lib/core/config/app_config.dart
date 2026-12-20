import 'package:hive_flutter/hive_flutter.dart';

/// Central runtime configuration.
///
/// The API base URL comes from, in order:
///  1. a server address saved on the sign-in screen ("Server address"),
///  2. the build-time define, e.g.
///     flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api/v1
///  3. http://localhost:3000/api/v1.
class AppConfig {
  static const String defaultApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000/api/v1',
  );

  static const _box = 'app_config';
  static const _kApiBaseUrl = 'apiBaseUrl';

  static String _apiBaseUrl = defaultApiBaseUrl;

  /// The API base URL in use. Read once at startup by [init].
  static String get apiBaseUrl => _apiBaseUrl;

  /// Loads a saved server address. Call after Hive.initFlutter().
  static Future<void> init() async {
    final box = await Hive.openBox(_box);
    final saved = box.get(_kApiBaseUrl) as String?;
    if (saved != null && saved.trim().isNotEmpty) _apiBaseUrl = saved.trim();
  }

  /// Saves a server address (null or empty resets to the default). The app's
  /// network clients read [apiBaseUrl] on every request, so it applies at once.
  static Future<void> saveApiBaseUrl(String? url) async {
    final box = Hive.box(_box);
    final v = normalizeApiBaseUrl(url ?? '');
    if (v.isEmpty) {
      await box.delete(_kApiBaseUrl);
      _apiBaseUrl = defaultApiBaseUrl;
    } else {
      await box.put(_kApiBaseUrl, v);
      _apiBaseUrl = v;
    }
  }

  /// Tidies a typed server address: adds a scheme when it is missing (http for
  /// localhost and LAN IPs, https otherwise), drops a trailing slash, and adds
  /// /api/v1 when only the host was given.
  /// "enterprise-pos-demo.onrender.com" -> "https://enterprise-pos-demo.onrender.com/api/v1".
  static String normalizeApiBaseUrl(String input) {
    var v = input.trim();
    if (v.isEmpty) return '';
    if (!v.contains('://')) {
      final host = v.split(RegExp(r'[:/]')).first;
      final local = host == 'localhost' || RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(host);
      v = '${local ? 'http' : 'https'}://$v';
    }
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    final uri = Uri.tryParse(v);
    if (uri != null && (uri.path.isEmpty || uri.path == '/')) v = '$v/api/v1';
    return v;
  }

  static const String storeName = String.fromEnvironment(
    'STORE_NAME',
    defaultValue: 'My Store',
  );
}
