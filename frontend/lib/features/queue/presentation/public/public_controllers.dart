import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/api_error.dart';
import '../../data/public_queue_repository.dart';

/// How often the status page polls (PLAN: every 5 s). Tests pass null.
final publicStatusPollProvider = Provider<Duration?>((ref) => const Duration(seconds: 5));

// --- join -----------------------------------------------------------------------

enum JoinFailure {
  paused,
  selfJoinOff,
  phoneInvalid,
  consentRequired,
  alreadyInQueue,
  offline,
  other,
}

/// What a join attempt gave back: a result to open, or a failure.
class JoinOutcome {
  const JoinOutcome.success(PublicJoinResult this.result)
      : failure = null,
        existingToken = null;
  const JoinOutcome.failed(JoinFailure this.failure, {this.existingToken}) : result = null;

  final PublicJoinResult? result;
  final JoinFailure? failure;

  /// `details.publicToken` of ALREADY_IN_QUEUE.
  final String? existingToken;
}

class PublicJoinState {
  const PublicJoinState({
    this.info,
    this.loading = true,
    this.loadFailed = false,
    this.offline = false,
    this.submitting = false,
  });

  final PublicQueueInfo? info;
  final bool loading;
  final bool loadFailed;
  final bool offline;
  final bool submitting;

  PublicJoinState copyWith({
    PublicQueueInfo? info,
    bool? loading,
    bool? loadFailed,
    bool? offline,
    bool? submitting,
  }) =>
      PublicJoinState(
        info: info ?? this.info,
        loading: loading ?? this.loading,
        loadFailed: loadFailed ?? this.loadFailed,
        offline: offline ?? this.offline,
        submitting: submitting ?? this.submitting,
      );
}

class PublicJoinController extends StateNotifier<PublicJoinState> {
  PublicJoinController(this._repo, this.outletCode) : super(const PublicJoinState()) {
    load();
  }

  final PublicQueueRepository _repo;
  final String outletCode;

  Future<void> load() async {
    state = state.copyWith(loading: true, loadFailed: false, offline: false);
    try {
      final info = await _repo.info(outletCode);
      if (mounted) state = PublicJoinState(info: info, loading: false);
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      state = PublicJoinState(loading: false, loadFailed: true, offline: err.isNetwork);
    }
  }

  Future<JoinOutcome> join({
    required String guestName,
    required String phone,
    required int partySize,
    String? areaId,
  }) async {
    state = state.copyWith(submitting: true);
    try {
      final result = await _repo.join(
        outletCode,
        guestName: guestName.trim(),
        phone: phone,
        partySize: partySize,
        areaId: areaId,
      );
      if (mounted) state = state.copyWith(submitting: false);
      return JoinOutcome.success(result);
    } catch (e) {
      final err = ApiError.from(e);
      final info = state.info;
      if (mounted) {
        // The queue changed while the guest filled the form: show that page.
        PublicQueueInfo? updated;
        if (info != null && err.code == 'QUEUE_PAUSED') {
          updated = PublicQueueInfo(
            outletName: info.outletName,
            open: false,
            selfJoin: info.selfJoin,
            areas: info.areas,
            waitByGroup: info.waitByGroup,
          );
        } else if (info != null && err.code == 'SELF_JOIN_OFF') {
          updated = PublicQueueInfo(
            outletName: info.outletName,
            open: info.open,
            selfJoin: false,
            areas: info.areas,
            waitByGroup: info.waitByGroup,
          );
        }
        state = state.copyWith(info: updated, submitting: false);
      }
      return switch (err.code) {
        'QUEUE_PAUSED' => const JoinOutcome.failed(JoinFailure.paused),
        'SELF_JOIN_OFF' => const JoinOutcome.failed(JoinFailure.selfJoinOff),
        'PHONE_INVALID' => const JoinOutcome.failed(JoinFailure.phoneInvalid),
        'CONSENT_REQUIRED' => const JoinOutcome.failed(JoinFailure.consentRequired),
        'ALREADY_IN_QUEUE' => JoinOutcome.failed(
            JoinFailure.alreadyInQueue,
            existingToken: err.stringDetail('publicToken'),
          ),
        _ => JoinOutcome.failed(err.isNetwork ? JoinFailure.offline : JoinFailure.other),
      };
    }
  }
}

final publicJoinControllerProvider = StateNotifierProvider.autoDispose
    .family<PublicJoinController, PublicJoinState, String>(
  (ref, outletCode) => PublicJoinController(ref.watch(publicQueueRepositoryProvider), outletCode),
);

// --- status ---------------------------------------------------------------------

class PublicStatusState {
  const PublicStatusState({
    this.entry,
    this.loading = true,
    this.offline = false,
    this.notFound = false,
    this.leaving = false,
    this.error = false,
  });

  /// Last data that loaded. Kept while the connection is down.
  final PublicQueueEntry? entry;
  final bool loading;
  final bool offline;
  final bool notFound;
  final bool leaving;

  /// A call failed for a reason other than being offline (shown once).
  final bool error;

  PublicStatusState copyWith({
    PublicQueueEntry? entry,
    bool? loading,
    bool? offline,
    bool? notFound,
    bool? leaving,
    bool? error,
  }) =>
      PublicStatusState(
        entry: entry ?? this.entry,
        loading: loading ?? this.loading,
        offline: offline ?? this.offline,
        notFound: notFound ?? this.notFound,
        leaving: leaving ?? this.leaving,
        error: error ?? this.error,
      );
}

class PublicStatusController extends StateNotifier<PublicStatusState> {
  PublicStatusController(this._repo, this.publicToken, Duration? interval)
      : super(const PublicStatusState()) {
    refresh();
    if (interval != null) _timer = Timer.periodic(interval, (_) => refresh());
  }

  final PublicQueueRepository _repo;
  final String publicToken;
  Timer? _timer;
  bool _busy = false;

  Future<void> refresh() async {
    if (_busy || state.leaving) return;
    final current = state.entry;
    // A closed entry never changes again: stop asking.
    if (current != null && !current.active) return;
    _busy = true;
    try {
      final entry = await _repo.entry(publicToken);
      if (mounted) state = PublicStatusState(entry: entry, loading: false);
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      state = PublicStatusState(
        entry: state.entry,
        loading: false,
        offline: err.isNetwork,
        notFound: err.status == 404 && state.entry == null,
        error: !err.isNetwork && err.status != 404,
      );
    } finally {
      _busy = false;
    }
  }

  /// POST .../cancel. Returns true when the guest left the queue.
  Future<bool> leave() async {
    state = state.copyWith(leaving: true, error: false);
    try {
      final entry = await _repo.cancel(publicToken);
      if (mounted) state = PublicStatusState(entry: entry, loading: false);
      return true;
    } catch (e) {
      if (mounted) {
        final err = ApiError.from(e);
        state = state.copyWith(leaving: false, offline: err.isNetwork, error: !err.isNetwork);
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

final publicStatusControllerProvider = StateNotifierProvider.autoDispose
    .family<PublicStatusController, PublicStatusState, String>(
  (ref, token) => PublicStatusController(
    ref.watch(publicQueueRepositoryProvider),
    token,
    ref.watch(publicStatusPollProvider),
  ),
);
