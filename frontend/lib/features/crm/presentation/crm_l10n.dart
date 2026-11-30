import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/crm_models.dart';
import '../domain/crm_rules.dart';

/// Every CRM string comes from the ARB files (`crm_` keys).
extension CrmL10nContext on BuildContext {
  AppLocalizations get crmL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error (PLAN 2.4 error codes). Unknown codes
/// fall back to the server's message.
String crmErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.crm_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.crm_err_network;
  final known = crmCodeMessage(l, e.code);
  if (known != null) return known;
  return e.message.isEmpty ? l.crm_err_generic : e.message;
}

/// Message for a known API error code, or null for an unknown one.
String? crmCodeMessage(AppLocalizations l, String? code) {
  switch (code) {
    case 'CUSTOMER_EXISTS':
      return l.crm_err_customer_exists;
    case 'PHONE_INVALID':
      return l.crm_err_phone_invalid;
    case 'NAME_REQUIRED':
      return l.crm_err_name_required;
    case 'CUSTOMER_ERASED':
      return l.crm_err_customer_erased;
    case 'CUSTOMER_NOT_FOUND':
      return l.crm_err_customer_not_found;
    case 'POINTS_NEGATIVE_BALANCE':
      return l.crm_err_negative_balance;
    case 'CONFIRM_REQUIRED':
      return l.crm_err_confirm_required;
    case 'CSV_INVALID':
      return l.crm_err_csv_invalid;
    case 'ORDER_CLOSED':
      return l.crm_err_order_closed;
    case 'LOYALTY_NO_CUSTOMER':
      return l.crm_err_loyalty_no_customer;
    case 'LOYALTY_INSUFFICIENT':
      return l.crm_err_loyalty_insufficient;
    case 'LOYALTY_OVER_LIMIT':
      return l.crm_err_loyalty_over_limit;
    case 'CRM_CONFIG_INVALID':
      return l.crm_err_config_invalid;
  }
  return null;
}

/// "Today", a short date, or "Never".
String crmLastVisitLabel(AppLocalizations l, DateTime? at, {DateTime? now}) {
  if (at == null) return l.crm_last_visit_never;
  if (isSameDay(at, now ?? DateTime.now())) return l.crm_last_visit_today;
  return shortDate(at);
}

/// Gold is the strong badge, Silver the info one, everything else neutral.
StatusTone crmTierTone(String key) => switch (key) {
      CrmTierKeys.gold => StatusTone.warning,
      CrmTierKeys.silver => StatusTone.info,
      _ => StatusTone.neutral,
    };

String crmSegmentLabel(AppLocalizations l, String segment, {int lapsedDays = 60}) => switch (segment) {
      CrmSegments.birthdayWeek => l.crm_segment_birthday,
      CrmSegments.lapsed => l.crm_segment_lapsed(lapsedDays),
      _ => l.crm_segment_all,
    };

String crmLedgerTypeLabel(AppLocalizations l, String type) => switch (type) {
      LoyaltyEntryTypes.earn => l.crm_ledger_earn,
      LoyaltyEntryTypes.redeem => l.crm_ledger_redeem,
      LoyaltyEntryTypes.adjust => l.crm_ledger_adjust,
      LoyaltyEntryTypes.reverse => l.crm_ledger_reverse,
      _ => type,
    };

String crmFieldError(AppLocalizations l, CustomerFieldError e) => switch (e) {
      CustomerFieldError.required => l.crm_err_field_required,
      CustomerFieldError.invalid => l.crm_err_field_invalid,
      CustomerFieldError.tooLong => l.crm_err_field_too_long,
    };

String crmAdjustError(AppLocalizations l, AdjustError e) => switch (e) {
      AdjustError.zero => l.crm_adjust_err_zero,
      AdjustError.notANumber => l.crm_adjust_err_number,
      AdjustError.tooLarge => l.crm_adjust_err_large,
      AdjustError.reasonShort => l.crm_adjust_err_reason_short,
      AdjustError.reasonLong => l.crm_adjust_err_reason_long,
      AdjustError.negativeBalance => l.crm_adjust_err_negative,
    };
