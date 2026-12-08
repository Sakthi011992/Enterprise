import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/ai_models.dart';

/// Every AI Assistant string comes from the ARB files (`ai_` keys).
extension AiL10nContext on BuildContext {
  AppLocalizations get aiL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the server's message.
String aiErrorMessage(AppLocalizations l, Object error) {
  if (error is! ApiError && error is! DioException) return l.ai_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.ai_err_network;
  final known = aiCodeMessage(l, e);
  if (known != null) return known;
  if (e.status == 402) return l.ai_err_credits;
  if (e.status == 503) return l.ai_err_not_configured;
  if (e.status == 413) return l.ai_err_file_big;
  if (e.status == 403) return l.ai_err_forbidden;
  return e.message.isEmpty ? l.ai_err_generic : e.message;
}

String? aiCodeMessage(AppLocalizations l, ApiError e) {
  switch (e.code) {
    case 'AI_CREDITS_EXHAUSTED':
      return l.ai_err_credits;
    case 'AI_NOT_CONFIGURED':
      return l.ai_err_not_configured;
    case 'CHANGE_SET_HAS_ISSUES':
      return l.ai_err_issues;
    case 'FEATURE_NOT_IN_PLAN':
      return l.ai_err_not_in_plan;
  }
  return null;
}

String aiKindLabel(AppLocalizations l, String kind) => switch (kind) {
      AiKinds.menu => l.ai_kind_menu,
      AiKinds.staff => l.ai_kind_staff,
      AiKinds.inventoryItems => l.ai_kind_inventory,
      AiKinds.vendors => l.ai_kind_vendors,
      AiKinds.priceRule => l.ai_kind_price_rule,
      AiKinds.translations => l.ai_kind_translations,
      _ => kind,
    };

/// Targets of the mapping dropdown per kind (PLAN 2.7). `variant_price:<label>` carries a free label.
List<String> aiTargetsFor(String kind) => switch (kind) {
      AiKinds.staff => const ['name', 'username', 'phone', 'email', 'persona', 'outlet', 'ignore'],
      AiKinds.inventoryItems => const ['name', 'sku', 'unit', 'cost', 'quantity', 'category', 'ignore'],
      AiKinds.vendors => const ['name', 'contact', 'phone', 'email', 'gstin', 'address', 'ignore'],
      _ => const [
          'item_name',
          'category',
          'price',
          'variant_price:30 ml',
          'variant_price:60 ml',
          'variant_price:bottle',
          'variant_price:pitcher',
          'tax_class',
          'food_type',
          'description',
          'sku',
          'ignore',
        ],
    };

String aiTargetLabel(AppLocalizations l, String target) {
  if (target.startsWith('variant_price:')) return l.ai_t_variant_price(target.substring('variant_price:'.length));
  return switch (target) {
    'item_name' => l.ai_t_item_name,
    'name' => l.ai_t_name,
    'category' => l.ai_t_category,
    'price' => l.ai_t_price,
    'tax_class' => l.ai_t_tax_class,
    'food_type' => l.ai_t_food_type,
    'description' => l.ai_t_description,
    'sku' => l.ai_t_sku,
    'username' => l.ai_t_username,
    'phone' => l.ai_t_phone,
    'email' => l.ai_t_email,
    'persona' => l.ai_t_persona,
    'outlet' => l.ai_t_outlet,
    'unit' => l.ai_t_unit,
    'cost' => l.ai_t_cost,
    'quantity' => l.ai_t_quantity,
    'contact' => l.ai_t_contact,
    'gstin' => l.ai_t_gstin,
    'address' => l.ai_t_address,
    'ignore' => l.ai_t_ignore,
    _ => target,
  };
}

String aiConfidenceLabel(AppLocalizations l, String c) => switch (c) {
      AiConfidence.high => l.ai_conf_high,
      AiConfidence.low => l.ai_conf_low,
      _ => l.ai_conf_check,
    };

StatusTone aiConfidenceTone(String c) => switch (c) {
      AiConfidence.high => StatusTone.success,
      AiConfidence.low => StatusTone.danger,
      _ => StatusTone.warning,
    };

String aiIssueLabel(AppLocalizations l, String issue) => switch (issue) {
      'PRICE_MISSING' => l.ai_issue_price_missing,
      'DUPLICATE' => l.ai_issue_duplicate,
      'UNKNOWN_CATEGORY' => l.ai_issue_unknown_category,
      'NOT_A_NUMBER' => l.ai_issue_not_a_number,
      'UNKNOWN_TAX_CLASS' => l.ai_issue_unknown_tax_class,
      'UNKNOWN_PERSONA' => l.ai_issue_unknown_persona,
      'OVER_LIMIT' => l.ai_issue_over_limit,
      _ => issue,
    };

String aiStatusLabel(AppLocalizations l, String status) => switch (status) {
      AiStatus.applied => l.ai_hist_applied,
      AiStatus.partiallyApplied => l.ai_hist_partial,
      AiStatus.undone => l.ai_hist_undone,
      AiStatus.discarded => l.ai_hist_discarded,
      _ => l.ai_hist_draft,
    };

StatusTone aiStatusTone(String status) => switch (status) {
      AiStatus.applied => StatusTone.success,
      AiStatus.partiallyApplied => StatusTone.warning,
      AiStatus.undone => StatusTone.neutral,
      AiStatus.discarded => StatusTone.neutral,
      _ => StatusTone.info,
    };

/// Label of a checklist step: the app's own wording for the 7 known keys, else the server's label.
String aiChecklistLabel(AppLocalizations l, AiChecklistStep s) {
  final k = s.key.toLowerCase();
  if (k.contains('menu')) return l.ai_cl_menu;
  if (k.contains('tax')) return l.ai_cl_taxes;
  if (k.contains('staff')) return l.ai_cl_staff;
  if (k.contains('floor')) return l.ai_cl_floor;
  if (k.contains('print')) return l.ai_cl_printers;
  if (k.contains('pay')) return l.ai_cl_payments;
  if (k.contains('theme') || k.contains('brand')) return l.ai_cl_theme;
  return s.label.isEmpty ? s.key : s.label;
}

/// "Wed 9 Dec" from yyyy-MM-dd.
String aiDayLabel(String wire) {
  final d = DateTime.tryParse(wire);
  if (d == null) return wire;
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
}

/// yyyy-MM-dd of a calendar day.
String aiWire(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
