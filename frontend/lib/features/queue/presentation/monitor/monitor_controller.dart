import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/api_error.dart';
import '../../data/monitor_repository.dart';

/// How often the TV polls GET /queue/monitor (PLAN D-13). Tests pass null.
final monitorPollIntervalProvider = Provider<Duration?>((ref) => const Duration(seconds: 3));

/// How often the monitor switches language (PLAN 3, Q-E). Tests pass null.
final monitorRotateIntervalProvider = Provider<Duration?>((ref) => const Duration(seconds: 15));

/// How often the clock re-reads the device time. Tests pass null.
final monitorClockIntervalProvider = Provider<Duration?>((ref) => const Duration(seconds: 1));

/// False in tests: an endless pulse would stop `pumpAndSettle`. The pulse is
/// also off when the platform asks to reduce motion.
final monitorPulseProvider = Provider<bool>((ref) => true);

class MonitorState {
  const MonitorState({this.view, this.offline = false, this.unpaired = false});

  /// Last data that loaded. Kept while the connection is down.
  final MonitorView? view;

  /// The last poll failed: show the small "reconnecting" note.
  final bool offline;

  /// The server refused the device key (`DEVICE_INVALID`) and nothing loaded.
  final bool unpaired;

  MonitorState copyWith({MonitorView? view, bool? offline, bool? unpaired}) => MonitorState(
        view: view ?? this.view,
        offline: offline ?? this.offline,
        unpaired: unpaired ?? this.unpaired,
      );
}

class MonitorController extends StateNotifier<MonitorState> {
  MonitorController(this._repo, Duration? interval) : super(const MonitorState()) {
    refresh();
    if (interval != null) _timer = Timer.periodic(interval, (_) => refresh());
  }

  final MonitorRepository _repo;
  Timer? _timer;
  bool _busy = false;

  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      final view = await _repo.fetch();
      if (mounted) state = MonitorState(view: view);
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      final refused = err.code == 'DEVICE_INVALID' || err.status == 401;
      state = MonitorState(
        view: state.view,
        offline: true,
        unpaired: refused && state.view == null,
      );
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final monitorControllerProvider = StateNotifierProvider.autoDispose<MonitorController, MonitorState>(
  (ref) => MonitorController(
    ref.watch(monitorRepositoryProvider),
    ref.watch(monitorPollIntervalProvider),
  ),
);
