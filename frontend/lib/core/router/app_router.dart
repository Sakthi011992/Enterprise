import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/outlet_picker_screen.dart';
import '../../features/auth/presentation/pin_login_screen.dart';
import '../../features/auth/presentation/reset_password_screen.dart';
import '../../features/bill_share/presentation/public_bill_screen.dart';
import '../../features/branding/presentation/branding_screen.dart';
import '../../features/dev/component_gallery_screen.dart';
import '../../features/floor/presentation/floor_plan_screen.dart';
import '../../features/floor/presentation/floor_setup_screen.dart';
import '../../features/guest/presentation/guest_screen.dart';
import '../../features/devices/presentation/devices_screen.dart';
import '../../features/kiosk/presentation/kiosk_admin_screen.dart';
import '../../features/guest_requests/presentation/guest_orders_screen.dart';
import '../../features/hardware/presentation/hardware_screen.dart';
import '../../features/hr/presentation/me/my_shifts_screen.dart';
// phase 9 M-E: head office and outlet prices.
import '../../features/ho/presentation/ho_screen.dart';
import '../../features/menu/presentation/outlet_prices_screen.dart';
// phase 9 M-F: Supply and Franchise.
import '../../features/franchise/presentation/franchise_screen.dart';
import '../../features/supply/presentation/supply_screen.dart';
import '../../features/settings/presentation/guest_ordering_settings_screen.dart';
// phase 10 N-F: online orders board, channel menu, settlements and settings.
import '../../features/online/presentation/channel_menu_screen.dart';
import '../../features/online/presentation/online_board_screen.dart';
import '../../features/online/presentation/online_settings_screen.dart';
import '../../features/online/presentation/settlements_screen.dart';
// end phase 10 N-F
// phase 11 S-H
import '../../features/ai/presentation/ai_screen.dart';
// end phase 11 S-H
import '../../features/inventory/presentation/inventory_screen.dart';
import '../../features/inventory/presentation/stock_count_screen.dart';
import '../../features/inventory/presentation/stock_item_editor_screen.dart';
import '../../features/kiosk/presentation/kiosk_display_screen.dart';
// Phase 5 (Q-E): waiting-area monitor and public queue pages.
import '../../features/queue/presentation/monitor/monitor_screen.dart';
import '../../features/queue/presentation/public/public_join_screen.dart';
import '../../features/queue/presentation/public/public_status_screen.dart';
// Phase 6 (R-D): customers, loyalty tiers and the customer page.
import '../../features/crm/presentation/customer_detail_screen.dart';
import '../../features/crm/presentation/customers_screen.dart';
// Phase 7 (A-E): accounting and day close.
import '../../features/accounting/presentation/accounting_screen.dart';
// Phase 6 (R-E): reservations screens and the public booking pages.
import '../../features/reservations/presentation/public/public_booking_screen.dart';
import '../../features/reservations/presentation/public/public_booking_status_screen.dart';
// phase 10 N-G: public own ordering pages.
import '../../features/online_order/presentation/online_order_screen.dart';
import '../../features/online_order/presentation/online_order_tracking_screen.dart';
import '../../features/reservations/presentation/reservation_settings_screen.dart';
// Phase 7 (A-F): accounting settings.
import '../../features/accounting/presentation/accounting_settings_screen.dart';
// Phase 8 (H-D): Staff & shifts and HR settings.
import '../../features/hr/presentation/hr_settings_screen.dart';
import '../../features/hr/presentation/staff_screen.dart';
import '../../features/kds/presentation/kds_screen.dart';
import '../../features/kds/presentation/ready_to_serve_screen.dart';
import '../../features/menu/presentation/availability_screen.dart';
import '../../features/procurement/presentation/grn_screen.dart';
import '../../features/queue/presentation/queue_host_screen.dart';
import '../../features/queue/presentation/queue_settings_screen.dart';
import '../../features/procurement/presentation/procurement_screen.dart';
import '../../features/procurement/presentation/purchase_order_screen.dart';
import '../../features/procurement/presentation/reorder_screen.dart';
import '../../features/tabs/presentation/bar_tabs_screen.dart';
import '../../features/menu/presentation/categories_screen.dart';
import '../../features/menu/presentation/combos_screen.dart';
import '../../features/menu/presentation/modifier_groups_screen.dart';
import '../../features/menu/presentation/price_rules_screen.dart';
import '../../features/menu/presentation/product_editor_screen.dart';
import '../../features/localisation/presentation/localisation_screen.dart';
import '../../features/orders/presentation/orders_screen.dart';
import '../../features/pos/presentation/pay_screen.dart';
import '../../features/pos/presentation/pos_screen.dart';
import '../../features/outlets/presentation/outlets_screen.dart';
import '../../features/personas/presentation/personas_screen.dart';
import '../../features/products/presentation/products_screen.dart';
import '../../features/reports/presentation/dashboard_screen.dart';
import '../../features/reports/presentation/day_close_screen.dart';
import '../../features/settings/presentation/settings_home_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/tax/presentation/tax_settings_screen.dart';
import '../../features/themes/presentation/appearance_settings_page.dart';
import '../../features/themes/presentation/theme_editor_page.dart';
import '../../features/themes/presentation/themes_list_page.dart';
import '../../features/users/presentation/users_screen.dart';
// phase 11 S-G: entitlements, Subscription and Monitoring.
import '../../features/monitoring/presentation/monitoring_screen.dart';
import '../../features/subscription/presentation/subscription_screen.dart';
import '../entitlements/entitlements_provider.dart';
import '../entitlements/feature_nav.dart';
import '../entitlements/locked_feature_screen.dart';
// end phase 11 S-G
// phase 11 S-F: Platform console.
import '../../features/platform/data/platform_providers.dart';
import '../../features/platform/data/platform_session_controller.dart';
import '../../features/platform/platform_routes.dart';
// end phase 11 S-F
import '../auth/permission_keys.dart';
import '../auth/permissions.dart';
import '../auth/session_controller.dart';
import '../shell/app_shell.dart';
import '../shell/nav_registry.dart';
import 'not_found.dart';

/// Reachable without a session.
const _publicPaths = {'/login', '/forgot-password', '/reset-password', '/pin'};

/// Only useful when signed out; a signed-in user is sent to their home.
const _signedOutOnlyPaths = {'/login', '/select-outlet', '/pin'};

/// Old paths kept so bookmarks and links from before the shell still work.
const _legacyRedirects = {
  '/admin': '/dashboard',
  '/admin/appearance': '/settings/appearance',
  '/admin/appearance/themes': '/settings/appearance/themes',
  '/billing': '/pos',
};

/// The guest app's public path `/t/:qrToken`, exempt from the login redirect.
bool isGuestPath(String path) => RegExp(r'^/t/[^/]+/?$').hasMatch(path);

/// Phase 5 (Q-E) pages outside the staff shell and exempt from the login
/// redirect: the TV monitor `/queue/monitor` (device key), the public join
/// page `/q/:outletCode` and the public status page `/q/s/:publicToken`.
bool isQueuePublicPath(String path) =>
    RegExp(r'^/queue/monitor/?$').hasMatch(path) ||
    RegExp(r'^/q/s/[^/]+/?$').hasMatch(path) ||
    RegExp(r'^/q/[^/]+/?$').hasMatch(path);

/// Phase 6 (R-E) public booking pages, outside the shell and exempt from the
/// login redirect: `/book/:outletCode` and `/book/s/:publicToken`.
bool isBookingPublicPath(String path) =>
    RegExp(r'^/book/s/[^/]+/?$').hasMatch(path) || RegExp(r'^/book/[^/]+/?$').hasMatch(path);

// phase 10 N-G: public own-ordering pages, outside the shell and exempt from
// the login redirect: `/o/:outletCode` and `/o/s/:publicToken`.
bool isOrderPublicPath(String path) =>
    RegExp(r'^/o/s/[^/]+/?$').hasMatch(path) || RegExp(r'^/o/[^/]+/?$').hasMatch(path);

/// Guest bill page from the WhatsApp message (Dec 2026): `/bill/:publicToken`, no login.
bool isBillPublicPath(String path) => RegExp(r'^/bill/[^/]+/?$').hasMatch(path);

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.onDispose(refresh.dispose);
  ref.listen<SessionState>(sessionProvider, (_, __) => refresh.value++);
  // phase 11 S-G: a plan change, a mode change or an outlet toggle re-runs the redirect.
  ref.listen<String>(entitlementsProvider.select((e) => e.routingKey), (_, __) => refresh.value++);
  // phase 11 S-F: the Platform console has its own session; its changes re-run the redirect too.
  ref.listen<PlatformSessionState>(platformSessionProvider, (_, __) => refresh.value++);
  // end phase 11 S-F

  bool _isForbidden(String path) {
    final session = ref.read(sessionProvider).session;
    final item = navItemForPath(path);
    return item != null && !item.allows(session);
  }

  String? redirect(BuildContext context, GoRouterState state) {
    final path = state.matchedLocation;

    // QA B-2: an old or mangled link (`/Enterprise/t/abc`, a trailing slash)
    // opens the page it meant instead of "page not found".
    final rescued = rescueRoute(state.uri);
    if (rescued != null) return rescued;

    // Guest QR ordering (Phase 4): public, no staff login, outside the shell.
    if (isGuestPath(path)) return null;
    // Walk-in queue (Phase 5): TV monitor and public guest pages.
    if (isQueuePublicPath(path)) return null;
    // Table booking (Phase 6): public booking and status pages.
    if (isBookingPublicPath(path)) return null;
    // phase 10 N-G: own online ordering and tracking pages.
    if (isOrderPublicPath(path)) return null;
    if (isBillPublicPath(path)) return null;
    // phase 11 S-F: Platform console pages use their own session, not the venue one.
    if (isPlatformPath(path)) {
      final platform = ref.read(platformSessionProvider.notifier);
      platform.ensureRestored();
      return platformRedirect(path, ref.read(platformSessionProvider));
    }
    // end phase 11 S-F

    final legacy = _legacyRedirects[path];
    if (legacy != null) return legacy;
    if (path.startsWith('/admin/appearance/themes/')) {
      return '/settings/appearance/themes/${path.substring('/admin/appearance/themes/'.length)}';
    }

    final auth = ref.read(sessionProvider);
    final session = auth.session;

    if (session == null) {
      if (auth.pendingOutletChoice != null) {
        return path == '/select-outlet' ? null : '/select-outlet';
      }
      if (path == '/select-outlet') return '/login';
      return _publicPaths.contains(path) ? null : '/login';
    }

    // phase 9 M-E: "All outlets" opens head office instead of the persona's home.
    final home = ref.read(headOfficeProvider) && canOf(session, Perm.hoView)
        ? '/ho'
        : session.persona.homeRoute;
    if (_signedOutOnlyPaths.contains(path) || _isForbidden(path)) {
      // Avoid a redirect loop when the home route is itself not permitted.
      return path == home ? null : home;
    }
    // phase 11 S-G: locked features and a suspended subscription.
    final locked = entitlementRedirect(
      path,
      ref.read(entitlementsProvider),
      admin: isSubscriptionAdmin(session),
    );
    if (locked != null) return locked;
    return null;
  }

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: refresh,
    redirect: redirect,
    // QA B-2: an unknown page never shows an error; it moves on to the start page.
    errorBuilder: (_, state) => NotFoundRedirect(uri: state.uri),
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/forgot-password', builder: (_, __) => const ForgotPasswordScreen()),
      GoRoute(
        path: '/reset-password',
        builder: (_, state) => ResetPasswordScreen(token: state.uri.queryParameters['token']),
      ),
      GoRoute(path: '/select-outlet', builder: (_, __) => const OutletPickerScreen()),
      GoRoute(path: '/pin', builder: (_, __) => const PinLoginScreen()),
      // Guest QR table ordering: public, outside the shell (PLAN 2.8).
      GoRoute(
        path: '/t/:qrToken',
        builder: (_, state) => GuestScreen(qrToken: state.pathParameters['qrToken']!),
      ),
      // phase 11 S-F
      ...platformRoutes(),
      // end phase 11 S-F
      // Kiosk display: full screen, outside the shell.
      GoRoute(path: '/kiosk', builder: (_, __) => const KioskDisplayScreen()),
      // Walk-in queue (Phase 5, Q-E): public, outside the shell. `/queue/monitor`
      // is its own top-level route; the staff `/queue` lives in the shell and
      // GoRouter matches exact paths, so the two never collide.
      GoRoute(path: '/queue/monitor', builder: (_, __) => const QueueMonitorScreen()),
      GoRoute(
        path: '/q/s/:publicToken',
        builder: (_, state) => QueueStatusScreen(publicToken: state.pathParameters['publicToken']!),
      ),
      GoRoute(
        path: '/q/:outletCode',
        builder: (_, state) => QueueJoinScreen(outletCode: state.pathParameters['outletCode']!),
      ),
      // Table booking (Phase 6, R-E): public, outside the shell. Longer path first.
      GoRoute(
        path: '/book/s/:publicToken',
        builder: (_, state) =>
            PublicBookingStatusScreen(publicToken: state.pathParameters['publicToken']!),
      ),
      GoRoute(
        path: '/book/:outletCode',
        builder: (_, state) => PublicBookingScreen(outletCode: state.pathParameters['outletCode']!),
      ),
      GoRoute(
        path: '/bill/:publicToken',
        builder: (_, state) => PublicBillScreen(publicToken: state.pathParameters['publicToken']!),
      ),
      // phase 10 N-G: own online ordering, public, outside the shell. Longer path first.
      GoRoute(
        path: '/o/s/:publicToken',
        builder: (_, state) =>
            OnlineOrderTrackingScreen(publicToken: state.pathParameters['publicToken']!),
      ),
      GoRoute(
        path: '/o/:outletCode',
        builder: (_, state) => OnlineOrderScreen(outletCode: state.pathParameters['outletCode']!),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (_, __) => const DashboardScreen()),
          // Navigation option C: Settings home with every setting in 6 cards.
          GoRoute(path: '/settings', builder: (_, __) => const SettingsHomeScreen()),
          // phase 11 S-G
          GoRoute(
            path: '/locked',
            builder: (_, state) => LockedFeatureScreen(
              feature: state.uri.queryParameters['feature'],
              reason: state.uri.queryParameters['reason'],
            ),
          ),
          GoRoute(path: '/settings/subscription', builder: (_, __) => const SubscriptionScreen()),
          GoRoute(path: '/settings/monitoring', builder: (_, __) => const MonitoringScreen()),
          // end phase 11 S-G
          GoRoute(
            path: '/pos',
            builder: (_, state) => PosScreen(tableId: state.uri.queryParameters['tableId']),
          ),
          GoRoute(
            path: '/pos/:orderId',
            builder: (_, state) => PosScreen(orderId: state.pathParameters['orderId']),
          ),
          GoRoute(
            path: '/pos/:orderId/pay',
            builder: (_, state) => PayScreen(orderId: state.pathParameters['orderId']!),
          ),
          GoRoute(path: '/floor', builder: (_, __) => const FloorPlanScreen()),
          GoRoute(path: '/orders', builder: (_, __) => const OrdersScreen()),
          GoRoute(path: '/reports/day-close', builder: (_, __) => const DayCloseScreen()),
          GoRoute(path: '/menu', builder: (_, __) => const ProductsScreen()),
          GoRoute(path: '/menu/categories', builder: (_, __) => const CategoriesScreen()),
          GoRoute(
            path: '/menu/products/:id',
            builder: (_, state) =>
                ProductEditorScreen(productId: state.pathParameters['id']!),
          ),
          GoRoute(path: '/menu/modifiers', builder: (_, __) => const ModifierGroupsScreen()),
          GoRoute(path: '/menu/combos', builder: (_, __) => const CombosScreen()),
          GoRoute(path: '/menu/happy-hours', builder: (_, __) => const PriceRulesScreen()),
          GoRoute(path: '/tabs', builder: (_, __) => const BarTabsScreen()),
          GoRoute(
            path: '/kds',
            builder: (_, state) => KdsScreen(initialStation: state.uri.queryParameters['station']),
          ),
          GoRoute(path: '/service/ready', builder: (_, __) => const ReadyToServeScreen()),
          // Phase 4 (G-E): guest ordering staff routes.
          GoRoute(path: '/service/guest-orders', builder: (_, __) => const GuestOrdersScreen()),
          GoRoute(path: '/settings/guest-ordering', builder: (_, __) => const GuestOrderingSettingsScreen()),
          // Phase 5 (Q-D): walk-in queue host desk and settings.
          GoRoute(path: '/queue', builder: (_, __) => const QueueHostScreen()),
          GoRoute(path: '/settings/queue', builder: (_, __) => const QueueSettingsScreen()),
          // Phase 6 (R-D): customers & bookings and the customer page.
          GoRoute(
            path: '/customers',
            builder: (_, state) => CustomersScreen(
              initialTab: CustomersScreen.tabFromQuery(state.uri.queryParameters['tab']),
            ),
          ),
          GoRoute(
            path: '/customers/:id',
            builder: (_, state) => CustomerDetailScreen(customerId: state.pathParameters['id']!),
          ),
          // Phase 6 (R-E): reservations (the Reservations tab on its own) and settings.
          // /reservations is the Reservations tab of Customers & bookings (one screen, R-D + R-E).
          GoRoute(path: '/reservations', redirect: (_, __) => '/customers?tab=reservations'),
          GoRoute(
            path: '/settings/reservations',
            builder: (_, __) => const ReservationSettingsScreen(),
          ),
          // Phase 7 (A-E): accounting & day close; `?tab=` picks the first tab.
          GoRoute(
            path: '/accounting',
            // Day close moved to its own page; keep old links working.
            redirect: (_, state) =>
                state.uri.queryParameters['tab'] == 'day-close' ? '/reports/day-close' : null,
            builder: (_, state) => AccountingScreen(
              initialTab: AccountingScreen.tabFromQuery(state.uri.queryParameters['tab']),
            ),
          ),
          // Phase 7 (A-F): accounting settings.
          GoRoute(
            path: '/settings/accounting',
            builder: (_, __) => const AccountingSettingsScreen(),
          ),
          // Phase 8 (H-D): Staff & shifts (`?tab=` picks the first tab) and HR settings.
          GoRoute(
            path: '/staff',
            builder: (_, state) => StaffScreen(
              initialTab: StaffScreen.tabFromQuery(state.uri.queryParameters['tab']),
            ),
          ),
          GoRoute(path: '/settings/hr', builder: (_, __) => const HrSettingsScreen()),
          // phase 9 M-F: Supply (`?tab=` picks the first tab) and Franchise.
          GoRoute(
            path: '/supply',
            builder: (_, state) => SupplyScreen(
              initialTab: SupplyScreen.tabFromQuery(state.uri.queryParameters['tab']),
            ),
          ),
          GoRoute(
            path: '/franchise',
            builder: (_, state) => FranchiseScreen(
              initialTab: FranchiseScreen.tabFromQuery(state.uri.queryParameters['tab']),
            ),
          ),
          // end phase 9 M-F
          // phase 10 N-F
          GoRoute(path: '/online', builder: (_, __) => const OnlineBoardScreen()),
          GoRoute(path: '/online/menu', builder: (_, __) => const ChannelMenuScreen()),
          GoRoute(path: '/online/settlements', builder: (_, __) => const SettlementsScreen()),
          GoRoute(path: '/settings/online', builder: (_, __) => const OnlineSettingsScreen()),
          // end phase 10 N-F
          // phase 11 S-H
          GoRoute(path: '/ai', builder: (_, __) => const AiScreen()),
          // end phase 11 S-H
          GoRoute(path: '/menu/availability', builder: (_, __) => const AvailabilityScreen()),
          // phase 9 M-E
          GoRoute(path: '/ho', builder: (_, __) => const HoScreen()),
          GoRoute(path: '/menu/outlet-prices', builder: (_, __) => const OutletPricesScreen()),
          // end phase 9 M-E
          GoRoute(path: '/inventory', builder: (_, __) => const InventoryScreen()),
          GoRoute(
            path: '/inventory/items/:id',
            builder: (_, state) =>
                StockItemEditorScreen(itemId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/stock-count',
            builder: (_, state) =>
                StockCountScreen(initialCountId: state.uri.queryParameters['countId']),
          ),
          GoRoute(path: '/procurement', builder: (_, __) => const ProcurementScreen()),
          GoRoute(path: '/procurement/reorder', builder: (_, __) => const ReorderScreen()),
          GoRoute(
            path: '/procurement/po/:id',
            builder: (_, state) => PurchaseOrderScreen(poId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/procurement/grn/:id',
            builder: (_, state) => GrnScreen(
              grnId: state.pathParameters['id']!,
              poId: state.uri.queryParameters['poId'],
            ),
          ),
          // Phase 8 (H-E): the staff app.
          GoRoute(path: '/my-shifts', builder: (_, __) => const MyShiftsScreen()),
          GoRoute(path: '/users', builder: (_, __) => const UsersScreen()),
          GoRoute(path: '/settings/general', builder: (_, __) => const SettingsScreen()),
          GoRoute(path: '/settings/personas', builder: (_, __) => const PersonasScreen()),
          GoRoute(path: '/settings/outlets', builder: (_, __) => const OutletsScreen()),
          GoRoute(path: '/settings/devices', builder: (_, __) => const DevicesScreen()),
          GoRoute(path: '/settings/tax', builder: (_, __) => const TaxSettingsScreen()),
          GoRoute(path: '/settings/hardware', builder: (_, __) => const HardwareScreen()),
          GoRoute(path: '/settings/floor', builder: (_, __) => const FloorSetupScreen()),
          GoRoute(path: '/settings/branding', builder: (_, __) => const BrandingScreen()),
          GoRoute(
            path: '/settings/localisation',
            builder: (_, __) => const LocalisationScreen(),
          ),
          GoRoute(path: '/settings/kiosk', builder: (_, __) => const KioskAdminScreen()),
          GoRoute(
            path: '/settings/appearance',
            builder: (_, __) => const AppearanceSettingsPage(),
          ),
          GoRoute(
            path: '/settings/appearance/themes',
            builder: (_, __) => const ThemesListPage(),
          ),
          GoRoute(
            path: '/settings/appearance/themes/:id',
            builder: (_, state) => ThemeEditorPage(themeId: state.pathParameters['id']!),
          ),
          if (kDebugMode)
            GoRoute(path: '/dev/components', builder: (_, __) => const ComponentGalleryScreen()),
        ],
      ),
    ],
  );
});
