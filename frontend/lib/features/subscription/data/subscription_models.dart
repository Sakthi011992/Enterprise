import '../../inventory/data/json_read.dart';

/// Plan order, cheapest first: decides "Upgrade" or "Downgrade" on a plan card.
const planOrder = ['starter', 'growth', 'pro', 'enterprise'];

/// Kinds of `POST /subscription/requests`.
abstract final class PlanRequestKinds {
  static const upgrade = 'UPGRADE';
  static const downgrade = 'DOWNGRADE';
  static const addAddon = 'ADD_ADDON';
  static const removeAddon = 'REMOVE_ADDON';
  static const changeCycle = 'CHANGE_CYCLE';
}

abstract final class BillingCycles {
  static const monthly = 'MONTHLY';
  static const yearly = 'YEARLY';
}

/// Feature status in the table: `INCLUDED`, `ADDON_ACTIVE`, `NOT_IN_PLAN`, `OVERRIDE`.
abstract final class FeatureStatuses {
  static const included = 'INCLUDED';
  static const addonActive = 'ADDON_ACTIVE';
  static const notInPlan = 'NOT_IN_PLAN';
  static const override = 'OVERRIDE';
}

/// The current plan: `plan` of `GET /subscription`.
class CurrentPlan {
  const CurrentPlan({
    required this.key,
    required this.name,
    this.version = 1,
    this.cycle = BillingCycles.monthly,
    this.price,
    this.renewsOn,
    this.status = 'ACTIVE',
    this.trialEndsAt,
  });

  final String key;
  final String name;
  final int version;
  final String cycle;

  /// Price per cycle as text, or null for custom pricing.
  final String? price;
  final String? renewsOn;
  final String status;
  final String? trialEndsAt;

  bool get yearly => cycle == BillingCycles.yearly;

  factory CurrentPlan.fromJson(Map<String, dynamic> j) => CurrentPlan(
        key: jsonStr(j, 'key'),
        name: jsonStr(j, 'name'),
        version: jsonInt(j, 'version', 1),
        cycle: jsonStr(j, 'cycle', BillingCycles.monthly),
        price: jsonDecimalOrNull(j, 'price'),
        renewsOn: jsonStrOrNull(j, 'renewsOn'),
        status: jsonStr(j, 'status', 'ACTIVE'),
        trialEndsAt: jsonStrOrNull(j, 'trialEndsAt'),
      );
}

/// One public plan card.
class PlanOption {
  const PlanOption({
    required this.key,
    required this.name,
    this.priceMonthly,
    this.priceYearly,
    this.limits = const {},
  });

  final String key;
  final String name;
  final String? priceMonthly;
  final String? priceYearly;

  /// `users`, `screens`, `outlets`, ... A null value means unlimited.
  final Map<String, int?> limits;

  int get order {
    final i = planOrder.indexOf(key);
    return i < 0 ? planOrder.length : i;
  }

  String? priceFor(String cycle) => cycle == BillingCycles.yearly ? priceYearly : priceMonthly;

  /// `limits` arrives as a map (`{users: 15}`) or as a list (`[{key, value}]`).
  static Map<String, int?> _limits(Object? raw) {
    final out = <String, int?>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        final v = e.value;
        out[e.key.toString()] = v is num ? v.toInt() : null;
      }
    } else if (raw is List) {
      for (final e in raw) {
        if (e is Map && e['key'] != null) {
          final v = e['value'];
          out[e['key'].toString()] = v is num ? v.toInt() : null;
        }
      }
    }
    return out;
  }

  factory PlanOption.fromJson(Map<String, dynamic> j) => PlanOption(
        key: jsonStr(j, 'key'),
        name: jsonStr(j, 'name'),
        priceMonthly: jsonDecimalOrNull(j, 'priceMonthly'),
        priceYearly: jsonDecimalOrNull(j, 'priceYearly'),
        limits: _limits(j['limits']),
      );
}

/// One row of the features table.
class FeatureRow {
  const FeatureRow({
    required this.key,
    required this.name,
    this.includedIn = '',
    this.needs = const [],
    this.status = FeatureStatuses.included,
    this.outletEnabled = true,
  });

  final String key;
  final String name;
  final String includedIn;
  final List<String> needs;
  final String status;

  /// Whether the feature is switched on at the selected outlet.
  final bool outletEnabled;

  /// A toggle only makes sense for features the plan gives.
  bool get inPlan => status == FeatureStatuses.included || status == FeatureStatuses.addonActive || status == FeatureStatuses.override;

  FeatureRow copyWith({bool? outletEnabled}) => FeatureRow(
        key: key,
        name: name,
        includedIn: includedIn,
        needs: needs,
        status: status,
        outletEnabled: outletEnabled ?? this.outletEnabled,
      );

  factory FeatureRow.fromJson(Map<String, dynamic> j) => FeatureRow(
        key: jsonStr(j, 'key'),
        name: jsonStr(j, 'name'),
        includedIn: jsonStr(j, 'includedIn'),
        needs: jsonStrings(j['needs']),
        status: jsonStr(j, 'status', FeatureStatuses.included),
        outletEnabled: jsonBool(j, 'outletEnabled', true),
      );
}

/// One usage meter: users, screens, whatsapp_messages, ai_credits, storage_gb.
class UsageRow {
  const UsageRow({required this.key, required this.used, this.limit});

  final String key;
  final num used;

  /// Null means unlimited.
  final num? limit;

  bool get reached => limit != null && limit! > 0 && used >= limit!;

  /// 0..1 for the bar; 0 when unlimited.
  double get fraction => limit == null || limit == 0 ? 0 : (used / limit!).clamp(0, 1).toDouble();

  factory UsageRow.fromJson(Map<String, dynamic> j) => UsageRow(
        key: jsonStr(j, 'key'),
        used: (j['used'] as num?) ?? 0,
        limit: j['limit'] as num?,
      );
}

class AddonRow {
  const AddonRow({required this.key, required this.name, this.active = false, this.quantity = 0, this.price});

  final String key;
  final String name;
  final bool active;
  final int quantity;
  final String? price;

  factory AddonRow.fromJson(Map<String, dynamic> j) => AddonRow(
        key: jsonStr(j, 'key'),
        name: jsonStr(j, 'name'),
        active: jsonBool(j, 'active'),
        quantity: jsonInt(j, 'quantity'),
        price: jsonDecimalOrNull(j, 'price'),
      );
}

/// `GET /subscription`.
class SubscriptionView {
  const SubscriptionView({
    required this.plan,
    this.plans = const [],
    this.features = const [],
    this.usage = const [],
    this.addons = const [],
    this.pendingRequests = 0,
  });

  final CurrentPlan plan;
  final List<PlanOption> plans;
  final List<FeatureRow> features;
  final List<UsageRow> usage;
  final List<AddonRow> addons;
  final int pendingRequests;

  /// The first meter that has hit its limit, or null.
  UsageRow? get firstReached {
    for (final u in usage) {
      if (u.reached) return u;
    }
    return null;
  }

  SubscriptionView withFeature(String key, bool enabled) => SubscriptionView(
        plan: plan,
        plans: plans,
        features: [for (final f in features) f.key == key ? f.copyWith(outletEnabled: enabled) : f],
        usage: usage,
        addons: addons,
        pendingRequests: pendingRequests,
      );

  factory SubscriptionView.fromJson(Map<String, dynamic> j) {
    final pending = j['pendingRequests'];
    return SubscriptionView(
      plan: CurrentPlan.fromJson(jsonMap(j['plan'])),
      plans: [for (final m in jsonMaps(j['plans'])) PlanOption.fromJson(m)],
      features: [for (final m in jsonMaps(j['features'])) FeatureRow.fromJson(m)],
      usage: [for (final m in jsonMaps(j['usage'])) UsageRow.fromJson(m)],
      addons: [for (final m in jsonMaps(j['addons'])) AddonRow.fromJson(m)],
      pendingRequests: pending is List ? pending.length : (pending is num ? pending.toInt() : 0),
    );
  }
}

/// A SaaS invoice row of `GET /subscription/invoices`.
class SaasInvoiceRow {
  const SaasInvoiceRow({
    required this.id,
    required this.number,
    this.status = 'ISSUED',
    this.total = '0',
    this.periodStart,
    this.periodEnd,
    this.dueAt,
  });

  final String id;
  final String number;
  final String status;
  final String total;
  final String? periodStart;
  final String? periodEnd;
  final String? dueAt;

  factory SaasInvoiceRow.fromJson(Map<String, dynamic> j) => SaasInvoiceRow(
        id: jsonStr(j, 'id'),
        number: jsonStr(j, 'number'),
        status: jsonStr(j, 'status', 'ISSUED'),
        total: jsonDecimal(j, 'total'),
        periodStart: jsonStrOrNull(j, 'periodStart'),
        periodEnd: jsonStrOrNull(j, 'periodEnd'),
        dueAt: jsonStrOrNull(j, 'dueAt'),
      );
}

/// What the request dialog sends (`POST /subscription/requests`).
class PlanRequestInput {
  const PlanRequestInput({required this.kind, this.planKey, this.addonKey, this.cycle, this.note});

  final String kind;
  final String? planKey;
  final String? addonKey;
  final String? cycle;
  final String? note;

  Map<String, dynamic> toJson() => {
        'kind': kind,
        if (planKey != null) 'planKey': planKey,
        if (addonKey != null) 'addonKey': addonKey,
        if (cycle != null) 'cycle': cycle,
        if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      };
}
