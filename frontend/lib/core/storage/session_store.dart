import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

/// Lightweight persistent session storage backed by Hive.
///
/// The session JSON (PLAN 1.5) is stored as a string so nested maps come back
/// with the right types. Tokens are stored separately. The device key, the
/// phone tab pins and the one-time hints survive logout; [clear] only removes the signed-in state.
class SessionStore {
  static const _box = 'session';
  static const _kAccess = 'accessToken';
  static const _kRefresh = 'refreshToken';
  static const _kUser = 'user';
  static const _kSession = 'sessionJson';
  static const _kDeviceKey = 'deviceKey';
  static const _kSectionTabs = 'sectionTabPins';
  static const _kSeenHints = 'seenHints';
  static const _kKdsTextScale = 'kdsTextScale';

  static Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox(_box);
  }

  Box get _b => Hive.box(_box);

  String? get accessToken => _b.get(_kAccess) as String?;
  String? get refreshToken => _b.get(_kRefresh) as String?;
  Map? get user => _b.get(_kUser) as Map?;
  String? get role => user?['role'] as String?;
  bool get isLoggedIn => accessToken != null;

  /// Session JSON from the last login or /auth/me (no tokens), or null.
  Map<String, dynamic>? get session {
    final raw = _b.get(_kSession) as String?;
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Saves a session payload. Tokens are written only when the payload carries
  /// them, so GET /auth/me can refresh the session info without wiping tokens.
  Future<void> saveSession(Map<String, dynamic> json) async {
    final body = Map<String, dynamic>.from(json)
      ..remove('accessToken')
      ..remove('refreshToken');
    final updates = <String, dynamic>{_kSession: jsonEncode(body)};
    final access = json['accessToken'];
    final refresh = json['refreshToken'];
    if (access is String) updates[_kAccess] = access;
    if (refresh is String) updates[_kRefresh] = refresh;
    await _b.putAll(updates);
  }

  /// Legacy writer kept for old callers.
  Future<void> save({
    required String accessToken,
    required String refreshToken,
    required Map user,
  }) async {
    await _b.putAll({_kAccess: accessToken, _kRefresh: refreshToken, _kUser: user});
  }

  Future<void> setAccessToken(String token) => _b.put(_kAccess, token);

  /// Shared-tablet key from POST /devices (shown once on the admin side).
  String? get deviceKey => _b.get(_kDeviceKey) as String?;

  Future<void> setDeviceKey(String? key) async {
    if (key == null || key.trim().isEmpty) {
      await _b.delete(_kDeviceKey);
    } else {
      await _b.put(_kDeviceKey, key.trim());
    }
  }

  /// "Choose my 3 tabs" pins for [userId]: section id to page ids.
  Map<String, List<String>> sectionTabPins(String userId) {
    final all = _b.get(_kSectionTabs) as Map?;
    final mine = all?[userId] as Map?;
    if (mine == null) return const {};
    return {
      for (final e in mine.entries) e.key.toString(): [for (final id in (e.value as List)) id.toString()],
    };
  }

  Future<void> setSectionTabPins(String userId, Map<String, List<String>> pins) {
    final all = Map<String, dynamic>.from((_b.get(_kSectionTabs) as Map?) ?? const {});
    all[userId] = pins;
    return _b.put(_kSectionTabs, all);
  }

  /// One-time hints already shown on this device (for example the phone
  /// "took the 3rd tab" toast).
  bool hasSeenHint(String key) => ((_b.get(_kSeenHints) as List?) ?? const []).contains(key);

  Future<void> markHintSeen(String key) {
    final seen = [...((_b.get(_kSeenHints) as List?) ?? const [])];
    if (!seen.contains(key)) seen.add(key);
    return _b.put(_kSeenHints, seen);
  }

  /// Kitchen display text size on this device (1.0 = normal).
  double get kdsTextScale => ((_b.get(_kKdsTextScale) as num?) ?? 1.0).toDouble();

  Future<void> setKdsTextScale(double scale) => _b.put(_kKdsTextScale, scale);

  /// Removes the signed-in state (tokens, session, legacy user). Keeps the
  /// device key, tab pins and hints.
  Future<void> clear() async {
    await _b.deleteAll([_kAccess, _kRefresh, _kUser, _kSession]);
  }
}
