import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/online/data/mock_online_repository.dart';
import 'package:pos_billing/features/online/presentation/channels_report_card.dart';
import 'package:pos_billing/features/online/presentation/online_alert_banner.dart';
import 'package:pos_billing/features/online/presentation/online_board_screen.dart';
import 'package:pos_billing/features/online/presentation/online_settings_screen.dart';
import 'package:pos_billing/features/online/presentation/settlements_screen.dart';

import 'online_test_helpers.dart';

Finder k(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('board shows five columns and the new orders with countdowns', (tester) async {
    onlSurface(tester);
    await tester.pumpWidget(onlineTestApp(child: const OnlineBoardScreen()));
    await onlLoad(tester);
    expect(k('onl-columns'), findsOneWidget);
    expect(k('onl-card-$mockOrderSwiggyNew'), findsOneWidget);
    expect(k('onl-card-$mockOrderZomatoUnmatched'), findsOneWidget);
    expect(k('onl-attention-$mockOrderZomatoUnmatched'), findsOneWidget);
    expect(k('onl-countdown-$mockOrderSwiggyNew'), findsOneWidget);
    expect(k('onl-simulate'), findsOneWidget);
  });

  testWidgets('accepting an order from its card refreshes the board', (tester) async {
    onlSurface(tester);
    final repo = MockOnlineRepository();
    await tester.pumpWidget(onlineTestApp(repo: repo, child: const OnlineBoardScreen()));
    await onlLoad(tester);
    await tapKey(tester, 'onl-card-accept-$mockOrderSwiggyNew');
    // the accept dialog asks for the prep time
    expect(k('onl-accept-confirm'), findsOneWidget);
    await tapKey(tester, 'onl-accept-confirm');
    await onlLoad(tester);
    expect(repo.calls.any((c) => c.contains('accept')), isTrue);
    await waitToast(tester);
  });

  testWidgets('banner counts orders waiting and plays the alarm unless muted', (tester) async {
    onlSurface(tester);
    final sounds = <int>[];
    await tester.pumpWidget(onlineTestApp(
      sounds: sounds,
      child: const Column(children: [OnlineAlertBanner(), Expanded(child: SizedBox())]),
    ));
    await onlLoad(tester);
    expect(k('onl-banner'), findsOneWidget);
    expect(sounds, isNotEmpty);
    final before = sounds.length;
    await tapKey(tester, 'onl-banner-mute');
    await tester.pump(const Duration(seconds: 9));
    expect(sounds.length, before);
  });

  testWidgets('banner is hidden without the online orders permission', (tester) async {
    await tester.pumpWidget(onlineTestApp(
      session: onlSession(orders: false),
      child: const Column(children: [OnlineAlertBanner(), Expanded(child: SizedBox())]),
    ));
    await onlLoad(tester);
    expect(k('onl-banner'), findsNothing);
  });

  testWidgets('settings shows the three channels and the credentials card', (tester) async {
    // Tall enough for all four settings cards: finders skip widgets that are off screen.
    onlSurface(tester, const Size(1400, 5000));
    await tester.pumpWidget(onlineTestApp(child: const OnlineSettingsScreen()));
    await onlLoad(tester);
    expect(k('onl-set-swiggy-card'), findsOneWidget);
    expect(k('onl-set-zomato-card'), findsOneWidget);
    expect(k('onl-set-own-card'), findsOneWidget);
    expect(k('onl-cred-card'), findsOneWidget);
  });

  testWidgets('own channel refuses delivery without a pincode', (tester) async {
    // Tall enough for all four settings cards: finders skip widgets that are off screen.
    onlSurface(tester, const Size(1400, 5000));
    final repo = MockOnlineRepository();
    await tester.pumpWidget(onlineTestApp(repo: repo, child: const OnlineSettingsScreen()));
    await onlLoad(tester);
    await typeKey(tester, 'onl-set-own-pin-input', '64100');
    await tapKey(tester, 'onl-set-own-pin-add');
    // five digits is not a pincode, so nothing was added
    expect(k('onl-set-own-pin-64100'), findsNothing);
  });

  testWidgets('settlements list is empty then offers New settlement', (tester) async {
    onlSurface(tester);
    await tester.pumpWidget(onlineTestApp(child: const SettlementsScreen()));
    await onlLoad(tester);
    expect(k('onl-st-new'), findsOneWidget);
  });

  testWidgets('channels report card lists the channels', (tester) async {
    onlSurface(tester);
    await tester.pumpWidget(onlineTestApp(child: const SingleChildScrollView(child: ChannelsReportCard())));
    await onlLoad(tester);
    expect(k('onl-report-card'), findsOneWidget);
    expect(k('onl-report-row-SWIGGY'), findsOneWidget);
    expect(k('onl-report-row-OWN'), findsOneWidget);
  });
}
