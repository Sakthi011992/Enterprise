import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'platform_dio.dart';
import 'platform_models.dart';
import 'platform_repositories.dart';
import 'platform_session_store.dart';

class PlatformSessionState {
  const PlatformSessionState({this.user, this.restored = false});

  /// The signed-in staff member, null when signed out.
  final PlatformUser? user;

  /// True once the stored session has been read (the router waits for it).
  final bool restored;

  bool get isSignedIn => user != null;
  bool get isSuperAdmin => user?.isSuperAdmin ?? false;
}

/// Owns the Platform console session. Separate from the venue `SessionController`: its own store, its own
/// tokens, its own expiry signal.
class PlatformSessionController extends StateNotifier<PlatformSessionState> {
  PlatformSessionController(this._store, this._auth) : super(const PlatformSessionState()) {
    platformSessionExpiredSignal.addListener(_onExpired);
  }

  final PlatformSessionStore _store;
  final PlatformAuthRepository _auth;
  bool _restoreStarted = false;

  /// Reads the stored session once, the first time a platform page is opened. Safe to call again.
  Future<void> ensureRestored() async {
    if (_restoreStarted) return;
    _restoreStarted = true;
    PlatformUser? user;
    try {
      await _store.load();
      final json = _store.user;
      if (json != null && _store.accessToken != null) user = PlatformUser.fromJson(json);
    } catch (_) {
      // Unreadable storage: stay signed out.
    }
    if (!mounted) return;
    state = PlatformSessionState(user: user, restored: true);
  }

  /// Step 1. Returns the result so the sign-in screen can move to the code step. A trusted browser comes back
  /// signed in (step DONE).
  Future<PlatformLoginResult> login(String email, String password) async {
    final result = await _auth.login(email, password);
    final auth = result.auth;
    if (auth != null) await _complete(auth);
    return result;
  }

  /// Step 2. Throws the repository's error (`TOTP_INVALID`, `TOO_MANY_ATTEMPTS`).
  Future<void> verify(String challenge, String code, {required bool trustBrowser}) async {
    final auth = await _auth.verify(challenge, code, trustBrowser: trustBrowser);
    await _complete(auth);
  }

  Future<void> _complete(PlatformAuthResult auth) async {
    await _store.saveSession(accessToken: auth.accessToken, refreshToken: auth.refreshToken, user: auth.user.toJson());
    final trust = auth.trustToken;
    if (trust != null) await _store.setTrustToken(trust);
    if (!mounted) return;
    state = PlatformSessionState(user: auth.user, restored: true);
  }

  Future<void> signOut() async {
    final refresh = _store.refreshToken;
    try {
      await _auth.logout(refresh);
    } catch (_) {
      // Signing out locally always works.
    }
    await _store.clear();
    if (!mounted) return;
    state = const PlatformSessionState(restored: true);
  }

  void _onExpired() {
    if (!mounted) return;
    state = const PlatformSessionState(restored: true);
  }

  @override
  void dispose() {
    platformSessionExpiredSignal.removeListener(_onExpired);
    super.dispose();
  }
}
