import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/reservation_models.dart';
import '../domain/reservation_rules.dart';

/// Every reservation string comes from the ARB files (`res_` keys).
extension ReservationL10nContext on BuildContext {
  AppLocalizations get resL10n => AppLocalizations.of(this);
}

/// Table ids named in an error (`TABLE_CONFLICT` / `TABLE_OCCUPIED` details).
List<String> errorTableIds(ApiError e) {
  final d = e.details;
  if (d == null) return const [];
  final raw = d['tableIds'] ?? d['tables'] ?? d['tableId'];
  if (raw is List) return [for (final v in raw) v is Map ? '${v['id']}' : '$v'];
  if (raw is String) return [raw];
  return const [];
}

/// Friendly message for an API error (PLAN 2.5 codes). [tableNames] maps a
/// table id to its name so a table conflict can say which tables. Unknown codes
/// fall back to the server's message.
String reservationErrorMessage(
  AppLocalizations l,
  Object error, {
  Map<String, String> tableNames = const {},
}) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.res_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.res_err_network;
  switch (e.code) {
    case 'SLOT_CLOSED':
      return l.res_err_slot_closed;
    case 'TABLE_CONFLICT':
    case 'TABLE_OCCUPIED':
      final names = [
        for (final id in errorTableIds(e))
          if (tableNames[id] != null) tableNames[id]!,
      ];
      if (names.isEmpty) {
        return e.code == 'TABLE_OCCUPIED' ? l.res_err_table_occupied_generic : l.res_err_table_conflict_generic;
      }
      return e.code == 'TABLE_OCCUPIED'
          ? l.res_err_table_occupied(names.join(', '))
          : l.res_err_table_conflict(names.join(', '));
    case 'PHONE_INVALID':
      return l.res_err_phone_invalid;
    case 'CONSENT_REQUIRED':
      return l.res_err_consent_required;
    case 'PARTY_SIZE_INVALID':
      return l.res_err_party_invalid;
    case 'RESERVATION_CLOSED':
      return l.res_err_closed;
    case 'RESERVATION_NOT_FOUND':
      return l.res_err_not_found;
    case 'DEPOSIT_ALREADY_PAID':
      return l.res_err_deposit_paid;
    case 'ONLINE_BOOKING_OFF':
      return l.res_err_online_off;
    case 'SLOT_UNAVAILABLE':
      return l.res_err_slot_unavailable;
    case 'PARTY_TOO_LARGE':
      return l.res_err_party_too_large;
    case 'TOO_FAR_AHEAD':
      return l.res_err_too_far_ahead;
    case 'TOO_MANY_BOOKINGS':
    case 'BOOKING_LIMIT':
      return l.res_err_booking_limit;
  }
  return e.message.isEmpty ? l.res_err_generic : e.message;
}

String reservationStatusLabel(AppLocalizations l, String status) => switch (status) {
      ReservationStatuses.unconfirmed => l.res_status_unconfirmed,
      ReservationStatuses.confirmed => l.res_status_confirmed,
      ReservationStatuses.seated => l.res_status_seated,
      ReservationStatuses.completed => l.res_status_completed,
      ReservationStatuses.cancelled => l.res_status_cancelled,
      ReservationStatuses.noShow => l.res_status_no_show,
      _ => status,
    };

StatusTone reservationStatusTone(String status) => switch (status) {
      ReservationStatuses.confirmed => StatusTone.info,
      ReservationStatuses.unconfirmed => StatusTone.warning,
      ReservationStatuses.seated => StatusTone.success,
      ReservationStatuses.noShow => StatusTone.danger,
      _ => StatusTone.neutral,
    };

String reservationActionLabel(AppLocalizations l, ReservationAction a) => switch (a) {
      ReservationAction.confirm => l.res_action_confirm,
      ReservationAction.seat => l.res_action_seat,
      ReservationAction.complete => l.res_action_complete,
      ReservationAction.remind => l.res_action_remind,
      ReservationAction.edit => l.res_action_edit,
      ReservationAction.cancel => l.res_action_cancel,
      ReservationAction.noShow => l.res_action_no_show,
    };

/// "₹5,000": whole rupees without decimals, paise kept when present.
String rupees(String money) {
  final v = num.tryParse(money) ?? 0;
  final whole = v == v.roundToDouble();
  final fmt = NumberFormat.decimalPattern('en_IN');
  fmt.minimumFractionDigits = whole ? 0 : 2;
  fmt.maximumFractionDigits = 2;
  return '₹${fmt.format(v)}';
}

String depositMethodLabel(AppLocalizations l, String method) => switch (method) {
      DepositMethods.cash => l.res_method_cash,
      DepositMethods.upi => l.res_method_upi,
      DepositMethods.card => l.res_method_card,
      _ => method,
    };

/// Deposit column: "₹5,000 paid", "₹2,000 due", "None".
String depositLabel(AppLocalizations l, ReservationDeposit d) {
  final amount = d.shownAmount;
  switch (d.status) {
    case DepositStatuses.paid:
      return l.res_deposit_paid(rupees(amount ?? '0'));
    case DepositStatuses.applied:
      return l.res_deposit_applied(rupees(amount ?? '0'));
    case DepositStatuses.refunded:
      return l.res_deposit_refunded(rupees(amount ?? '0'));
    case DepositStatuses.forfeited:
      return l.res_deposit_forfeited(rupees(amount ?? '0'));
    case DepositStatuses.needed:
      return amount == null ? l.res_deposit_none : l.res_deposit_due(rupees(amount));
  }
  return l.res_deposit_none;
}

String _messageKindLabel(AppLocalizations l, String kind) => switch (kind) {
      'RES_CONFIRMED' => l.res_msg_confirmation,
      'RES_REMINDER' => l.res_msg_reminder,
      'RES_CANCELLED' => l.res_msg_cancellation,
      'RES_NO_SHOW' => l.res_msg_no_show,
      'RES_CONFIRM_ACK' => l.res_msg_ack,
      _ => kind,
    };

String _messageStatusLabel(AppLocalizations l, String status) => switch (status) {
      'QUEUED' => l.res_msg_queued,
      'SENT' => l.res_msg_sent,
      'DELIVERED' => l.res_msg_delivered,
      'READ' => l.res_msg_read,
      'FAILED' => l.res_msg_failed,
      _ => status,
    };

/// WhatsApp line under the status: `Replied “CONFIRM”`, "Confirmation · read",
/// "Not sent" or "No WhatsApp consent".
String reservationWhatsAppLabel(AppLocalizations l, Reservation r) {
  final reply = r.lastReply;
  if (reply != null && reply.isNotEmpty) return l.res_wa_replied(reply);
  final m = r.lastMessage;
  if (m == null) return r.whatsappConsent ? l.res_wa_not_sent : l.res_wa_no_consent;
  return l.res_wa_message(_messageKindLabel(l, m.kind), _messageStatusLabel(l, m.status).toLowerCase());
}

/// "Fri, 21 Nov".
String reservationDayLabel(DateTime d) => DateFormat('EEE, d MMM').format(d);
