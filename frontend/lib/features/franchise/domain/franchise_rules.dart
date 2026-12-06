/// Pure helpers of the Franchise screen.
library;

/// "6.00" gives "6", "2.50" gives "2.5": a percentage without trailing zeros.
String frPercent(String wire) {
  final v = num.tryParse(wire);
  if (v == null) return wire;
  final text = v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
  return text.endsWith('.') ? text.substring(0, text.length - 1) : text;
}

/// Half of a GST percentage ("18.00" gives "9"): the CGST or SGST rate.
String frHalfPercent(String wire) {
  final v = num.tryParse(wire);
  return v == null ? wire : frPercent((v / 2).toStringAsFixed(2));
}

/// Amount text for a request body: two decimals.
String frAmountWire(num v) => v.toStringAsFixed(2);

/// Amount as typed, or null when it is not a positive number.
num? parseAmount(String text) {
  final v = num.tryParse(text.trim());
  return v == null || v <= 0 ? null : v;
}

/// Amount for a text field: no trailing `.00` on whole rupees.
String frAmountField(num v) {
  final r = (v * 100).round() / 100;
  return r == r.roundToDouble() ? r.toInt().toString() : r.toStringAsFixed(2);
}
