import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/platform_models.dart';

/// Every Platform console string comes from the ARB files (`plt_` keys).
extension PltL10nContext on BuildContext {
  AppLocalizations get pltL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the server's message.
String pltErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.plt_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.plt_err_network;
  switch (e.code) {
    case 'TOTP_INVALID':
      return l.plt_err_totp_invalid;
    case 'TOO_MANY_ATTEMPTS':
      return l.plt_err_too_many;
    case 'INVALID_CREDENTIALS':
      return l.plt_err_credentials;
    case 'CHALLENGE_EXPIRED':
      return l.plt_err_challenge;
    case 'IP_NOT_ALLOWED':
      return l.plt_err_ip;
    case 'PLATFORM_FORBIDDEN':
      return l.plt_err_forbidden;
    case 'CONSENT_REQUIRED':
      return l.plt_err_consent;
    case 'REASON_REQUIRED':
      return l.plt_err_reason;
    case 'SESSION_NOT_ACTIVE':
      return l.plt_err_session_inactive;
  }
  if (e.status == 403) return l.plt_err_forbidden;
  return e.message.isEmpty ? l.plt_err_generic : e.message;
}

/// Label and tone of a tenant's subscription status.
String pltStatusLabel(AppLocalizations l, TenantRow t) {
  switch (t.status) {
    case TenantStatuses.trial:
      final days = t.trialDaysLeft;
      return days == null ? l.plt_status_trial : l.plt_status_trial_days(days);
    case TenantStatuses.active:
      return l.plt_status_active;
    case TenantStatuses.pastDue:
      return l.plt_status_past_due;
    case TenantStatuses.grace:
      return l.plt_status_grace;
    case TenantStatuses.readOnly:
      return l.plt_status_read_only;
    case TenantStatuses.suspended:
      return l.plt_status_suspended;
    case TenantStatuses.cancelled:
      return l.plt_status_cancelled;
  }
  return t.status;
}

StatusTone pltStatusTone(String status) {
  switch (status) {
    case TenantStatuses.active:
      return StatusTone.success;
    case TenantStatuses.pastDue:
    case TenantStatuses.grace:
      return StatusTone.warning;
    case TenantStatuses.readOnly:
    case TenantStatuses.suspended:
    case TenantStatuses.cancelled:
      return StatusTone.danger;
  }
  return StatusTone.neutral;
}

String pltStatusFilterLabel(AppLocalizations l, String status) {
  switch (status) {
    case TenantStatuses.trial:
      return l.plt_status_trial;
    case TenantStatuses.active:
      return l.plt_status_active;
    case TenantStatuses.pastDue:
      return l.plt_status_past_due;
    case TenantStatuses.grace:
      return l.plt_status_grace;
    case TenantStatuses.readOnly:
      return l.plt_status_read_only;
    case TenantStatuses.suspended:
      return l.plt_status_suspended;
    case TenantStatuses.cancelled:
      return l.plt_status_cancelled;
  }
  return status;
}

StatusTone pltHealthTone(String health) {
  switch (health) {
    case TenantHealth.incident:
      return StatusTone.danger;
    case TenantHealth.issues:
      return StatusTone.warning;
  }
  return StatusTone.success;
}

/// The health text from the server, or a plain word when it has none.
String pltHealthText(AppLocalizations l, String health, String text) {
  if (text.isNotEmpty) return text;
  switch (health) {
    case TenantHealth.incident:
      return l.plt_health_incident;
    case TenantHealth.issues:
      return l.plt_health_issues;
  }
  return l.plt_health_ok;
}

StatusTone pltPriorityTone(String? priority) {
  switch (priority) {
    case 'P1':
      return StatusTone.danger;
    case 'P2':
      return StatusTone.warning;
    case 'P3':
      return StatusTone.warning;
  }
  return StatusTone.success;
}

String pltConsentLabel(AppLocalizations l, String level) {
  switch (level) {
    case 'OFF':
      return l.plt_consent_off;
    case 'STANDARD':
      return l.plt_consent_standard;
    case 'FULL_DIAGNOSTIC':
      return l.plt_consent_full;
  }
  return l.plt_consent_errors;
}

String pltCycleLabel(AppLocalizations l, String cycle) => cycle == 'YEARLY' ? l.plt_cycle_yearly : l.plt_cycle_monthly;

/// "Now", "12 min", "2 h", "3 d" since [at].
String pltAgo(AppLocalizations l, DateTime? at, DateTime now) {
  if (at == null) return l.plt_dash;
  final diff = now.difference(at);
  if (diff.inMinutes < 2) return l.plt_ago_now;
  if (diff.inMinutes < 60) return l.plt_ago_minutes(diff.inMinutes);
  if (diff.inHours < 48) return l.plt_ago_hours(diff.inHours);
  return l.plt_ago_days(diff.inDays);
}

String pltLimitLabel(AppLocalizations l, String key) {
  switch (key) {
    case 'users':
      return l.plt_limit_users;
    case 'screens':
      return l.plt_limit_screens;
    case 'outlets':
      return l.plt_limit_outlets;
    case 'whatsapp_messages':
      return l.plt_limit_whatsapp;
    case 'ai_credits':
      return l.plt_limit_ai;
    case 'storage_gb':
      return l.plt_limit_storage;
  }
  return key;
}

String pltStageLabel(AppLocalizations l, String stage) {
  switch (stage) {
    case FlagStages.off:
      return l.plt_stage_off;
    case FlagStages.beta:
      return l.plt_stage_beta;
    case FlagStages.percent25:
      return l.plt_stage_25;
    case FlagStages.all:
      return l.plt_stage_all;
  }
  return l.plt_stage_internal;
}

String pltInvoiceStatusLabel(AppLocalizations l, String status) {
  switch (status) {
    case InvoiceStatuses.paid:
      return l.plt_inv_paid;
    case InvoiceStatuses.overdue:
      return l.plt_inv_overdue;
    case InvoiceStatuses.voided:
      return l.plt_inv_void;
    case InvoiceStatuses.draft:
      return l.plt_inv_draft;
  }
  return l.plt_inv_issued;
}

StatusTone pltInvoiceTone(String status) {
  switch (status) {
    case InvoiceStatuses.paid:
      return StatusTone.success;
    case InvoiceStatuses.overdue:
      return StatusTone.danger;
    case InvoiceStatuses.issued:
      return StatusTone.warning;
  }
  return StatusTone.neutral;
}

String pltPlanRequestLabel(AppLocalizations l, PlanRequest r) {
  switch (r.kind) {
    case 'UPGRADE':
      return l.plt_req_upgrade(r.planKey ?? '');
    case 'DOWNGRADE':
      return l.plt_req_downgrade(r.planKey ?? '');
    case 'ADD_ADDON':
      return l.plt_req_add_addon(r.addonKey ?? '');
    case 'REMOVE_ADDON':
      return l.plt_req_remove_addon(r.addonKey ?? '');
  }
  return l.plt_req_cycle(r.cycle ?? '');
}

/// A two-digit clock `21:44:02` in local time.
String pltClock(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  final local = at.toLocal();
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

/// `23:41` from a number of seconds (never below zero).
String pltCountdown(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(s ~/ 60)}:${two(s % 60)}';
}

/// yyyy-MM-dd of a local date.
String pltDay(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
}

/// `12 Dec 2026`.
String pltDate(DateTime? d) {
  if (d == null) return '—';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final local = d.toLocal();
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}
