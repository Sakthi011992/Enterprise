import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../data/online_order_models.dart';
import '../data/online_order_repository.dart';

/// Wait after the last cart change before asking for a quote. Tests shorten it.
final onlineOrderQuoteDebounceProvider =
    Provider<Duration>((ref) => const Duration(milliseconds: 400));

/// How often the tracking page polls. Tests pass null or a short time.
final onlineOrderTrackPollProvider = Provider<Duration?>((ref) => const Duration(seconds: 15));

/// How long "Resend code" stays off after an OTP was sent.
final onlineOrderResendSecondsProvider = Provider<int>((ref) => 30);

/// GET /public/order/:outletCode. Invalidate to retry.
final onlineOrderMenuProvider =
    FutureProvider.autoDispose.family<OrderMenu, String>((ref, outletCode) {
  return ref.watch(onlineOrderRepositoryProvider).menu(outletCode);
});

// --- cart and live quote ---------------------------------------------------------

class OrderCartState {
  const OrderCartState({
    this.mode = OrderModes.pickup,
    this.lines = const [],
    this.pincode = '',
    this.quote,
    this.quoting = false,
    this.quoteFailed = false,
  });

  final String mode;
  final List<CartLine> lines;

  /// Only sent once it has six digits.
  final String pincode;
  final OrderQuote? quote;
  final bool quoting;
  final bool quoteFailed;

  bool get delivery => mode == OrderModes.delivery;
  bool get validPincode => RegExp(r'^\d{6}$').hasMatch(pincode);
  int get count => lines.fold(0, (n, l) => n + l.qty);
  num get estimate => lines.fold<num>(0, (n, l) => n + l.lineTotal);

  /// Quote errors that matter now. A missing pincode is not a "we don't
  /// deliver there" yet.
  List<String> get errors {
    final q = quote;
    if (q == null) return const [];
    return [
      for (final e in q.errors)
        if (!(e == QuoteErrors.pincode && !validPincode)) e,
    ];
  }

  /// The quote matches the cart and has no problems.
  bool get ready => lines.isNotEmpty && quote != null && !quoting && errors.isEmpty;

  OrderCartState copyWith({
    String? mode,
    List<CartLine>? lines,
    String? pincode,
    OrderQuote? quote,
    bool clearQuote = false,
    bool? quoting,
    bool? quoteFailed,
  }) =>
      OrderCartState(
        mode: mode ?? this.mode,
        lines: lines ?? this.lines,
        pincode: pincode ?? this.pincode,
        quote: clearQuote ? null : (quote ?? this.quote),
        quoting: quoting ?? this.quoting,
        quoteFailed: quoteFailed ?? this.quoteFailed,
      );
}

class OrderCartController extends StateNotifier<OrderCartState> {
  OrderCartController(this._repo, this.outletCode, this._debounce) : super(const OrderCartState());

  final OnlineOrderRepository _repo;
  final String outletCode;
  final Duration _debounce;
  Timer? _timer;
  int _request = 0;

  void setMode(String mode) {
    if (mode == state.mode) return;
    state = state.copyWith(mode: mode);
    _requote();
  }

  void setPincode(String pincode) {
    if (pincode == state.pincode) return;
    state = state.copyWith(pincode: pincode);
    if (state.delivery) _requote();
  }

  void add(CartLine line) {
    final lines = [...state.lines];
    final i = lines.indexWhere((l) => l.key == line.key);
    if (i >= 0) {
      lines[i] = lines[i].withQty(lines[i].qty + line.qty);
    } else {
      lines.add(line);
    }
    state = state.copyWith(lines: lines);
    _requote();
  }

  void setQty(String key, int qty) {
    final lines = [
      for (final l in state.lines)
        if (l.key != key) l else if (qty > 0) l.withQty(qty),
    ];
    state = state.copyWith(lines: lines);
    _requote();
  }

  void clear() {
    _timer?.cancel();
    _request++;
    state = OrderCartState(mode: state.mode, pincode: state.pincode);
  }

  /// Quantity of the plain (no choices) line of a product, for the menu badge.
  int qtyOfProduct(String productId) =>
      state.lines.where((l) => l.productId == productId).fold(0, (n, l) => n + l.qty);

  void _requote() {
    _timer?.cancel();
    _request++;
    if (state.lines.isEmpty) {
      state = state.copyWith(clearQuote: true, quoting: false, quoteFailed: false);
      return;
    }
    state = state.copyWith(quoting: true, quoteFailed: false);
    _timer = Timer(_debounce, _fetch);
  }

  Future<void> _fetch() async {
    final mine = _request;
    try {
      final q = await _repo.quote(
        outletCode,
        mode: state.mode,
        pincode: state.delivery && state.validPincode ? state.pincode : null,
        items: [for (final l in state.lines) l.toRequest()],
      );
      if (mounted && mine == _request) state = state.copyWith(quote: q, quoting: false);
    } catch (_) {
      if (mounted && mine == _request) state = state.copyWith(quoting: false, quoteFailed: true);
    }
  }

  /// Asks again now (after "try again").
  void retryQuote() => _requote();

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final onlineOrderCartProvider =
    StateNotifierProvider.autoDispose.family<OrderCartController, OrderCartState, String>(
  (ref, outletCode) => OrderCartController(
    ref.watch(onlineOrderRepositoryProvider),
    outletCode,
    ref.watch(onlineOrderQuoteDebounceProvider),
  ),
);

// --- tracking ---------------------------------------------------------------------

class OrderTrackState {
  const OrderTrackState({
    this.order,
    this.loading = true,
    this.offline = false,
    this.notFound = false,
    this.cancelling = false,
    this.error = false,
  });

  final OrderTracking? order;
  final bool loading;
  final bool offline;
  final bool notFound;
  final bool cancelling;
  final bool error;

  OrderTrackState copyWith({bool? cancelling, bool? offline, bool? error}) => OrderTrackState(
        order: order,
        loading: loading,
        offline: offline ?? this.offline,
        notFound: notFound,
        cancelling: cancelling ?? this.cancelling,
        error: error ?? this.error,
      );
}

class OrderTrackController extends StateNotifier<OrderTrackState> {
  OrderTrackController(this._repo, this.publicToken, Duration? interval)
      : super(const OrderTrackState()) {
    refresh();
    if (interval != null) _timer = Timer.periodic(interval, (_) => refresh());
  }

  final OnlineOrderRepository _repo;
  final String publicToken;
  Timer? _timer;
  bool _busy = false;

  Future<void> refresh() async {
    if (_busy || state.cancelling) return;
    // A finished order never changes again: stop asking.
    if (state.order?.closed ?? false) {
      _timer?.cancel();
      return;
    }
    _busy = true;
    try {
      final order = await _repo.tracking(publicToken);
      if (mounted) state = OrderTrackState(order: order, loading: false);
    } catch (e) {
      if (!mounted) return;
      final err = ApiError.from(e);
      state = OrderTrackState(
        order: state.order,
        loading: false,
        offline: err.isNetwork,
        notFound: err.status == 404 && state.order == null,
        error: !err.isNetwork && err.status != 404,
      );
    } finally {
      _busy = false;
    }
  }

  /// POST .../cancel then reload. Returns true when it went through.
  Future<bool> cancel() async {
    state = state.copyWith(cancelling: true, error: false);
    try {
      await _repo.cancel(publicToken);
      final order = await _repo.tracking(publicToken);
      if (mounted) state = OrderTrackState(order: order, loading: false);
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

final onlineOrderTrackProvider =
    StateNotifierProvider.autoDispose.family<OrderTrackController, OrderTrackState, String>(
  (ref, token) => OrderTrackController(
    ref.watch(onlineOrderRepositoryProvider),
    token,
    ref.watch(onlineOrderTrackPollProvider),
  ),
);
