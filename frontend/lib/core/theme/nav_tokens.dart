// Size tokens for the app navigation (section rail, page tabs, phone bottom
// bar) from agents/designer/designs/navigation/HANDOFF.md.
//
// Why a separate set: the token JSON contract (`ThemeTokens`) has no size
// group, and a new required key would make every stored theme fail to parse.
// Colours come from the theme's own tokens; only sizes live here, the same way
// `PosTokens` holds the till sizes.

/// Sizes the navigation shares, in logical px.
abstract final class NavTokens {
  /// Width of the section rail on tablet and web (`size.navRail`).
  static const double navRail = 88;

  /// Selected-item pill behind a rail or bottom-bar icon (`size.navIndicator`).
  static const double navIndicatorWidth = 56;
  static const double navIndicatorHeight = 32;

  /// Smallest tap target for a rail item, page tab or dropdown row.
  static const double navTarget = 48;

  /// Height of the top bar.
  static const double topBar = 56;

  /// Width of the "N more" dropdown on a phone.
  static const double moreMenuWidth = 300;

  /// Most columns of cards on Settings home, and the narrowest a card gets
  /// before the grid drops a column.
  static const int settingsMaxColumns = 3;
  static const double settingsCardMinWidth = 320;

  /// Width at and above which the rail and full tab row replace the phone
  /// bottom bar and "3 + N more" tabs.
  static const double railBreakpoint = 768;

  /// Settings pages: the list of the area's other pages beside the page, from
  /// this content width up.
  static const double settingsSideBreakpoint = 960;
  static const double settingsSideWidth = 232;

  /// Phone top bar: from this width up it has room for the page search icon
  /// next to the title. Below it, search is the field at the top of More.
  static const double topBarSearchBreakpoint = 520;

  /// Room the title needs before "Settings" fits beside the back arrow.
  static const double topBarCrumbMinWidth = 130;
}
