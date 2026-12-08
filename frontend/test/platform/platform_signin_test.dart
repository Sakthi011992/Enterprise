import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/platform/data/mock_platform_auth_repository.dart';
import 'package:pos_billing/features/platform/data/platform_session_store.dart';
import 'package:pos_billing/features/platform/platform_routes.dart';
import 'package:pos_billing/features/platform/data/platform_session_controller.dart';
import 'package:pos_billing/features/platform/data/platform_models.dart';
import 'package:pos_billing/features/platform/presentation/platform_signin_screen.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'platform_test_helpers.dart';

void main() {
  testWidgets('step 1 refuses a wrong password and stays on step 1', (tester) async {
    pltSurface(tester);
    await tester.pumpWidget(pltTestApp(child: const PlatformSigninScreen(), mocks: PltMocks(), user: null));
    await pltLoad(tester);

    await typeKey(tester, 'plt-email', 'superadmin@platform.local');
    await typeKey(tester, 'plt-password', 'wrong');
    await tapKey(tester, 'plt-continue');

    expect(find.byKey(const ValueKey('plt-signin-error')), findsOneWidget);
    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(find.byKey(const ValueKey('plt-step-2')), findsNothing);
    await pltUnmount(tester);
  });

  testWidgets('two steps: enrol with QR and secret, wrong code, then the right code signs in and trusts', (tester) async {
    pltSurface(tester);
    final store = MemoryPlatformSessionStore();
    await tester.pumpWidget(pltTestApp(child: const PlatformSigninScreen(), mocks: PltMocks(), user: null, store: store));
    await pltLoad(tester);

    expect(find.byKey(const ValueKey('plt-step-1')), findsOneWidget);
    await typeKey(tester, 'plt-email', 'superadmin@platform.local');
    await typeKey(tester, 'plt-password', 'Platform@123');
    await tapKey(tester, 'plt-continue');

    // Step 2 with the enrolment: QR and the secret as selectable text.
    expect(find.byKey(const ValueKey('plt-step-2')), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    final secret = tester.widget<SelectableText>(find.byKey(const ValueKey('plt-enrol-secret')));
    expect(secret.data, MockPlatformAuthRepository.secret);

    // A wrong code shows the design's message and keeps step 2.
    await typeKey(tester, 'plt-code', '000000');
    await tapKey(tester, 'plt-verify');
    expect(find.byKey(const ValueKey('plt-code-error')), findsOneWidget);
    expect(find.textContaining("That code didn't work"), findsOneWidget);
    expect(pltSessionOf(tester).isSignedIn, isFalse);

    // A short code is refused before it is sent.
    await typeKey(tester, 'plt-code', '12');
    await tapKey(tester, 'plt-verify');
    expect(find.textContaining('6-digit code'), findsWidgets);
    expect(pltSessionOf(tester).isSignedIn, isFalse);

    // The right code, trusting the browser.
    await typeKey(tester, 'plt-code', MockPlatformAuthRepository.validCode);
    await tapKey(tester, 'plt-trust');
    await tapKey(tester, 'plt-verify');
    final state = pltSessionOf(tester);
    expect(state.isSignedIn, isTrue);
    expect(state.isSuperAdmin, isTrue);
    expect(store.accessToken, isNotNull);
    expect(store.trustToken, isNotNull);
    await pltUnmount(tester);
  });

  test('platformRedirect keeps /platform away from the venue session and sends signed-out users to sign-in', () {
    const out = PlatformSessionState(restored: true);
    final inn = PlatformSessionState(
      restored: true,
      user: PlatformUser.fromJson(Map<String, dynamic>.from(pltSuperAdminJson)),
    );
    expect(isPlatformPath('/platform/tenants'), isTrue);
    expect(isPlatformPath('/platformer'), isFalse);
    expect(isPlatformPath('/dashboard'), isFalse);
    expect(platformRedirect('/platform/tenants', out), '/platform/signin');
    expect(platformRedirect('/platform/support/sessions/s1', out), '/platform/signin');
    expect(platformRedirect('/platform/signin', out), isNull);
    expect(platformRedirect('/platform', out), '/platform/signin');
    expect(platformRedirect('/platform/signin', inn), '/platform/tenants');
    expect(platformRedirect('/platform/plans', inn), isNull);
    expect(platformRedirect('/platform/plans', const PlatformSessionState()), isNull);
  });
}
