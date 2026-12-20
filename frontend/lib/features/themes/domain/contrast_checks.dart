import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../../core/theme/glass.dart';
import '../../../core/theme/theme_tokens.dart';

/// WCAG contrast ratio between two opaque colours (1.0 to 21.0).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// One readability check the theme editor runs on every change.
class ContrastCheck {
  const ContrastCheck({
    required this.id,
    required this.label,
    required this.ratio,
    required this.minimum,
    required this.fixToken,
    this.fixColor,
  });

  final String id;

  /// Plain words for the pair, such as "Text on surface".
  final String label;
  final double ratio;

  /// 4.5 is the WCAG AA minimum for normal-size text.
  final double minimum;

  /// The token to change to fix a failure, such as "Muted".
  final String fixToken;

  /// The nearest colour for [fixToken] that passes, when one exists.
  final Color? fixColor;

  bool get passes => ratio >= minimum;
}

/// The minimum for body text (WCAG 2.1 AA).
const double kTextContrastMinimum = 4.5;

/// Runs the editor's contrast checks on one mode of a theme.
///
/// Translucent (glass) surfaces are measured after blending onto the glass
/// base, which is what a cashier actually sees.
List<ContrastCheck> runContrastChecks(ThemeTokens t) {
  final bg = t.color.background;
  final content = t.color.content;
  final surface = t.solid(bg.surface);
  final glass = t.isGlass;
  final on = glass ? 'on glass' : 'on surface';

  ContrastCheck check(String id, String label, Color fg, Color back, String fixToken, {bool fixBackground = false}) {
    final ratio = contrastRatio(fg, back);
    final pass = ratio >= kTextContrastMinimum;
    return ContrastCheck(
      id: id,
      label: label,
      ratio: ratio,
      minimum: kTextContrastMinimum,
      fixToken: fixToken,
      fixColor: pass
          ? null
          : fixBackground
              ? nearestPassing(back, fg, kTextContrastMinimum)
              : nearestPassing(fg, back, kTextContrastMinimum),
    );
  }

  return [
    check('text', 'Text $on', content.primary, surface, 'Text'),
    check('secondary', 'Secondary text $on', content.secondary, surface, 'Secondary'),
    check('muted', 'Muted text $on', content.muted, surface, 'Muted'),
    check('accent', 'Accent button text', content.onAccent, t.solid(bg.accent), 'Accent', fixBackground: true),
    check('danger', 'Error text $on', content.danger, surface, 'Danger text'),
  ];
}

/// The closest version of [colour] (same hue and saturation, lightness moved
/// away from [against]) that reaches [minimum]. Null when none does.
Color? nearestPassing(Color colour, Color against, double minimum) {
  final hsl = HSLColor.fromColor(colour.withValues(alpha: 1));
  final darken = against.computeLuminance() > colour.computeLuminance() ||
      (against.computeLuminance() == colour.computeLuminance() && against.computeLuminance() > 0.5);
  for (var step = 1; step <= 100; step++) {
    final l = darken ? hsl.lightness - step / 100 : hsl.lightness + step / 100;
    if (l < 0 || l > 1) break;
    final candidate = hsl.withLightness(l).toColor();
    if (contrastRatio(candidate, against) >= minimum) return candidate;
  }
  return null;
}

/// "#3F4C60" for a colour, ignoring alpha.
String hexOf(Color c) {
  final rgb = (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
  return '#$rgb';
}

/// One-line summary for the warning under the preview, or null when all pass.
String? contrastFixHint(List<ContrastCheck> checks) {
  final failing = checks.where((c) => !c.passes).toList();
  if (failing.isEmpty) return null;
  final first = failing.first;
  final count = failing.length == 1 ? '1 check fails' : '${failing.length} checks fail';
  final what = '${first.label[0].toLowerCase()}${first.label.substring(1)} is '
      '${first.ratio.toStringAsFixed(1)} : 1, below ${first.minimum.toStringAsFixed(1)}';
  final fix = first.fixColor == null ? '' : '. Change ${first.fixToken} to ${hexOf(first.fixColor!)} to pass';
  return '$count: $what$fix.';
}
