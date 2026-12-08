import '../../../core/auth/api_error.dart';
import 'platform_models.dart';
import 'platform_repositories.dart';

/// In-memory catalog, plans and flags for `PLATFORM_MOCK=true` and the tests: the feature catalog, plans and
/// add-ons of PLAN 2.2 and the rollout card of `PlatformPlans.dc.html`.
class MockPlatformPlansRepository implements PlatformPlansRepository {
  MockPlatformPlansRepository({this.canEdit = true}) {
    _plans.addAll([
      _plan('starter', 'Starter', 1499, 14990, _starterFeatures, {'users': 5, 'screens': 2, 'outlets': 1, 'whatsapp_messages': 0, 'ai_credits': 0, 'storage_gb': 2}),
      _plan('growth', 'Growth', 2999, 29990, _growthFeatures, {'users': 15, 'screens': 5, 'outlets': 1, 'whatsapp_messages': 5000, 'ai_credits': 0, 'storage_gb': 10}),
      _plan('pro', 'Pro', 5999, 59990, _proFeatures, {'users': 50, 'screens': 20, 'outlets': 3, 'whatsapp_messages': 20000, 'ai_credits': 500, 'storage_gb': 50}),
      _plan('enterprise', 'Enterprise', null, null, _enterpriseFeatures, {'users': null, 'screens': null, 'outlets': null, 'whatsapp_messages': null, 'ai_credits': null, 'storage_gb': null}),
    ]);
    for (final p in _plans) {
      _history[p.key] = [PlanVersion(version: 1, publishedAt: DateTime(2026, 6, 1), priceMonthly: p.priceMonthly, priceYearly: p.priceYearly)];
    }
  }

  /// A Support account cannot edit plans (403 `PLATFORM_FORBIDDEN`).
  final bool canEdit;

  /// Calls made, for tests: `draft:growth`, `publish:growth`, `stage:qr_ordering.v2:PERCENT_25`, `kill:key:reason`.
  final List<String> log = [];

  static const features = <FeatureDef>[
    FeatureDef(key: 'pos', name: 'POS, tables, bar tabs, happy hours', core: true),
    FeatureDef(key: 'kds', name: 'Kitchen & bar display'),
    FeatureDef(key: 'qr_ordering', name: 'QR ordering & guest requests'),
    FeatureDef(key: 'inventory', name: 'Inventory & liquor variance'),
    FeatureDef(key: 'procurement', name: 'Vendors, POs, GRNs'),
    FeatureDef(key: 'queue', name: 'Walk-in queue + WhatsApp'),
    FeatureDef(key: 'online_ordering', name: 'Own online ordering page'),
    FeatureDef(key: 'aggregators', name: 'Swiggy/Zomato'),
    FeatureDef(key: 'signage', name: 'Digital signage', status: 'BETA'),
    FeatureDef(key: 'campaigns', name: 'Brand campaigns', status: 'BETA'),
    FeatureDef(key: 'crm', name: 'CRM & loyalty'),
    FeatureDef(key: 'reservations', name: 'Reservations & events'),
    FeatureDef(key: 'accounting', name: 'Accounting'),
    FeatureDef(key: 'hr', name: 'Staff & HR'),
    FeatureDef(key: 'multi_outlet', name: 'Head office, central kitchen, franchise'),
    FeatureDef(key: 'ai_assistant', name: 'AI Assistant & insights'),
  ];

  static const _starterFeatures = {'pos': 'INCLUDED', 'kds': 'INCLUDED', 'qr_ordering': 'INCLUDED'};
  static const _growthFeatures = {
    'pos': 'INCLUDED',
    'kds': 'INCLUDED',
    'qr_ordering': 'INCLUDED',
    'inventory': 'INCLUDED',
    'procurement': 'INCLUDED',
    'queue': 'INCLUDED',
    'online_ordering': 'INCLUDED',
    'aggregators': 'ADDON',
    'signage': 'ADDON',
    'ai_assistant': 'ADDON',
  };
  static const _proFeatures = {
    'pos': 'INCLUDED',
    'kds': 'INCLUDED',
    'qr_ordering': 'INCLUDED',
    'inventory': 'INCLUDED',
    'procurement': 'INCLUDED',
    'queue': 'INCLUDED',
    'online_ordering': 'INCLUDED',
    'aggregators': 'ADDON',
    'signage': 'INCLUDED',
    'campaigns': 'ADDON',
    'crm': 'INCLUDED',
    'reservations': 'INCLUDED',
    'accounting': 'INCLUDED',
    'hr': 'INCLUDED',
    'multi_outlet': 'INCLUDED',
    'ai_assistant': 'INCLUDED',
  };
  static const _enterpriseFeatures = {
    'pos': 'INCLUDED',
    'kds': 'INCLUDED',
    'qr_ordering': 'INCLUDED',
    'inventory': 'INCLUDED',
    'procurement': 'INCLUDED',
    'queue': 'INCLUDED',
    'online_ordering': 'INCLUDED',
    'aggregators': 'INCLUDED',
    'signage': 'INCLUDED',
    'campaigns': 'INCLUDED',
    'crm': 'INCLUDED',
    'reservations': 'INCLUDED',
    'accounting': 'INCLUDED',
    'hr': 'INCLUDED',
    'multi_outlet': 'INCLUDED',
    'ai_assistant': 'INCLUDED',
  };

  static PlanDef _plan(String key, String name, num? monthly, num? yearly, Map<String, String> features, Map<String, int?> limits) =>
      PlanDef(
        key: key,
        name: name,
        version: 1,
        priceMonthly: monthly,
        priceYearly: yearly,
        features: Map<String, String>.of(features),
        limits: Map<String, int?>.of(limits),
      );

  final List<PlanDef> _plans = [];
  final Map<String, PlanDef> _drafts = {};
  final Map<String, List<PlanVersion>> _history = {};

  final List<AddonDef> _addons = [
    const AddonDef(key: 'signage', name: 'Digital signage', priceMonthly: 499, priceYearly: 4990, featureKeys: ['signage']),
    const AddonDef(key: 'ai_assistant', name: 'AI Assistant credits', priceMonthly: 799, priceYearly: 7990, featureKeys: ['ai_assistant']),
    const AddonDef(key: 'whatsapp_pack', name: 'WhatsApp pack (+5,000)', priceMonthly: 999, priceYearly: 9990),
    const AddonDef(key: 'screen_pack', name: 'Screen pack (+5)', priceMonthly: 499, priceYearly: 4990),
    const AddonDef(key: 'aggregators', name: 'Aggregators', priceMonthly: 999, priceYearly: 9990, featureKeys: ['aggregators']),
    const AddonDef(key: 'campaigns', name: 'Brand campaigns', priceMonthly: 1499, priceYearly: 14990, featureKeys: ['campaigns']),
  ];

  final List<PlatformFlag> _flags = [
    const PlatformFlag(
      key: 'qr_ordering.v2',
      description: 'QR ordering v2',
      stage: FlagStages.beta,
      killed: false,
      errorThresholdPct: 2,
      betaErrorPct: 0.4,
      betaNormalPct: 0.3,
      events24h: 1240,
    ),
    const PlatformFlag(
      key: 'printing.retry_v2',
      description: 'Print retry v2',
      stage: FlagStages.all,
      killed: false,
      errorThresholdPct: 2,
      betaErrorPct: 1.1,
      betaNormalPct: 0.3,
      events24h: 6800,
    ),
  ];

  void _requireEdit() {
    if (!canEdit) {
      throw const ApiError(status: 403, code: 'PLATFORM_FORBIDDEN', message: 'Only a Super Admin can do this.');
    }
  }

  @override
  Future<PlatformCatalog> catalog() async => PlatformCatalog(
        features: features,
        plans: List<PlanDef>.of(_plans),
        addons: List<AddonDef>.of(_addons),
      );

  @override
  Future<void> saveDraft(PlanDef plan) async {
    _requireEdit();
    _drafts[plan.key] = plan;
    log.add('draft:${plan.key}');
  }

  @override
  Future<int> publish(String key) async {
    _requireEdit();
    final draft = _drafts.remove(key);
    final i = _plans.indexWhere((p) => p.key == key);
    if (i < 0) throw const ApiError(status: 404, code: 'PLAN_NOT_FOUND', message: 'Plan not found.');
    final base = draft ?? _plans[i];
    final version = _plans[i].version + 1;
    _plans[i] = PlanDef(
      key: key,
      name: base.name,
      version: version,
      priceMonthly: base.priceMonthly,
      priceYearly: base.priceYearly,
      features: Map<String, String>.of(base.features),
      limits: Map<String, int?>.of(base.limits),
    );
    _history[key] = [
      ...?_history[key],
      PlanVersion(version: version, publishedAt: DateTime.now(), priceMonthly: base.priceMonthly, priceYearly: base.priceYearly),
    ];
    log.add('publish:$key');
    return version;
  }

  @override
  Future<List<PlanVersion>> versions(String key) async => List<PlanVersion>.of(_history[key] ?? const <PlanVersion>[]).reversed.toList();

  @override
  Future<void> saveAddon(AddonDef addon) async {
    _requireEdit();
    final i = _addons.indexWhere((a) => a.key == addon.key);
    if (i >= 0) _addons[i] = addon;
    log.add('addon:${addon.key}');
  }

  @override
  Future<List<PlatformFlag>> flags() async => List<PlatformFlag>.of(_flags);

  PlatformFlag _swap(String key, PlatformFlag Function(PlatformFlag) change) {
    final i = _flags.indexWhere((f) => f.key == key);
    if (i < 0) throw const ApiError(status: 404, code: 'FLAG_NOT_FOUND', message: 'Flag not found.');
    _flags[i] = change(_flags[i]);
    return _flags[i];
  }

  PlatformFlag _with(PlatformFlag f, {String? stage, bool? killed, String? reason}) => PlatformFlag(
        key: f.key,
        description: f.description,
        stage: stage ?? f.stage,
        killed: killed ?? f.killed,
        killedReason: killed == null ? f.killedReason : reason,
        errorThresholdPct: f.errorThresholdPct,
        betaErrorPct: f.betaErrorPct,
        betaNormalPct: f.betaNormalPct,
        events24h: f.events24h,
      );

  @override
  Future<void> setStage(String key, String stage) async {
    _requireEdit();
    _swap(key, (f) => _with(f, stage: stage));
    log.add('stage:$key:$stage');
  }

  @override
  Future<void> kill(String key, String reason) async {
    _requireEdit();
    if (reason.trim().isEmpty) {
      throw const ApiError(status: 400, code: 'REASON_REQUIRED', message: 'A reason is required.');
    }
    _swap(key, (f) => _with(f, stage: FlagStages.off, killed: true, reason: reason));
    log.add('kill:$key:$reason');
  }

  @override
  Future<void> unkill(String key) async {
    _requireEdit();
    _swap(key, (f) => _with(f, stage: FlagStages.internal, killed: false));
    log.add('unkill:$key');
  }
}
