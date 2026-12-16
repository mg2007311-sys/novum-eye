import 'package:material_ui/material_ui.dart';

/// The colours a screen may use beyond the Material scheme.
///
/// They are a [ThemeExtension], so one widget tree carries both the dark and
/// the light set and a screen never branches on brightness itself.
@immutable
class NvPalette extends ThemeExtension<NvPalette> {
  const NvPalette({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.hairline,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.accentSoft,
    required this.glow,
    required this.danger,
    required this.isDark,
  });

  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color hairline;
  final Color ink;
  final Color inkMuted;
  final Color accent;
  final Color accentSoft;
  final Color glow;
  final Color danger;
  final bool isDark;

  static const NvPalette dark = NvPalette(
    background: Color(0xFF07070A),
    surface: Color(0xFF121216),
    surfaceRaised: Color(0xFF1C1C22),
    hairline: Color(0x1FFFFFFF),
    ink: Color(0xFFF5F5F7),
    inkMuted: Color(0xFF9A9AA4),
    accent: Color(0xFF8B6CFF),
    accentSoft: Color(0x2E8B6CFF),
    glow: Color(0x5C6B4BD6),
    danger: Color(0xFFFF453A),
    isDark: true,
  );

  static const NvPalette light = NvPalette(
    background: Color(0xFFF2F2F7),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFF7F7FA),
    hairline: Color(0x14000000),
    ink: Color(0xFF0B0B0F),
    inkMuted: Color(0xFF6E6E76),
    accent: Color(0xFF6B4BD6),
    accentSoft: Color(0x1F6B4BD6),
    glow: Color(0x336B4BD6),
    danger: Color(0xFFD70015),
    isDark: false,
  );

  static NvPalette of(BuildContext context) =>
      Theme.of(context).extension<NvPalette>() ?? NvPalette.dark;

  @override
  NvPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceRaised,
    Color? hairline,
    Color? ink,
    Color? inkMuted,
    Color? accent,
    Color? accentSoft,
    Color? glow,
    Color? danger,
    bool? isDark,
  }) {
    return NvPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      hairline: hairline ?? this.hairline,
      ink: ink ?? this.ink,
      inkMuted: inkMuted ?? this.inkMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      glow: glow ?? this.glow,
      danger: danger ?? this.danger,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  NvPalette lerp(ThemeExtension<NvPalette>? other, double t) {
    if (other is! NvPalette) {
      return this;
    }
    return NvPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      glow: Color.lerp(glow, other.glow, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

/// One visual identity across phone, tablet and desktop.
///
/// Dark is the default: the product is a pair of glasses used in the street and
/// indoors, so the interface stays quiet and the content carries the light. A
/// light theme exists and follows the same rules.
class NovumTheme {
  const NovumTheme._();

  static const String fontFamily = 'Inter';
  static const Color purple = Color(0xFF6B4BD6);

  static ThemeData dark() => _build(NvPalette.dark, Brightness.dark);

  static ThemeData light() => _build(NvPalette.light, Brightness.light);

  static ThemeData _build(NvPalette palette, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
    ).copyWith(
      primary: palette.accent,
      onPrimary: brightness == Brightness.dark ? const Color(0xFF0A0614) : Colors.white,
      secondary: palette.accent,
      surface: palette.surface,
      onSurface: palette.ink,
      onSurfaceVariant: palette.inkMuted,
      error: palette.danger,
      outlineVariant: palette.hairline,
      surfaceContainerHighest: palette.surfaceRaised,
      surfaceContainerLowest: palette.surface,
    );

    final text = _textTheme(palette);

    return ThemeData(
      colorScheme: scheme,
      brightness: brightness,
      useMaterial3: true,
      fontFamily: fontFamily,
      textTheme: text,
      scaffoldBackgroundColor: palette.background,
      canvasColor: palette.background,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      extensions: <ThemeExtension<dynamic>>[palette],
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: NvPageTransitionsBuilder(),
          TargetPlatform.iOS: NvPageTransitionsBuilder(),
          TargetPlatform.macOS: NvPageTransitionsBuilder(),
          TargetPlatform.windows: NvPageTransitionsBuilder(),
          TargetPlatform.linux: NvPageTransitionsBuilder(),
          TargetPlatform.fuchsia: NvPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: palette.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: palette.hairline),
        ),
      ),
      dividerTheme: DividerThemeData(color: palette.hairline, space: 1, thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceRaised,
        hintStyle: text.bodyLarge?.copyWith(color: palette.inkMuted),
        labelStyle: text.bodyLarge?.copyWith(color: palette.inkMuted),
        floatingLabelStyle: text.labelLarge?.copyWith(color: palette.accent),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.accent, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.danger, width: 1.6),
        ),
        errorStyle: text.bodySmall?.copyWith(color: palette.danger),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 54),
          backgroundColor: palette.accent,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: palette.accentSoft,
          disabledForegroundColor: palette.inkMuted,
          elevation: 0,
          textStyle: text.titleMedium,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 24),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 54),
          foregroundColor: palette.ink,
          side: BorderSide(color: palette.hairline),
          textStyle: text.titleMedium,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 22),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.accent,
          textStyle: text.titleSmall,
          shape: const StadiumBorder(),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: palette.inkMuted),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.white : palette.inkMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? palette.accent : palette.surfaceRaised,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.transparent : palette.hairline,
        ),
        thumbIcon: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? const Icon(Icons.check, size: 14) : null,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        indicatorColor: palette.accentSoft,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 23,
            color: states.contains(WidgetState.selected) ? palette.accent : palette.inkMuted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected) ? palette.ink : palette.inkMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: palette.accentSoft,
        indicatorShape: const StadiumBorder(),
        selectedIconTheme: IconThemeData(color: palette.accent, size: 24),
        unselectedIconTheme: IconThemeData(color: palette.inkMuted, size: 24),
        selectedLabelTextStyle: text.labelMedium?.copyWith(color: palette.ink),
        unselectedLabelTextStyle: text.labelMedium?.copyWith(color: palette.inkMuted),
        useIndicator: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: palette.inkMuted),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: palette.surfaceRaised,
        contentTextStyle: text.bodyMedium?.copyWith(color: palette.ink),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.accent,
        linearTrackColor: palette.hairline,
        circularTrackColor: Colors.transparent,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.surfaceRaised,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: text.bodySmall?.copyWith(color: palette.ink),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: palette.inkMuted,
        textColor: palette.ink,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll<Color>(palette.inkMuted.withValues(alpha: 0.35)),
        thickness: const WidgetStatePropertyAll<double>(6),
        radius: const Radius.circular(3),
      ),
    );
  }

  /// Inter at Apple's proportions: tight tracking on the big sizes, roomy on
  /// the small ones, and never more than three weights on one screen.
  static TextTheme _textTheme(NvPalette palette) {
    return TextTheme(
      displayLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 42,
        height: 1.08,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.4,
        color: palette.ink,
      ),
      displayMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 34,
        height: 1.12,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.0,
        color: palette.ink,
      ),
      displaySmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 30,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
        color: palette.ink,
      ),
      headlineMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 25,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.5,
        color: palette.ink,
      ),
      headlineSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 22,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.35,
        color: palette.ink,
      ),
      titleLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 19,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: palette.ink,
      ),
      titleMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: palette.ink,
      ),
      titleSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        height: 1.35,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        color: palette.ink,
      ),
      bodyLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        height: 1.45,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.1,
        color: palette.ink,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14.5,
        height: 1.45,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.05,
        color: palette.ink,
      ),
      bodySmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12.5,
        height: 1.4,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        color: palette.inkMuted,
      ),
      labelLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 13.5,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        color: palette.ink,
      ),
      labelMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: palette.inkMuted,
      ),
      labelSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
        color: palette.inkMuted,
      ),
    );
  }
}

/// A page arrives the way an Apple sheet does: a short fade with a small rise.
class NvPageTransitionsBuilder extends PageTransitionsBuilder {
  const NvPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.015), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }
}
