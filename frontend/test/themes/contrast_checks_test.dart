import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/theme/theme_tokens.dart';
import 'package:pos_billing/features/themes/domain/contrast_checks.dart';

/// The seeded "Frosted Glass" light mode, with [muted] swapped in when given.
ThemeTokens _glassLight({String? muted}) {
  final raw = jsonDecode(File('../backend/prisma/themes/frosted-glass.json').readAsStringSync())
      as Map<String, dynamic>;
  final light = raw['modes']['light'] as Map<String, dynamic>;
  if (muted != null) light['color']['content']['muted'] = muted;
  return ThemeTokens.fromJson(light, 'test');
}

void main() {
  test('contrast ratio matches WCAG for black on white', () {
    expect(contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)), closeTo(21, 0.01));
    expect(contrastRatio(const Color(0xFFFFFFFF), const Color(0xFFFFFFFF)), closeTo(1, 0.01));
  });

  test('runs five checks and names the glass surface', () {
    final checks = runContrastChecks(_glassLight());
    expect(checks.map((c) => c.id), ['text', 'secondary', 'muted', 'accent', 'danger']);
    expect(checks.first.label, 'Text on glass');
    expect(checks.first.passes, isTrue);
  });

  test('a pale muted colour fails, with a fix that passes', () {
    final checks = runContrastChecks(_glassLight(muted: '#C8C8D0'));
    final muted = checks.firstWhere((c) => c.id == 'muted');
    expect(muted.passes, isFalse);
    expect(muted.fixColor, isNotNull);
    expect(contrastRatio(muted.fixColor!, const Color(0xFFFFFFFF)), greaterThan(kTextContrastMinimum - 1));
    final hint = contrastFixHint(checks)!;
    expect(hint, contains('muted text on glass'));
    expect(hint, contains('Change Muted to #'));
  });

  test('nearestPassing darkens on light and lightens on dark', () {
    const white = Color(0xFFFFFFFF);
    const black = Color(0xFF000000);
    final dark = nearestPassing(const Color(0xFFBBBBBB), white, 4.5)!;
    expect(contrastRatio(dark, white), greaterThanOrEqualTo(4.5));
    expect(dark.computeLuminance(), lessThan(const Color(0xFFBBBBBB).computeLuminance()));
    final light = nearestPassing(const Color(0xFF444444), black, 4.5)!;
    expect(contrastRatio(light, black), greaterThanOrEqualTo(4.5));
  });

  test('no hint when everything passes', () {
    expect(contrastFixHint(const []), isNull);
  });
}
