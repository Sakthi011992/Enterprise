// Size tokens for the Dec 2026 redesigns of the Kitchen display, Dashboard
// and Menu (Designer audit PR #30, options KDS A, Dashboard B, Menu B).
//
// Why a separate set: the token JSON contract (`ThemeTokens`) has no size
// group, and a new required key would make every stored theme fail to parse.
// Colours always come from the active theme; only sizes live here, the same
// way `PosTokens` and `NavTokens` do.

/// Kitchen display sizes, in logical px.
abstract final class KdsTokens {
  /// Narrowest a ticket gets before the board drops a ticket column.
  static const double ticketMinWidth = 260;

  /// Coloured ticket header (age, icon, label, timer).
  static const double headerHeight = 48;

  /// Item line text and its modifier line, at text size 100 %.
  static const double itemText = 18;
  static const double modifierText = 14;

  /// Age timer in the ticket header.
  static const double timerText = 22;

  /// Text size steps for the A− / A+ buttons (per device).
  static const List<double> textScales = [0.85, 1.0, 1.15, 1.3, 1.5];

  /// Width at which the board shows New wider than the other columns.
  static const double wideBoard = 1024;
}

/// Dashboard sizes, in logical px.
abstract final class DashTokens {
  /// Narrowest a KPI card gets before the strip wraps to two rows.
  static const double kpiMinWidth = 200;

  /// Sparkline in a KPI card.
  static const double sparkWidth = 72;
  static const double sparkHeight = 24;

  /// Hourly sales chart height.
  static const double chartHeight = 220;

  /// Right-hand column (Right now, Payments) on tablet and web.
  static const double sideColumn = 300;

  /// Payment mix bar.
  static const double mixBarHeight = 10;

  /// Width at which the chart and the side column sit side by side.
  static const double wideBreakpoint = 900;

  /// Below this content width the page uses the phone side margin (sm).
  static const double phoneBreakpoint = 600;
}

/// Menu & products sizes, in logical px.
abstract final class MenuTokens {
  /// Side editor on tablet and web.
  static const double editorWidth = 380;

  /// Width at which the editor opens beside the list instead of full screen.
  static const double sideEditorBreakpoint = 1000;

  /// Price column in the product table.
  static const double priceColumn = 120;

  /// Tax column in the product table.
  static const double taxColumn = 130;

  /// Status column in the product table.
  static const double statusColumn = 130;

  /// Till tile preview in the editor.
  static const double previewWidth = 180;

  /// Category column in the product table.
  static const double categoryColumn = 160;

  /// Product table row height (also the tap target).
  static const double rowHeight = 56;

  /// Below this list width the table drops the category and tax columns.
  static const double tableBreakpoint = 720;

  /// Widest the floating bulk bar grows.
  static const double bulkBarMaxWidth = 760;
}

/// Categorical chart colours (identity, not status), first slots of the
/// validated default data-viz palette, in fixed order: never cycled, never
/// reused for status. Light and dark are separately stepped for their surface.
/// Used by the dashboard payment mix (UPI, Cash, Card); "Other" uses the
/// theme's muted text colour.
abstract final class ChartTokens {
  static const List<int> seriesLight = [0xFF257DE0, 0xFFF47230, 0xFF00B894];
  static const List<int> seriesDark = [0xFF338CED, 0xFFE76624, 0xFF00A888];

  /// Rounded data end of a bar, and the surface gap between adjacent fills.
  static const double barEndRadius = 4;
  static const double fillGap = 2;

  /// Comparison line and sparkline stroke.
  static const double lineWidth = 2;
}

/// Sizes for back-office list screens with a detail panel (inventory,
/// purchasing, staff).
abstract final class BackOfficeTokens {
  /// Detail panel beside the list on tablet and web.
  static const double detailWidth = 360;

  /// Width at which the detail panel opens beside the list instead of as a sheet.
  static const double sideBreakpoint = 1000;

  /// Narrowest stat tile; tiles wrap to two columns on phones.
  static const double statMinWidth = 150;

  /// Height of the small usage chart in a detail panel.
  static const double useChartHeight = 64;

  /// Width of a two-option switch at the top of a page (Accounting Daily / Books).
  static const double groupBarWidth = 280;

  /// Roster: staff column, hours column, initials circle, shift block height,
  /// the shift block in the phone day view, and the phone day chips.
  static const double staffColumn = 168;
  static const double hoursColumn = 56;
  static const double avatar = 32;
  static const double shiftBlockHeight = 32;
  static const double dayShiftWidth = 96;
  static const double dayChipHeight = 48;

  /// Row height in back-office tables (also the tap target).
  static const double rowHeight = 56;

  /// Quantity and status columns in back-office tables.
  static const double qtyColumn = 120;
  static const double statusColumn = 120;
}

/// Number keypad used for counting and cash entry.
abstract final class KeypadTokens {
  /// Key height (and minimum width). 64 dp so a gloved or wet finger hits it.
  static const double key = 64;

  /// Widest the keypad grows on tablet and web.
  static const double maxWidth = 420;
}

/// Guest-facing pages: booking, queue, QR ordering, online ordering, kiosk.
abstract final class GuestTokens {
  /// Booking: date chips shown before "More dates", and their size.
  static const int dateChips = 8;
  static const double dateChipWidth = 56;
  static const double dateChipHeight = 64;

  /// Booking: party sizes shown as buttons; larger parties use a picker.
  static const int partyButtons = 8;
  /// Area choice on booking: names need room, so the bar scrolls on a phone.
  static const double areaSegment = 96;
  static const double minSegment = 36;

  /// Queue status: the big position number.
  static const double positionSize = 72;

  /// Dish card photo and the veg / non-veg mark.
  static const double dishPhoto = 96;
  static const double foodMark = 14;

  /// Online board: the accept countdown ring.
  static const double countdownRing = 36;

  /// Kiosk: headline size, QR size.
  static const double kioskHeadline = 64;
  static const double kioskHeadlinePhone = 36;
  static const double kioskQr = 120;

  /// Online ordering: "Your order" panel beside the menu on wide screens.
  static const double orderPanelWidth = 340;
  static const double orderPanelBreakpoint = 1100;
}

/// Online orders board.
class OnlineTokens {
  OnlineTokens._();

  /// Below this card width Accept and Reject stack instead of sitting side by side.
  static const double cardButtonsRowMin = 220;
}

/// Sign-in screens.
class SignInTokens {
  SignInTokens._();

  /// From this width the brand panel sits beside the form.
  static const double splitBreakpoint = 900;
  static const double formMaxWidth = 400;
  static const double logoTile = 36;
  static const double brandHeadline = 44;

  /// Outlet picker shows a search box from this many outlets.
  static const int pickerSearchFrom = 4;
}

/// Settings > Subscription.
class SubTokens {
  SubTokens._();

  static const double moduleCardMinWidth = 260;
  static const double moduleIcon = 36;
  static const double outletSelectWidth = 220;
}

/// Platform console: the striped band that tells staff they are not in a
/// venue account.
abstract final class PlatformTokens {
  static const double bandHeight = 24;
  static const double stripeWidth = 12;
}

/// Theme editor.
abstract final class ThemeEditorTokens {
  /// Room under the app bar for the Light / Dark bar.
  static const double modeBarHeight = 56;
}

/// Ready to serve (captain phone).
abstract final class ServeTokens {
  /// Served button: 56 dp, in thumb reach.
  static const double servedButtonHeight = 56;

  /// Cards go two to a row from this width.
  static const double twoColumnFrom = 720;
}

/// Bar tabs.
abstract final class TabTokens {
  /// Spend meter thickness.
  static const double meterHeight = 6;

  /// Cards (with Add drinks) from this width; compact rows below it.
  static const double cardsFrom = 700;
  static const double cardMinWidth = 300;
  static const double filterBarWidth = 560;
  static const double filterMinSegment = 96;
  static const double bartenderWidth = 220;

  /// Room under the last phone row for the Open tab button.
  static const double fabClearance = 88;
}

/// Orders list.
abstract final class OrderTokens {
  /// The order opens beside the list from this width.
  static const double sideDetailFrom = 1000;
  static const double sideDetailWidth = 380;

  /// Cards instead of a table below this width.
  static const double cardsBelow = 700;
  static const double dateBarWidth = 420;
  static const double statusBarWidth = 620;
  static const double statusMinSegment = 84;
}

/// Staff PIN sign-in.
abstract final class PinTokens {
  /// Keypad keys: 72 dp.
  static const double key = 72;
  static const double avatar = 56;
  static const double faceAvatar = 44;
  static const double faceTileWidth = 150;
  static const double padPanelWidth = 360;
  static const double nameChipRow = 56;
}

/// Ask AI panel.
abstract final class AskAiTokens {
  static const double panelWidth = 380;

  /// Share of the screen height the phone sheet takes.
  static const double sheetHeight = 0.85;
}

/// POS quick start (Start an order).
abstract final class QuickStartTokens {
  /// Quick takeaway sits beside the tables from this width.
  static const double sidePanelFrom = 900;
  static const double sidePanelWidth = 260;
  static const double tileMinWidth = 150;
  static const double tileAspect = 1.15;
  static const double areaBarWidth = 420;

  /// Header actions sit beside the title from this width; below it they fold
  /// into one "More actions" menu so the title stays on one line.
  static const double inlineActionsFrom = 600;

  /// Room under the last row for the phone's Takeaway button.
  static const double fabClearance = 72;
}

/// AppSegmentedBar sizes.
abstract final class SegmentedBarTokens {
  /// Narrowest a segment may be in the phone (stacked: icon above label)
  /// layout before the bar falls back to sideways scrolling. Stacked labels
  /// may take two lines, so a 360 dp phone still fits four or five options.
  static const double minStackedSegmentWidth = 64;

  /// Label lines in the stacked layout ("Bar / counter").
  static const int stackedLabelLines = 2;
}
