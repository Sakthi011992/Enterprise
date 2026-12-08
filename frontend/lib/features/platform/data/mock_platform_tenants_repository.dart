import '../../../core/auth/api_error.dart';
import 'platform_models.dart';
import 'platform_repositories.dart';

class _MockTenant {
  _MockTenant({
    required this.id,
    required this.name,
    required this.city,
    required this.planKey,
    required this.planName,
    this.planVersion = 1,
    this.addons = const [],
    this.outlets = 1,
    this.mrr,
    this.health = TenantHealth.ok,
    this.healthText = 'OK',
    this.status = TenantStatuses.active,
    this.trialDaysLeft,
    required this.lastActiveAt,
    this.cycle = 'MONTHLY',
    this.consentLevel = 'STANDARD',
    List<TenantFeatureOverride>? featureOverrides,
    List<TenantLimitOverride>? limitOverrides,
    List<TenantFlag>? flags,
    this.beta = false,
  })  : featureOverrides = featureOverrides ?? <TenantFeatureOverride>[],
        limitOverrides = limitOverrides ?? <TenantLimitOverride>[],
        flags = flags ?? <TenantFlag>[];

  final String id;
  String name;
  String city;
  String planKey;
  String planName;
  int planVersion;
  List<String> addons;
  int outlets;
  num? mrr;
  String health;
  String healthText;
  String status;
  int? trialDaysLeft;
  DateTime lastActiveAt;
  String cycle;
  String consentLevel;
  List<TenantFeatureOverride> featureOverrides;
  List<TenantLimitOverride> limitOverrides;
  List<TenantFlag> flags;
  bool beta;

  TenantRow toRow() => TenantRow(
        id: id,
        name: name,
        city: city,
        planKey: planKey,
        planName: planName,
        planVersion: planVersion,
        addons: addons,
        outlets: outlets,
        mrr: mrr,
        health: health,
        healthText: healthText,
        status: status,
        trialDaysLeft: trialDaysLeft,
        lastActiveAt: lastActiveAt,
      );
}

/// In-memory tenants for `PLATFORM_MOCK=true` and the tests. The five tenants of `PlatformTenants.dc.html`.
class MockPlatformTenantsRepository implements PlatformTenantsRepository {
  MockPlatformTenantsRepository({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    final now = _clock();
    _tenants.addAll([
      _MockTenant(
        id: 'ten-1',
        name: 'Your Venue',
        city: 'Bengaluru',
        planKey: 'growth',
        planName: 'Growth',
        addons: ['signage', 'ai_assistant'],
        mrr: 4497,
        health: TenantHealth.issues,
        healthText: '1 issue',
        lastActiveAt: now,
        cycle: 'YEARLY',
        featureOverrides: [
          TenantFeatureOverride(featureKey: 'campaigns', enabled: true, until: DateTime(2026, 12, 31), reason: 'Pilot'),
        ],
        limitOverrides: [const TenantLimitOverride(key: 'screens', value: 5)],
        flags: [
          const TenantFlag(flagKey: 'qr_ordering.v2', description: 'QR ordering v2', enabled: false),
        ],
      ),
      _MockTenant(
        id: 'ten-2',
        name: 'Hop House',
        city: 'Pune',
        planKey: 'pro',
        planName: 'Pro',
        outlets: 2,
        mrr: 5999,
        health: TenantHealth.incident,
        healthText: 'Payments failing',
        lastActiveAt: now,
        consentLevel: 'STANDARD',
        flags: [
          const TenantFlag(flagKey: 'qr_ordering.v2', description: 'QR ordering v2', enabled: null),
        ],
      ),
      _MockTenant(
        id: 'ten-3',
        name: 'Urban Tap',
        city: 'Mumbai',
        planKey: 'growth',
        planName: 'Growth',
        mrr: 2999,
        status: TenantStatuses.pastDue,
        healthText: 'OK',
        lastActiveAt: now.subtract(const Duration(hours: 2)),
        consentLevel: 'ERRORS_ONLY',
      ),
      _MockTenant(
        id: 'ten-4',
        name: 'The Brew Lab',
        city: 'Chennai',
        planKey: 'pro',
        planName: 'Pro',
        status: TenantStatuses.trial,
        trialDaysLeft: 9,
        lastActiveAt: now.subtract(const Duration(days: 1)),
        beta: true,
      ),
      _MockTenant(
        id: 'ten-5',
        name: 'Coastline Bars',
        city: 'Goa',
        planKey: 'enterprise',
        planName: 'Enterprise',
        outlets: 7,
        mrr: 42000,
        lastActiveAt: now,
        consentLevel: 'FULL_DIAGNOSTIC',
        beta: true,
      ),
    ]);
  }

  final DateTime Function() _clock;
  final List<_MockTenant> _tenants = [];
  final List<PlanRequest> _requests = [
    const PlanRequest(
      id: 'pr-1',
      tenantId: 'ten-3',
      tenantName: 'Urban Tap',
      kind: 'UPGRADE',
      planKey: 'pro',
      cycle: 'MONTHLY',
      note: 'We want Accounting for the audit.',
    ),
  ];
  int _seq = 10;

  /// Calls made, for tests: `suspend:ten-3:reason`, `subscription:ten-1:pro`, `overrides:ten-1`, ...
  final List<String> log = [];

  _MockTenant _find(String id) {
    for (final t in _tenants) {
      if (t.id == id) return t;
    }
    throw const ApiError(status: 404, code: 'TENANT_NOT_FOUND', message: 'Tenant not found.');
  }

  static const _planNames = {
    'starter': 'Starter',
    'growth': 'Growth',
    'pro': 'Pro',
    'enterprise': 'Enterprise',
  };

  @override
  Future<TenantList> tenants({String? plan, String? status, String? q}) async {
    final needle = (q ?? '').trim().toLowerCase();
    final rows = [
      for (final t in _tenants)
        if ((plan == null || plan.isEmpty || t.planKey == plan) &&
            (status == null || status.isEmpty || t.status == status) &&
            (needle.isEmpty || t.name.toLowerCase().contains(needle) || t.city.toLowerCase().contains(needle)))
          t.toRow(),
    ];
    return TenantList(rows: rows, count: rows.length);
  }

  @override
  Future<TenantDetail> tenant(String id) async {
    final t = _find(id);
    final now = _clock();
    return TenantDetail(
      row: t.toRow(),
      cycle: t.cycle,
      renewsOn: DateTime(now.year + (t.cycle == 'YEARLY' ? 1 : 0), now.month + (t.cycle == 'YEARLY' ? 0 : 1), 1),
      trialEndsAt: t.trialDaysLeft == null ? null : now.add(Duration(days: t.trialDaysLeft!)),
      addons: [for (final a in t.addons) TenantAddon(key: a)],
      featureOverrides: List<TenantFeatureOverride>.of(t.featureOverrides),
      limitOverrides: List<TenantLimitOverride>.of(t.limitOverrides),
      flags: List<TenantFlag>.of(t.flags),
      beta: t.beta,
      consentLevel: t.consentLevel,
      invoices: const [],
      usage: const [
        TenantUsage(key: 'users', used: 11, limit: 15),
        TenantUsage(key: 'screens', used: 4, limit: 5),
        TenantUsage(key: 'whatsapp_messages', used: 2310, limit: 5000),
      ],
      since: DateTime(2026, 6, 1),
    );
  }

  @override
  Future<NewTenantResult> createTenant(NewTenantInput input) async {
    final id = 'ten-${++_seq}';
    _tenants.add(_MockTenant(
      id: id,
      name: input.name,
      city: input.city,
      planKey: input.planKey,
      planName: _planNames[input.planKey] ?? input.planKey,
      status: input.trialDays > 0 ? TenantStatuses.trial : TenantStatuses.active,
      trialDaysLeft: input.trialDays > 0 ? input.trialDays : null,
      lastActiveAt: _clock(),
      cycle: input.cycle,
      consentLevel: 'ERRORS_ONLY',
    ));
    log.add('create:$id:${input.name}');
    return NewTenantResult(tenantId: id, inviteUrl: 'https://app.example.test/reset-password?token=invite-$id');
  }

  @override
  Future<void> changeSubscription(String id, SubscriptionChange change) async {
    final t = _find(id);
    final plan = change.planKey;
    if (plan != null) {
      t.planKey = plan;
      t.planName = _planNames[plan] ?? plan;
    }
    final cycle = change.cycle;
    if (cycle != null) t.cycle = cycle;
    final addons = change.addons;
    if (addons != null) t.addons = [for (final a in addons) a.key];
    log.add('subscription:$id:${plan ?? '-'}:${change.effective}');
  }

  @override
  Future<void> saveOverrides(
    String id, {
    required List<TenantFeatureOverride> features,
    required List<TenantLimitOverride> limits,
    required String reason,
  }) async {
    final t = _find(id);
    t.featureOverrides = List<TenantFeatureOverride>.of(features);
    t.limitOverrides = List<TenantLimitOverride>.of(limits);
    log.add('overrides:$id:$reason');
  }

  @override
  Future<void> saveFlags(String id, {required Map<String, bool?> flags, required bool beta}) async {
    final t = _find(id);
    t.flags = [
      for (final f in t.flags)
        TenantFlag(flagKey: f.flagKey, description: f.description, enabled: flags.containsKey(f.flagKey) ? flags[f.flagKey] : f.enabled),
    ];
    t.beta = beta;
    log.add('flags:$id:$beta');
  }

  @override
  Future<void> suspend(String id, String reason) async {
    if (reason.trim().isEmpty) {
      throw const ApiError(status: 400, code: 'REASON_REQUIRED', message: 'A reason is required.');
    }
    final t = _find(id);
    t.status = TenantStatuses.suspended;
    log.add('suspend:$id:$reason');
  }

  @override
  Future<void> reactivate(String id) async {
    final t = _find(id);
    t.status = TenantStatuses.active;
    log.add('reactivate:$id');
  }

  @override
  Future<List<PlanRequest>> planRequests() async => List<PlanRequest>.of(_requests);

  @override
  Future<void> decidePlanRequest(String id, {required bool approve, String? note}) async {
    PlanRequest? found;
    for (final r in _requests) {
      if (r.id == id) found = r;
    }
    if (found == null) return;
    _requests.removeWhere((r) => r.id == id);
    if (approve && found.planKey != null) {
      final t = _find(found.tenantId);
      t.planKey = found.planKey!;
      t.planName = _planNames[found.planKey] ?? found.planKey!;
    }
    log.add('decide:$id:${approve ? 'approve' : 'reject'}');
  }
}
