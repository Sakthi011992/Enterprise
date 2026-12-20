import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/ai/data/mock_ai_repository.dart';
import 'package:pos_billing/features/ai/presentation/ai_mapping_card.dart';
import 'package:pos_billing/features/ai/presentation/ask_ai_panel.dart';

import 'ai_test_helpers.dart';

void main() {
  testWidgets('the panel runs the same assistant: attach a menu, see the mapping', (tester) async {
    aiSurface(tester);
    final repo = MockAiRepository();
    var closed = 0;
    await tester.pumpWidget(aiTestApp(repo: repo, child: AskAiPanel(onClose: () => closed++)));
    await aiLoad(tester);
    expect(find.text('Ask AI'), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-ai-chat')), findsOneWidget);

    await tapKey(tester, 'ai-attach');
    await aiLoad(tester);
    expect(repo.calls, contains('upload:menu-2026.xlsx'));
    expect(find.byType(AiMappingCard), findsOneWidget);
    await tapKey(tester, 'ask-ai-close');
    expect(closed, 1);
  });
}
