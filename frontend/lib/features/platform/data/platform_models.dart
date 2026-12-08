import '../../inventory/data/json_read.dart';

/// Models of the Platform console (PLAN 2.4 and the platform side of 2.6). Parsing is tolerant: a missing field
/// gets a neutral default so one odd row never blanks a screen.

abstract final class PlatformRoles {
  static const superAdmin = 'SUPER_ADMIN';
  static const support = 'SUPPORT';
}

class PlatformUser {
  const PlatformUser({required this.id, required this.email, required this.role, this.name});

  final String id;
  final String email;
  final String role;
  final String? name;

  bool get isSuperAdmin => role == PlatformRoles.superAdmin;

  /// "Ravi" or the part of the email before the @.
  String get label {
    final n = name;
    if (n != null && n.isNotEmpty) return n;
    final at = email.indexOf('@');
    return at > 0 ? email.substring(0, at) : email;
  }

  factory PlatformUser.fromJson(Map<String, dynamic> j) => PlatformUser(
        id: jsonStr(j, 'id'),
        email: jsonStr(j, 'email'),
        role: jsonStr(j, 'role', PlatformRoles.support),
        name: jsonStrOrNull(j, 'name'),
      );

  Map<String, dynamic> toJson() => {'id': id, 'email': email, 'role': role, 'name': name};
}

/// Tokens and user after a completed sign-in.
class PlatformAuthResult {
  const PlatformAuthResult({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    this.trustToken,
  });

  final String accessToken;
  final String refreshToken;
  final PlatformUser user;

  /// Sent as `X-Platform-Trust` on the next sign-in to skip the code for 12 hours.
  final String? trustToken;

  factory PlatformAuthResult.fromJson(Map<String, dynamic> j) => PlatformAuthResult(
        accessToken: jsonStr(j, 'accessToken'),
        refreshToken: jsonStr(j, 'refreshToken'),
        user: PlatformUser.fromJson(jsonMap(j['user'])),
        trustToken: jsonStrOrNull(j, 'trustToken'),
      );
}

abstract final class PlatformLoginSteps {
  static const totpRequired = 'TOTP_REQUIRED';
  static const totpEnrol = 'TOTP_ENROL';
  static const done = 'DONE';
}

/// Answer of POST /platform/auth/login.
class PlatformLoginResult {
  const PlatformLoginResult({
    required this.step,
    this.challenge,
    this.enrolSecret,
    this.otpauthUrl,
    this.auth,
  });

  final String step;
  final String? challenge;
  final String? enrolSecret;
  final String? otpauthUrl;

  /// Set when the step is DONE (a trusted browser).
  final PlatformAuthResult? auth;

  bool get needsEnrol => step == PlatformLoginSteps.totpEnrol;

  factory PlatformLoginResult.fromJson(Map<String, dynamic> j) {
    final step = jsonStr(j, 'step', PlatformLoginSteps.totpRequired);
    final enrol = jsonMap(j['enrol']);
    return PlatformLoginResult(
      step: step,
      challenge: jsonStrOrNull(j, 'challenge'),
      enrolSecret: jsonStrOrNull(enrol, 'secret'),
      otpauthUrl: jsonStrOrNull(enrol, 'otpauthUrl'),
      auth: step == PlatformLoginSteps.done ? PlatformAuthResult.fromJson(j) : null,
    );
  }
}

// ---------------------------------------------------------------- tenants

abstract final class TenantHealth {
  static const ok = 'OK';
  static const issues = 'ISSUES';
  static const incident = 'INCIDENT';
}

abstract final class TenantStatuses {
  static const trial = 'TRIAL';
  static const active = 'ACTIVE';
  static const pastDue = 'PAST_DUE';
  static const grace = 'GRACE';
  static const readOnly = 'READ_ONLY';
  static const suspended = 'SUSPENDED';
  static const cancelled = 'CANCELLED';

  static const all = [trial, active, pastDue, grace, readOnly, suspended, cancelled];
}

class TenantRow {
  const TenantRow({
    required this.id,
    required this.name,
    required this.city,
    required this.planKey,
    required this.planName,
    required this.planVersion,
    required this.addons,
    required this.outlets,
    required this.mrr,
    required this.health,
    required this.healthText,
    required this.status,
    required this.trialDaysLeft,
    required this.lastActiveAt,
  });

  final String id;
  final String name;
  final String city;
  final String planKey;
  final String planName;
  final int planVersion;
  final List<String> addons;
  final int outlets;

  /// Monthly recurring revenue in rupees, null when the tenant does not pay (trial).
  final num? mrr;
  final String health;
  final String healthText;
  final String status;
  final int? trialDaysLeft;
  final DateTime? lastActiveAt;

  factory TenantRow.fromJson(Map<String, dynamic> j) {
    final plan = jsonMap(j['plan']);
    return TenantRow(
      id: jsonStr(j, 'id'),
      name: jsonStr(j, 'name'),
      city: jsonStr(j, 'city'),
      planKey: jsonStr(plan, 'key'),
      planName: jsonStr(plan, 'name'),
      planVersion: jsonInt(plan, 'version', 1),
      addons: jsonStrings(j['addons']),
      outlets: jsonInt(j, 'outlets'),
      mrr: decimalOrNull(j['mrr']),
      health: jsonStr(j, 'health', TenantHealth.ok),
      healthText: jsonStr(j, 'healthText'),
      status: jsonStr(j, 'status', TenantStatuses.active),
      trialDaysLeft: j['trialDaysLeft'] is num ? (j['trialDaysLeft'] as num).toInt() : null,
      lastActiveAt: jsonDate(j, 'lastActiveAt'),
    );
  }
}

class TenantList {
  const TenantList({required this.rows, required this.count});

  final List<TenantRow> rows;
  final int count;

  factory TenantList.fromJson(Map<String, dynamic> j) {
    final rows = [for (final r in jsonMaps(j['data'])) TenantRow.fromJson(r)];
    final totals = jsonMap(j['totals']);
    return TenantList(rows: rows, count: jsonInt(totals, 'count', rows.length));
  }
}

class TenantAddon {
  const TenantAddon({required this.key, this.quantity = 1});

  final String key;
  final int quantity;

  factory TenantAddon.fromJson(Object? v) {
    if (v is String) return TenantAddon(key: v);
    final m = jsonMap(v);
    return TenantAddon(key: jsonStr(m, 'key'), quantity: jsonInt(m, 'quantity', 1));
  }
}

class TenantFeatureOverride {
  const TenantFeatureOverride({
    required this.featureKey,
    required this.enabled,
    this.until,
    this.reason,
  });

  final String featureKey;
  final bool enabled;
  final DateTime? until;
  final String? reason;

  TenantFeatureOverride withEnabled(bool v) =>
      TenantFeatureOverride(featureKey: featureKey, enabled: v, until: until, reason: reason);

  factory TenantFeatureOverride.fromJson(Map<String, dynamic> j) => TenantFeatureOverride(
        featureKey: jsonStr(j, 'featureKey'),
        enabled: jsonBool(j, 'enabled', true),
        until: jsonDate(j, 'until'),
        reason: jsonStrOrNull(j, 'reason'),
      );
}

class TenantLimitOverride {
  const TenantLimitOverride({required this.key, this.value, this.reason});

  final String key;

  /// Null = unlimited.
  final int? value;
  final String? reason;

  factory TenantLimitOverride.fromJson(Map<String, dynamic> j) => TenantLimitOverride(
        key: jsonStr(j, 'key'),
        value: j['value'] is num ? (j['value'] as num).toInt() : null,
        reason: jsonStrOrNull(j, 'reason'),
      );
}

/// One feature flag as seen on a tenant: `enabled` null = follows the rollout stage.
class TenantFlag {
  const TenantFlag({required this.flagKey, this.description, this.enabled});

  final String flagKey;
  final String? description;
  final bool? enabled;

  factory TenantFlag.fromJson(Map<String, dynamic> j) => TenantFlag(
        flagKey: jsonStr(j, 'flagKey', jsonStr(j, 'key')),
        description: jsonStrOrNull(j, 'description'),
        enabled: j['enabled'] is bool ? j['enabled'] as bool : null,
      );
}

class TenantUsage {
  const TenantUsage({required this.key, required this.used, this.limit});

  final String key;
  final int used;
  final int? limit;

  factory TenantUsage.fromJson(Map<String, dynamic> j) => TenantUsage(
        key: jsonStr(j, 'key'),
        used: jsonInt(j, 'used'),
        limit: j['limit'] is num ? (j['limit'] as num).toInt() : null,
      );
}

class TenantDetail {
  const TenantDetail({
    required this.row,
    required this.cycle,
    required this.renewsOn,
    required this.trialEndsAt,
    required this.addons,
    required this.featureOverrides,
    required this.limitOverrides,
    required this.flags,
    required this.beta,
    required this.consentLevel,
    required this.invoices,
    required this.usage,
    required this.since,
  });

  final TenantRow row;

  /// `MONTHLY` or `YEARLY`.
  final String cycle;
  final DateTime? renewsOn;
  final DateTime? trialEndsAt;
  final List<TenantAddon> addons;
  final List<TenantFeatureOverride> featureOverrides;
  final List<TenantLimitOverride> limitOverrides;
  final List<TenantFlag> flags;
  final bool beta;

  /// `OFF`, `ERRORS_ONLY`, `STANDARD` or `FULL_DIAGNOSTIC` (set by the tenant, read-only here).
  final String consentLevel;
  final List<PlatformInvoice> invoices;
  final List<TenantUsage> usage;
  final DateTime? since;

  String get id => row.id;
  String get name => row.name;

  factory TenantDetail.fromJson(Map<String, dynamic> j) {
    final sub = jsonMap(j['subscription']);
    final overrides = jsonMap(j['overrides']);
    final featureList = j['featureOverrides'] ?? overrides['features'] ?? (j['overrides'] is List ? j['overrides'] : null);
    final limitList = j['limitOverrides'] ?? overrides['limits'];
    final addonSource = sub['addons'] ?? j['addons'];
    final flagSource = j['flags'];
    return TenantDetail(
      row: TenantRow.fromJson(j),
      cycle: jsonStr(sub, 'cycle', jsonStr(j, 'cycle', 'MONTHLY')),
      renewsOn: jsonDate(sub, 'currentPeriodEnd') ?? jsonDate(j, 'renewsOn'),
      trialEndsAt: jsonDate(sub, 'trialEndsAt') ?? jsonDate(j, 'trialEndsAt'),
      addons: [for (final a in (addonSource as List?) ?? const []) TenantAddon.fromJson(a)],
      featureOverrides: [for (final o in jsonMaps(featureList)) TenantFeatureOverride.fromJson(o)],
      limitOverrides: [for (final o in jsonMaps(limitList)) TenantLimitOverride.fromJson(o)],
      flags: [for (final f in jsonMaps(flagSource is List ? flagSource : null)) TenantFlag.fromJson(f)],
      beta: jsonBool(j, 'beta'),
      consentLevel: jsonStr(j, 'consentLevel', jsonStr(jsonMap(j['consent']), 'level', 'ERRORS_ONLY')),
      invoices: [for (final i in jsonMaps(j['invoices'])) PlatformInvoice.fromJson(i)],
      usage: [for (final u in jsonMaps(j['usage'])) TenantUsage.fromJson(u)],
      since: jsonDate(j, 'createdAt') ?? jsonDate(j, 'since'),
    );
  }
}

class NewTenantInput {
  const NewTenantInput({
    required this.name,
    required this.city,
    required this.stateCode,
    this.gstin,
    required this.planKey,
    required this.cycle,
    required this.trialDays,
    required this.adminName,
    required this.adminUsername,
    this.adminEmail,
    this.adminPhone,
    required this.outletName,
    required this.outletCode,
    required this.timezone,
  });

  final String name;
  final String city;
  final String stateCode;
  final String? gstin;
  final String planKey;
  final String cycle;
  final int trialDays;
  final String adminName;
  final String adminUsername;
  final String? adminEmail;
  final String? adminPhone;
  final String outletName;
  final String outletCode;
  final String timezone;

  Map<String, dynamic> toJson() => {
        'name': name,
        'city': city,
        'stateCode': stateCode,
        if (gstin != null) 'gstin': gstin,
        'planKey': planKey,
        'cycle': cycle,
        'trialDays': trialDays,
        'admin': {
          'name': adminName,
          'username': adminUsername,
          if (adminEmail != null) 'email': adminEmail,
          if (adminPhone != null) 'phone': adminPhone,
        },
        'outlet': {'name': outletName, 'code': outletCode, 'timezone': timezone},
      };
}

class NewTenantResult {
  const NewTenantResult({required this.tenantId, required this.inviteUrl});

  final String tenantId;
  final String inviteUrl;

  factory NewTenantResult.fromJson(Map<String, dynamic> j) =>
      NewTenantResult(tenantId: jsonStr(j, 'tenantId'), inviteUrl: jsonStr(j, 'inviteUrl'));
}

/// PATCH /platform/tenants/:id/subscription.
class SubscriptionChange {
  const SubscriptionChange({this.planKey, this.cycle, this.addons, this.effective = 'NOW'});

  final String? planKey;
  final String? cycle;
  final List<TenantAddon>? addons;

  /// `NOW` or `RENEWAL`.
  final String effective;

  Map<String, dynamic> toJson() => {
        if (planKey != null) 'planKey': planKey,
        if (cycle != null) 'cycle': cycle,
        if (addons != null) 'addons': [for (final a in addons!) {'key': a.key, 'quantity': a.quantity}],
        'effective': effective,
      };
}

class PlanRequest {
  const PlanRequest({
    required this.id,
    required this.tenantId,
    required this.tenantName,
    required this.kind,
    this.planKey,
    this.addonKey,
    this.cycle,
    this.note,
  });

  final String id;
  final String tenantId;
  final String tenantName;

  /// `UPGRADE`, `DOWNGRADE`, `ADD_ADDON`, `REMOVE_ADDON` or `CHANGE_CYCLE`.
  final String kind;
  final String? planKey;
  final String? addonKey;
  final String? cycle;
  final String? note;

  factory PlanRequest.fromJson(Map<String, dynamic> j) => PlanRequest(
        id: jsonStr(j, 'id'),
        tenantId: jsonStr(j, 'tenantId'),
        tenantName: jsonStr(j, 'tenantName', jsonStr(jsonMap(j['tenant']), 'name')),
        kind: jsonStr(j, 'kind'),
        planKey: jsonStrOrNull(j, 'planKey'),
        addonKey: jsonStrOrNull(j, 'addonKey'),
        cycle: jsonStrOrNull(j, 'cycle'),
        note: jsonStrOrNull(j, 'note'),
      );
}

// ------------------------------------------------------------------ plans

class FeatureDef {
  const FeatureDef({required this.key, required this.name, this.core = false, this.status = 'GA'});

  final String key;
  final String name;
  final bool core;
  final String status;

  factory FeatureDef.fromJson(Map<String, dynamic> j) => FeatureDef(
        key: jsonStr(j, 'key'),
        name: jsonStr(j, 'name'),
        core: jsonBool(j, 'core'),
        status: jsonStr(j, 'status', 'GA'),
      );
}

abstract final class PlanModes {
  static const included = 'INCLUDED';
  static const addon = 'ADDON';
  static const none = 'NONE';

  /// none -> included -> add-on -> none.
  static String next(String mode) => switch (mode) {
        none => included,
        included => addon,
        _ => none,
      };
}

/// Limit keys of a plan, in display order (PLAN 2.2).
const planLimitKeys = ['users', 'screens', 'outlets', 'whatsapp_messages', 'ai_credits', 'storage_gb'];

class PlanDef {
  const PlanDef({
    required this.key,
    required this.name,
    required this.version,
    this.priceMonthly,
    this.priceYearly,
    required this.features,
    required this.limits,
    this.published = true,
    this.notes,
  });

  final String key;
  final String name;
  final int version;

  /// Rupees excluding GST; null = custom (Enterprise).
  final num? priceMonthly;
  final num? priceYearly;

  /// Feature key -> `INCLUDED` or `ADDON`. A missing key means not included.
  final Map<String, String> features;

  /// Limit key -> value, null = unlimited.
  final Map<String, int?> limits;
  final bool published;
  final String? notes;

  String modeOf(String featureKey) => features[featureKey] ?? PlanModes.none;

  PlanDef copyWith({
    String? name,
    Object? priceMonthly = _keep,
    Object? priceYearly = _keep,
    Map<String, String>? features,
    Map<String, int?>? limits,
  }) =>
      PlanDef(
        key: key,
        name: name ?? this.name,
        version: version,
        priceMonthly: identical(priceMonthly, _keep) ? this.priceMonthly : priceMonthly as num?,
        priceYearly: identical(priceYearly, _keep) ? this.priceYearly : priceYearly as num?,
        features: features ?? this.features,
        limits: limits ?? this.limits,
        published: published,
        notes: notes,
      );

  /// Body of PUT /platform/plans/:key/draft.
  Map<String, dynamic> toDraftJson() => {
        'name': name,
        'priceMonthly': priceMonthly,
        'priceYearly': priceYearly,
        'features': [for (final e in features.entries) {'key': e.key, 'mode': e.value}],
        'limits': [for (final e in limits.entries) {'key': e.key, 'value': e.value}],
        'notes': notes,
      };

  factory PlanDef.fromJson(Map<String, dynamic> j) {
    final features = <String, String>{};
    for (final f in jsonMaps(j['features'])) {
      final key = jsonStr(f, 'key', jsonStr(f, 'featureKey'));
      if (key.isNotEmpty) features[key] = jsonStr(f, 'mode', PlanModes.included);
    }
    final limits = <String, int?>{};
    for (final l in jsonMaps(j['limits'])) {
      final key = jsonStr(l, 'key');
      if (key.isNotEmpty) limits[key] = l['value'] is num ? (l['value'] as num).toInt() : null;
    }
    return PlanDef(
      key: jsonStr(j, 'key'),
      name: jsonStr(j, 'name'),
      version: jsonInt(j, 'version', 1),
      priceMonthly: decimalOrNull(j['priceMonthly']),
      priceYearly: decimalOrNull(j['priceYearly']),
      features: features,
      limits: limits,
      published: j['publishedAt'] != null || j['published'] == true || !j.containsKey('publishedAt'),
      notes: jsonStrOrNull(j, 'notes'),
    );
  }
}

const Object _keep = Object();

class AddonDef {
  const AddonDef({
    required this.key,
    required this.name,
    required this.priceMonthly,
    required this.priceYearly,
    this.featureKeys = const [],
    this.active = true,
  });

  final String key;
  final String name;
  final num priceMonthly;
  final num priceYearly;
  final List<String> featureKeys;
  final bool active;

  AddonDef withPrices(num monthly, num yearly) => AddonDef(
        key: key,
        name: name,
        priceMonthly: monthly,
        priceYearly: yearly,
        featureKeys: featureKeys,
        active: active,
      );

  factory AddonDef.fromJson(Map<String, dynamic> j) => AddonDef(
        key: jsonStr(j, 'key'),
        name: jsonStr(j, 'name'),
        priceMonthly: decimalValue(j['priceMonthly']),
        priceYearly: decimalValue(j['priceYearly']),
        featureKeys: jsonStrings(j['featureKeys']),
        active: jsonBool(j, 'isActive', true),
      );
}

class PlatformCatalog {
  const PlatformCatalog({required this.features, required this.plans, required this.addons});

  final List<FeatureDef> features;
  final List<PlanDef> plans;
  final List<AddonDef> addons;

  factory PlatformCatalog.fromJson(Map<String, dynamic> j) => PlatformCatalog(
        features: [for (final f in jsonMaps(j['features'])) FeatureDef.fromJson(f)],
        plans: [for (final p in jsonMaps(j['plans'])) PlanDef.fromJson(p)],
        addons: [for (final a in jsonMaps(j['addons'])) AddonDef.fromJson(a)],
      );
}

class PlanVersion {
  const PlanVersion({required this.version, this.publishedAt, this.priceMonthly, this.priceYearly, this.notes});

  final int version;
  final DateTime? publishedAt;
  final num? priceMonthly;
  final num? priceYearly;
  final String? notes;

  factory PlanVersion.fromJson(Map<String, dynamic> j) => PlanVersion(
        version: jsonInt(j, 'version', 1),
        publishedAt: jsonDate(j, 'publishedAt'),
        priceMonthly: decimalOrNull(j['priceMonthly']),
        priceYearly: decimalOrNull(j['priceYearly']),
        notes: jsonStrOrNull(j, 'notes'),
      );
}

// ------------------------------------------------------------------ flags

/// Rollout stages in order. `OFF` is only ever shown, never picked.
abstract final class FlagStages {
  static const off = 'OFF';
  static const internal = 'INTERNAL';
  static const beta = 'BETA';
  static const percent25 = 'PERCENT_25';
  static const all = 'ALL';

  /// The four chips of the design.
  static const picks = [internal, beta, percent25, all];

  /// The next stage in the rollout, or null at ALL.
  static String? next(String stage) {
    final i = picks.indexOf(stage);
    if (i < 0) return internal;
    return i + 1 < picks.length ? picks[i + 1] : null;
  }
}

class PlatformFlag {
  const PlatformFlag({
    required this.key,
    this.description,
    required this.stage,
    required this.killed,
    this.killedReason,
    required this.errorThresholdPct,
    this.betaErrorPct,
    this.betaNormalPct,
    this.events24h = 0,
  });

  final String key;
  final String? description;
  final String stage;
  final bool killed;
  final String? killedReason;
  final num errorThresholdPct;
  final num? betaErrorPct;
  final num? betaNormalPct;
  final int events24h;

  factory PlatformFlag.fromJson(Map<String, dynamic> j) {
    final beta = jsonMap(j['beta']);
    return PlatformFlag(
      key: jsonStr(j, 'key'),
      description: jsonStrOrNull(j, 'description'),
      stage: jsonStr(j, 'stage', FlagStages.internal),
      killed: jsonBool(j, 'killed'),
      killedReason: jsonStrOrNull(j, 'killedReason'),
      errorThresholdPct: decimalOrNull(j['errorThresholdPct']) ?? 2,
      betaErrorPct: decimalOrNull(beta['errorPct']),
      betaNormalPct: decimalOrNull(beta['normalPct']),
      events24h: jsonInt(beta, 'events24h'),
    );
  }
}

// ---------------------------------------------------------------- revenue

class MrrPoint {
  const MrrPoint({required this.month, required this.mrr});

  /// `2026-11`.
  final String month;
  final num mrr;
}

class FeatureUse {
  const FeatureUse({required this.key, required this.name, required this.sharePct});

  final String key;
  final String name;
  final num sharePct;
}

class PassThroughRow {
  const PassThroughRow({
    required this.service,
    required this.volume,
    required this.cost,
    required this.billed,
    required this.margin,
  });

  /// `WHATSAPP`, `AI` or `SMS`.
  final String service;
  final num volume;
  final num cost;
  final num billed;
  final num margin;
}

class RevenueMetrics {
  const RevenueMetrics({
    required this.mrr,
    required this.mrrChangePct,
    required this.paying,
    required this.payingDelta,
    required this.trials,
    required this.trialConversionPct,
    required this.churnPct,
    required this.churnedThisMonth,
    required this.outletsLive,
    required this.outletsPerTenant,
    required this.mrrByMonth,
    required this.featureUse,
    required this.passThrough,
  });

  final num mrr;
  final num mrrChangePct;
  final int paying;
  final int payingDelta;
  final int trials;
  final num trialConversionPct;
  final num churnPct;
  final int churnedThisMonth;
  final int outletsLive;
  final num outletsPerTenant;
  final List<MrrPoint> mrrByMonth;
  final List<FeatureUse> featureUse;
  final List<PassThroughRow> passThrough;

  factory RevenueMetrics.fromJson(Map<String, dynamic> j) => RevenueMetrics(
        mrr: decimalValue(j['mrr']),
        mrrChangePct: decimalValue(j['mrrChangePct']),
        paying: jsonInt(j, 'paying'),
        payingDelta: jsonInt(j, 'payingDelta'),
        trials: jsonInt(j, 'trials'),
        trialConversionPct: decimalValue(j['trialConversionPct']),
        churnPct: decimalValue(j['churnPct']),
        churnedThisMonth: jsonInt(j, 'churnedThisMonth'),
        outletsLive: jsonInt(j, 'outletsLive'),
        outletsPerTenant: decimalValue(j['outletsPerTenant']),
        mrrByMonth: [
          for (final m in jsonMaps(j['mrrByMonth'])) MrrPoint(month: jsonStr(m, 'month'), mrr: decimalValue(m['mrr'])),
        ],
        featureUse: [
          for (final f in jsonMaps(j['featureUse']))
            FeatureUse(key: jsonStr(f, 'key'), name: jsonStr(f, 'name'), sharePct: decimalValue(f['sharePct'])),
        ],
        passThrough: [
          for (final p in jsonMaps(j['passThrough']))
            PassThroughRow(
              service: jsonStr(p, 'service'),
              volume: decimalValue(p['volume']),
              cost: decimalValue(p['cost']),
              billed: decimalValue(p['billed']),
              margin: decimalValue(p['margin']),
            ),
        ],
      );
}

abstract final class InvoiceStatuses {
  static const draft = 'DRAFT';
  static const issued = 'ISSUED';
  static const paid = 'PAID';
  static const overdue = 'OVERDUE';
  static const voided = 'VOID';
}

class PlatformInvoice {
  const PlatformInvoice({
    required this.id,
    required this.tenantId,
    required this.tenantName,
    required this.number,
    required this.total,
    required this.status,
    this.dueAt,
    this.paidAt,
  });

  final String id;
  final String tenantId;
  final String tenantName;
  final String number;
  final num total;
  final String status;
  final DateTime? dueAt;
  final DateTime? paidAt;

  bool get isPayable => status == InvoiceStatuses.issued || status == InvoiceStatuses.overdue;

  factory PlatformInvoice.fromJson(Map<String, dynamic> j) => PlatformInvoice(
        id: jsonStr(j, 'id'),
        tenantId: jsonStr(j, 'tenantId'),
        tenantName: jsonStr(j, 'tenantName', jsonStr(jsonMap(j['tenant']), 'name')),
        number: jsonStr(j, 'number'),
        total: decimalValue(j['total']),
        status: jsonStr(j, 'status', InvoiceStatuses.issued),
        dueAt: jsonDate(j, 'dueAt'),
        paidAt: jsonDate(j, 'paidAt'),
      );
}

/// A downloaded file (the invoice PDF).
class PlatformFile {
  const PlatformFile({required this.filename, required this.bytes});

  final String filename;
  final List<int> bytes;
}

// ---------------------------------------------------------------- support

class SupportTenantItem {
  const SupportTenantItem({
    required this.id,
    required this.name,
    required this.health,
    required this.healthText,
    this.priority,
    this.ticketNumber,
    this.outlets = 0,
  });

  final String id;
  final String name;
  final String health;
  final String healthText;

  /// `P1`, `P2`, `P3` of the most urgent open ticket, or null.
  final String? priority;
  final int? ticketNumber;
  final int outlets;

  factory SupportTenantItem.fromJson(Map<String, dynamic> j) {
    final ticket = jsonMap(j['ticket']);
    return SupportTenantItem(
      id: jsonStr(j, 'id'),
      name: jsonStr(j, 'name'),
      health: jsonStr(j, 'health', TenantHealth.ok),
      healthText: jsonStr(j, 'healthText'),
      priority: jsonStrOrNull(j, 'priority') ?? jsonStrOrNull(ticket, 'priority'),
      ticketNumber: j['ticketNumber'] is num
          ? (j['ticketNumber'] as num).toInt()
          : (ticket['number'] is num ? (ticket['number'] as num).toInt() : null),
      outlets: jsonInt(j, 'outlets'),
    );
  }
}

class SupportOverview {
  const SupportOverview({required this.tenants, required this.p1Incidents, required this.openTickets});

  final List<SupportTenantItem> tenants;
  final int p1Incidents;
  final int openTickets;

  factory SupportOverview.fromJson(Map<String, dynamic> j) {
    final tenants = [for (final t in jsonMaps(j['tenants'] ?? j['data'])) SupportTenantItem.fromJson(t)];
    return SupportOverview(
      tenants: tenants,
      p1Incidents: j['incidents'] is num
          ? (j['incidents'] as num).toInt()
          : tenants.where((t) => t.priority == 'P1').length,
      openTickets: j['openTickets'] is num ? (j['openTickets'] as num).toInt() : tenants.where((t) => t.ticketNumber != null).length,
    );
  }
}

class SupportTenantPanel {
  const SupportTenantPanel({
    required this.id,
    required this.name,
    required this.city,
    required this.outlets,
    required this.planName,
    required this.appVersion,
    required this.accessLevel,
    required this.errorRatePct,
    required this.failedPayments,
    required this.devicesOnline,
    required this.devicesTotal,
    required this.syncBacklog,
  });

  final String id;
  final String name;
  final String city;
  final int outlets;
  final String planName;
  final String appVersion;

  /// `OFF`, `ERRORS_ONLY`, `STANDARD` or `FULL_DIAGNOSTIC`.
  final String accessLevel;
  final num errorRatePct;
  final int failedPayments;
  final int devicesOnline;
  final int devicesTotal;
  final int syncBacklog;

  factory SupportTenantPanel.fromJson(Map<String, dynamic> j) {
    final plan = jsonMap(j['plan']);
    final versions = j['appVersions'];
    final versionText = j['appVersion'] != null
        ? j['appVersion'].toString()
        : (versions is List && versions.isNotEmpty ? versions.first.toString() : '');
    final devices = jsonMap(j['devices']);
    return SupportTenantPanel(
      id: jsonStr(j, 'id'),
      name: jsonStr(j, 'name'),
      city: jsonStr(j, 'city'),
      outlets: jsonInt(j, 'outlets'),
      planName: jsonStr(plan, 'name', jsonStr(j, 'planName')),
      appVersion: versionText,
      accessLevel: jsonStr(j, 'accessLevel', jsonStr(j, 'consentLevel', 'ERRORS_ONLY')),
      errorRatePct: decimalValue(j['errorRatePct'] ?? j['errorRate']),
      failedPayments: jsonInt(j, 'failedPayments'),
      devicesOnline: jsonInt(j, 'devicesOnline', jsonInt(devices, 'online')),
      devicesTotal: jsonInt(j, 'devicesTotal', jsonInt(devices, 'total')),
      syncBacklog: jsonInt(j, 'syncBacklog'),
    );
  }
}

class LogLine {
  const LogLine({
    required this.id,
    required this.at,
    required this.severity,
    required this.message,
    this.deviceId,
  });

  final String id;
  final DateTime at;

  /// `DEBUG`, `INFO`, `WARN` or `ERROR`.
  final String severity;
  final String message;
  final String? deviceId;

  factory LogLine.fromJson(Map<String, dynamic> j) => LogLine(
        id: jsonStr(j, 'id'),
        at: jsonDate(j, 'createdAt') ?? jsonDate(j, 'at') ?? jsonDate(j, 'time') ?? DateTime.fromMillisecondsSinceEpoch(0),
        severity: jsonStr(j, 'severity', 'INFO'),
        message: jsonStr(j, 'message'),
        deviceId: jsonStrOrNull(j, 'deviceId'),
      );
}

class SupportTicketItem {
  const SupportTicketItem({
    required this.id,
    required this.number,
    required this.tenantId,
    required this.tenantName,
    required this.subject,
    required this.priority,
    required this.status,
  });

  final String id;
  final int number;
  final String tenantId;
  final String tenantName;
  final String subject;
  final String priority;
  final String status;

  factory SupportTicketItem.fromJson(Map<String, dynamic> j) => SupportTicketItem(
        id: jsonStr(j, 'id'),
        number: jsonInt(j, 'number'),
        tenantId: jsonStr(j, 'tenantId'),
        tenantName: jsonStr(j, 'tenantName', jsonStr(jsonMap(j['tenant']), 'name')),
        subject: jsonStr(j, 'subject'),
        priority: jsonStr(j, 'priority', 'P3'),
        status: jsonStr(j, 'status', 'OPEN'),
      );
}

/// Body of POST /platform/support/sessions.
class SessionRequest {
  const SessionRequest({
    required this.tenantId,
    this.ticketId,
    this.deviceId,
    required this.reason,
    required this.scope,
    required this.minutes,
  });

  final String tenantId;
  final String? ticketId;
  final String? deviceId;
  final String reason;

  /// `LOGS`, `ACTIONS` and/or `VIEW_AS`.
  final List<String> scope;
  final int minutes;

  Map<String, dynamic> toJson() => {
        'tenantId': tenantId,
        if (ticketId != null) 'ticketId': ticketId,
        if (deviceId != null) 'deviceId': deviceId,
        'reason': reason,
        'scope': scope,
        'minutes': minutes,
      };
}

abstract final class SessionStatuses {
  static const requested = 'REQUESTED';
  static const approved = 'APPROVED';
  static const declined = 'DECLINED';
  static const active = 'ACTIVE';
  static const ended = 'ENDED';
  static const expired = 'EXPIRED';
}

/// The actions a live session can run (PLAN 2.6).
abstract final class SupportActions {
  static const refreshConfig = 'REFRESH_CONFIG';
  static const clearPrintQueue = 'CLEAR_PRINT_QUEUE';
  static const restartApp = 'RESTART_APP';
  static const verboseLogs = 'VERBOSE_LOGS';
  static const rollbackFlag = 'ROLLBACK_FLAG';

  static const all = [refreshConfig, clearPrintQueue, restartApp, verboseLogs, rollbackFlag];
}

class TimelineEntry {
  const TimelineEntry({required this.at, required this.text});

  final DateTime at;
  final String text;
}

class SupportSessionDetail {
  const SupportSessionDetail({
    required this.id,
    required this.tenantId,
    required this.tenantName,
    required this.status,
    required this.scope,
    required this.endsAt,
    this.approvedBy,
    this.deviceName,
    this.ticketId,
    this.ticketNumber,
    this.ticketSubject,
    this.flagHint,
    required this.timeline,
  });

  final String id;
  final String tenantId;
  final String tenantName;
  final String status;
  final List<String> scope;
  final DateTime? endsAt;
  final String? approvedBy;
  final String? deviceName;
  final String? ticketId;
  final int? ticketNumber;
  final String? ticketSubject;

  /// Flag the actions card offers to roll back (the ticket's suspect), if the server names one.
  final String? flagHint;
  final List<TimelineEntry> timeline;

  bool get isActive => status == SessionStatuses.active;
  bool get allowsActions => scope.contains('ACTIONS');

  factory SupportSessionDetail.fromJson(Map<String, dynamic> j) {
    final ticket = jsonMap(j['ticket']);
    final entries = <TimelineEntry>[];
    for (final a in jsonMaps(j['actions'])) {
      final at = jsonDate(a, 'createdAt');
      if (at == null) continue;
      final target = jsonStrOrNull(a, 'target');
      final result = jsonStrOrNull(a, 'result');
      final head = jsonStr(a, 'action');
      entries.add(TimelineEntry(
        at: at,
        text: [head, if (target != null) target, if (result != null) result].join(' · '),
      ));
    }
    for (final n in jsonMaps(ticket['notes'] ?? j['notes'])) {
      final at = jsonDate(n, 'createdAt');
      if (at == null) continue;
      entries.add(TimelineEntry(at: at, text: jsonStr(n, 'body')));
    }
    entries.sort((a, b) => a.at.compareTo(b.at));
    return SupportSessionDetail(
      id: jsonStr(j, 'id'),
      tenantId: jsonStr(j, 'tenantId'),
      tenantName: jsonStr(j, 'tenantName', jsonStr(jsonMap(j['tenant']), 'name')),
      status: jsonStr(j, 'status', SessionStatuses.requested),
      scope: jsonStrings(j['scope']),
      endsAt: jsonDate(j, 'endsAt'),
      approvedBy: jsonStrOrNull(j, 'approvedByName'),
      deviceName: jsonStrOrNull(j, 'deviceName'),
      ticketId: jsonStrOrNull(j, 'ticketId') ?? jsonStrOrNull(ticket, 'id'),
      ticketNumber: ticket['number'] is num ? (ticket['number'] as num).toInt() : null,
      ticketSubject: jsonStrOrNull(ticket, 'subject'),
      flagHint: jsonStrOrNull(j, 'flagHint'),
      timeline: entries,
    );
  }
}
