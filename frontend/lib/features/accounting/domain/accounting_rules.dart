/// Pure rules for the accounting screens: the denomination count, the cash
/// difference, what the lock needs, expense and payment validation, ageing
/// and allocation. No widgets, so the tests call it directly.
library;

import '../data/accounting_models.dart';

double paise(num v) => (v * 100).round() / 100;

/// Money as the API wants it: two decimals, no thousands separators.
String wire2(num v) => paise(v).toStringAsFixed(2);

// --- denomination count ------------------------------------------------------

/// Note faces on the board's count grid, highest first. Coins are one amount.
const denominationFaces = [500, 200, 100, 50];

/// The drawer count: how many notes of each face and the coins in rupees.
class DayCount {
  const DayCount({this.notes = const {}, this.coins = 0});

  final Map<int, int> notes;
  final double coins;

  int notesOf(int face) => notes[face] ?? 0;

  double amountOf(int face) => (notesOf(face) * face).toDouble();

  double get total => paise(denominationFaces.fold<double>(0, (a, f) => a + amountOf(f)) + coins);

  /// Nothing has been counted.
  bool get isEmpty => total <= 0;

  /// `{ "500": 58, …, "coins": "120.00" }` as `POST /day-close/z-lock` expects.
  Map<String, Object> toWire() => {
        for (final f in denominationFaces) '$f': notesOf(f),
        'coins': wire2(coins),
      };

  factory DayCount.fromWire(Map<String, dynamic> j) => DayCount(
        notes: {
          for (final f in denominationFaces) f: _int(j['$f']),
        },
        coins: double.tryParse('${j['coins'] ?? 0}') ?? 0,
      );

  static int _int(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);
}

/// A note count typed in a field: digits only, anything else is 0.
int parseNoteCount(String text) {
  final t = text.trim();
  if (!RegExp(r'^\d{1,6}$').hasMatch(t)) return 0;
  return int.parse(t);
}

/// A coins amount typed in a field: a non-negative number, otherwise 0.
double parseCoins(String text) {
  final v = double.tryParse(text.replaceAll(',', '').trim());
  return v == null || v < 0 ? 0 : paise(v);
}

/// Counted minus expected, to the paisa. Negative is short.
double cashDifference(double counted, double expected) => paise(counted - expected);

/// A reason is needed when the drawer is out by more than the tolerance.
bool reasonRequired(double difference, double tolerance) => difference.abs() > tolerance + 0.0001;

// --- lock --------------------------------------------------------------------

/// The reasons offered as chips. The English text is what the server stores.
abstract final class ZReasons {
  static const changeWrong = 'Change given wrongly';
  static const unrecordedPayout = 'Unrecorded payout';
  static const other = 'Other';
  static const all = [changeWrong, unrecordedPayout, other];
}

/// The text stored as `differenceReason`: the chip, with the note after it.
/// "Other" is the note alone. Null when nothing was chosen.
String? buildDifferenceReason(String? chip, String note) {
  final n = note.trim();
  if (chip == null || chip.isEmpty) return n.isEmpty ? null : n;
  if (chip == ZReasons.other) return n.isEmpty ? chip : n;
  return n.isEmpty ? chip : '$chip: $n';
}

/// What still stops the lock button, in the order the board asks for it.
enum LockBlock { none, noCount, reasonMissing, noteMissing, pinMissing }

LockBlock lockBlock({
  required DayCount count,
  required double difference,
  required double tolerance,
  required String? chip,
  required String note,
  required String pin,
  required bool pinRequired,
}) {
  if (count.isEmpty) return LockBlock.noCount;
  if (reasonRequired(difference, tolerance)) {
    if (chip == null) return LockBlock.reasonMissing;
    if (chip == ZReasons.other && note.trim().isEmpty) return LockBlock.noteMissing;
  }
  if (pinRequired && pin.trim().length < 4) return LockBlock.pinMissing;
  return LockBlock.none;
}

// --- expenses ------------------------------------------------------------------

enum ExpenseField { category, paidTo, amount, gst }

enum ExpenseFieldError { required, invalid, gstTooHigh }

/// Fields that are wrong in the Record expense form. A missing key is fine.
Map<ExpenseField, ExpenseFieldError> validateExpense({
  required String? category,
  required String paidTo,
  required String amountText,
  required String gstText,
}) {
  final errors = <ExpenseField, ExpenseFieldError>{};
  if (category == null || category.isEmpty) errors[ExpenseField.category] = ExpenseFieldError.required;
  if (paidTo.trim().isEmpty) errors[ExpenseField.paidTo] = ExpenseFieldError.required;
  final amount = double.tryParse(amountText.replaceAll(',', '').trim());
  if (amount == null || amount <= 0) {
    errors[ExpenseField.amount] = ExpenseFieldError.invalid;
  }
  if (gstText.trim().isNotEmpty) {
    final gst = double.tryParse(gstText.replaceAll(',', '').trim());
    if (gst == null || gst < 0) {
      errors[ExpenseField.gst] = ExpenseFieldError.invalid;
    } else if (amount != null && gst > amount) {
      errors[ExpenseField.gst] = ExpenseFieldError.gstTooHigh;
    }
  }
  return errors;
}

/// A cashier (expenses LIMITED) may only record expenses paid from the drawer.
List<String> paidFromOptions({required bool fullAccess}) =>
    fullAccess ? PaidFrom.all : const [PaidFrom.cashDrawer];

/// Monday to Sunday of the week holding [now], as wire dates.
(String, String) weekRange(DateTime now, {int weeksBack = 0}) {
  final day = DateTime(now.year, now.month, now.day);
  final monday = day.subtract(Duration(days: day.weekday - 1 + 7 * weeksBack));
  final sunday = monday.add(const Duration(days: 6));
  return (dateToWire(monday), dateToWire(sunday));
}

/// First to last day of the month holding [now], as wire dates.
(String, String) monthRange(DateTime now) {
  final first = DateTime(now.year, now.month, 1);
  final last = DateTime(now.year, now.month + 1, 0);
  return (dateToWire(first), dateToWire(last));
}

// --- payables ------------------------------------------------------------------

/// Which ageing bucket an unpaid bill falls in on [asOf].
enum AgeBucket { current, d1to30, d31to60, d61to90, d90plus }

AgeBucket ageBucket(String dueDate, DateTime asOf) {
  final due = wireToDate(dueDate);
  if (due == null) return AgeBucket.current;
  final today = DateTime(asOf.year, asOf.month, asOf.day);
  final days = today.difference(due).inDays;
  if (days <= 0) return AgeBucket.current;
  if (days <= 30) return AgeBucket.d1to30;
  if (days <= 60) return AgeBucket.d31to60;
  if (days <= 90) return AgeBucket.d61to90;
  return AgeBucket.d90plus;
}

/// Days past due; negative while not yet due.
int daysPastDue(String dueDate, DateTime asOf) {
  final due = wireToDate(dueDate);
  if (due == null) return 0;
  return DateTime(asOf.year, asOf.month, asOf.day).difference(due).inDays;
}

/// Ageing buckets from bills' outstanding amounts.
BillAgeing ageingOf(Iterable<AccBill> bills, DateTime asOf) {
  final sums = {for (final b in AgeBucket.values) b: 0.0};
  for (final bill in bills) {
    if (bill.isSettled) continue;
    final out = bill.outstanding;
    if (out <= 0) continue;
    final bucket = ageBucket(bill.dueDate, asOf);
    sums[bucket] = sums[bucket]! + out;
  }
  return BillAgeing(
    current: wire2(sums[AgeBucket.current]!),
    d1to30: wire2(sums[AgeBucket.d1to30]!),
    d31to60: wire2(sums[AgeBucket.d31to60]!),
    d61to90: wire2(sums[AgeBucket.d61to90]!),
    d90plus: wire2(sums[AgeBucket.d90plus]!),
  );
}

/// One bill a payment can be spread over.
class PayableBill {
  const PayableBill({required this.id, required this.outstanding, required this.dueDate});

  final String id;
  final double outstanding;
  final String dueDate;
}

/// Spreads [amount] over [bills], oldest due first (the server does the same
/// when no allocations are sent). Returns a bill id to rupees map with only
/// the bills that get something, or null when [amount] is more than all of
/// them owe (`OVERPAYMENT`).
Map<String, double>? allocateOldestFirst(double amount, List<PayableBill> bills) {
  final total = bills.fold<double>(0, (a, b) => a + b.outstanding);
  if (amount > total + 0.001) return null;
  final sorted = [...bills]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  final out = <String, double>{};
  var left = paise(amount);
  for (final b in sorted) {
    if (left <= 0) break;
    final take = left < b.outstanding ? left : b.outstanding;
    if (take > 0) out[b.id] = paise(take);
    left = paise(left - take);
  }
  return out;
}

/// Why a bill edit is refused before it is sent. Null when fine.
enum BillEditError { amountInvalid, gstInvalid, belowPaid, dueBeforeBill }

BillEditError? validateBillEdit({
  required String taxableText,
  required String gstText,
  required double paid,
  required double debitNotes,
  required String billDate,
  required String dueDate,
}) {
  final taxable = double.tryParse(taxableText.replaceAll(',', '').trim());
  if (taxable == null || taxable <= 0) return BillEditError.amountInvalid;
  final gst = gstText.trim().isEmpty ? 0.0 : double.tryParse(gstText.replaceAll(',', '').trim());
  if (gst == null || gst < 0) return BillEditError.gstInvalid;
  if (paise(taxable + gst) < paise(paid)) return BillEditError.belowPaid;
  if (dueDate.isNotEmpty && billDate.isNotEmpty && dueDate.compareTo(billDate) < 0) {
    return BillEditError.dueBeforeBill;
  }
  return null;
}

// --- receivables ------------------------------------------------------------------

/// Whether a charge of [amount] fits under the limit. No limit means it fits.
bool fitsHouseLimit({required double balance, required double? limit, required double amount}) =>
    limit == null || balance + amount <= limit + 0.0001;

enum SettlementError { amountInvalid, exceedsBalance }

SettlementError? validateSettlement({required String amountText, required double balance}) {
  final amount = double.tryParse(amountText.replaceAll(',', '').trim());
  if (amount == null || amount <= 0) return SettlementError.amountInvalid;
  if (amount > balance + 0.0001) return SettlementError.exceedsBalance;
  return null;
}

enum LimitError { invalid }

/// A credit limit typed in the form: empty means no limit; otherwise > 0.
(String?, LimitError?) parseCreditLimit(String text) {
  final t = text.replaceAll(',', '').trim();
  if (t.isEmpty) return (null, null);
  final v = double.tryParse(t);
  if (v == null || v <= 0) return (null, LimitError.invalid);
  return (wire2(v), null);
}

// --- cash in / out ------------------------------------------------------------------

enum CashError { amountInvalid, reasonMissing }

CashError? validateCashMovement({required String amountText, required String reason}) {
  final amount = double.tryParse(amountText.replaceAll(',', '').trim());
  if (amount == null || amount <= 0) return CashError.amountInvalid;
  if (reason.trim().length < 3) return CashError.reasonMissing;
  return null;
}
