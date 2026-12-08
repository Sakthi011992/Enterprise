import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth/session_controller.dart';
import '../entitlements/entitlements_provider.dart';
import '../realtime/realtime_client.dart';
import '../router/app_router.dart';
import 'diagnostics_event.dart';
import 'diagnostics_providers.dart';

/// Realtime event a platform support agent triggers during a live session.
const supportCommandEvent = 'support.command';

/// Actions of `support.command` `{ sessionId, action, deviceId, target }`.
abstract final class SupportActions {
  static const refreshConfig = 'REFRESH_CONFIG';
  static const clearPrintQueue = 'CLEAR_PRINT_QUEUE';
  static const restartApp = 'RESTART_APP';
  static const verboseLogs = 'VERBOSE_LOGS';
}

/// Reloads the app: the browser tab on the web, the home screen elsewhere.
/// Tests override it with a recorder.
final restartAppProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    if (kIsWeb) {
      await launchUrl(Uri.base, webOnlyWindowName: '_self');
      return;
    }
    // No splash route exists: /login sends a signed-in user to their home, which rebuilds the shell.
    ref.read(routerProvider).go('/login');
  };
});

/// Clears the local print queue. The app has no print queue of its own (the print agent
/// holds it), so the default reports "unsupported". Tests and a future print-queue API override it.
final clearPrintQueueProvider = Provider<Future<bool> Function()>((ref) {
  return () async => false;
});

/// Runs one command. Returns true when it was handled. Commands for another
/// device are ignored; commands without a device target run on every device of the outlet.
Future<bool> handleSupportCommand(Ref ref, Map<String, dynamic> payload) async {
  final action = payload['action'];
  if (action is! String) return false;
  final target = payload['deviceId'];
  final own = ref.read(ownDeviceIdProvider);
  if (target is String && target.isNotEmpty && own != null && target != own) return false;

  switch (action) {
    case SupportActions.refreshConfig:
      await ref.read(entitlementsProvider.notifier).refresh();
      await ref.read(sessionProvider.notifier).refreshMe();
      return true;
    case SupportActions.restartApp:
      await ref.read(restartAppProvider)();
      return true;
    case SupportActions.clearPrintQueue:
      final cleared = await ref.read(clearPrintQueueProvider)();
      if (!cleared) {
        ref.read(diagnosticsReporterProvider).report(
              severity: DiagSeverity.warn,
              code: 'COMMAND_UNSUPPORTED',
              message: 'CLEAR_PRINT_QUEUE is not supported on this device',
            );
      }
      return cleared;
    case SupportActions.verboseLogs:
      // The server opened a one-hour FULL window: pick it up now.
      await ref.read(diagnosticsReporterProvider).refreshConsent();
      return true;
    default:
      return false;
  }
}

/// Listens to `support.command` on the realtime client and runs each command.
/// Watched by `saasLifecycleProvider` while signed in.
final supportCommandListenerProvider = Provider<void>((ref) {
  final client = ref.watch(realtimeClientProvider);
  final sub = client.on(supportCommandEvent).listen((event) {
    handleSupportCommand(ref, event.payload).catchError((_) => false);
  });
  ref.onDispose(sub.cancel);
});
