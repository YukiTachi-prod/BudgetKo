import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  // ── Color Tokens: Light (Smooth Minimalism & Flat Design) ────────
  static const Color lightBg = Color(0xFFF6F7F9); // Crisp soft canvas
  static const Color lightCard = Color(0xFFFFFFFF); // Pure flat elevated surface
  static const Color lightSurfaceSubtle = Color(0xFFEDF0F5); // Tonal recessed fill
  static const Color lightBorder = Color(0xFFE6E9F0); // Hairline subtle border
  static const Color lightText = Color(0xFF141820); // Deep ink charcoal
  static const Color lightSubtext = Color(0xFF68707E); // Calm slate gray
  static const Color lightAccent = Color(0xFF2F6FED); // Clean flat cobalt

  // ── Color Tokens: Dark (Velvet Obsidian Minimalism) ──────────────
  static const Color darkBg = Color(0xFF0F1115); // Deep matte obsidian
  static const Color darkCard = Color(0xFF181B22); // Smooth slate surface
  static const Color darkSurfaceSubtle = Color(0xFF222631); // Tonal recessed fill
  static const Color darkBorder = Color(0xFF272B36); // Subtle hairline border
  static const Color darkText = Color(0xFFF3F5F8); // Crisp soft white
  static const Color darkSubtext = Color(0xFF8E96A4); // Cool muted slate
  static const Color darkAccent = Color(0xFF5B8DEF); // Luminous flat cobalt

  // ── Semantic Status Colors (Flat & Accessible) ───────────────────
  static Color incomeColor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF4ADE80)
          : const Color(0xFF16A34A);

  static Color expenseColor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFFF87171)
          : const Color(0xFFE04556);

  static Color transferColor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF60A5FA)
          : const Color(0xFF2F6FED);

  static Color warningColor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFFFBBF24)
          : const Color(0xFFD97706);

  static Color resolvedColor(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF2DD4BF)
          : const Color(0xFF0D9488);

  static Color surfaceSubtle(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurfaceSubtle
          : lightSurfaceSubtle;

  static Color contrastOn(Color color) =>
      ThemeData.estimateBrightnessForColor(color) == Brightness.dark
          ? Colors.white
          : const Color(0xFF141820);

  // ── Smooth Corner Radii ──────────────────────────────────────────
  static const double radius = 18.0;
  static const double innerRadius = 14.0;
  static const double buttonRadius = 14.0;
  static const double pillRadius = 999.0;
  static const double chipRadius = 12.0;
  static const double dialogRadius = 22.0;

  // ── Smooth Shape Helpers (pills, chips, badges) ──────────────────
  static RoundedSuperellipseBorder squircleShape({
    double radius = pillRadius,
    BorderSide side = BorderSide.none,
  }) => RoundedSuperellipseBorder(
    borderRadius: BorderRadius.circular(radius),
    side: side,
  );

  static ShapeDecoration squircleDecoration({
    Color? color,
    double radius = pillRadius,
    BorderSide side = BorderSide.none,
  }) => ShapeDecoration(
    color: color,
    shape: squircleShape(radius: radius, side: side),
  );

  // ── Clean Sans-Serif Font Fallbacks ──────────────────────────────
  static const String fontFamily = 'Inter';
  static const List<String> fontFamilyFallback = [
    'Helvetica Neue',
    'Helvetica',
    'Arial',
    'sans-serif',
  ];

  static ThemeData light([Color? accentColor]) => _build(
    brightness: Brightness.light,
    bg: lightBg,
    surface: lightCard,
    surfaceSubtleColor: lightSurfaceSubtle,
    border: lightBorder,
    text: lightText,
    subtext: lightSubtext,
    accent: accentColor ?? lightAccent,
  );

  static ThemeData dark([Color? accentColor]) => _build(
    brightness: Brightness.dark,
    bg: darkBg,
    surface: darkCard,
    surfaceSubtleColor: darkSurfaceSubtle,
    border: darkBorder,
    text: darkText,
    subtext: darkSubtext,
    accent: accentColor ?? darkAccent,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color bg,
    required Color surface,
    required Color surfaceSubtleColor,
    required Color border,
    required Color text,
    required Color subtext,
    required Color accent,
  }) {
    final isDark = brightness == Brightness.dark;
    final onAccent = contrastOn(accent);
    final errorColor = expenseColor(brightness);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: bg,
      cardColor: surface,
      dividerColor: border,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      hoverColor: accent.withValues(alpha: 0.05),
      splashColor: Colors.transparent,
      highlightColor: accent.withValues(alpha: 0.06),
      splashFactory: NoSplash.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accent,
        onPrimary: onAccent,
        secondary: subtext,
        onSecondary: isDark ? darkBg : Colors.white,
        error: errorColor,
        onError: Colors.white,
        surface: surface,
        onSurface: text,
        outline: border,
        outlineVariant: border,
        tertiary: subtext,
        onTertiary: bg,
        primaryContainer: accent.withValues(alpha: isDark ? 0.2 : 0.12),
        onPrimaryContainer: accent,
        secondaryContainer: surfaceSubtleColor,
        onSecondaryContainer: text,
        surfaceContainerHighest: surfaceSubtleColor,
        surfaceContainerHigh: surface,
        surfaceContainer: surface,
        surfaceContainerLow: bg,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: text, size: 21),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
          borderRadius: BorderRadius.circular(pillRadius),
        ),
        labelColor: accent,
        unselectedLabelColor: subtext,
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: accent,
        unselectedItemColor: subtext,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        showUnselectedLabels: true,
        selectedLabelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 11,
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1.0, space: 1),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceSubtleColor,
        selectedColor: accent.withValues(alpha: isDark ? 0.24 : 0.14),
        disabledColor: surfaceSubtleColor,
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: text,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12.5,
          color: accent,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(pillRadius),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceSubtleColor,
        border: UnderlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(innerRadius),
        ),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(innerRadius),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: accent, width: 2.0),
          borderRadius: BorderRadius.circular(innerRadius),
        ),
        errorBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: errorColor, width: 1.5),
          borderRadius: BorderRadius.circular(innerRadius),
        ),
        focusedErrorBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: errorColor, width: 2.0),
          borderRadius: BorderRadius.circular(innerRadius),
        ),
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          color: subtext,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: TextStyle(
          fontFamily: fontFamily,
          color: subtext,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: TextStyle(
          fontFamily: fontFamily,
          color: subtext.withValues(alpha: 0.75),
          fontSize: 13.5,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        isDense: false,
      ),
      textTheme: TextTheme(
        displayLarge: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 40,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.2,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 30,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 14.5,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 13.5,
          height: 1.45,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: subtext,
          fontSize: 12,
          height: 1.4,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        titleSmall: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        labelMedium: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: subtext,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        labelSmall: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: subtext,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        constraints: const BoxConstraints(minWidth: 400, maxWidth: 480),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: subtext,
          fontSize: 13.5,
          height: 1.45,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(dialogRadius),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFF282D3A) : const Color(0xFF1A1F2B),
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(innerRadius),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border, width: 1.0),
        ),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: text,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          minimumSize: const Size(0, 42),
          elevation: 0,
          shadowColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          enableFeedback: false,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          splashFactory: NoSplash.splashFactory,
          enableFeedback: false,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          backgroundColor: Colors.transparent,
          side: BorderSide(color: border, width: 1.2),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          minimumSize: const Size(0, 42),
          elevation: 0,
          splashFactory: NoSplash.splashFactory,
          enableFeedback: false,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: subtext,
          splashFactory: NoSplash.splashFactory,
          enableFeedback: false,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: onAccent,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        splashColor: Colors.transparent,
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        enableFeedback: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(pillRadius),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return accent;
            }
            return surfaceSubtleColor;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return onAccent;
            }
            return subtext;
          }),
          side: WidgetStateProperty.all(BorderSide.none),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(innerRadius),
            ),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStateProperty.all(Colors.transparent),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isDark ? const Color(0xFF6B7280) : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return isDark ? const Color(0xFF2B303E) : const Color(0xFFD5DAE3);
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(onAccent),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: border, width: 1.5),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(innerRadius),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
    );
  }

  // ── Clean, Balanced Flat Category Palette ────────────────────────
  static const _categoryPalette = [
    Color(0xFF3B82F6), // Flat Blue
    Color(0xFF10B981), // Flat Emerald
    Color(0xFFF59E0B), // Flat Amber
    Color(0xFFEC4899), // Flat Rose
    Color(0xFF8B5CF6), // Flat Violet
    Color(0xFF06B6D4), // Flat Cyan
    Color(0xFFEF4444), // Flat Coral
    Color(0xFF64748B), // Flat Slate
  ];

  static Color categoryColor(String category) {
    final index =
        category.toLowerCase().hashCode.abs() % _categoryPalette.length;
    return _categoryPalette[index];
  }
}
