import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_controller.dart';
import '../entitlements/entitlements_provider.dart';
import 'diagnostics_providers.dart';
import 'support_commands.dart';

/// Everything Phase 11 runs in the background while a person is signed in:
/// the entitlement map (with its Dio hook), the client error reporter and the
/// `support.command` listener. `PosApp` watches it once; tests never do.
final saasLifecycleProvider = Provider<void>((ref) {
  final signedIn = ref.watch(sessionProvider.select((s) => s.session != null));
  if (!signedIn) return;
  ref.watch(entitlementsProvider);
  ref.watch(entitlementsDioHookProvider);
  ref.watch(diagnosticsLifecycleProvider);
  ref.watch(supportCommandListenerProvider);
});
