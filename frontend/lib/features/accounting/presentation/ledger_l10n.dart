import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../l10n/app_localizations.dart';
import '../data/ledger_models.dart';

/// Every string of the ledger screens comes from the ARB files (`acc_l_` keys).
extension AccLedgerL10nContext on BuildContext {
  AppLocalizations get accLedgerL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the server's
/// message.
String ledgerErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.acc_l_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.acc_l_err_network;
  switch (e.code) {
    case 'JOURNAL_UNBALANCED':
      return l.acc_l_err_unbalanced;
    case 'DAY_LOCKED':
      return l.acc_l_err_day_locked;
    case 'ACCOUNT_CODE_EXISTS':
      return l.acc_l_err_code_exists;
    case 'SYSTEM_ACCOUNT':
      return l.acc_l_err_system_account;
    case 'ACCOUNT_HAS_POSTINGS':
      return l.acc_l_err_has_postings;
    case 'ACCOUNT_HAS_BALANCE':
      return l.acc_l_err_has_balance;
    case 'BANK_MATCH_MISMATCH':
      return l.acc_l_err_match_mismatch;
    case 'BANK_CSV_UNRECOGNISED':
      return l.acc_l_err_csv_unrecognised;
    case 'ALREADY_REVERSED':
      return l.acc_l_err_already_reversed;
  }
  if (e.status == 403) return l.acc_l_err_forbidden;
  return e.message.isEmpty ? l.acc_l_err_generic : e.message;
}

String accountTypeLabel(AppLocalizations l, String type) => switch (type) {
      AccountTypes.asset => l.acc_l_type_asset,
      AccountTypes.liability => l.acc_l_type_liability,
      AccountTypes.equity => l.acc_l_type_equity,
      AccountTypes.income => l.acc_l_type_income,
      AccountTypes.expense => l.acc_l_type_expense,
      _ => type,
    };

String journalSourceLabel(AppLocalizations l, String source) => switch (source) {
      'MANUAL' => l.acc_l_src_manual,
      'DAY_CLOSE' => l.acc_l_src_day_close,
      'COGS' => l.acc_l_src_cogs,
      'WASTAGE' => l.acc_l_src_wastage,
      'BILL' => l.acc_l_src_bill,
      'DEBIT_NOTE' => l.acc_l_src_debit_note,
      'VENDOR_PAYMENT' => l.acc_l_src_vendor_payment,
      'EXPENSE' => l.acc_l_src_expense,
      'CASH_MOVEMENT' => l.acc_l_src_cash_movement,
      'HOUSE_SETTLEMENT' => l.acc_l_src_house_settlement,
      'BANK_MATCH' => l.acc_l_src_bank_match,
      'OPENING' => l.acc_l_src_opening,
      _ => source,
    };
