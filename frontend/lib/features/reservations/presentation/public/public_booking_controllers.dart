import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/api_error.dart';
import '../../data/public_booking_repository.dart';
import '../../domain/reservation_rules.dart';

/// How often the status page polls. Tests pass null.
final publicBookingStatusPollProvider = Provider<Duration?>((ref) => const Duration(seconds: 15));

// --- booking page ---------------------------------------------------------------

enum BookFailure {
  onlineOff,
  slotUnavailable,
  partyTooLarge,
  tooFarAhead,
  phoneInvalid,
  consentRequired,
  limit,
  offline,
  other,
}

/// What a booking attempt gave back: a result to open, or a failure.
class BookOutcome {
  const BookOutcome.success(PublicBookingResult this.result) : failure = null;
  const BookOutcome.failed(BookFailure this.failure) : result = null;

  final PublicBookingResult? result;
  final BookFailure? failure;
}

class PublicBookingState {
  const PublicBookingState({
    this.info,
    this.loading = true,
    this.loadFailed = false,
    this.offline = false,
    this.bookingOff = false,
    this.submitting = false,
  });

  final PublicBookingInfo? info;

  /// First load (nothing to show yet).
  final bool loading;
  final bool loadFailed;
  final bool offline;

  /// The server said ONLINE_BOOKING_OFF.
  final bool bookingOff;
  final bool submitting;

  bool get off => bookingOff || (info != null && !info!.onlineBooking);

  PublicBookingState copyWith({
    PublicBookingInfo? info,
    bool? loading,
    bool? loadFailed,
    bool? offline,
    bool? bookingOff,
    bool? submitting,
  }) =>
      PublicBookingState(
        info: info ?? this.info,
        loading: loading ?? this.loading,
        loadFailed: loadFailed ?? this.loadFailed,
        offline: offline ?? this.offline,
        bookingOff: bookingOff ?? this.bookingOff,
        submitting: submitting ?? this.submitting,
      );
}

class PublicBookingController extends StateNotifier<PublicBookingState> {
  PublicBookingController(this._repo, this.outletCode) : super(const PublicBookingState()) {
    load(date: dateOnly(DateTime.now()), partySize: 2);
  }

  final PublicBookingRepository _repo;
  final String outletCode;

  DateTime _date = dateOnly(DateTime.now());
  int _party = 2;
  String? _areaId;
  int _request = 0;

  /// Loads the slots for [date], [partySize] and [areaId]. The last answer
  /// stays on screen while the next one loads.
  Future<void> load({required DateTime date, required int partySize, String? areaId}) async {
    _date = date;
    _party = partySize;
    _areaId = areaId;
    final mine = ++_request;
    state = state.copyWith(loadFailed: false, offline: false);
    try {
      final info = await _repo.info(
        outletCode,
        date: reservationDateKey(date),
        partySize: partySize,
        areaId: areaId,
      );
      if (mounted && mine == _request) {
        state = PublicBookingState(info: info, loading: false, bookingOff: !info.onlineBooking);
      }
    } catch (e) {
      if (!mounted || mine != _request) return;
      final err = ApiError.from(e);
      if (err.code == 'ONLINE_BOOKING_OFF') {
        state = PublicBookingState(info: state.info, loading: false, bookingOff: true);
        return;
      }
      state = PublicBookingState(
        info: state.info,
        loading: false,
        loadFailed: state.info == null,
        offline: err.isNetwork,
      );
    }
  }

  /// Reloads with the last query (after a slot was taken).
  Future<void> refresh() => load(date: _date, partySize: _party, areaId: _areaId);

  Future<BookOutcome> book({
    required String guestName,
    required String phone,
    required int partySize,
    required DateTime startAt,
    String? areaId,
    String? occasion,
  }) async {
    state = state.copyWith(submitting: true);
    try {
      final result = await _repo.book(
        outletCode,
        guestName: guestName.trim(),
        phone: phone,
        partySize: partySize,
        startAt: startAt,
        areaId: areaId,
        occasion: occasion,
      );
      if (mounted) state = state.copyWith(submitting: false);
      return BookOutcome.success(result);
    } catch (e) {
      final err = ApiError.from(e);
      if (mounted) state = state.copyWith(submitting: false);
      final failure = switch (err.code) {
        'ONLINE_BOOKING_OFF' => BookFailure.onlineOff,
        'SLOT_UNAVAILABLE' => BookFailure.slotUnavailable,
        'PARTY_TOO_LARGE' => BookFailure.partyTooLarge,
        'TOO_FAR_AHEAD' => BookFailure.tooFarAhead,
        'PHONE_INVALID' => BookFailure.phoneInvalid,
        'CONSENT_REQUIRED' => BookFailure.consentRequired,
        'TOO_MANY_BOOKINGS' || 'BOOKING_LIMIT' => BookFailure.limit,
        _ => err.isNetwork ? BookFailure.offline : BookFailure.other,
      };
      if (mounted) {
        if (failure == BookFailure.onlineOff) {
          state = state.copyWith(bookingOff: true);
        } else if (failure == BookFailure.slotUnavailable) {
          // 409: someone took the slot. Show the fresh grid.
          unawaited(refresh());
        }
      }
      return BookOutcome.failed(failure);
    }
  }
}

final publicBookingControllerProvider = StateNotifierProvider.autoDispose
    .family<PublicBookingController, PublicBookingState, String>(
  (ref, outletCode) =>
      PublicBookingController(ref.watch(publicBookingRepositoryProvider), outletCode),
);

// --- status page ----------------------------------------------------------------

class PublicBookingStatusState {
  const PublicBookingStatusState({
    this.booking,
    this.loading = true,
    this.offline = false,
    this.notFound = false,
    this.cancelling = false,
    this.error = false,
  });

  /// Last data that loaded. Kept while the connection is down.
  final PublicBooking? booking;
  final bool loading;
  final bool offline;
  final bool notFound;
  final bool cancelling;

  /// A call failed for a reason other than being offline.
  final bool error;

  PublicBookingStatusState copyWith({
    bool? cancelling,
    bool? offline,
    bool? error,
  }) =>
      PublicBookingStatusState(
        booking: booking,
        loading: loading,
        offline: offline ?? this.offline,
        notFound: notFound,
        cancelling: cancelling ?? this.cancelling,
        error: error ?? this.error,
      );
}

class PublicBookingStatusController extends StateNotifier<PublicBookingStatusState> {
  PublicBookingStatusController(this._repo, this.publicToken, Duration? interval)
      : super(const PublicBookingStatusState()) {
    refresh();
    if (interval != null) _timer = Timer.periodic(interval, (_) => refresh());
  }

  final PublicBookingRepository _repo;
  final String publicToken;
  Timer? _timer;
  bool _busy = false;

  Future<void> refresh() async {
    if (_busy || state.cancelling) return;
    final current = state.booking;
    // A closed booking never changes again: stop asking.
    if (current != null && !current.active) return;
    _busy = true;
    try {
      final booking = await _repo.booking(publicToken);
      if (mounted) state = PublicBookingStatusState(booking: booking, loading: false);
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      state = PublicBookingStatusState(
        booking: state.booking,
        loading: false,
        offline: err.isNetwork,
        notFound: err.status == 404 && state.booking == null,
        error: !err.isNetwork && err.status != 404,
      );
    } finally {
      _busy = false;
    }
  }

  /// POST .../cancel. Returns true when the booking was cancelled.
  Future<bool> cancel() async {
    state = state.copyWith(cancelling: true, error: false);
    try {
      final booking = await _repo.cancel(publicToken);
      if (mounted) state = PublicBookingStatusState(booking: booking, loading: false);
      return true;
    } catch (e) {
      if (mounted) {
        final err = ApiError.from(e);
        state = state.copyWith(cancelling: false, offline: err.isNetwork, error: !err.isNetwork);
      }
      return false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final publicBookingStatusControllerProvider = StateNotifierProvider.autoDispose
    .family<PublicBookingStatusController, PublicBookingStatusState, String>(
  (ref, token) => PublicBookingStatusController(
    ref.watch(publicBookingRepositoryProvider),
    token,
    ref.watch(publicBookingStatusPollProvider),
  ),
);
