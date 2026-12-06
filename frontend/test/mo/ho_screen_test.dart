import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/permission_keys.dart';
import 'package:pos_billing/core/auth/session.dart';
import 'package:pos_billing/features/ho/data/ho_models.dart';
import 'package:pos_billing/features/ho/data/mock_ho_repository.dart';
import 'package:pos_billing/features/ho/presentation/ho_screen.dart';

import '../guest_requests/guest_test_helpers.dart';
import '../ui/test_harness.dart';
import 'mo_test_helpers.dart';

// Tall: the page is one long list and only what is near the viewport gets built.
const _wide = Size(1400, 3400);
const _phone = Size(700, 5200);

Future<MockHoRepository> _open(
  WidgetTester tester, {
  Size size = _wide,
  Session? session,
  MockHoRepository? repo,
  List<HoFile>? saved,
}) async {
  final ho = repo ?? MockHoRepository();
  moSurface(tester, size);
  await tester.pumpWidget(moTestApp(child: const HoScreen(), session: session, ho: ho, saved: saved));
  await tester.pumpAndSettle();
  return ho;
}

void main() {
  group('rendering', () {
    testWidgets('KPI tiles carry the totals and the change on the previous period', (tester) async {
      await _open(tester);
      // 84,200 + 61,500 + 29,800.
      expect(moText(tester, 'mo-ho-kpi-net'), '₹1,75,500');
      expect(moInner(tester, 'mo-ho-kpi-net-change'), '+8.7%');
      expect(moText(tester, 'mo-ho-kpi-orders'), '301');
      expect(moText(tester, 'mo-ho-kpi-covers'), '590');
      expect(moText(tester, 'mo-ho-kpi-voids'), '3');
      expect(find.text('vs previous period'), findsOneWidget);
    });

    testWidgets('the comparison table lists every outlet with its change', (tester) async {
      await _open(tester);
      expect(moText(tester, 'mo-ho-net-o-main'), '₹84,200');
      expect(moText(tester, 'mo-ho-net-o-roof'), '₹61,500');
      expect(moText(tester, 'mo-ho-net-o-pol'), '₹29,800');
      expect(moInner(tester, 'mo-ho-change-o-roof'), '+17.4%');
      expect(moInner(tester, 'mo-ho-change-o-pol'), '−3.9%');
      // The franchise is marked, and there are no phone cards at this width.
      expect(find.text('Franchise'), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-ho-card-o-roof')), findsNothing);
    });

    testWidgets('below 1000 px the outlets become cards', (tester) async {
      await _open(tester, size: _phone);
      expect(find.byKey(const ValueKey('mo-ho-card-o-main')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-ho-card-o-roof')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-ho-card-o-pol')), findsOneWidget);
      expect(moText(tester, 'mo-ho-net-o-roof'), '₹61,500');
      expect(find.byKey(const ValueKey('mo-ho-change-o-roof')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sales by hour has a row per outlet, top products show per outlet quantities', (tester) async {
      await _open(tester);
      for (final id in ['o-main', 'o-roof', 'o-pol']) {
        expect(find.byKey(ValueKey('mo-ho-hours-$id')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('mo-ho-top-p-mojito')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const ValueKey('mo-ho-top-p-mojito-o-roof')), matching: find.text('ROOF 64')),
        findsOneWidget,
      );
      expect(find.text('84 sold · ₹29,400'), findsOneWidget);
    });

    testWidgets('day close strip and alerts', (tester) async {
      await _open(tester);
      expect(
        find.descendant(of: find.byKey(const ValueKey('mo-ho-dayclose-o-main')), matching: find.text('Day closed')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(const ValueKey('mo-ho-dayclose-o-pol')), matching: find.text('Not started')),
        findsOneWidget,
      );
      expect(find.text('Cash variance -₹40'), findsOneWidget);
      expect(find.text('Rooftop bar: Gravy base is below par (2 kg of 8 kg)'), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-ho-alert-2')), findsOneWidget);
    });

    testWidgets('without ho.view the page says so', (tester) async {
      await _open(tester, session: moSession(permissions: {}));
      expect(find.text("You don't have access to head office."), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-ho-kpi-net')), findsNothing);
    });
  });

  group('period and outlet filter', () {
    testWidgets('the period chips change the range sent to the server', (tester) async {
      final repo = await _open(tester);
      expect([repo.lastSummaryFrom, repo.lastSummaryTo], ['2026-11-20', '2026-11-20']);
      await tapKey(tester, 'mo-ho-period-week');
      await tester.pumpAndSettle();
      // Friday 20 Nov: the week starts on Monday the 16th.
      expect([repo.lastSummaryFrom, repo.lastSummaryTo], ['2026-11-16', '2026-11-20']);
      await tapKey(tester, 'mo-ho-period-month');
      await tester.pumpAndSettle();
      expect([repo.lastSummaryFrom, repo.lastSummaryTo], ['2026-11-01', '2026-11-20']);
      await tapKey(tester, 'mo-ho-period-yesterday');
      await tester.pumpAndSettle();
      expect([repo.lastSummaryFrom, repo.lastSummaryTo], ['2026-11-19', '2026-11-19']);
    });

    testWidgets('a custom range needs valid dates in order', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'mo-ho-period-custom');
      await tester.pumpAndSettle();
      await moType(tester, 'mo-ho-from', '2026-11-10');
      await moType(tester, 'mo-ho-to', '2026-11-05');
      await tapKey(tester, 'mo-ho-custom-apply');
      expect(find.text('The start date is after the end date'), findsOneWidget);
      await moType(tester, 'mo-ho-to', 'tomorrow');
      await tapKey(tester, 'mo-ho-custom-apply');
      expect(find.text('Use the date format YYYY-MM-DD'), findsOneWidget);
      await moType(tester, 'mo-ho-to', '2026-11-15');
      await tapKey(tester, 'mo-ho-custom-apply');
      await tester.pumpAndSettle();
      expect([repo.lastSummaryFrom, repo.lastSummaryTo], ['2026-11-10', '2026-11-15']);
    });

    testWidgets('the outlet filter narrows every figure', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'mo-ho-outlet-o-roof');
      await tester.pumpAndSettle();
      expect(repo.lastSummaryOutletIds, ['o-roof']);
      expect(moText(tester, 'mo-ho-kpi-net'), '₹61,500');
      expect(find.byKey(const ValueKey('mo-ho-net-o-main')), findsNothing);
      await tapKey(tester, 'mo-ho-outlet-all');
      await tester.pumpAndSettle();
      expect(moText(tester, 'mo-ho-kpi-net'), '₹1,75,500');
    });
  });

  group('approvals from every outlet', () {
    testWidgets('lists requests with their outlet', (tester) async {
      await _open(tester);
      expect(find.byKey(const ValueKey('mo-ho-appr-ap-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-ho-appr-ap-2')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const ValueKey('mo-ho-appr-ap-1')), matching: find.text('Rooftop bar')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(const ValueKey('mo-ho-appr-ap-1')), matching: find.text('Void')),
        findsOneWidget,
      );
      expect(find.text('Requested by Arjun'), findsOneWidget);
    });

    testWidgets('a void raised at Rooftop is approved from head office', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'mo-ho-approve-ap-1');
      await tester.pumpAndSettle();
      expect(repo.decisions, [('ap-1', 'APPROVED')]);
      expect(find.byKey(const ValueKey('mo-ho-appr-ap-1')), findsNothing);
      expect(find.byKey(const ValueKey('mo-ho-appr-ap-2')), findsOneWidget);
      expect(find.text('Approved at Rooftop bar'), findsOneWidget);
    });

    testWidgets('decline sends DECLINED', (tester) async {
      final repo = await _open(tester);
      await tapKey(tester, 'mo-ho-decline-ap-2');
      await tester.pumpAndSettle();
      expect(repo.decisions, [('ap-2', 'DECLINED')]);
      expect(find.text('Declined at Main outlet'), findsOneWidget);
    });

    testWidgets('a refusal from the server is shown and the list reloads', (tester) async {
      final repo = MockHoRepository()..decideErrorCode = 'APPROVAL_FORBIDDEN';
      await _open(tester, repo: repo);
      await tapKey(tester, 'mo-ho-approve-ap-1');
      await tester.pumpAndSettle();
      expect(find.text("You can't decide this request at that outlet."), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-ho-appr-ap-1')), findsOneWidget);
    });

    testWidgets('ho.view at VIEW can read the inbox but not decide', (tester) async {
      await _open(tester, session: moSession(permissions: {Perm.hoView: grant(AccessLevel.view)}));
      expect(find.byKey(const ValueKey('mo-ho-appr-ap-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('mo-ho-approve-ap-1')), findsNothing);
      expect(find.text('You can see this request but not decide it.'), findsWidgets);
    });
  });

  group('export', () {
    testWidgets('hands the .xlsx to the saver and says so', (tester) async {
      final saved = <HoFile>[];
      final repo = await _open(tester, saved: saved);
      await tapKey(tester, 'mo-ho-export');
      await tester.pumpAndSettle();
      expect(repo.exportCount, 1);
      expect(saved.single.filename, 'head-office-2026-11-20-to-2026-11-20.xlsx');
      expect(find.text('Saved head-office-2026-11-20-to-2026-11-20.xlsx'), findsOneWidget);
    });
  });
}
