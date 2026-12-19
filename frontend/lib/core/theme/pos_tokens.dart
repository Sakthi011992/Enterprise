// Tokens for the till screens (POS order, Pay, Floor plan) from the Dec 2026
// redesign (agents/designer/designs/*/HANDOFF.md). Colours are derived from the
// active theme's own tokens; sizes are the till touch-target rules.

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'glass.dart';
import 'theme_tokens.dart';

/// Colours and sizes the redesigned till screens share.
///
/// Why a separate set: the token JSON contract (`ThemeTokens`) is strict, so a
/// new required key would make every stored theme fail to parse. These values
/// are derived from keys every theme already has, the same way `ExtTokens` is.
///
/// * Glass themes keep glass for chrome only (top bar, rail). Cards, tiles,
///   sheets and the ticket sit on [card], which is the theme's `raised` colour
///   made opaque, so prices never sit on a blurred, moving background.
/// * [sunk] is the Designer's proposed `color.background.sunk` (totals box,
///   qty box, segmented tracks on a card).
/// * The proposed `color.background.accentSoft` already exists as
///   `context.ext.accentSubtle` / `onAccentSubtle` (Send button, selected size
///   tile, selected line), so it is not repeated here.
@immutable
class PosTokens {
  const PosTokens({
    required this.card,
    required this.sunk,
    required this.cardBorder,
  });

  /// Solid surface for cards, tiles, the ticket and sheets.
  final Color card;

  /// A shade darker (light mode) or lighter (dark mode) than [card].
  final Color sunk;

  /// Hairline around a [card]. The theme's own border colours are translucent
  /// white in glass themes, which disappear on an opaque light card.
  final Color cardBorder;

  // --- sizes (logical px). Till rules from the handoff notes. ---------------

  /// Every till action (Send, Pay, Print, keypad keys, stepper buttons).
  static const double tillTarget = 56;

  /// Product tile height on the order screen.
  static const double productTileHeight = 96;

  /// Widest a product tile grows before the grid adds a column (two columns
  /// on a phone, three beside the ticket on a tablet).
  static const double productTileMaxWidth = 210;

  /// Size (variant) tiles in the variant sheet.
  static const double sizeTile = 72;

  /// Tender tiles (UPI, Cash, Card) on the Pay screen.
  static const double tenderTile = 76;

  /// Coloured category edge on a product tile.
  static const double categoryEdge = 4;

  /// Veg / non-veg mark (the FSSAI square with a dot).
  static const double foodMark = 14;

  /// Quantity box in front of a ticket line.
  static const double qtyBox = 32;

  /// Category list on tablet and web.
  static const double railWidth = 180;

  /// Ticket and floor side panels on tablet and web.
  static const double sidePanelWidth = 400;

  /// Smallest floor table tile on a phone and on a tablet.
  static const double floorTilePhone = 64;
  static const double floorTileTablet = 110;

  /// One floor grid cell (table positions are cell indices).
  static const double floorCell = 132;

  /// Server initials circle on a table tile.
  static const double serverDot = 24;

  /// UPI QR code on the Pay screen (white quiet zone included).
  static const double qrSize = 208;

  /// Hero amount on the Pay screen ("₹2,216.00").
  static const double heroAmountSize = 40;

  /// Width at which the POS and Pay screens show side panels.
  static const double wideBreakpoint = 900;

  /// Width below which the floor plan uses compact tiles and a bottom sheet.
  static const double phoneBreakpoint = 600;

  factory PosTokens.from(ThemeTokens t, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final card = t.solid(t.color.background.raised);
    final ink = t.color.content.primary;
    Color mix(Color a, Color b, double f) => Color.lerp(a, b, f)!;
    return PosTokens(
      card: card,
      sunk: mix(card, ink, dark ? 0.06 : 0.04),
      cardBorder: mix(card, ink, dark ? 0.14 : 0.10),
    );
  }

  /// Text style for the Pay screen's hero amount: the theme's display style at
  /// [heroAmountSize], with tabular figures so the digits do not jump.
  static TextStyle heroAmount(ThemeTokens t) => TextStyle(
        fontFamily: t.typography.displayFamily,
        fontSize: heroAmountSize,
        fontWeight: t.typography.display.fontWeight,
        height: t.typography.display.height,
        letterSpacing: t.typography.display.letterSpacing,
        color: t.color.content.primary,
        fontFeatures: kTabularFigures,
      );
}

extension PosTokenContext on BuildContext {
  /// Till-screen tokens for the active theme and brightness.
  PosTokens get pos => PosTokens.from(tokens, Theme.of(this).brightness);
}
