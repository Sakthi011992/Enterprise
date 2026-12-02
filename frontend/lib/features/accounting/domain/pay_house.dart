/// What the Pay screen charges to the customer's house account. Pure, so the
/// tests can check it.
library;

import '../data/accounting_models.dart';
import 'accounting_rules.dart';

/// The option can be offered: the customer has an enabled house account.
bool houseOptionAvailable(HouseAccountInfo? info) => info != null && info.enabled;

/// The account is at or over its limit, so nothing more can be charged.
bool houseOverLimit(HouseAccountInfo? info) {
  final h = info?.headroom;
  return h != null && h <= 0.0001;
}

/// The most that can go on the account for a share still owing [due]
/// rupees: the due, or the room under the credit limit if that is less.
double houseCap(HouseAccountInfo? info, double due) {
  if (!houseOptionAvailable(info) || due <= 0) return 0;
  final h = info!.headroom;
  if (h == null) return paise(due);
  final room = h < 0 ? 0.0 : h;
  return paise(due < room ? due : room);
}

/// Works out the rupees from the toggle and the typed amount. [due] is the
/// share's due after points and deposit. An empty [text] means "as much as
/// allowed"; a bigger number is capped.
double resolveHouseAmount({
  required double due,
  HouseAccountInfo? info,
  bool on = false,
  String text = '',
}) {
  if (!on) return 0;
  final cap = houseCap(info, due);
  if (cap <= 0) return 0;
  if (text.trim().isEmpty) return cap;
  final typed = double.tryParse(text.replaceAll(',', '').trim()) ?? 0;
  if (typed <= 0) return 0;
  return paise(typed < cap ? typed : cap);
}
