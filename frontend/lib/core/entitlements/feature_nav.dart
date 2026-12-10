import '../auth/permission_keys.dart';
import '../auth/permissions.dart';
import '../auth/session.dart';
import '../shell/nav_registry.dart';
import 'entitlements_models.dart';

/// Nav item id to the feature key that gates it (PLAN 2.2 catalog). Items that
/// are not listed belong to the core `pos` feature and are never gated.
///
/// `ai` and `ai-assistant` are the ids S-H may register for `/ai`.
const navFeatureById = <String, String>{
  'kds': 'kds',
  'ready': 'kds',
  'guest-orders': 'qr_ordering',
  'queue': 'queue',
  'queue-settings': 'queue',
  'customers': 'crm',
  'reservation-settings': 'reservations',
  'inventory': 'inventory',
  'stock-count': 'inventory',
  'procurement': 'procurement',
  'supply': 'multi_outlet',
  'franchise': 'multi_outlet',
  'ho': 'multi_outlet',
  'online': 'online_ordering',
  'online-menu': 'online_ordering',
  'online-settings': 'online_ordering',
  'online-settlements': 'aggregators',
  'my-shifts': 'hr',
  'staff': 'hr',
  'hr-settings': 'hr',
  'accounting': 'accounting',
  'accounting-settings': 'accounting',
  'ai': 'ai_assistant',
  'ai-assistant': 'ai_assistant',
};

/// Routes that have no nav item of their own, or that must map differently
/// from the nav item that is their parent path.
const _extraRouteFeatures = <String, String>{
  '/menu/outlet-prices': 'multi_outlet',
  '/reservations': 'reservations',
  '/settings/guest-ordering': 'qr_ordering',
  '/ai': 'ai_assistant',
};

/// Feature key for nav item [id], or null for a core page.
String? featureForNavId(String id) => navFeatureById[id];

/// Feature key that gates [path], or null when the page is core. The longest
/// matching route wins, whether it comes from the nav registry or the extras.
String? featureForRoute(String path) {
  String? feature;
  var best = -1;
  bool matches(String route) => path == route || path.startsWith('$route/');
  for (final item in navItems) {
    if (matches(item.route) && item.route.length > best) {
      best = item.route.length;
      feature = navFeatureById[item.id];
    }
  }
  for (final entry in _extraRouteFeatures.entries) {
    if (matches(entry.key) && entry.key.length > best) {
      best = entry.key.length;
      feature = entry.value;
    }
  }
  return feature;
}

/// Admins are the people who may open Subscription.
bool isSubscriptionAdmin(Session? session) => canOf(session, Perm.subscriptionView);

/// The nav after entitlements: [items] to show, and the ids among them that are locked.
class NavEntitlementView {
  const NavEntitlementView({required this.items, this.lockedIds = const {}});

  final List<NavItem> items;
  final Set<String> lockedIds;
}

/// Hides features that are not in the plan for staff, and shows them locked
/// (with an "Upgrade" chip) for admins. A feature that is switched off at this
/// outlet disappears for everyone: admins turn it on in Subscription.
NavEntitlementView applyNavEntitlements({
  required List<NavItem> items,
  required Session? session,
  required Entitlements entitlements,
}) {
  final admin = isSubscriptionAdmin(session);
  final shown = <NavItem>[];
  final locked = <String>{};
  for (final item in items) {
    final feature = featureForNavId(item.id);
    if (feature == null || entitlements.allows(feature)) {
      shown.add(item);
      continue;
    }
    if (admin && entitlements.reasonFor(feature) == FeatureReasons.notInPlan) {
      shown.add(item);
      locked.add(item.id);
    }
  }
  return NavEntitlementView(items: shown, lockedIds: locked);
}

/// Where the router sends [path], or null to let it through.
///
/// - SUSPENDED: only Subscription (admins) or the locked page.
/// - A feature that is not allowed: the locked page for that feature.
String? entitlementRedirect(String path, Entitlements entitlements, {required bool admin}) {
  if (path == lockedRoute || path.startsWith('$lockedRoute/')) return null;
  if (entitlements.isSuspended) {
    if (path == subscriptionRoute || path.startsWith('$subscriptionRoute/')) return null;
    return admin ? subscriptionRoute : '$lockedRoute?reason=SUSPENDED';
  }
  final feature = featureForRoute(path);
  if (feature != null && !entitlements.allows(feature)) {
    final reason = entitlements.reasonFor(feature) ?? FeatureReasons.notInPlan;
    return '$lockedRoute?feature=$feature&reason=$reason';
  }
  return null;
}

const lockedRoute = '/locked';
const subscriptionRoute = '/settings/subscription';
const monitoringRoute = '/settings/monitoring';
