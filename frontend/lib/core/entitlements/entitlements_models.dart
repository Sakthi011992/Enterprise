/// Entitlement map of the signed-in outlet: `GET /entitlements` (PLAN 2.5).
library;

/// What the app may do right now, derived from the subscription status.
enum AppMode {
  /// Everything works.
  normal,

  /// Everything works and a banner explains (past due, grace, trial ending).
  banner,

  /// No new orders or edits; open orders can still be settled and closed.
  readOnly,

  /// Only sign-in, Subscription, invoices and data export.
  suspended;

  static AppMode fromWire(Object? value) {
    switch (value) {
      case 'BANNER':
        return AppMode.banner;
      case 'READ_ONLY':
        return AppMode.readOnly;
      case 'SUSPENDED':
        return AppMode.suspended;
      default:
        return AppMode.normal;
    }
  }
}

/// Why a feature is not allowed.
abstract final class FeatureReasons {
  static const notInPlan = 'NOT_IN_PLAN';
  static const offAtOutlet = 'OFF_AT_OUTLET';
}

/// One feature of the map: `{ allowed, reason, inPlan, upgradeTo }`.
class FeatureEntitlement {
  const FeatureEntitlement({
    required this.allowed,
    this.reason,
    this.inPlan = 'INCLUDED',
    this.upgradeTo,
  });

  final bool allowed;

  /// `NOT_IN_PLAN`, `OFF_AT_OUTLET` or null when allowed.
  final String? reason;

  /// `INCLUDED`, `ADDON` or `NONE`.
  final String inPlan;

  /// `growth`, `pro`, `enterprise` or null.
  final String? upgradeTo;

  factory FeatureEntitlement.fromJson(Map<String, dynamic> json) => FeatureEntitlement(
        allowed: json['allowed'] != false,
        reason: json['reason'] as String?,
        inPlan: (json['inPlan'] as String?) ?? 'INCLUDED',
        upgradeTo: json['upgradeTo'] as String?,
      );
}

/// The banner at the top of the shell: `{ kind, text, dueAt }`.
class EntitlementBanner {
  const EntitlementBanner({required this.kind, required this.text, this.dueAt});

  /// `PAST_DUE`, `GRACE`, `READ_ONLY`, `SUSPENDED` (or `TRIAL`).
  final String kind;
  final String text;
  final DateTime? dueAt;

  factory EntitlementBanner.fromJson(Map<String, dynamic> json) => EntitlementBanner(
        kind: ((json['kind'] as String?) ?? '').toUpperCase(),
        text: (json['text'] as String?) ?? '',
        dueAt: DateTime.tryParse((json['dueAt'] as String?) ?? ''),
      );
}

/// `{ limit, used }`; a null limit means unlimited.
class LimitUsage {
  const LimitUsage({this.limit, this.used = 0});

  final int? limit;
  final int used;

  factory LimitUsage.fromJson(Map<String, dynamic> json) => LimitUsage(
        limit: (json['limit'] as num?)?.toInt(),
        used: (json['used'] as num?)?.toInt() ?? 0,
      );
}

/// The whole map. A missing feature counts as allowed, so an older backend
/// (404 on `/entitlements`) or an unreachable API never locks anything.
class Entitlements {
  const Entitlements({
    this.status = 'ACTIVE',
    this.mode = AppMode.normal,
    this.banner,
    this.features = const {},
    this.limits = const {},
    this.flags = const {},
  });

  /// Everything allowed, no banner.
  static const allowAll = Entitlements();

  final String status;
  final AppMode mode;
  final EntitlementBanner? banner;
  final Map<String, FeatureEntitlement> features;
  final Map<String, LimitUsage> limits;
  final Map<String, bool> flags;

  /// True when [featureKey] may be used. Unknown keys are allowed.
  bool allows(String featureKey) => features[featureKey]?.allowed ?? true;

  /// `NOT_IN_PLAN`, `OFF_AT_OUTLET` or null (allowed or unknown).
  String? reasonFor(String featureKey) {
    final f = features[featureKey];
    if (f == null || f.allowed) return null;
    return f.reason ?? FeatureReasons.notInPlan;
  }

  /// False in READ_ONLY and SUSPENDED.
  bool get canWrite => mode == AppMode.normal || mode == AppMode.banner;

  bool get isSuspended => mode == AppMode.suspended;

  /// Changes only when routing or the nav could change (not on every poll).
  String get routingKey {
    final blocked = [
      for (final e in features.entries)
        if (!e.value.allowed) '${e.key}:${e.value.reason ?? ''}',
    ]..sort();
    return '${mode.name}|${blocked.join(',')}';
  }

  factory Entitlements.fromJson(Map<String, dynamic> json) {
    final rawFeatures = (json['features'] as Map?) ?? const {};
    final rawLimits = (json['limits'] as Map?) ?? const {};
    final rawFlags = (json['flags'] as Map?) ?? const {};
    final rawBanner = json['banner'];
    return Entitlements(
      status: (json['status'] as String?) ?? 'ACTIVE',
      mode: AppMode.fromWire(json['mode']),
      banner: rawBanner is Map ? EntitlementBanner.fromJson(Map<String, dynamic>.from(rawBanner)) : null,
      features: {
        for (final e in rawFeatures.entries)
          if (e.value is Map) e.key as String: FeatureEntitlement.fromJson(Map<String, dynamic>.from(e.value as Map)),
      },
      limits: {
        for (final e in rawLimits.entries)
          if (e.value is Map) e.key as String: LimitUsage.fromJson(Map<String, dynamic>.from(e.value as Map)),
      },
      flags: {
        for (final e in rawFlags.entries) e.key as String: e.value == true,
      },
    );
  }
}
