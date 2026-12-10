import '../../../core/auth/api_error.dart';
import 'subscription_models.dart';
import 'subscription_repository.dart';

/// In-memory Subscription data: Hop House on Growth (the Phase 11 exit-test tenant).
class MockSubscriptionRepository implements SubscriptionRepository {
  MockSubscriptionRepository({SubscriptionView? view, List<SaasInvoiceRow>? invoices})
      : view = view ?? demoSubscription(),
        invoiceRows = invoices ?? demoInvoices();

  static final MockSubscriptionRepository shared = MockSubscriptionRepository();

  SubscriptionView view;
  List<SaasInvoiceRow> invoiceRows;

  /// Every request sent, newest last.
  final List<PlanRequestInput> requests = [];

  /// Every outlet toggle sent as `outletId:featureKey:enabled`.
  final List<String> toggles = [];

  int exports = 0;
  int pdfs = 0;

  /// Features that need another feature: turning the needed one off is refused while a dependent is on.
  static const dependencies = {'procurement': 'inventory', 'online_ordering': 'qr_ordering'};

  @override
  Future<SubscriptionView> subscription({String? outletId}) async => view;

  @override
  Future<void> setOutletFeature({required String outletId, required String featureKey, required bool enabled}) async {
    if (!enabled) {
      final dependents = [
        for (final f in view.features)
          if (dependencies[f.key] == featureKey && f.outletEnabled) f.name,
      ];
      if (dependents.isNotEmpty) {
        throw ApiError(
          status: 409,
          code: 'FEATURE_DEPENDENCY',
          message: 'Other features need this one.',
          details: {'dependents': dependents},
        );
      }
    }
    toggles.add('$outletId:$featureKey:$enabled');
    view = view.withFeature(featureKey, enabled);
  }

  @override
  Future<void> request(PlanRequestInput input) async {
    requests.add(input);
    view = SubscriptionView(
      plan: view.plan,
      plans: view.plans,
      features: view.features,
      usage: view.usage,
      addons: view.addons,
      pendingRequests: view.pendingRequests + 1,
    );
  }

  @override
  Future<List<SaasInvoiceRow>> invoices() async => invoiceRows;

  @override
  Future<List<int>> invoicePdf(String id) async {
    pdfs++;
    return const [37, 80, 68, 70];
  }

  @override
  Future<void> startExport() async {
    exports++;
  }
}

SubscriptionView demoSubscription() => const SubscriptionView(
      plan: CurrentPlan(
        key: 'growth',
        name: 'Growth',
        cycle: BillingCycles.monthly,
        price: '2999.00',
        renewsOn: '2026-12-31',
        status: 'TRIAL',
        trialEndsAt: '2026-12-17',
      ),
      plans: [
        PlanOption(
          key: 'starter',
          name: 'Starter',
          priceMonthly: '1499.00',
          priceYearly: '14990.00',
          limits: {'outlets': 1, 'users': 5, 'screens': 2},
        ),
        PlanOption(
          key: 'growth',
          name: 'Growth',
          priceMonthly: '2999.00',
          priceYearly: '29990.00',
          limits: {'outlets': 1, 'users': 15, 'screens': 5},
        ),
        PlanOption(
          key: 'pro',
          name: 'Pro',
          priceMonthly: '5999.00',
          priceYearly: '59990.00',
          limits: {'outlets': 3, 'users': 50, 'screens': 20},
        ),
        PlanOption(key: 'enterprise', name: 'Enterprise', limits: {'outlets': null, 'users': null, 'screens': null}),
      ],
      features: [
        FeatureRow(key: 'pos', name: 'POS, tables, bar tabs, happy hours', includedIn: 'All plans'),
        FeatureRow(key: 'kds', name: 'Kitchen & bar display', includedIn: 'All plans', needs: ['POS']),
        FeatureRow(key: 'inventory', name: 'Inventory & liquor variance', includedIn: 'Growth +'),
        FeatureRow(key: 'procurement', name: 'Vendors, POs, GRNs', includedIn: 'Growth +', needs: ['Inventory']),
        FeatureRow(key: 'queue', name: 'Walk-in queue + WhatsApp', includedIn: 'Growth +'),
        FeatureRow(
          key: 'signage',
          name: 'Digital signage + Display Control',
          includedIn: 'Add-on on Growth',
          status: FeatureStatuses.addonActive,
        ),
        FeatureRow(
          key: 'accounting',
          name: 'Accounting',
          includedIn: 'Pro +',
          status: FeatureStatuses.notInPlan,
          outletEnabled: false,
        ),
        FeatureRow(key: 'hr', name: 'Staff & HR', includedIn: 'Pro +', status: FeatureStatuses.notInPlan, outletEnabled: false),
      ],
      usage: [
        UsageRow(key: 'users', used: 12, limit: 15),
        UsageRow(key: 'screens', used: 5, limit: 5),
        UsageRow(key: 'whatsapp_messages', used: 3420, limit: 5000),
        UsageRow(key: 'ai_credits', used: 0, limit: 0),
        UsageRow(key: 'storage_gb', used: 2, limit: 10),
      ],
      addons: [
        AddonRow(key: 'signage', name: 'Digital signage', active: true, quantity: 1, price: '499.00'),
        AddonRow(key: 'ai_assistant', name: 'AI Assistant', price: '799.00'),
        AddonRow(key: 'screen_pack', name: 'Screen pack (+5)', price: '499.00'),
      ],
    );

List<SaasInvoiceRow> demoInvoices() => const [
      SaasInvoiceRow(
        id: 'inv-1',
        number: 'SAAS/2026-27/0001',
        status: 'PAID',
        total: '3538.82',
        periodStart: '2026-11-10',
        periodEnd: '2026-12-09',
        dueAt: '2026-11-17',
      ),
    ];
