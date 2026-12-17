import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_controller.dart';
import 'theme_providers.dart';

/// Re-pulls the assigned theme after sign-in and whenever the app comes back
/// to the foreground.
///
/// Without this the theme is fetched once, at launch. On a sleeping server (the
/// free hosted demo takes about a minute to wake) that first request times out,
/// and a theme an admin assigned later never reaches the device until the app
/// is killed and reopened.
final themeAutoRefreshProvider = Provider<void>((ref) {
  void refresh() => ref.read(themeControllerProvider.notifier).refreshUnlessPreviewing();

  final lifecycle = AppLifecycleListener(onResume: refresh);
  ref.onDispose(lifecycle.dispose);

  ref.listen<bool>(
    sessionProvider.select((s) => s.session != null),
    (wasSignedIn, signedIn) {
      if (signedIn && wasSignedIn != true) refresh();
    },
  );
});
