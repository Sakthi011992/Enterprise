import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/online_models.dart';

/// Every Online channels string comes from the ARB files (`onl_` keys).
extension OnlL10nContext on BuildContext {
  AppLocalizations get onlL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the server's message.
String onlErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.onl_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.onl_err_network;
  final known = onlCodeMessage(l, e);
  if (known != null) return known;
  if (e.status == 403) return l.onl_err_forbidden;
  return e.message.isEmpty ? l.onl_err_generic : e.message;
}

/// Message for a known API error code, or null for an unknown one.
String? onlCodeMessage(AppLocalizations l, ApiError e) {
  switch (e.code) {
    case 'ORDER_NEEDS_ATTENTION':
      return l.onl_err_needs_attention;
    case 'ONLINE_INVALID_TRANSITION':
      return l.onl_err_transition;
    case 'RIDER_REQUIRED':
      return l.onl_err_rider_required;
    case 'TENDER_REQUIRED':
      return l.onl_err_tender_required;
    case 'MENU_HAS_PROBLEMS':
      return l.onl_err_menu_problems;
    case 'SETTLEMENT_OVERLAP':
      return l.onl_err_settlement_overlap;
    case 'SECRET_KEY_MISSING':
      return l.onl_err_secret_key;
    case 'SIMULATOR_DISABLED':
      return l.onl_err_simulator_disabled;
    case 'AUTO_ACCEPT_USER_REQUIRED':
      return l.onl_err_auto_accept_user;
    case 'HOURS_INVALID':
      return l.onl_err_hours;
    case 'PINCODE_INVALID':
      return l.onl_err_pincode;
    case 'CHANNEL_EXISTS':
      return l.onl_err_channel_exists;
    case 'FIELD_NOT_FOR_CHANNEL':
      return l.onl_err_field_not_for_channel;
  }
  return null;
}

String onlKindLabel(AppLocalizations l, String kind) => switch (kind) {
      ChannelKinds.swiggy => l.onl_kind_swiggy,
      ChannelKinds.zomato => l.onl_kind_zomato,
      ChannelKinds.own => l.onl_kind_own,
      _ => kind,
    };

/// Tone of a channel badge.
StatusTone onlKindTone(String kind) => switch (kind) {
      ChannelKinds.swiggy => StatusTone.warning,
      ChannelKinds.zomato => StatusTone.danger,
      _ => StatusTone.info,
    };

String onlStatusLabel(AppLocalizations l, String status) => switch (status) {
      OnlineStatus.placed => l.onl_status_placed,
      OnlineStatus.acknowledged => l.onl_status_acknowledged,
      OnlineStatus.foodReady => l.onl_status_food_ready,
      OnlineStatus.dispatched => l.onl_status_dispatched,
      OnlineStatus.completed => l.onl_status_completed,
      OnlineStatus.cancelled => l.onl_status_cancelled,
      _ => status,
    };

String onlReasonLabel(AppLocalizations l, String code) => switch (code) {
      'item_out_of_stock' => l.onl_reason_item_out_of_stock,
      'store_closed' => l.onl_reason_store_closed,
      'store_busy' => l.onl_reason_store_busy,
      'rider_not_available' => l.onl_reason_rider_not_available,
      'out_of_delivery_radius' => l.onl_reason_out_of_delivery_radius,
      'connectivity_issue' => l.onl_reason_connectivity_issue,
      'total_mismatch' => l.onl_reason_total_mismatch,
      'invalid_item' => l.onl_reason_invalid_item,
      'option_out_of_stock' => l.onl_reason_option_out_of_stock,
      'invalid_option' => l.onl_reason_invalid_option,
      'unspecified' => l.onl_reason_unspecified,
      _ => code,
    };

String onlUnmatchedLabel(AppLocalizations l, String reason) => switch (reason) {
      'UNKNOWN_ITEM' => l.onl_unmatched_unknown_item,
      'UNKNOWN_OPTION' => l.onl_unmatched_unknown_option,
      'NOT_ON_CHANNEL' => l.onl_unmatched_not_on_channel,
      'LIQUOR' => l.onl_unmatched_liquor,
      _ => reason,
    };

String onlPaymentLabel(AppLocalizations l, String mode) => switch (mode) {
      OnlinePaymentModes.prepaidPlatform => l.onl_pay_prepaid,
      OnlinePaymentModes.payAtPickup => l.onl_pay_at_pickup,
      OnlinePaymentModes.cashOnDelivery => l.onl_pay_cod,
      OnlinePaymentModes.upiOnDelivery => l.onl_pay_upi,
      _ => mode,
    };

String onlRoundingLabel(AppLocalizations l, String rounding) => switch (rounding) {
      'NEAREST_1' => l.onl_round_1,
      'NEAREST_5' => l.onl_round_5,
      'NEAREST_10' => l.onl_round_10,
      _ => l.onl_round_none,
    };

String onlProblemLabel(AppLocalizations l, String code) => switch (code) {
      MenuProblems.noImage => l.onl_problem_no_image,
      MenuProblems.noFoodType => l.onl_problem_no_food_type,
      MenuProblems.noCategory => l.onl_problem_no_category,
      MenuProblems.liquor => l.onl_problem_liquor,
      _ => code,
    };

String onlFoodTypeLabel(AppLocalizations l, String? type) => switch (type) {
      'VEG' => l.onl_food_veg,
      'NON_VEG' => l.onl_food_non_veg,
      'EGG' => l.onl_food_egg,
      _ => l.onl_food_none,
    };

String onlSyncKindLabel(AppLocalizations l, String kind) => switch (kind) {
      'ORDER_STATUS' => l.onl_sync_kind_order_status,
      'MENU_PUBLISH' => l.onl_sync_kind_menu_publish,
      'ITEM_TOGGLE' => l.onl_sync_kind_item_toggle,
      'STORE_TOGGLE' => l.onl_sync_kind_store_toggle,
      _ => kind,
    };

String onlSyncStatusLabel(AppLocalizations l, String status) => switch (status) {
      SyncStatus.pending => l.onl_sync_pending,
      SyncStatus.sent => l.onl_sync_sent,
      SyncStatus.confirmed => l.onl_sync_confirmed,
      SyncStatus.failed => l.onl_sync_failed,
      _ => status,
    };

StatusTone onlSyncTone(String status) => switch (status) {
      SyncStatus.confirmed => StatusTone.success,
      SyncStatus.sent => StatusTone.info,
      SyncStatus.failed => StatusTone.danger,
      _ => StatusTone.neutral,
    };

String onlSettlementStatusLabel(AppLocalizations l, String status) => switch (status) {
      SettlementStatuses.draft => l.onl_settle_status_draft,
      SettlementStatuses.posted => l.onl_settle_status_posted,
      SettlementStatuses.voided => l.onl_settle_status_void,
      _ => status,
    };

StatusTone onlSettlementTone(String status) => switch (status) {
      SettlementStatuses.posted => StatusTone.success,
      SettlementStatuses.voided => StatusTone.danger,
      _ => StatusTone.warning,
    };

/// Label of a channel in the report (`POS`, `QR`, `SWIGGY`, `ZOMATO`, `OWN`).
String onlReportChannelLabel(AppLocalizations l, String channel) => switch (channel) {
      'POS' => l.onl_channel_pos,
      'QR' => l.onl_channel_qr,
      'SWIGGY' => l.onl_kind_swiggy,
      'ZOMATO' => l.onl_kind_zomato,
      'OWN' => l.onl_kind_own,
      'TOTAL' => l.onl_report_total,
      _ => channel,
    };

/// "Mon".."Sun" for `day` 0 = Sunday.
String onlDayLabel(AppLocalizations l, int day) => switch (day) {
      0 => l.onl_day_sun,
      1 => l.onl_day_mon,
      2 => l.onl_day_tue,
      3 => l.onl_day_wed,
      4 => l.onl_day_thu,
      5 => l.onl_day_fri,
      _ => l.onl_day_sat,
    };

/// yyyy-MM-dd as "7 Dec".
String onlShortDate(String wire) {
  final m = RegExp(r'^\d{4}-(\d{2})-(\d{2})').firstMatch(wire);
  if (m == null) return wire;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final month = int.parse(m.group(1)!);
  return '${int.parse(m.group(2)!)} ${months[(month - 1).clamp(0, 11)]}';
}

/// "8:40 pm" from a date in device-local time.
String onlClock(DateTime time) {
  final t = time.toLocal();
  final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$hour12:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
}
