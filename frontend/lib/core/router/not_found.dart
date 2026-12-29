// Never show "page not found" (QA B-2, Dec 2026).
// `rescueRoute` turns a mangled or old link into the page it meant (a table QR
// link with the repository name inside the route, a trailing slash, …), and
// `NotFoundRedirect` is the router's error page: it moves on at once instead of
// showing an error.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Public pages a guest reaches from a link we sent: table QR, queue and
/// booking status, online order tracking, a shared bill, password reset. At most one stray
/// segment may come first (the repository name, `index.html`), so staff routes
/// are never mistaken for these.
final _publicRoutes = [
  RegExp(r'^(?:/[^/]+)?(/(?:t|q/s|book/s|o/s|bill)/[^/]+)$'),
  RegExp(r'^(?:/[^/]+)?(/(?:q|book|o)/[^/]+)$'),
  RegExp(r'^(?:/[^/]+)?(/(?:reset-password|forgot-password))$'),
];

/// The route a mangled link most likely meant, or null when [uri] is fine as
/// it is (or has nothing worth saving).
///
/// Examples:
/// - `/Enterprise/t/abc`     → `/t/abc`  (repository name pasted into the route)
/// - `/index.html/q/s/p1`    → `/q/s/p1`
/// - `/t/abc/`               → `/t/abc`  (trailing slash)
/// - `/t/abc`                → null      (already right)
/// - `/Enterprise/reset-password?token=x` → `/reset-password?token=x`
String? rescueRoute(Uri uri) {
  var path = uri.path;
  if (path.length > 1) path = path.replaceAll(RegExp(r'/+$'), '');
  if (path.isEmpty) path = '/';
  var found = path;
  for (final re in _publicRoutes) {
    final m = re.firstMatch(path);
    if (m != null) {
      found = m.group(1)!;
      break;
    }
  }
  if (found == uri.path) return null;
  return uri.hasQuery ? '$found?${uri.query}' : found;
}

/// The router's error page. It never shows an error: it opens the page the
/// link meant, or the start page (sign-in, which sends a signed-in user on to
/// their home screen).
class NotFoundRedirect extends StatefulWidget {
  const NotFoundRedirect({super.key, required this.uri});

  final Uri uri;

  @override
  State<NotFoundRedirect> createState() => _NotFoundRedirectState();
}

class _NotFoundRedirectState extends State<NotFoundRedirect> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.go(rescueRoute(widget.uri) ?? '/login');
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Opening…'),
          ],
        ),
      ),
    );
  }
}
