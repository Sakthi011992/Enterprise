import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

/// Where the Platform console keeps its own tokens. It never shares a box or a key with the venue session
/// (`SessionStore`, box `session`): signing in to the console must not sign anyone in to a venue, and the other
/// way round.
abstract class PlatformSessionStore {
  /// Reads the stored values. Call before the getters are meaningful.
  Future<void> load();

  String? get accessToken;
  String? get refreshToken;

  /// `X-Platform-Trust` token of a browser trusted for 12 hours.
  String? get trustToken;

  /// The signed-in staff member as JSON, or null.
  Map<String, dynamic>? get user;

  Future<void> saveSession({required String accessToken, required String refreshToken, required Map<String, dynamic> user});

  Future<void> setAccessToken(String token);

  Future<void> setTrustToken(String? token);

  /// Removes the signed-in state. The trust token stays, so the next sign-in can skip the code.
  Future<void> clear();
}

/// Hive-backed store (box `platform_session`). `Hive.initFlutter()` has already run in `main()`.
class HivePlatformSessionStore implements PlatformSessionStore {
  static const _box = 'platform_session';
  static const _kAccess = 'accessToken';
  static const _kRefresh = 'refreshToken';
  static const _kTrust = 'trustToken';
  static const _kUser = 'userJson';

  Box? _b;

  Future<Box> _open() async {
    final open = _b;
    if (open != null) return open;
    final box = Hive.isBoxOpen(_box) ? Hive.box(_box) : await Hive.openBox(_box);
    _b = box;
    return box;
  }

  @override
  Future<void> load() async {
    await _open();
  }

  @override
  String? get accessToken => _b?.get(_kAccess) as String?;

  @override
  String? get refreshToken => _b?.get(_kRefresh) as String?;

  @override
  String? get trustToken => _b?.get(_kTrust) as String?;

  @override
  Map<String, dynamic>? get user {
    final raw = _b?.get(_kUser) as String?;
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required Map<String, dynamic> user,
  }) async {
    final box = await _open();
    await box.putAll({_kAccess: accessToken, _kRefresh: refreshToken, _kUser: jsonEncode(user)});
  }

  @override
  Future<void> setAccessToken(String token) async => (await _open()).put(_kAccess, token);

  @override
  Future<void> setTrustToken(String? token) async {
    final box = await _open();
    if (token == null || token.isEmpty) {
      await box.delete(_kTrust);
    } else {
      await box.put(_kTrust, token);
    }
  }

  @override
  Future<void> clear() async {
    final box = await _open();
    await box.deleteAll([_kAccess, _kRefresh, _kUser]);
  }
}

/// In-memory store for tests and the mock mode.
class MemoryPlatformSessionStore implements PlatformSessionStore {
  MemoryPlatformSessionStore({String? accessToken, String? refreshToken, String? trustToken, Map<String, dynamic>? user})
      : _access = accessToken,
        _refresh = refreshToken,
        _trust = trustToken,
        _user = user;

  String? _access;
  String? _refresh;
  String? _trust;
  Map<String, dynamic>? _user;

  @override
  Future<void> load() async {}

  @override
  String? get accessToken => _access;

  @override
  String? get refreshToken => _refresh;

  @override
  String? get trustToken => _trust;

  @override
  Map<String, dynamic>? get user => _user;

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required Map<String, dynamic> user,
  }) async {
    _access = accessToken;
    _refresh = refreshToken;
    _user = Map<String, dynamic>.from(user);
  }

  @override
  Future<void> setAccessToken(String token) async => _access = token;

  @override
  Future<void> setTrustToken(String? token) async => _trust = (token == null || token.isEmpty) ? null : token;

  @override
  Future<void> clear() async {
    _access = null;
    _refresh = null;
    _user = null;
  }
}
