import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'http_platform_repositories.dart';
import 'mock_platform_auth_repository.dart';
import 'mock_platform_plans_repository.dart';
import 'mock_platform_revenue_repository.dart';
import 'mock_platform_support_repository.dart';
import 'mock_platform_tenants_repository.dart';
import 'platform_dio.dart';
import 'platform_models.dart';
import 'platform_repositories.dart';
import 'platform_session_controller.dart';
import 'platform_session_store.dart';

/// "Now" for countdowns and relative times. Tests override it.
final platformClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Seconds between two polls of the live log tail (PLAN 2.8).
final platformLogPollProvider = Provider<Duration>((ref) => const Duration(seconds: 5));

/// The console's own storage (box `platform_session`). Tests override it with a memory store.
final platformSessionStoreProvider = Provider<PlatformSessionStore>((ref) => HivePlatformSessionStore());

/// The console's own Dio: platform tokens and `X-Platform-Trust`, never the venue session.
final platformDioProvider = Provider<Dio>((ref) => createPlatformDio(ref.watch(platformSessionStoreProvider)));

final platformAuthRepositoryProvider = Provider<PlatformAuthRepository>(
  (ref) => platformMockEnabled ? MockPlatformAuthRepository() : HttpPlatformAuthRepository(ref.watch(platformDioProvider)),
);

final platformTenantsRepositoryProvider = Provider<PlatformTenantsRepository>(
  (ref) => platformMockEnabled
      ? MockPlatformTenantsRepository(clock: ref.watch(platformClockProvider))
      : HttpPlatformTenantsRepository(ref.watch(platformDioProvider)),
);

final platformPlansRepositoryProvider = Provider<PlatformPlansRepository>(
  (ref) => platformMockEnabled ? MockPlatformPlansRepository() : HttpPlatformPlansRepository(ref.watch(platformDioProvider)),
);

final platformRevenueRepositoryProvider = Provider<PlatformRevenueRepository>(
  (ref) => platformMockEnabled
      ? MockPlatformRevenueRepository(clock: ref.watch(platformClockProvider))
      : HttpPlatformRevenueRepository(ref.watch(platformDioProvider)),
);

final platformSupportRepositoryProvider = Provider<PlatformSupportRepository>(
  (ref) => platformMockEnabled
      ? MockPlatformSupportRepository(clock: ref.watch(platformClockProvider))
      : HttpPlatformSupportRepository(ref.watch(platformDioProvider)),
);

final platformSessionProvider = StateNotifierProvider<PlatformSessionController, PlatformSessionState>(
  (ref) => PlatformSessionController(
    ref.watch(platformSessionStoreProvider),
    ref.watch(platformAuthRepositoryProvider),
  ),
);

// ---------------------------------------------------------------- data

/// Filters of the tenants list.
class TenantFilters {
  const TenantFilters({this.query = '', this.plan = '', this.status = ''});

  final String query;
  final String plan;
  final String status;

  TenantFilters copyWith({String? query, String? plan, String? status}) =>
      TenantFilters(query: query ?? this.query, plan: plan ?? this.plan, status: status ?? this.status);

  @override
  bool operator ==(Object other) =>
      other is TenantFilters && other.query == query && other.plan == plan && other.status == status;

  @override
  int get hashCode => Object.hash(query, plan, status);
}

final tenantFiltersProvider = StateProvider<TenantFilters>((ref) => const TenantFilters());

final platformTenantsProvider = FutureProvider.autoDispose<TenantList>((ref) {
  final f = ref.watch(tenantFiltersProvider);
  return ref.watch(platformTenantsRepositoryProvider).tenants(plan: f.plan, status: f.status, q: f.query);
});

final platformTenantDetailProvider = FutureProvider.autoDispose.family<TenantDetail, String>(
  (ref, id) => ref.watch(platformTenantsRepositoryProvider).tenant(id),
);

final platformPlanRequestsProvider = FutureProvider.autoDispose<List<PlanRequest>>(
  (ref) => ref.watch(platformTenantsRepositoryProvider).planRequests(),
);

final platformCatalogProvider = FutureProvider.autoDispose<PlatformCatalog>(
  (ref) => ref.watch(platformPlansRepositoryProvider).catalog(),
);

final platformFlagsProvider = FutureProvider.autoDispose<List<PlatformFlag>>(
  (ref) => ref.watch(platformPlansRepositoryProvider).flags(),
);

final platformRevenueProvider = FutureProvider.autoDispose<RevenueMetrics>(
  (ref) => ref.watch(platformRevenueRepositoryProvider).revenue(),
);

/// Status filter of the invoices list ('' = all).
final invoiceStatusFilterProvider = StateProvider<String>((ref) => '');

final platformInvoicesProvider = FutureProvider.autoDispose<List<PlatformInvoice>>(
  (ref) => ref.watch(platformRevenueRepositoryProvider).invoices(status: ref.watch(invoiceStatusFilterProvider)),
);

final supportOverviewProvider = FutureProvider.autoDispose<SupportOverview>(
  (ref) => ref.watch(platformSupportRepositoryProvider).overview(),
);

final supportTenantPanelProvider = FutureProvider.autoDispose.family<SupportTenantPanel, String>(
  (ref, id) => ref.watch(platformSupportRepositoryProvider).tenantPanel(id),
);

final supportTicketsProvider = FutureProvider.autoDispose<List<SupportTicketItem>>(
  (ref) => ref.watch(platformSupportRepositoryProvider).tickets(),
);

final supportSessionProvider = FutureProvider.autoDispose.family<SupportSessionDetail, String>(
  (ref, id) => ref.watch(platformSupportRepositoryProvider).session(id),
);
