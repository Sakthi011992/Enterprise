/// Pure rules of the Online channels screens: money in whole paise, board
/// columns, which actions an order allows, field checks.
library;

import '../data/online_models.dart';

/// Rupee text ("1195", "47.34", "₹1,195.50", "-3") to whole paise, or null
/// when it is not a plain amount with at most two decimals.
int? paise(String text) {
  final cleaned = text.replaceAll(',', '').replaceAll('₹', '').trim();
  final m = RegExp(r'^(-)?(\d+)(?:\.(\d{1,2}))?$').firstMatch(cleaned);
  if (m == null) return null;
  final whole = int.parse(m.group(2)!);
  final frac = (m.group(3) ?? '').padRight(2, '0');
  final value = whole * 100 + (frac.isEmpty ? 0 : int.parse(frac));
  return m.group(1) == null ? value : -value;
}

/// Paise as "872.66" (two decimals, no symbol, no grouping).
String paiseText(int value) {
  final negative = value < 0;
  final abs = value.abs();
  final text = '${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
  return negative ? '-$text' : text;
}

/// Blank counts as 0.00 (an amount left empty on the settlement form).
int paiseOrZero(String text) => text.trim().isEmpty ? 0 : (paise(text) ?? 0);

/// True when [text] is blank or a valid amount.
bool isAmount(String text) => text.trim().isEmpty || paise(text) != null;

/// payout minus (expected - commission - gst - tds - other + adjustments), in paise.
/// Zero when the payout matches the orders.
int settlementDifferencePaise({
  required int expected,
  required int commission,
  required int commissionGst,
  required int tds,
  required int otherDeductions,
  required int adjustments,
  required int payout,
}) =>
    payout - (expected - commission - commissionGst - tds - otherDeductions + adjustments);

/// "m:ss" for a countdown.
String countdownLabel(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Below this many seconds the countdown turns red.
const countdownDangerSeconds = 60;

/// Board columns, left to right.
enum BoardColumn { fresh, preparing, ready, out, done }

BoardColumn boardColumnOf(String status) => switch (status) {
      OnlineStatus.placed => BoardColumn.fresh,
      OnlineStatus.acknowledged => BoardColumn.preparing,
      OnlineStatus.foodReady => BoardColumn.ready,
      OnlineStatus.dispatched => BoardColumn.out,
      _ => BoardColumn.done,
    };

/// What the staff may do to an order from the drawer.
enum OnlineAction { accept, reject, ready, dispatch, complete, cancel }

/// The actions that fit [o] (PLAN 2.5 transitions). Aggregator partner orders complete from the platform,
/// and the restaurant can cancel them only up to ACKNOWLEDGED.
List<OnlineAction> actionsFor(OnlineOrderSummary o) {
  final self = o.isOwn || o.isSelfDelivered;
  switch (o.status) {
    case OnlineStatus.placed:
      return const [OnlineAction.accept, OnlineAction.reject];
    case OnlineStatus.acknowledged:
      return const [OnlineAction.ready, OnlineAction.cancel];
    case OnlineStatus.foodReady:
      return [
        if (o.isPickup && self) OnlineAction.complete else if (!o.isPickup) OnlineAction.dispatch,
        if (self) OnlineAction.cancel,
      ];
    case OnlineStatus.dispatched:
      return [
        if (self) OnlineAction.complete,
        if (self) OnlineAction.cancel,
      ];
    default:
      return const [];
  }
}

/// Own online orders ask which tender collected the money.
bool completeNeedsTender(OnlineOrderSummary o) => o.isOwn;

/// Dispatch needs the rider's name and phone for our own delivery.
bool dispatchNeedsRider(OnlineOrderSummary o) => o.isOwn || o.isSelfDelivered;

/// Six digits.
bool isPincode(String text) => RegExp(r'^\d{6}$').hasMatch(text.trim());

/// "HH:MM", 00:00 to 23:59.
bool isHhmm(String text) => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(text.trim());

/// A whole number from [min] to [max], or null.
int? wholeIn(String text, int min, int max) {
  final v = int.tryParse(text.trim());
  return v == null || v < min || v > max ? null : v;
}

/// yyyy-MM-dd for a date.
String dayWire(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A valid yyyy-MM-dd text as a date, or null.
DateTime? parseDay(String text) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
  if (m == null) return null;
  final d = DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  return dayWire(d) == text.trim() ? d : null;
}

/// Monday to Sunday of the week containing [now].
({DateTime from, DateTime to}) weekOf(DateTime now) {
  final day = DateTime(now.year, now.month, now.day);
  final monday = day.subtract(Duration(days: day.weekday - 1));
  return (from: monday, to: monday.add(const Duration(days: 6)));
}

/// The markup field as typed ("10", "7.5"), or null when it is not 0 to 100.
String? markupWire(String text) {
  final v = double.tryParse(text.trim());
  if (v == null || v < 0 || v > 100) return null;
  return v.toStringAsFixed(2);
}

/// True for a nonnegative amount with at most two decimals (blank is not valid here).
bool isMoney(String text) {
  final p = paise(text);
  return p != null && p >= 0;
}

/// Problems that block a clean publish.
bool menuItemHasProblem(ChannelMenuItem i) => i.problems.isNotEmpty;
