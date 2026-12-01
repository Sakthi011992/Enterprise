import 'package:intl/intl.dart';

// Pure rules for the ledger screens (PLAN 2.5, 2.7, 2.8). Money is handled as
// whole paise (int) so nothing here uses floating point arithmetic.

/// "1234.50" -> 123450. Accepts commas and a leading sign. Null for anything
/// that is not a plain decimal number. A third decimal rounds half up.
int? parsePaise(String? input) {
  if (input == null) return null;
  var s = input.trim().replaceAll(',', '');
  if (s.isEmpty) return null;
  var negative = false;
  if (s.startsWith('-') || s.startsWith('−')) {
    negative = true;
    s = s.substring(1);
  } else if (s.startsWith('+')) {
    s = s.substring(1);
  }
  if (!RegExp(r'^(\d+(\.\d*)?|\.\d+)$').hasMatch(s)) return null;
  final parts = s.split('.');
  final whole = parts[0].isEmpty ? 0 : int.parse(parts[0]);
  final frac = parts.length > 1 ? parts[1] : '';
  var paise = 0;
  if (frac.isNotEmpty) {
    paise = int.parse(frac.padRight(2, '0').substring(0, 2));
    if (frac.length > 2 && int.parse(frac[2]) >= 5) paise += 1;
  }
  final total = whole * 100 + paise;
  return negative ? -total : total;
}

/// 123450 -> "1234.50" (the wire format: 2 decimals, no separators).
String paiseText(int paise) {
  final a = paise.abs();
  final body = '${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')}';
  return paise < 0 ? '-$body' : body;
}

/// Normalises any money value from the API to the 2 decimal wire format.
String moneyText(Object? v) => paiseText(parsePaise(v?.toString()) ?? 0);

/// "₹1,23,456.00", negative as "−₹330.00" (always two decimals).
String inr(int paise) {
  final fmt = NumberFormat.decimalPattern('en_IN')
    ..minimumFractionDigits = 2
    ..maximumFractionDigits = 2;
  final body = '₹${fmt.format(paise.abs() / 100)}';
  return paise < 0 ? '−$body' : body;
}

/// [inr] of a wire money string.
String inrText(String? money) => inr(parsePaise(money) ?? 0);

/// Amount without the symbol ("1,23,456.00"), for table cells.
String inrPlain(int paise) {
  final fmt = NumberFormat.decimalPattern('en_IN')
    ..minimumFractionDigits = 2
    ..maximumFractionDigits = 2;
  final body = fmt.format(paise.abs() / 100);
  return paise < 0 ? '−$body' : body;
}

// --- Dates -----------------------------------------------------------------

String two(int n) => n.toString().padLeft(2, '0');

/// `YYYY-MM-DD` of a local date.
String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';

/// Strict `YYYY-MM-DD`; null for anything else (including 2026-02-30).
DateTime? parseIsoDate(String? text) {
  if (text == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final date = DateTime(y, mo, d);
  if (date.year != y || date.month != mo || date.day != d) return null;
  return date;
}

/// "20 Nov 2026" style short date from `YYYY-MM-DD`; the input is returned
/// unchanged when it does not parse.
String shortDate(String iso) {
  final d = parseIsoDate(iso.length >= 10 ? iso.substring(0, 10) : iso);
  if (d == null) return iso;
  return DateFormat('d MMM yyyy').format(d);
}

enum PlPreset { thisMonth, lastMonth, fyToDate, custom }

/// Inclusive `(from, to)` range for a preset. [fyStartMonth] is 1 to 12
/// (April = 4 for an Indian financial year). [PlPreset.custom] has no range.
({String from, String to})? presetRange(PlPreset preset, DateTime now, {int fyStartMonth = 4}) {
  switch (preset) {
    case PlPreset.thisMonth:
      return (
        from: isoDate(DateTime(now.year, now.month, 1)),
        to: isoDate(DateTime(now.year, now.month + 1, 0)),
      );
    case PlPreset.lastMonth:
      return (
        from: isoDate(DateTime(now.year, now.month - 1, 1)),
        to: isoDate(DateTime(now.year, now.month, 0)),
      );
    case PlPreset.fyToDate:
      final startYear = now.month >= fyStartMonth ? now.year : now.year - 1;
      return (
        from: isoDate(DateTime(startYear, fyStartMonth, 1)),
        to: isoDate(DateTime(now.year, now.month, now.day)),
      );
    case PlPreset.custom:
      return null;
  }
}

/// Null when [from] and [to] are valid dates in order, else a reason code:
/// `invalid` or `order`.
String? dateRangeProblem(String from, String to) {
  final f = parseIsoDate(from);
  final t = parseIsoDate(to);
  if (f == null || t == null) return 'invalid';
  if (f.isAfter(t)) return 'order';
  return null;
}

// --- Ledger ------------------------------------------------------------------

/// True for account types whose normal balance is a debit.
bool isDebitNormal(String type) => type == 'ASSET' || type == 'EXPENSE';

/// Running balance after each movement, starting from [openingPaise], on the
/// account's normal side ([debitNormal] true: debit adds, credit subtracts).
List<int> runningBalances(
  int openingPaise,
  List<({int debit, int credit})> movements, {
  required bool debitNormal,
}) {
  var balance = openingPaise;
  final out = <int>[];
  for (final m in movements) {
    balance += debitNormal ? m.debit - m.credit : m.credit - m.debit;
    out.add(balance);
  }
  return out;
}

// --- Manual journal --------------------------------------------------------------

/// One line as typed in the manual journal form.
class JournalLineInput {
  const JournalLineInput({this.accountId, this.debit = '', this.credit = ''});

  final String? accountId;
  final String debit;
  final String credit;

  JournalLineInput copyWith({String? accountId, String? debit, String? credit}) => JournalLineInput(
        accountId: accountId ?? this.accountId,
        debit: debit ?? this.debit,
        credit: credit ?? this.credit,
      );
}

enum JournalLineProblem { noAccount, amountMissing, bothSides, invalidAmount }

/// Result of checking a manual journal.
class JournalCheck {
  const JournalCheck({
    required this.totalDebit,
    required this.totalCredit,
    required this.lineProblems,
    required this.lineCount,
  });

  final int totalDebit;
  final int totalCredit;

  /// Problem per line index (only lines with a problem).
  final Map<int, JournalLineProblem> lineProblems;
  final int lineCount;

  int get difference => totalDebit - totalCredit;
  bool get balanced => totalDebit == totalCredit && totalDebit > 0;
  bool get enoughLines => lineCount >= 2;
  bool get linesValid => lineProblems.isEmpty;

  /// Ready to post: two or more lines, each valid, total debit equals total credit.
  bool get canPost => enoughLines && linesValid && balanced;
}

/// Checks a manual journal the same way the server does: every line has an
/// account and exactly one of debit or credit above zero, and the totals match
/// to the paisa.
JournalCheck checkJournal(List<JournalLineInput> lines) {
  var debit = 0;
  var credit = 0;
  final problems = <int, JournalLineProblem>{};
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final d = line.debit.trim().isEmpty ? 0 : parsePaise(line.debit);
    final c = line.credit.trim().isEmpty ? 0 : parsePaise(line.credit);
    if (d == null || c == null || d < 0 || c < 0) {
      problems[i] = JournalLineProblem.invalidAmount;
      continue;
    }
    debit += d;
    credit += c;
    if (line.accountId == null || line.accountId!.isEmpty) {
      problems[i] = JournalLineProblem.noAccount;
    } else if (d > 0 && c > 0) {
      problems[i] = JournalLineProblem.bothSides;
    } else if (d == 0 && c == 0) {
      problems[i] = JournalLineProblem.amountMissing;
    }
  }
  return JournalCheck(
    totalDebit: debit,
    totalCredit: credit,
    lineProblems: problems,
    lineCount: lines.length,
  );
}

// --- Bank match ---------------------------------------------------------------

/// What a selection of ledger lines means for one bank line.
enum BankMatchKind { empty, exact, clearingFee, mismatch }

class BankMatchCheck {
  const BankMatchCheck({required this.kind, required this.selectedPaise, required this.diffPaise});

  final BankMatchKind kind;

  /// Sum of the selected ledger lines.
  final int selectedPaise;

  /// Selected minus the bank amount. For [BankMatchKind.clearingFee] this is
  /// the fee that posts to bank charges.
  final int diffPaise;

  bool get ok => kind == BankMatchKind.exact || kind == BankMatchKind.clearingFee;
}

const clearingAccountKeys = {'CARD_CLEARING', 'UPI_CLEARING'};

/// Multi-select needs the amounts to add up to the bank amount. A single
/// card/UPI clearing line may be larger than the bank amount: the difference is
/// the settlement fee (posts to bank charges).
BankMatchCheck checkBankMatch(
  int bankPaise,
  List<({int paise, String? accountKey})> selected,
) {
  if (selected.isEmpty) {
    return BankMatchCheck(kind: BankMatchKind.empty, selectedPaise: 0, diffPaise: -bankPaise);
  }
  final sum = selected.fold<int>(0, (a, s) => a + s.paise);
  final diff = sum - bankPaise;
  if (diff == 0) {
    return BankMatchCheck(kind: BankMatchKind.exact, selectedPaise: sum, diffPaise: 0);
  }
  if (selected.length == 1 &&
      clearingAccountKeys.contains(selected.first.accountKey) &&
      diff > 0) {
    return BankMatchCheck(kind: BankMatchKind.clearingFee, selectedPaise: sum, diffPaise: diff);
  }
  return BankMatchCheck(kind: BankMatchKind.mismatch, selectedPaise: sum, diffPaise: diff);
}

// --- P&L -----------------------------------------------------------------------

/// Percentage with one decimal ("70.0"), from paise amounts; "0.0" when the
/// base is zero.
String marginPercent(int partPaise, int basePaise) {
  if (basePaise == 0) return '0.0';
  // Tenths of a percent, rounded half away from zero, all in integers.
  final scaled = partPaise * 1000;
  final tenths = (scaled.abs() * 2 + basePaise.abs()) ~/ (basePaise.abs() * 2);
  final negative = (scaled < 0) != (basePaise < 0) && tenths != 0;
  final body = '${tenths ~/ 10}.${tenths % 10}';
  return negative ? '-$body' : body;
}

/// "my-category name" -> "my_category_name": a stable key for a new expense
/// category, unique against [taken].
String categoryKeyFor(String name, Set<String> taken) {
  var base = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  base = base.replaceAll(RegExp(r'^_+|_+$'), '');
  if (base.isEmpty) base = 'category';
  var key = base;
  var n = 2;
  while (taken.contains(key)) {
    key = '${base}_$n';
    n++;
  }
  return key;
}
