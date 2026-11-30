import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/core/providers.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/queue/data/mock_queue_repository.dart';
import 'package:pos_billing/features/queue/data/queue_providers.dart';
import 'package:pos_billing/features/queue/data/queue_repository.dart';
import 'package:pos_billing/l10n/app_localizations.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';

/// Host session: EDIT on the queue, VIEW on settings (override with [permissions]).
Session queueSession({Map<String, PermissionGrant>? permissions}) => testSession(
      persona: 'captain',
      permissions: permissions ??
          {
            Perm.guestsQueue: grant(AccessLevel.edit),
            Perm.adminSettings: grant(AccessLevel.edit),
          },
    );

/// The app theme, English strings from the real ARB layer, and the mock queue
/// repository. Live sync (socket and polling) is switched off.
Widget queueTestApp({
  required Widget child,
  required QueueRepository repo,
  Session? session,
}) {
  final s = session ?? queueSession();
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore(s)),
      queueRepositoryProvider.overrideWithValue(repo),
      queueLiveProvider.overrideWith((ref) {}),
    ],
    child: TokenTheme(
      tokens: testTokens.forBrightness(Brightness.light),
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.from(testTokens.light, Brightness.light),
        home: child,
      ),
    ),
  );
}

/// Sets the test surface size and clears it afterwards.
void useSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

MockQueueRepository demoQueue() => MockQueueRepository();
