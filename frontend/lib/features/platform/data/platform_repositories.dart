import 'platform_models.dart';

/// `--dart-define=PLATFORM_MOCK=true` runs the Platform console on in-memory data.
const platformMockEnabled = bool.fromEnvironment('PLATFORM_MOCK');

/// Sign-in calls (PLAN 2.4). Dio errors come out as `ApiError` with the server `code`
/// (`TOTP_INVALID`, `TOO_MANY_ATTEMPTS`, `IP_NOT_ALLOWED`, `PLATFORM_FORBIDDEN`).
abstract interface class PlatformAuthRepository {
  /// POST /platform/auth/login
  Future<PlatformLoginResult> login(String email, String password);

  /// POST /platform/auth/verify
  Future<PlatformAuthResult> verify(String challenge, String code, {bool trustBrowser = false});

  /// POST /platform/auth/logout
  Future<void> logout(String? refreshToken);

  /// GET /platform/me
  Future<PlatformUser> me();
}

abstract interface class PlatformTenantsRepository {
  /// GET /platform/tenants
  Future<TenantList> tenants({String? plan, String? status, String? q});

  /// GET /platform/tenants/:id
  Future<TenantDetail> tenant(String id);

  /// POST /platform/tenants
  Future<NewTenantResult> createTenant(NewTenantInput input);

  /// PATCH /platform/tenants/:id/subscription
  Future<void> changeSubscription(String id, SubscriptionChange change);

  /// PUT /platform/tenants/:id/overrides
  Future<void> saveOverrides(
    String id, {
    required List<TenantFeatureOverride> features,
    required List<TenantLimitOverride> limits,
    required String reason,
  });

  /// PUT /platform/tenants/:id/flags. `enabled` null removes the tenant's own setting.
  Future<void> saveFlags(String id, {required Map<String, bool?> flags, required bool beta});

  /// POST /platform/tenants/:id/suspend
  Future<void> suspend(String id, String reason);

  /// POST /platform/tenants/:id/reactivate
  Future<void> reactivate(String id);

  /// GET /platform/plan-requests?status=PENDING
  Future<List<PlanRequest>> planRequests();

  /// POST /platform/plan-requests/:id/decide
  Future<void> decidePlanRequest(String id, {required bool approve, String? note});
}

abstract interface class PlatformPlansRepository {
  /// GET /platform/catalog
  Future<PlatformCatalog> catalog();

  /// PUT /platform/plans/:key/draft
  Future<void> saveDraft(PlanDef plan);

  /// POST /platform/plans/:key/publish. Returns the new version number.
  Future<int> publish(String key);

  /// GET /platform/plans/:key/versions
  Future<List<PlanVersion>> versions(String key);

  /// PUT /platform/addons/:key
  Future<void> saveAddon(AddonDef addon);

  /// GET /platform/flags
  Future<List<PlatformFlag>> flags();

  /// POST /platform/flags/:key/stage
  Future<void> setStage(String key, String stage);

  /// POST /platform/flags/:key/kill. The reason is required.
  Future<void> kill(String key, String reason);

  /// POST /platform/flags/:key/unkill
  Future<void> unkill(String key);
}

abstract interface class PlatformRevenueRepository {
  /// GET /platform/metrics/revenue?months=
  Future<RevenueMetrics> revenue({int months = 12});

  /// GET /platform/invoices?status=&tenantId=
  Future<List<PlatformInvoice>> invoices({String? status, String? tenantId});

  /// POST /platform/invoices/:id/payment. `paidAt` is yyyy-MM-dd, `method` BANK, UPI, CHEQUE or OTHER.
  Future<void> recordPayment(String id, {required String paidAt, required String method, required String reference});

  /// GET /platform/invoices/:id/pdf
  Future<PlatformFile> invoicePdf(String id);
}

abstract interface class PlatformSupportRepository {
  /// GET /platform/support/overview
  Future<SupportOverview> overview();

  /// GET /platform/support/tenants/:id
  Future<SupportTenantPanel> tenantPanel(String tenantId);

  /// GET /platform/support/tenants/:id/logs. A 403 `CONSENT_REQUIRED` means the tenant's level is too low.
  Future<List<LogLine>> logs(String tenantId, {String? severity, String? deviceId, DateTime? after});

  /// GET /platform/support/tickets
  Future<List<SupportTicketItem>> tickets();

  /// POST /platform/support/sessions. Returns the new session id.
  Future<String> requestSession(SessionRequest request);

  /// GET /platform/support/sessions/:id
  Future<SupportSessionDetail> session(String id);

  /// POST /platform/support/sessions/:id/actions
  Future<void> runAction(String sessionId, String action, {String? target});

  /// POST /platform/support/sessions/:id/end
  Future<void> endSession(String sessionId);

  /// POST /platform/support/tickets/:id/notes
  Future<void> addNote(String ticketId, String body);

  /// POST /platform/support/tickets/:id/close
  Future<void> closeTicket(String ticketId, {required String resolution, required String customerMessage});
}
