import 'package:dio/dio.dart' show DioException;
import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';
import '../auth/api_error.dart';

/// Every Subscription, Monitoring and entitlement string comes from the ARB files (`sub_` keys).
extension SubL10nContext on BuildContext {
  AppLocalizations get subL10n => AppLocalizations.of(this);
}

/// Friendly message for an API error. Unknown codes fall back to the server's message.
String subErrorMessage(AppLocalizations l, Object error) {
  if (error is! ApiError && error is! DioException) return l.sub_err_generic;
  final e = ApiError.from(error);
  if (e.isNetwork) return l.sub_err_network;
  switch (e.code) {
    case 'FEATURE_DEPENDENCY':
      final deps = e.details?['dependents'];
      final names = deps is List ? deps.join(', ') : '';
      return names.isEmpty ? l.sub_err_dependency : l.sub_err_dependency_with(names);
    case 'FEATURE_NOT_IN_PLAN':
      return l.sub_err_not_in_plan;
    case 'SUBSCRIPTION_READ_ONLY':
      return l.sub_err_read_only;
    case 'LIMIT_REACHED':
      return l.sub_err_limit;
  }
  if (e.status == 403) return l.sub_err_forbidden;
  return e.message.isEmpty ? l.sub_err_generic : e.message;
}
