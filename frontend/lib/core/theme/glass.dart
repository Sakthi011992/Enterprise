import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'theme_tokens.dart';

/// Frosted-glass ("glassy") themes.
///
/// A theme turns glass on through its own tokens, with no new key in the token
/// contract: a see-through page colour (`color.background.canvas` with alpha
/// below FF, e.g. `#00DDE4F2`) marks a glass theme. Then
///  - [GlassBackdrop] paints a soft colour field behind every screen, built from
///    the canvas colour (made opaque) and the accent;
///  - surfaces keep their own translucent colours (`surface`, `raised`, `header`)
///    and [GlassBlur] frosts whatever sits behind cards, the top bar and the sidebar;
///  - dialogs, menus and sheets are made solid (see [AppTheme.from]) so they stay readable.
/// Opaque themes are untouched: every helper here returns its child as is.
extension GlassTokens on ThemeTokens {
  /// True when the page colour is see-through.
  bool get isGlass => color.background.canvas.a < 0.999;

  /// The page colour without its transparency: the base of the backdrop, and the
  /// colour solid surfaces (dialogs, menus) are blended onto.
  Color get glassBase => color.background.canvas.withValues(alpha: 1);

  /// [c] blended onto [glassBase], so it reads as one opaque colour.
  Color solid(Color c) => isGlass ? Color.alphaBlend(c, glassBase) : c;

  /// The background of anything that floats over a page: dialogs, bottom
  /// sheets, popup and dropdown menus, drawers and side panels. It is the
  /// theme's `raised` colour, always opaque, so the page behind never shows
  /// through the text. Use this, never `color.background.raised` or `surface`,
  /// for a popup's own background.
  Color get popupSurface => solid(color.background.raised);

  /// Like [popupSurface] but from `surface`, for popups designed on the
  /// page-level surface colour (the guest app's sheets and drawer).
  Color get popupSurfaceLow => solid(color.background.surface);
}

/// Blur strength for frosted surfaces, in logical pixels.
const double kGlassBlurSigma = 18;

/// Paints the colour field a glass theme sits on, behind [child]. Does nothing
/// for opaque themes. [tokens] defaults to the active theme.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child, this.tokens});

  final Widget child;
  final ThemeTokens? tokens;

  @override
  Widget build(BuildContext context) {
    final t = tokens ?? context.dependOnInheritedWidgetOfExactType<TokenTheme>()?.tokens;
    if (t == null || !t.isGlass) return child;

    final base = t.glassBase;
    final dark = ThemeData.estimateBrightnessForColor(base) == Brightness.dark;
    final accent = HSLColor.fromColor(t.color.background.accent);
    Color hue(double shift, double alpha) =>
        accent.withHue((accent.hue + shift) % 360).toColor().withValues(alpha: alpha);
    final strength = dark ? 0.45 : 0.55;

    Widget blob(Alignment at, Color c) => Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: at,
                radius: 0.9,
                colors: [c, c.withValues(alpha: 0)],
              ),
            ),
          ),
        );

    return BackdropGroup(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              key: const ValueKey('glass-backdrop'),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    base,
                    Color.lerp(base, hue(0, 1), dark ? 0.18 : 0.10)!,
                  ],
                ),
              ),
            ),
          ),
          blob(const Alignment(-0.9, -0.8), hue(0, strength)),
          blob(const Alignment(1.0, -0.3), hue(55, strength * 0.8)),
          blob(const Alignment(-0.2, 1.1), hue(-150, strength * 0.7)),
          child,
        ],
      ),
    );
  }
}

/// Frosts what is behind [child] when the active theme is glass; otherwise
/// returns [child] unchanged.
class GlassBlur extends StatelessWidget {
  const GlassBlur({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.sigma = kGlassBlurSigma,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double sigma;

  @override
  Widget build(BuildContext context) {
    final t = context.dependOnInheritedWidgetOfExactType<TokenTheme>()?.tokens;
    if (t == null || !t.isGlass) return child;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter.grouped(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: child,
      ),
    );
  }
}
