/// Spacing, geometry, breakpoint, and tap-target constants for Vynl.
abstract final class VynlSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  static const double artworkRadius = 10;
  static const double controlRadius = 12;
  static const double panelRadius = 18;
  static const double heroRadius = 20;
  static const double playerArtRadius = 24;
  static const double pillRadius = 999;

  static const double minTouchTarget = 48;
  static const double expandedBreakpoint = 600;
  static const double maxContentWidth = 840;

  static double pageHorizontalPadding(double viewportWidth) {
    return viewportWidth >= expandedBreakpoint ? lg : md;
  }
}
