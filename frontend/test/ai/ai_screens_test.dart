import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/ai/data/ai_models.dart';
import 'package:pos_billing/features/ai/data/mock_ai_repository.dart';
import 'package:pos_billing/features/ai/presentation/ai_screen.dart';
import 'package:pos_billing/features/ai/presentation/insights_cards.dart';

import 'ai_test_helpers.dart';

/// Item id of the mock's change set row (1-based `row`), read from the repository.
Future<String> rowId(MockAiRepository repo, int row) async {
  final set = (await repo.history()).first;
  for (var p = 1;; p++) {
    final page = await repo.changeSet(set.id, page: p);
    if (page.items.isEmpty) break;
    for (final i in page.items) {
      if (i.row == row) return i.id;
    }
  }
  throw StateError('row $row not found');
}

/// Attach the menu file and build the preview.
Future<void> buildMenuPreview(WidgetTester tester) async {
  await tapKey(tester, 'ai-attach');
  await aiLoad(tester);
  await tapKey(tester, 'ai-map-build');
  await aiLoad(tester);
}

void main() {
  testWidgets('menu import: upload, mapping, preview counts, skip issues, apply, summary, undo', (tester) async {
    aiSurface(tester);
    final repo = MockAiRepository();
    await tester.pumpWidget(aiTestApp(repo: repo, child: const AiScreen()));
    await aiLoad(tester);

    // credits chip: 500 - 90 = 410 left
    expect(tester.widget<StatusBadge>(k('ai-credits-chip')).label, 'AI credits 410 / 500');

    // upload -> mapping
    await tapKey(tester, 'ai-attach');
    await aiLoad(tester);
    expect(repo.calls, contains('upload:menu-2026.xlsx'));
    expect(k('ai-mapping-card'), findsOneWidget);
    expect(tester.widget<AppSelect<String>>(k('ai-map-target-0')).value, 'item_name');
    expect(tester.widget<StatusBadge>(k('ai-map-conf-0')).label, 'High');
    expect(tester.widget<AppSelect<String>>(k('ai-map-target-2')).value, 'variant_price:bottle');
    expect(tester.widget<StatusBadge>(k('ai-map-conf-2')).label, 'Check');

    // build -> preview counts
    await tapKey(tester, 'ai-map-build');
    await aiLoad(tester);
    expect(k('ai-preview-card'), findsOneWidget);
    expect(find.text('New 172'), findsOneWidget);
    expect(find.text('Update 10'), findsOneWidget);
    expect(find.text('Needs input 4'), findsOneWidget);
    expect(find.text('All 186'), findsOneWidget);
    expect(k('ai-nothing-changes'), findsOneWidget);

    // rows with issues block Apply until they are skipped
    expect(pressedOf(tester, 'ai-apply'), isNull);
    expect(k('ai-apply-blocked'), findsOneWidget);
    await tapKey(tester, 'ai-skip-issues');
    expect(find.text('Apply 182 changes'), findsOneWidget);
    expect(pressedOf(tester, 'ai-apply'), isNotNull);

    // the issues show on the Needs input tab
    await tapKey(tester, 'ai-tab-needs');
    expect(find.text('Price missing'), findsOneWidget);
    expect(find.text('Duplicate: update or skip?'), findsOneWidget);
    expect(find.text('Unknown category'), findsOneWidget);
    expect(find.text('Not a number'), findsOneWidget);

    // apply -> summary
    await tapKey(tester, 'ai-apply');
    await aiLoad(tester);
    expect(repo.calls.any((c) => c.startsWith('apply:') && c.endsWith('skip=true')), isTrue);
    expect(find.text('182 applied · 4 skipped · 0 failed'), findsOneWidget);
    expect(k('ai-preview-card'), findsNothing);
    await waitToast(tester);

    // undo the whole import
    await tapKey(tester, 'ai-undo');
    await tester.tap(find.text('Undo import'));
    await aiLoad(tester);
    expect(repo.calls.any((c) => c.startsWith('undo:')), isTrue);
    expect(k('ai-undone'), findsOneWidget);
    expect(k('ai-undo'), findsNothing);
    await waitToast(tester);
  });

  testWidgets('needs-input rows can be edited inline and recount', (tester) async {
    aiSurface(tester);
    final repo = MockAiRepository();
    await tester.pumpWidget(aiTestApp(repo: repo, child: const AiScreen()));
    await aiLoad(tester);
    await buildMenuPreview(tester);
    await tapKey(tester, 'ai-tab-needs');

    // row 12: price missing -> enter a price
    final r12 = await rowId(repo, 12);
    await tapKey(tester, 'ai-edit-$r12');
    expect(k('ai-editor-$r12'), findsOneWidget);
    await typeKey(tester, 'ai-edit-price-$r12', '2600');
    await tapKey(tester, 'ai-edit-save-$r12');
    await aiLoad(tester);
    expect(find.text('Needs input 3'), findsOneWidget);
    expect(find.text('New 173'), findsOneWidget);
    expect(k('ai-editor-$r12'), findsNothing);

    // row 132: "N/A" is not a number
    final r132 = await rowId(repo, 132);
    await tapKey(tester, 'ai-edit-$r132');
    await typeKey(tester, 'ai-edit-price-$r132', '290');
    await tapKey(tester, 'ai-edit-save-$r132');
    await aiLoad(tester);
    expect(find.text('Needs input 2'), findsOneWidget);

    // row 48: a duplicate can update the existing item
    final r48 = await rowId(repo, 48);
    await tapKey(tester, 'ai-edit-$r48');
    await tapKey(tester, 'ai-row-update-$r48');
    await aiLoad(tester);
    expect(find.text('Needs input 1'), findsOneWidget);
    expect(find.text('Update 11'), findsOneWidget);

    // row 91: "create missing categories" clears the unknown category
    expect(k('ai-create-cats'), findsOneWidget);
    await tapKey(tester, 'ai-create-cats');
    expect(find.text('Needs input 0'), findsOneWidget);
    expect(k('ai-skip-issues'), findsNothing);

    // nothing left to skip: Apply works and sends the flag
    expect(find.text('Apply 186 changes'), findsOneWidget);
    await tapKey(tester, 'ai-apply');
    await aiLoad(tester);
    expect(find.text('186 applied · 0 skipped · 0 failed'), findsOneWidget);
    await waitToast(tester);
  });

  testWidgets('staff import flags the plan limit and lists copyable invite links', (tester) async {
    aiSurface(tester);
    final repo = MockAiRepository();
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(aiTestApp(repo: repo, files: staffFiles(), child: const AiScreen()));
    await aiLoad(tester);
    await buildMenuPreview(tester);
    expect(repo.calls, contains('suggest:STAFF'));
    expect(k('ai-over-limit'), findsOneWidget);
    expect(find.text('New 15'), findsOneWidget);
    expect(find.text('Needs input 3'), findsOneWidget);
    // over-limit rows cannot be edited into place
    await tapKey(tester, 'ai-tab-needs');
    expect(find.text('Over your plan limit'), findsNWidgets(3));

    await tapKey(tester, 'ai-skip-issues');
    await tapKey(tester, 'ai-apply');
    await aiLoad(tester);
    expect(find.text('15 applied · 3 skipped · 0 failed'), findsOneWidget);
    expect(k('ai-invite-0'), findsOneWidget);
    expect(k('ai-invite-14'), findsOneWidget);
    await tapKey(tester, 'ai-copy-link-0');
    expect(copied.last, 'https://app.example.test/invite/staff1');
    await waitToast(tester);
    await tapKey(tester, 'ai-copy-all');
    expect(copied.last.split('\n'), hasLength(15));
    await waitToast(tester);
  });

  testWidgets('a happy hour request comes back as a proposal that can be applied', (tester) async {
    aiSurface(tester);
    final repo = MockAiRepository();
    await tester.pumpWidget(aiTestApp(repo: repo, child: const AiScreen()));
    await aiLoad(tester);
    await typeKey(tester, 'ai-input', 'Happy hour Mon-Thu 5-8 pm 30% off beer');
    await tapKey(tester, 'ai-send');
    await aiLoad(tester);
    expect(k('ai-msg-0'), findsOneWidget);
    expect(find.textContaining('price rule'), findsOneWidget);
    await tapKey(tester, 'ai-credits-chip');
    await tester.tap(find.widgetWithText(AppButton, 'Review changes'));
    await aiLoad(tester);
    expect(find.text('Apply 1 change'), findsOneWidget);
    await tapKey(tester, 'ai-apply');
    await aiLoad(tester);
    expect(find.text('1 applied · 0 skipped · 0 failed'), findsOneWidget);
    await waitToast(tester);
  });

  testWidgets('no credits left shows a clear message', (tester) async {
    aiSurface(tester);
    final repo = MockAiRepository(creditsUsed: 500);
    await tester.pumpWidget(aiTestApp(repo: repo, child: const AiScreen()));
    await aiLoad(tester);
    expect(tester.widget<StatusBadge>(k('ai-credits-chip')).label, 'AI credits 0 / 500');
    await typeKey(tester, 'ai-input', 'Set up my menu');
    await tapKey(tester, 'ai-send');
    await aiLoad(tester);
    expect(k('ai-error'), findsOneWidget);
    expect(find.textContaining('used all your AI credits'), findsOneWidget);
    // the text stays in the box so nothing is lost
    expect(tester.widget<TextField>(find.descendant(of: k('ai-input'), matching: find.byType(TextField))).controller!.text, 'Set up my menu');
    await tapKey(tester, 'ai-send');
    await tester.pump();
    await tester.tap(find.text('Dismiss'));
    await tester.pump();
    expect(k('ai-error'), findsNothing);
  });

  testWidgets('AI not configured shows its own message', (tester) async {
    aiSurface(tester);
    final repo = MockAiRepository(
      sendError: const ApiError(status: 503, code: 'AI_NOT_CONFIGURED', message: 'AI is not configured.'),
    );
    await tester.pumpWidget(aiTestApp(repo: repo, child: const AiScreen()));
    await aiLoad(tester);
    await typeKey(tester, 'ai-input', 'Hello');
    await tapKey(tester, 'ai-send');
    await aiLoad(tester);
    expect(find.textContaining("isn’t set up on this server"), findsOneWidget);
  });

  testWidgets('checklist and history panels open from the header', (tester) async {
    aiSurface(tester);
    final repo = MockAiRepository();
    await tester.pumpWidget(aiTestApp(repo: repo, child: const AiScreen()));
    await aiLoad(tester);
    expect(find.textContaining('4 / 7'), findsOneWidget);

    await tapKey(tester, 'ai-checklist-btn');
    expect(k('ai-checklist-panel'), findsOneWidget);
    expect(find.text('Payment methods'), findsOneWidget);
    expect(find.text('Theme & branding'), findsOneWidget);
    await tapKey(tester, 'ai-panel-close');
    await tester.pump(const Duration(milliseconds: 300));

    // empty history, then an applied import with Undo
    await tapKey(tester, 'ai-history-btn');
    expect(k('ai-hist-empty'), findsOneWidget);
    await tapKey(tester, 'ai-panel-close');
    await tester.pump(const Duration(milliseconds: 300));

    await buildMenuPreview(tester);
    await tapKey(tester, 'ai-skip-issues');
    await tapKey(tester, 'ai-apply');
    await aiLoad(tester);
    await waitToast(tester);
    await tapKey(tester, 'ai-history-btn');
    expect(find.text('Partly applied'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Undo'));
    await aiLoad(tester);
    await tester.tap(find.text('Undo import'));
    await aiLoad(tester);
    expect(find.text('Undone'), findsOneWidget);
    await tapKey(tester, 'ai-panel-close');
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('narrow screens stack the chat and use cards', (tester) async {
    aiSurface(tester, const Size(700, 6000));
    final repo = MockAiRepository();
    await tester.pumpWidget(aiTestApp(repo: repo, child: const AiScreen()));
    await aiLoad(tester);
    await buildMenuPreview(tester);
    expect(k('ai-map-row-0'), findsOneWidget);
    await tapKey(tester, 'ai-tab-needs');
    final r12 = await rowId(repo, 12);
    expect(k('ai-edit-$r12'), findsOneWidget);
  });

  group('dashboard cards', () {
    Widget cards({MockAiRepository? repo, bool aiUse = true}) =>
        aiTestApp(repo: repo, session: aiSession(aiUse: aiUse), child: const SingleChildScrollView(child: AiInsightsCards()));

    testWidgets('render yesterday and the forecast with top items', (tester) async {
      aiSurface(tester);
      final repo = MockAiRepository();
      await tester.pumpWidget(cards(repo: repo));
      await aiLoad(tester);
      expect(k('ai-daily-card'), findsOneWidget);
      expect(find.text('Yesterday at a glance'), findsOneWidget);
      expect(find.textContaining('84,200'), findsOneWidget);
      expect(repo.calls, contains('daily:o:2026-12-07'));
      expect(k('ai-forecast-card'), findsOneWidget);
      expect(find.text('Next 7 days'), findsOneWidget);
      for (var d = 9; d <= 15; d++) {
        expect(k('ai-forecast-day-2026-12-${d.toString().padLeft(2, '0')}'), findsOneWidget);
      }
      expect(find.text('Wed 9 Dec'), findsOneWidget);
      expect(find.text('₹70,000'), findsOneWidget);
      expect(find.text('Top items to prep'), findsOneWidget);
      expect(k('ai-forecast-item-p1'), findsOneWidget);
      expect(find.text('Classic Mojito'), findsOneWidget);
    });

    testWidgets('hide silently on 403, 404 and other errors', (tester) async {
      aiSurface(tester);
      for (final status in [403, 404, 500]) {
        final repo = MockAiRepository(
          insightsError: ApiError(status: status, code: 'X', message: 'no'),
        );
        await tester.pumpWidget(cards(repo: repo));
        await aiLoad(tester);
        expect(k('ai-daily-card'), findsNothing, reason: '$status');
        expect(k('ai-forecast-card'), findsNothing, reason: '$status');
        expect(find.byType(ErrorState), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('are not even requested without ai.use', (tester) async {
      aiSurface(tester);
      final repo = MockAiRepository();
      await tester.pumpWidget(cards(repo: repo, aiUse: false));
      await aiLoad(tester);
      expect(k('ai-insights'), findsNothing);
      expect(repo.calls, isEmpty);
    });
  });
}
