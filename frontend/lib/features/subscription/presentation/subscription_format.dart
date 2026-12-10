import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';

// One import for the screens: the l10n context extension and the error text.
export '../../../core/entitlements/sub_l10n.dart' show SubL10nContext, subErrorMessage;

final _plain = NumberFormat.decimalPattern('en_IN');

/// `₹2,999` for "2999.00"; the paise show only when there are any. Null gives an empty string.
String subMoney(String? amount) {
  if (amount == null) return '';
  final v = double.tryParse(amount);
  if (v == null) return amount;
  final whole = v == v.roundToDouble();
  final text = whole ? _plain.format(v.round()) : NumberFormat('#,##0.00', 'en_IN').format(v);
  return '₹$text';
}

/// `1 Jan 2027` for an ISO date or timestamp; the raw text when it can't be read.
String subDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso);
  return d == null ? iso : DateFormat('d MMM y').format(d.toLocal());
}

/// Whole numbers with Indian grouping: `3,420`.
String subCount(num value) => _plain.format(value);

/// Label of a usage meter or limit key; unknown keys show as they are.
String subLimitLabel(AppLocalizations l, String key) {
  switch (key) {
    case 'users':
      return l.sub_usage_users;
    case 'screens':
      return l.sub_usage_screens;
    case 'outlets':
      return l.sub_usage_outlets;
    case 'whatsapp_messages':
      return l.sub_usage_whatsapp;
    case 'ai_credits':
      return l.sub_usage_ai;
    case 'storage_gb':
      return l.sub_usage_storage;
  }
  return key;
}

/// Label of a feature status badge.
String subStatusLabel(AppLocalizations l, String status) {
  switch (status) {
    case 'INCLUDED':
      return l.sub_status_included;
    case 'ADDON_ACTIVE':
      return l.sub_status_addon_active;
    case 'OVERRIDE':
      return l.sub_status_override;
    default:
      return l.sub_status_not_in_plan;
  }
}

/// `9:31 pm` for a timestamp.
String subTime(DateTime when) => DateFormat('h:mm a').format(when.toLocal()).toLowerCase();
