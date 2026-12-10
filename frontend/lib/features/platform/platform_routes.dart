import 'package:go_router/go_router.dart';

import 'data/platform_session_controller.dart';
import 'presentation/plans/platform_plans_screen.dart';
import 'presentation/platform_shell.dart';
import 'presentation/platform_signin_screen.dart';
import 'presentation/revenue/platform_revenue_screen.dart';
import 'presentation/support/support_console_screen.dart';
import 'presentation/support/support_session_screen.dart';
import 'presentation/tenants/platform_tenants_screen.dart';

/// Every `/platform` page is outside the venue shell and must not trigger the venue sign-in redirect.
bool isPlatformPath(String path) => path == '/platform' || path.startsWith('/platform/');

/// The redirect of a `/platform` path, from the console's own session (never the venue session): signed-out
/// visitors go to `/platform/signin`, a signed-in staff member skips it. While the stored session is still being
/// read nothing redirects (the shell shows a spinner).
String? platformRedirect(String path, PlatformSessionState state) {
  if (!state.restored) return null;
  final signedIn = state.isSignedIn;
  if (path == '/platform' || path == '/platform/') {
    return signedIn ? '/platform/tenants' : '/platform/signin';
  }
  if (path == '/platform/signin') return signedIn ? '/platform/tenants' : null;
  return signedIn ? null : '/platform/signin';
}

/// The console's routes: the sign-in page, and the four tabs inside [PlatformShell].
List<RouteBase> platformRoutes() => [
      GoRoute(path: '/platform', redirect: (_, __) => '/platform/tenants'),
      GoRoute(path: '/platform/signin', builder: (_, __) => const PlatformSigninScreen()),
      ShellRoute(
        builder: (context, state, child) => PlatformShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/platform/tenants', builder: (_, __) => const PlatformTenantsScreen()),
          GoRoute(path: '/platform/plans', builder: (_, __) => const PlatformPlansScreen()),
          GoRoute(path: '/platform/revenue', builder: (_, __) => const PlatformRevenueScreen()),
          GoRoute(path: '/platform/support', builder: (_, __) => const SupportConsoleScreen()),
          GoRoute(
            path: '/platform/support/sessions/:id',
            builder: (_, state) => SupportSessionScreen(sessionId: state.pathParameters['id']!),
          ),
        ],
      ),
    ];
