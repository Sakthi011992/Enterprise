/// Pure reservation rules: which actions a booking offers, form validation,
/// date keys and the floor-plan helpers. No Flutter imports.
library;

import 'package:intl/intl.dart';

import '../data/reservation_models.dart';

/// `YYYY-MM-DD` of a local date, the `?date=` of the reservation endpoints.
String reservationDateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Actions a row offers (Customers board: Edit / Cancel / Send reminder, plus
/// Confirm, Seat, No-show and Complete).
enum ReservationAction { confirm, seat, complete, remind, edit, cancel, noShow }

List<ReservationAction> reservationActions(Reservation r, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final canRemind = r.hasPhone && r.whatsappConsent;
  switch (r.status) {
    case ReservationStatuses.unconfirmed:
      return [
        ReservationAction.confirm,
        if (canRemind) ReservationAction.remind,
        ReservationAction.edit,
        ReservationAction.cancel,
      ];
    case ReservationStatuses.confirmed:
      return [
        ReservationAction.seat,
        if (canRemind) ReservationAction.remind,
        ReservationAction.edit,
        ReservationAction.cancel,
        if (r.holdOver || r.startAt.isBefore(at)) ReservationAction.noShow,
      ];
    case ReservationStatuses.seated:
      return [ReservationAction.complete, ReservationAction.edit];
    default:
      return const [];
  }
}

/// The digits of a mobile number as typed: spaces, dashes and a `+91` / `91` /
/// `0` prefix are dropped, so "+91 98765 43210" gives "9876543210".
String mobileDigits(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.length == 12 && d.startsWith('91')) {
    d = d.substring(2);
  } else if (d.length == 11 && d.startsWith('0')) {
    d = d.substring(1);
  }
  return d;
}

bool isValidMobileNumber(String raw) => mobileDigits(raw).length == 10;

/// Which host form fields fail. Empty means the form can be sent.
enum ReservationProblem { name, phone, party, slot, consentNeedsPhone, deposit }

List<ReservationProblem> reservationProblems({
  required String name,
  required String phone,
  required int? partySize,
  required bool hasSlot,
  required bool consent,
  required bool depositOn,
  required String depositAmount,
  bool phoneOptionalWhenEditing = false,
}) {
  final phoneEmpty = phone.trim().isEmpty;
  final amount = num.tryParse(depositAmount.trim());
  return [
    if (name.trim().isEmpty) ReservationProblem.name,
    if (!phoneEmpty && !isValidMobileNumber(phone)) ReservationProblem.phone,
    if (partySize == null || partySize < 1 || partySize > 50) ReservationProblem.party,
    if (!hasSlot) ReservationProblem.slot,
    if (consent && phoneEmpty && !phoneOptionalWhenEditing) ReservationProblem.consentNeedsPhone,
    if (depositOn && (amount == null || amount <= 0)) ReservationProblem.deposit,
  ];
}

/// First word of the guest name, for the floor label ("Arjun N" gives "Arjun").
String firstName(String guestName) {
  final parts = guestName.trim().split(RegExp(r'\s+'));
  return parts.isEmpty ? '' : parts.first;
}

/// "21:30 · Arjun · 6": what a RESERVED table shows on the floor plan.
String reservationTableLabel(Reservation r) =>
    '${DateFormat.Hm().format(r.startAt)} · ${firstName(r.guestName)} · ${r.partySize}';

/// Slot and list time, "9:30 pm".
String reservationTime(DateTime d) => DateFormat('h:mm a').format(d).toLowerCase();

/// The booking a table is waiting for: active but not seated, assigned to
/// [tableId] and not over yet. Earliest start wins. Used for the RESERVED label.
Reservation? upcomingReservationForTable(
  List<Reservation> rows,
  String tableId, {
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  Reservation? best;
  for (final r in rows) {
    if (!(r.isUnconfirmed || r.isConfirmed)) continue;
    if (!r.tableIds.contains(tableId)) continue;
    if (!r.endAt.isAfter(at)) continue;
    if (best == null || r.startAt.isBefore(best.startAt)) best = r;
  }
  return best;
}

/// The booking that can be seated on [tableId] now: [upcomingReservationForTable]
/// that starts within the next hour (or has started already).
Reservation? seatableReservationForTable(
  List<Reservation> rows,
  String tableId, {
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final r = upcomingReservationForTable(rows, tableId, now: at);
  if (r == null) return null;
  return r.startAt.isAfter(at.add(const Duration(hours: 1))) ? null : r;
}
