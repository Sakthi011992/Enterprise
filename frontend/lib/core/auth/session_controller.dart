import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';
import '../network/dio_client.dart';
import '../providers.dart';
import '../storage/session_store.dart';
import 'api_error.dart';
import 'session.dart';

/// Error codes set by the controller (not from the API).
abstract class SessionErrorCode {
  static const network = 'NETWORK';
  static const sessionExpired = 'SESSION_EXPIRED';
  static const deviceInvalid = 'DEVICE_INVALID';
}

class SessionState {
  const SessionState({
    this.session,
    this.loading = false,
    this.error,
    this.errorCode,
    this.errorDetails,
    this.pendingOutletChoice,
  });

  final Session? session;
  final bool loading;

  /// Message from the last failed call. Screens map [errorCode] to friendly text.
  final String? error;

  /// API `code`, [SessionErrorCode.network], or null.
  final String? errorCode;
  final Map<String, dynamic>? errorDetails;

  /// Set after a password login that needs an outlet choice.
  final OutletChoice? pendingOutletChoice;

  bool get isLoggedIn => session != null;
}

/// Phase 9 (M-E): true while the person looks at "All outlets" (head office).
/// Local only: the server session still has a current outlet. Switching to an
/// outlet, signing out or an expired session clears it.
final headOfficeProvider = StateProvider<bool>((ref) => false);

/// Owns the signed-in session and every auth call that changes it.
class SessionController extends StateNotifier<SessionState> {
  SessionController(this._ref) : super(const SessionState()) {
    _restore();
    sessionExpiredSignal.addListener(_onExpired);
  }

  final Ref _ref;

  AuthRepository get _repo => _ref.read(authRepositoryProvider);
  SessionStore get _store => _ref.read(sessionStoreProvider);

  void _restore() {
    final json = _store.session;
    if (json == null || _store.accessToken == null) return;
    try {
      state = SessionState(session: Session.fromJson(json));
    } catch (_) {
      // Unreadable stored session: stay signed out and let the user log in again.
    }
  }

  void _clearHeadOffice() {
    // Not read while disposed (the provider container may be gone in tests).
    try {
      _ref.read(headOfficeProvider.notifier).state = false;
    } catch (_) {}
  }

  void _onExpired() {
    _clearHeadOffice();
    state = const SessionState(
      error: 'Your session has ended. Sign in again.',
      errorCode: SessionErrorCode.sessionExpired,
    );
  }

  void _failed(Object e, {Session? keepSession, OutletChoice? keepChoice}) {
    final err = ApiError.from(e);
    state = SessionState(
      session: keepSession,
      pendingOutletChoice: keepChoice,
      error: err.message,
      errorCode: err.isNetwork ? SessionErrorCode.network : err.code,
      errorDetails: err.details,
    );
  }

  Future<void> loginWithPassword(String username, String password) async {
    state = const SessionState(loading: true);
    try {
      final outcome = await _repo.login(username, password);
      final session = outcome.session;
      state = session != null
          ? SessionState(session: session)
          : SessionState(pendingOutletChoice: outcome.choice);
    } catch (e) {
      _failed(e);
    }
  }

  /// Completes the outlet choice from a password login.
  Future<void> selectOutlet(String outletId) async {
    final choice = state.pendingOutletChoice;
    if (choice == null) return;
    state = SessionState(pendingOutletChoice: choice, loading: true);
    try {
      final session = await _repo.selectOutlet(choice.selectionToken, outletId);
      state = SessionState(session: session);
    } catch (e) {
      _failed(e, keepChoice: choice);
    }
  }

  /// Moves a signed-in user to another outlet. Returns true on success.
  Future<bool> switchOutlet(String outletId) async {
    final current = state.session;
    state = SessionState(session: current, loading: true);
    try {
      final session = await _repo.switchOutlet(outletId);
      _clearHeadOffice();
      state = SessionState(session: session);
      return true;
    } catch (e) {
      _failed(e, keepSession: current);
      return false;
    }
  }

  /// Completes the outlet choice as "All outlets (head office)": the session is
  /// opened at [outletId] (any outlet of the person) and the head office flag is
  /// set before the session lands, so the router opens `/ho`.
  Future<void> selectHeadOffice(String outletId) async {
    _ref.read(headOfficeProvider.notifier).state = true;
    await selectOutlet(outletId);
    if (state.session == null) _clearHeadOffice();
  }

  /// Marks the head office view on for a signed-in person (header switcher).
  void enterHeadOffice() {
    _ref.read(headOfficeProvider.notifier).state = true;
  }

  /// Staff PIN login on a registered tablet. Returns true on success.
  Future<bool> loginWithPin(String userId, String pin) async {
    if (_store.deviceKey == null) {
      state = const SessionState(
        error: "This tablet isn't set up yet.",
        errorCode: SessionErrorCode.deviceInvalid,
      );
      return false;
    }
    state = const SessionState(loading: true);
    try {
      final session = await _repo.pinLogin(userId, pin);
      state = SessionState(session: session);
      return true;
    } catch (e) {
      _failed(e);
      return false;
    }
  }

  /// Always resolves to true when the server was reached: the reset link is
  /// sent silently and the screen shows the same message either way.
  Future<bool> forgotPassword(String usernameOrEmail) async {
    try {
      await _repo.forgotPassword(usernameOrEmail);
      return true;
    } catch (e) {
      _failed(e, keepSession: state.session);
      return false;
    }
  }

  Future<bool> resetPassword(String token, String newPassword) async {
    state = const SessionState();
    try {
      await _repo.resetPassword(token, newPassword);
      return true;
    } catch (e) {
      _failed(e);
      return false;
    }
  }

  Future<void> logout() async {
    _clearHeadOffice();
    await _repo.logout();
    state = const SessionState();
  }

  /// Drops a pending outlet choice so the user can go back to sign-in.
  void cancelOutletChoice() {
    state = const SessionState();
  }

  /// Clears the last error (keeps the session and any pending choice).
  void clearError() {
    state = SessionState(
      session: state.session,
      pendingOutletChoice: state.pendingOutletChoice,
    );
  }

  /// Reloads the session from GET /auth/me. A 401 ends the session.
  Future<void> refreshMe() async {
    try {
      final session = await _repo.me();
      state = SessionState(session: session);
    } catch (e) {
      final err = ApiError.from(e);
      if (err.isUnauthorized) {
        await _store.clear();
        state = const SessionState();
      } else {
        _failed(e, keepSession: state.session);
      }
    }
  }

  @override
  void dispose() {
    sessionExpiredSignal.removeListener(_onExpired);
    super.dispose();
  }
}

final sessionProvider = StateNotifierProvider<SessionController, SessionState>(
  (ref) => SessionController(ref),
);
