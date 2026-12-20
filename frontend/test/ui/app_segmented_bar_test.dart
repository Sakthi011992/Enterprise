import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/ui/ui.dart';
import 'package:pos_billing/features/pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;

import 'test_harness.dart';

List<AppSegment> _segs(List<String> labels, {String? selected, void Function(String)? onTap, bool icons = false}) => [
      for (final l in labels)
        AppSegment(
          key: ValueKey('seg-$l'),
          label: l,
          icon: icons ? Icons.circle : null,
          selected: l == selected,
          onTap: onTap == null ? null : () => onTap(l),
        ),
    ];

Future<void> _pump(WidgetTester tester, Size size, Widget child) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(testApp(child: Align(alignment: Alignment.topLeft, child: child)));
}

void main() {
  testWidgets('four options share one row on a phone, icon above label', (tester) async {
    String? tapped;
    await _pump(
      tester,
      const Size(360, 700),
      AppSegmentedBar(segments: _segs(['A', 'B', 'C', 'D'], selected: 'A', onTap: (l) => tapped = l, icons: true)),
    );
    final a = tester.getRect(find.byKey(const ValueKey('seg-A')));
    final d = tester.getRect(find.byKey(const ValueKey('seg-D')));
    expect(a.top, d.top, reason: 'all segments on one line');
    expect(a.width, closeTo(d.width, 1));
    final iconTop = tester.getRect(find.byIcon(Icons.circle).first).top;
    expect(iconTop, lessThan(tester.getRect(find.text('A')).top), reason: 'icon stacked above label');
    await tester.tap(find.text('C'));
    expect(tapped, 'C');
  });

  testWidgets('four icon options fit a 360 dp phone with page padding, no clipping', (tester) async {
    // POS "Start an order": 360 dp phone minus 16 dp padding each side.
    await _pump(
      tester,
      const Size(328, 700),
      AppSegmentedBar(
        segments: _segs(['Dine-in', 'Bar counter', 'Takeaway', 'Delivery'], selected: 'Dine-in', onTap: (_) {}, icons: true),
      ),
    );
    expect(find.byType(SingleChildScrollView), findsNothing, reason: 'no sideways scroll');
    final first = tester.getRect(find.byKey(const ValueKey('seg-Dine-in')));
    final last = tester.getRect(find.byKey(const ValueKey('seg-Delivery')));
    expect(first.top, last.top, reason: 'all segments on one line');
    expect(first.width, closeTo(last.width, 1), reason: 'equal width');
    expect(last.right, lessThanOrEqualTo(328));
    expect(tester.takeException(), isNull);
  });

  testWidgets('is capped and left-aligned on a wide screen, icon beside label', (tester) async {
    await _pump(
      tester,
      const Size(1400, 800),
      AppSegmentedBar(segments: _segs(['A', 'B', 'C', 'D'], selected: 'B', onTap: (_) {}, icons: true)),
    );
    final bar = tester.getRect(find.byType(AppSegmentedBar).first);
    final d = tester.getRect(find.byKey(const ValueKey('seg-D')));
    expect(d.right, lessThanOrEqualTo(bar.left + 561));
    final icon = tester.getRect(find.byIcon(Icons.circle).first);
    expect(icon.center.dy, closeTo(tester.getRect(find.text('A')).center.dy, 2));
  });

  testWidgets('scrolls sideways when the options do not fit', (tester) async {
    final labels = ['Central kitchen Peelamedu', 'Main outlet', 'Pollachi', 'Rooftop bar', 'All'];
    await _pump(tester, const Size(360, 700), AppSegmentedBar(segments: _segs(labels, selected: 'Main outlet', onTap: (_) {})));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    final first = tester.getRect(find.byKey(const ValueKey('seg-Central kitchen Peelamedu')));
    final second = tester.getRect(find.byKey(const ValueKey('seg-Main outlet')));
    expect(first.top, second.top);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PosChoiceChip is only as wide as its label', (tester) async {
    await _pump(
      tester,
      const Size(400, 700),
      Wrap(children: [PosChoiceChip(label: 'Hi', selected: false, onTap: () {}), PosChoiceChip(label: 'Yo', selected: true, onTap: () {})]),
    );
    final hi = tester.getRect(find.ancestor(of: find.text('Hi'), matching: find.byType(PosChoiceChip)));
    final yo = tester.getRect(find.ancestor(of: find.text('Yo'), matching: find.byType(PosChoiceChip)));
    expect(hi.width, lessThan(120));
    expect(hi.top, yo.top, reason: 'two short chips share a row');
  });
}
