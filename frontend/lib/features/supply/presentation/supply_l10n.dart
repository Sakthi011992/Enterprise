import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../l10n/app_localizations.dart';
import '../data/supply_models.dart';
import '../domain/supply_rules.dart';

/// Every Supply, Franchise and Book string comes from the ARB files
/// (`sup_` keys).
extension SupL10nContext on BuildContext {
  AppLocalizations get supL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the server's
/// message.
String supErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.sup_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.sup_err_network;
  final known = supCodeMessage(l, e);
  if (known != null) return known;
  if (e.status == 403) return l.sup_err_forbidden;
  return e.message.isEmpty ? l.sup_err_generic : e.message;
}

/// Message for a known API error code, or null for an unknown one.
String? supCodeMessage(AppLocalizations l, ApiError e) {
  switch (e.code) {
    case 'INSUFFICIENT_STOCK':
      return l.sup_err_insufficient_stock;
    case 'SHORT_REASON_REQUIRED':
      return l.sup_err_short_reason;
    case 'RECEIVE_MORE_THAN_DISPATCHED':
      return l.sup_err_over_dispatched;
    case 'QTY_OVER_APPROVED':
    case 'QTY_OVER_REQUESTED':
      return l.sup_err_over_approved;
    case 'SUPPLIER_INVALID':
      return l.sup_err_supplier_invalid;
    case 'LOCATION_INVALID':
      return l.sup_err_location_invalid;
    case 'LIQUOR_TRANSFER_NOT_ALLOWED':
      return l.sup_err_liquor;
    case 'PRODUCTION_LIQUOR':
      return l.sup_err_production_liquor;
    case 'INVALID_STATUS':
      return l.sup_err_invalid_status;
    case 'RECIPE_EXISTS':
      return l.sup_err_recipe_exists;
    case 'FRANCHISE_SCOPE':
      return l.sup_err_franchise_scope;
    case 'DAYS_NOT_CLOSED':
      final dates = e.details?['dates'];
      final list = [
        for (final d in (dates is List ? dates : const [])) supShortDate(d.toString()),
      ];
      return l.sup_err_days_not_closed(list.join(', '));
    case 'STATEMENT_EXISTS':
      return l.sup_err_statement_exists;
    case 'AMOUNT_OVER_DUE':
      return l.sup_err_amount_over_due;
    case 'INDENT_FORBIDDEN':
      return l.sup_err_indent_forbidden;
    case 'NOTHING_TO_DISPATCH':
      return l.sup_err_nothing_to_dispatch;
    case 'EMPTY_INDENT':
      return l.sup_err_no_lines;
    case 'STATEMENT_NOT_DRAFT':
    case 'STATEMENT_NOT_ISSUED':
    case 'STATEMENT_VOID':
      return l.sup_err_statement_state;
    case 'NOTHING_TO_BILL':
      return l.sup_err_nothing_to_bill;
    case 'STATEMENT_HAS_RECEIPTS':
      return l.sup_err_statement_has_receipts;
    case 'RECEIPT_TARGET_AMBIGUOUS':
    case 'SUPPLY_INVOICE_NOT_FOUND':
    case 'STATEMENT_NOT_FOUND':
      return l.sup_err_receipt_target;
  }
  return null;
}

/// Label of an indent status.
String supStatusLabel(AppLocalizations l, String status) => switch (status) {
      IndentStatus.draft => l.sup_status_draft,
      IndentStatus.submitted => l.sup_status_submitted,
      IndentStatus.accepted => l.sup_status_accepted,
      IndentStatus.dispatched => l.sup_status_dispatched,
      IndentStatus.received => l.sup_status_received,
      IndentStatus.rejected => l.sup_status_rejected,
      IndentStatus.cancelled => l.sup_status_cancelled,
      _ => status,
    };

/// Label of a short-line reason.
String supReasonLabel(AppLocalizations l, String reason) => switch (reason) {
      'DAMAGED' => l.sup_reason_damaged,
      'SHORT_SHIPPED' => l.sup_reason_short_shipped,
      'EXPIRED' => l.sup_reason_expired,
      'OTHER' => l.sup_reason_other,
      _ => reason,
    };
