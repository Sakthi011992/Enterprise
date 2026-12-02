import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/accounting_models.dart';

/// Every accounting string comes from the ARB files (`acc_` keys).
extension AccL10nContext on BuildContext {
  AppLocalizations get accL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the
/// server's message.
String accErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.acc_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.acc_err_network;
  final known = accCodeMessage(l, e.code);
  if (known != null) return known;
  if (e.status == 403) return l.acc_err_forbidden;
  return e.message.isEmpty ? l.acc_err_generic : e.message;
}

/// A ledger warning returned by the Z lock: known codes get a friendly line, others show as sent.
String accWarningMessage(AppLocalizations l, String warning) {
  switch (warning) {
    case 'UNBALANCED_TO_SUSPENSE':
      return l.acc_warn_unbalanced;
  }
  return warning;
}

/// Message for a known API error code, or null for an unknown one.
String? accCodeMessage(AppLocalizations l, String? code) {
  switch (code) {
    case 'DAY_LOCKED':
      return l.acc_err_day_locked;
    case 'REASON_REQUIRED':
      return l.acc_err_reason_required;
    case 'PIN_INVALID':
      return l.acc_err_pin_invalid;
    case 'OVERPAYMENT':
      return l.acc_err_overpayment;
    case 'ALLOCATION_INVALID':
    case 'ALLOCATION_MISMATCH':
      return l.acc_err_allocation;
    case 'BILL_BELOW_PAID':
      return l.acc_err_bill_below_paid;
    case 'HOUSE_LIMIT_EXCEEDED':
      return l.acc_err_house_limit;
  }
  return null;
}

String accMethodLabel(AppLocalizations l, String method) => switch (method) {
      ZMethods.cash => l.acc_method_cash,
      ZMethods.card => l.acc_method_card,
      ZMethods.upi => l.acc_method_upi,
      ZMethods.houseAccount => l.acc_method_house,
      _ => method,
    };

String accPaidFromLabel(AppLocalizations l, String paidFrom) => switch (paidFrom) {
      PaidFrom.cashDrawer || PayableSources.cash => l.acc_paid_from_drawer,
      PaidFrom.pettyCash => l.acc_paid_from_petty,
      PaidFrom.bank => l.acc_paid_from_bank,
      _ => paidFrom,
    };

String accPayModeLabel(AppLocalizations l, String mode) => switch (mode) {
      PayableModes.neft => l.acc_mode_neft,
      PayableModes.upi => l.acc_mode_upi,
      PayableModes.cheque => l.acc_mode_cheque,
      PayableModes.cash => l.acc_mode_cash,
      _ => mode,
    };

String accSettleModeLabel(AppLocalizations l, String mode) => switch (mode) {
      SettlementModes.bank => l.acc_settle_mode_bank,
      SettlementModes.cash => l.acc_mode_cash,
      SettlementModes.upi => l.acc_mode_upi,
      SettlementModes.card => l.acc_settle_mode_card,
      _ => mode,
    };

String accBillStatusLabel(AppLocalizations l, String status) => switch (status) {
      BillStatuses.open => l.acc_bill_open,
      BillStatuses.partlyPaid => l.acc_bill_partly,
      BillStatuses.paid => l.acc_bill_paid,
      BillStatuses.cancelled => l.acc_bill_cancelled,
      _ => status,
    };

StatusTone accBillStatusTone(String status) => switch (status) {
      BillStatuses.paid => StatusTone.success,
      BillStatuses.partlyPaid => StatusTone.info,
      BillStatuses.cancelled => StatusTone.neutral,
      _ => StatusTone.warning,
    };

String accEntryKindLabel(AppLocalizations l, String kind) => switch (kind) {
      HouseEntryKinds.charge => l.acc_entry_charge,
      HouseEntryKinds.settlement => l.acc_entry_settlement,
      HouseEntryKinds.adjustment => l.acc_entry_adjustment,
      _ => kind,
    };

String accReasonLabel(AppLocalizations l, String reason) => switch (reason) {
      'Change given wrongly' => l.acc_reason_change,
      'Unrecorded payout' => l.acc_reason_payout,
      'Other' => l.acc_reason_other,
      _ => reason,
    };
