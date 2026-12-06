import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../pos/presentation/pos_format.dart';

/// Every Phase 9 M-E string (outlets, outlet prices, head office, picker and
/// switcher) comes from the ARB files (`mo_` keys).
extension MoL10nContext on BuildContext {
  AppLocalizations get moL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the server's message.
String moErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.mo_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.mo_err_network;
  final known = moCodeMessage(l, e.code);
  if (known != null) return known;
  if (e.status == 403) return l.mo_err_forbidden;
  return e.message.isEmpty ? l.mo_err_generic : e.message;
}

/// Message for a known API error code, or null for an unknown one.
String? moCodeMessage(AppLocalizations l, String? code) {
  switch (code) {
    case 'FRANCHISE_SCOPE':
      return l.mo_err_franchise_scope;
    case 'OUTLET_SCOPE':
      return l.mo_err_outlet_scope;
    case 'OWNERSHIP_LOCKED':
      return l.mo_err_ownership_locked;
    case 'INVOICE_PREFIX_TAKEN':
      return l.mo_err_prefix_taken;
    case 'GSTIN_INVALID':
      return l.mo_err_gstin_invalid;
    case 'FRANCHISE_TERMS_REQUIRED':
      return l.mo_err_franchise_terms;
    case 'APPROVAL_FORBIDDEN':
      return l.mo_err_approval_forbidden;
    case 'APPROVAL_NOT_PENDING':
      return l.mo_err_approval_not_pending;
    case 'APPROVAL_NOT_FOUND':
      return l.mo_err_approval_not_found;
    case 'STATE_CODE_INVALID':
    case 'DATE_INVALID':
    case 'DATE_RANGE_INVALID':
    case 'RANGE_TOO_LONG':
    case 'PERCENT_REQUIRED':
    case 'PERCENT_INVALID':
    case 'CHANGE_INVALID':
    case 'CHANGE_TARGET_INVALID':
      return l.mo_err_bad_input;
  }
  return null;
}

/// A wire money string as rupees; a dash when there is none.
String moMoney(String? wire) => wire == null ? '—' : formatWire(wire);

/// "+8.7%", "−3.9%" or a dash when the previous period had no sales.
String moChange(String? percent) {
  final v = percent == null ? null : double.tryParse(percent);
  if (v == null) return '—';
  if (v == 0) return '0%';
  final body = '${v.abs().toStringAsFixed(1)}%';
  return v > 0 ? '+$body' : '−$body';
}

/// Below this width tables become cards.
const moTableMinWidth = 1000.0;

/// "Open · 22 tables occupied", "Day not started" or "Day closed".
String moLiveLine(AppLocalizations l, String dayStatus, int occupiedTables) => switch (dayStatus) {
      'OPEN' => l.mo_live_open(occupiedTables),
      'LOCKED' => l.mo_live_closed,
      _ => l.mo_live_not_started,
    };
