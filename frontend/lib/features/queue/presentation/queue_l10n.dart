import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/queue_models.dart';
import '../domain/queue_rules.dart';

/// Every host-desk string comes from the ARB files (`queue_` keys).
extension QueueL10nContext on BuildContext {
  AppLocalizations get queueL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error (PLAN 2.4 error codes). Unknown codes
/// fall back to the server's message.
String queueErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.queue_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.queue_err_network;
  switch (e.code) {
    case 'GUEST_NAME_REQUIRED':
      return l.queue_err_guest_name_required;
    case 'PHONE_INVALID':
      return l.queue_err_phone_invalid;
    case 'CONSENT_REQUIRED':
      return l.queue_err_consent_required;
    case 'AREA_NOT_FOUND':
      return l.queue_err_area_not_found;
    case 'QUEUE_DISABLED':
      return l.queue_err_disabled;
    case 'QUEUE_ENTRY_CLOSED':
      return l.queue_err_entry_closed;
    case 'QUEUE_BAD_STATUS':
      return l.queue_err_bad_status;
    case 'TABLE_OCCUPIED':
      return l.queue_err_table_occupied;
    case 'TABLE_NOT_FOUND':
      return l.queue_err_table_not_found;
    case 'TAB_NOT_LINKABLE':
      return l.queue_err_tab_not_linkable;
    case 'QUEUE_TOKEN_CONFLICT':
      return l.queue_err_token_conflict;
  }
  return e.message.isEmpty ? l.queue_err_generic : e.message;
}

/// "Rooftop", or "Any" when the party has no preference.
String queueAreaLabel(AppLocalizations l, QueueRef? area) => area?.name ?? l.queue_area_any;

String queueMessageStatusLabel(AppLocalizations l, String status) => switch (status) {
      QueueMessageStatuses.queued => l.queue_msg_queued,
      QueueMessageStatuses.sent => l.queue_msg_sent,
      QueueMessageStatuses.delivered => l.queue_msg_delivered,
      QueueMessageStatuses.read => l.queue_msg_read,
      QueueMessageStatuses.failed => l.queue_msg_failed,
      _ => status,
    };

/// The WhatsApp column: "Called · read", "Delivered", `Replied "5 MIN"`,
/// "SMS fallback".
String queueWhatsAppLabel(AppLocalizations l, QueueEntry e) {
  final reply = e.lastReply;
  if (reply != null && reply.isNotEmpty) return l.queue_wa_replied(reply);
  final m = e.lastMessage;
  if (m == null) return e.whatsappConsent ? l.queue_wa_not_sent : l.queue_wa_no_consent;
  if (m.isSms) return l.queue_wa_sms_fallback;
  final status = queueMessageStatusLabel(l, m.status);
  return m.kind == QueueMessageKinds.called ? l.queue_wa_called(status.toLowerCase()) : status;
}

/// Status badge text. A called party shows how long ago, or "grace over".
String queueStatusLabel(AppLocalizations l, QueueEntry e, {DateTime? now}) {
  switch (e.status) {
    case QueueStatuses.waiting:
      return l.queue_status_waiting;
    case QueueStatuses.onHold:
      return l.queue_status_on_hold;
    case QueueStatuses.called:
      if (e.graceOver) return l.queue_status_grace_over;
      final at = e.calledAt;
      if (at == null) return l.queue_status_called;
      final minutes = (now ?? DateTime.now()).difference(at).inMinutes;
      return l.queue_status_called_min(minutes < 0 ? 0 : minutes);
    case QueueStatuses.seated:
      return l.queue_status_seated;
    case QueueStatuses.cancelled:
      return l.queue_status_cancelled;
    case QueueStatuses.noShow:
      return l.queue_status_no_show;
  }
  return e.status;
}

StatusTone queueStatusTone(QueueEntry e) => switch (e.status) {
      QueueStatuses.onHold => StatusTone.warning,
      QueueStatuses.called => e.graceOver ? StatusTone.danger : StatusTone.info,
      QueueStatuses.seated => StatusTone.success,
      QueueStatuses.noShow => StatusTone.danger,
      _ => StatusTone.neutral,
    };

StatusTone waitTone(int minutes) => switch (waitSeverity(minutes)) {
      WaitSeverity.ok => StatusTone.success,
      WaitSeverity.warn => StatusTone.warning,
      WaitSeverity.late => StatusTone.danger,
    };

String queueActionLabel(AppLocalizations l, QueueAction a) => switch (a) {
      QueueAction.call => l.queue_action_call,
      QueueAction.recall => l.queue_action_recall,
      QueueAction.seat => l.queue_action_seat,
      QueueAction.hold => l.queue_action_hold,
      QueueAction.resume => l.queue_action_resume,
      QueueAction.noShow => l.queue_action_no_show,
      QueueAction.cancel => l.queue_action_cancel,
      QueueAction.edit => l.queue_action_edit,
      QueueAction.linkTab => l.queue_action_link_tab,
      QueueAction.print => l.queue_action_print,
      QueueAction.messages => l.queue_action_messages,
    };
