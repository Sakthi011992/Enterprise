/// Pure rules of the Supply and Franchise screens: quantity text, cost
/// previews, receipt checks and dates. No Flutter imports.
library;

import '../data/supply_models.dart';

/// Quantity as typed, or null when it is not a number.
num? parseQty(String? text) {
  final t = (text ?? '').trim();
  if (t.isEmpty) return null;
  return num.tryParse(t);
}

/// Request-body quantity: three decimals.
String qtyWire(num v) => v.toStringAsFixed(3);

String _trim(num v) {
  final milli = (v.abs() * 1000).round();
  final whole = milli ~/ 1000;
  final frac = milli % 1000;
  final sign = v < 0 && milli != 0 ? '-' : '';
  if (frac == 0) return '$sign$whole';
  final digits = frac.toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
  return '$sign$whole.$digits';
}

/// "6 kg", "40 pc", "750 ml", "1.5 l". Grams and millilitres switch to kg and
/// l from 1000; the quantity itself is always base units on the wire.
String supQty(num qty, String unit) {
  final u = unit.toLowerCase();
  if (u == 'g' && qty.abs() >= 1000) return '${_trim(qty / 1000)} kg';
  if (u == 'ml' && qty.abs() >= 1000) return '${_trim(qty / 1000)} l';
  return '${_trim(qty)} $u';
}

/// [supQty] for a wire string.
String supQtyText(String? wire, String unit) => wire == null ? '-' : supQty(num.tryParse(wire) ?? 0, unit);

/// Unit label for an input: `g`, `ml`, `pc`.
String supUnitLabel(String unit) => unit.toLowerCase();

/// Cost per base unit shown per kg or litre for g and ml: `0.18` g gives
/// `₹180 / kg`. Other units stay per unit.
({num amount, String unit}) supUnitCostParts(num unitCost, String unit) {
  final u = unit.toLowerCase();
  if (u == 'g') return (amount: unitCost * 1000, unit: 'kg');
  if (u == 'ml') return (amount: unitCost * 1000, unit: 'l');
  return (amount: unitCost, unit: u);
}

/// Half-up rounding to two decimals.
num round2(num v) => (v * 100).round() / 100;

// --- production -------------------------------------------------------------

/// One input of a batch preview.
class BatchLinePreview {
  const BatchLinePreview({
    required this.stockItemId,
    required this.name,
    required this.unit,
    required this.qty,
    required this.unitCost,
    required this.cost,
  });

  final String stockItemId;
  final String name;
  final String unit;
  final num qty;
  final num unitCost;
  final num cost;
}

class BatchPreview {
  const BatchPreview({
    required this.lines,
    required this.outputQty,
    required this.totalCost,
    required this.unitCost,
  });

  final List<BatchLinePreview> lines;
  final num outputQty;

  /// Sum of the inputs, rounded to two decimals.
  final num totalCost;

  /// Per output base unit.
  final num unitCost;
}

/// Mirror of the server's `productionCost`: the cost of a batch is the cost
/// of what went in. [qtys] holds the actual quantity per stock item id (the
/// recipe times [multiplier] when absent); [costs] the item's average cost.
BatchPreview previewBatch({
  required ProdRecipe recipe,
  required num multiplier,
  Map<String, num> qtys = const {},
  required Map<String, num> costs,
}) {
  final lines = <BatchLinePreview>[];
  var total = 0.0;
  for (final l in recipe.lines) {
    final qty = qtys[l.stockItemId] ?? l.qtyNum * multiplier;
    final unitCost = costs[l.stockItemId] ?? 0;
    final cost = qty * unitCost;
    total += cost;
    lines.add(BatchLinePreview(
      stockItemId: l.stockItemId,
      name: l.name,
      unit: l.unit,
      qty: qty,
      unitCost: unitCost,
      cost: cost,
    ));
  }
  final output = recipe.outputQtyNum * multiplier;
  final rounded = round2(total);
  return BatchPreview(
    lines: lines,
    outputQty: output,
    totalCost: rounded,
    unitCost: output <= 0 ? 0 : rounded / output,
  );
}

// --- receiving --------------------------------------------------------------

/// What is wrong with a receipt line, or null when it is fine.
enum ReceiptProblem { notANumber, overDispatched, reasonRequired }

ReceiptProblem? receiptProblem({
  required num dispatched,
  required String qtyText,
  required String? reason,
}) {
  final q = parseQty(qtyText);
  if (q == null || q < 0) return ReceiptProblem.notANumber;
  if (q > dispatched) return ReceiptProblem.overDispatched;
  if (q < dispatched && (reason == null || reason.isEmpty)) return ReceiptProblem.reasonRequired;
  return null;
}

/// Status of an indent in words the lists group by.
bool indentNeedsSupplier(String status) => status == IndentStatus.submitted || status == IndentStatus.accepted;

bool indentIsClosed(String status) =>
    status == IndentStatus.received || status == IndentStatus.rejected || status == IndentStatus.cancelled;

// --- dates ------------------------------------------------------------------

String supDateWire(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? supParseDate(String? text) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch((text ?? '').trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final date = DateTime(y, mo, d);
  // Reject 2026-02-31 style dates that DateTime would roll over.
  if (date.year != y || date.month != mo || date.day != d) return null;
  return date;
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "20 Nov" from `YYYY-MM-DD`; the text itself when it is not a date.
String supShortDate(String? wire) {
  final d = supParseDate(wire);
  return d == null ? (wire ?? '') : '${d.day} ${_months[d.month - 1]}';
}

/// "Nov 2026" from `YYYY-MM`.
String supMonthLabel(String month) {
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(month);
  if (m == null) return month;
  final idx = int.parse(m.group(2)!) - 1;
  if (idx < 0 || idx > 11) return month;
  return '${_months[idx]} ${m.group(1)}';
}

/// The last [count] months ending with the month before [now], newest first
/// (`2026-11`, `2026-10`, ...). Statements are raised for finished months.
List<String> monthOptions(DateTime now, {int count = 12}) {
  final out = <String>[];
  var y = now.year;
  var m = now.month - 1;
  for (var i = 0; i < count; i++) {
    if (m < 1) {
      m = 12;
      y -= 1;
    }
    out.add('${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}');
    m -= 1;
  }
  return out;
}
