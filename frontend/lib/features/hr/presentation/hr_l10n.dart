import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/hr_models.dart';
import '../domain/hr_rules.dart';

/// Every Staff & shifts string comes from the ARB files (`hr_` keys).
extension HrL10nContext on BuildContext {
  AppLocalizations get hrL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the server's message.
String hrErrorMessage(AppLocalizations l, Object error) {
  // Anything that is not an API or network failure is a bug, not an outage.
  if (error is! ApiError && error is! DioException) return l.hr_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.hr_err_network;
  final known = hrCodeMessage(l, e.code);
  if (known != null) return known;
  if (e.status == 403) return l.hr_err_forbidden;
  return e.message.isEmpty ? l.hr_err_generic : e.message;
}

/// Message for a known API error code, or null for an unknown one.
String? hrCodeMessage(AppLocalizations l, String? code) {
  switch (code) {
    case 'SHIFT_OVERLAP':
      return l.hr_err_shift_overlap;
    case 'ON_LEAVE':
      return l.hr_err_on_leave;
    case 'OVER_WEEKLY_HOURS':
      return l.hr_err_over_weekly_hours;
    case 'TIP_POOL_UNALLOCATED':
      return l.hr_err_tip_unallocated;
    case 'TIP_POOL_LOCKED':
      return l.hr_err_tip_locked;
    case 'PAYROLL_BLOCKED':
      return l.hr_err_payroll_blocked;
    case 'STAFF_EXISTS':
      return l.hr_err_staff_exists;
    case 'REASON_REQUIRED':
      return l.hr_err_reason_required;
    case 'INSUFFICIENT_BALANCE':
      return l.hr_err_insufficient_balance;
    case 'LEAVE_OVERLAP':
      return l.hr_err_leave_overlap;
    case 'TIP_POOL_EMPTY':
      return l.hr_err_tip_empty;
    case 'ADJUSTMENT_TOO_LOW':
      return l.hr_err_adjustment_too_low;
    case 'PIN_AMBIGUOUS':
      return l.hr_err_pin_ambiguous;
    case 'HR_CONFIG_INVALID':
      return l.hr_err_config_invalid;
  }
  return null;
}

/// True when [error] is an API error with [code].
bool hrIsCode(Object error, String code) => error is ApiError && error.code == code;

String hrAttStatusLabel(AppLocalizations l, HrAttendanceRow row) => switch (row.status) {
      HrAttStatus.onShift => l.hr_att_on_shift,
      HrAttStatus.onBreak => l.hr_att_on_break,
      HrAttStatus.late => l.hr_att_late(row.lateMinutes),
      HrAttStatus.absent => l.hr_att_absent,
      HrAttStatus.done => l.hr_att_done,
      HrAttStatus.missingClockOut => l.hr_att_missing_out,
      HrAttStatus.onLeave => l.hr_att_on_leave,
      _ => l.hr_att_scheduled,
    };

StatusTone hrStatusTone(HrTone tone) => switch (tone) {
      HrTone.ok => StatusTone.success,
      HrTone.warn => StatusTone.warning,
      HrTone.bad => StatusTone.danger,
      HrTone.neutral => StatusTone.neutral,
    };

String hrFlagLabel(AppLocalizations l, String flag) => switch (flag) {
      HrFlag.missingClockOut => l.hr_flag_missing_out,
      HrFlag.late => l.hr_flag_late,
      HrFlag.absent => l.hr_flag_absent,
      HrFlag.edited => l.hr_flag_edited,
      _ => flag,
    };

StatusTone hrFlagTone(String flag) => switch (flag) {
      HrFlag.missingClockOut || HrFlag.absent => StatusTone.danger,
      HrFlag.late => StatusTone.warning,
      _ => StatusTone.neutral,
    };

String hrEventTypeLabel(AppLocalizations l, String type) => switch (type) {
      HrEventType.clockIn => l.hr_event_in,
      HrEventType.breakStart => l.hr_event_break_start,
      HrEventType.breakEnd => l.hr_event_break_end,
      HrEventType.clockOut => l.hr_event_out,
      _ => type,
    };

String hrTipMethodLabel(AppLocalizations l, String method) => switch (method) {
      HrTipMethod.equal => l.hr_tips_method_equal,
      HrTipMethod.hours => l.hr_tips_method_hours,
      _ => l.hr_tips_method_points,
    };

String hrFormatLabel(AppLocalizations l, String format) => switch (format) {
      HrExportFormat.tally => l.hr_pay_format_tally,
      HrExportFormat.zoho => l.hr_pay_format_zoho,
      _ => l.hr_pay_format_xlsx,
    };

/// Leave type name from the config, else the key capitalised.
String hrLeaveTypeName(HrConfig? config, String key) {
  if (config != null) {
    for (final t in config.leaveTypes) {
      if (t.key == key && t.name.isNotEmpty) return t.name;
    }
  }
  return key.isEmpty ? key : '${key[0].toUpperCase()}${key.substring(1)}';
}

/// "Match night · 1 bartender left" from a clash.
String hrClashLabel(AppLocalizations l, HrClash clash, HrConfig? config) {
  final role = roleName(config, clash.roleKey).toLowerCase();
  final left = l.hr_leave_clash_left(clash.remaining, role);
  final label = clash.label;
  return label == null || label.isEmpty ? left : '$label · $left';
}

/// A readable reason for a skipped shift when copying a week.
String hrSkipReason(AppLocalizations l, String reason) => switch (reason) {
      'ON_LEAVE' => l.hr_copy_skip_on_leave,
      'INACTIVE' => l.hr_copy_skip_inactive,
      _ => reason,
    };

/// A base-date label for the 7 grid columns: "Mon 16".
String hrColumnLabel(String date) {
  final d = date.length >= 10 ? date.substring(8, 10) : date;
  return '${hrWeekdayShort(date)} ${int.tryParse(d) ?? d}';
}
