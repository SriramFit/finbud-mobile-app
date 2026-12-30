import 'package:flutter/material.dart';

/// Light-palette constants. Kept for print/PDF colors, member colors, and
/// non-widget code. Widget code should prefer `context.palette` (below) so
/// the dark appearance works.
class AppColors {
  static const background = Color(0xFFF2F7F4);
  static const surface = Colors.white;
  static const ink = Color(0xFF121A17);
  // Darkened for WCAG AA contrast (>=4.5:1) at the small sizes this color
  // is used for (subtitles, hints, section labels) on white/background.
  static const muted = Color(0xFF5E6E67);
  static const line = Color(0xFFDCE8E2);

  static const primary = Color(0xFF1F8F72);
  static const primaryDeep = Color(0xFF166B55);
  static const primarySoft = Color(0xFFDFF1E9);

  static const income = Color(0xFF1A8C64);
  // Darkened from 0xFFD14B4B so expense amounts meet 4.5:1 on white and on
  // expenseSoft at normal text sizes.
  static const expense = Color(0xFFCC4A4A);
  static const expenseSoft = Color(0xFFFBECEC);
  static const amber = Color(0xFFD89A1A);
  static const amberSoft = Color(0xFFFBF2DA);

  static const memberPalette = [
    Color(0xFF5B8DEF),
    Color(0xFF2FA8A0),
    Color(0xFFE0A21A),
    Color(0xFFE07A6A),
    Color(0xFF3FA77A),
    Color(0xFF7C8AE6),
    Color(0xFFB06A9E),
    Color(0xFF8A9490),
  ];
}

/// Theme-aware palette. Access via `context.palette` in widget code.
class FinBudPalette extends ThemeExtension<FinBudPalette> {
  const FinBudPalette({
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.primary,
    required this.primaryDeep,
    required this.primarySoft,
    required this.income,
    required this.expense,
    required this.expenseSoft,
    required this.amber,
    required this.amberSoft,
    required this.wash,
    required this.chartIncomeMuted,
    required this.chartExpenseMuted,
    required this.amberInk,
    required this.amberLine,
  });

  final Color background;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color line;
  final Color primary;
  final Color primaryDeep;
  final Color primarySoft;
  final Color income;
  final Color expense;
  final Color expenseSoft;
  final Color amber;
  final Color amberSoft;

  /// Subtle filled surfaces (inputs, metric strips, progress tracks).
  final Color wash;
  final Color chartIncomeMuted;
  final Color chartExpenseMuted;
  final Color amberInk;
  final Color amberLine;

  static const light = FinBudPalette(
    background: AppColors.background,
    surface: AppColors.surface,
    ink: AppColors.ink,
    muted: AppColors.muted,
    line: AppColors.line,
    primary: AppColors.primary,
    primaryDeep: AppColors.primaryDeep,
    primarySoft: AppColors.primarySoft,
    income: AppColors.income,
    expense: AppColors.expense,
    expenseSoft: AppColors.expenseSoft,
    amber: AppColors.amber,
    amberSoft: AppColors.amberSoft,
    wash: Color(0xFFF7FAF8),
    chartIncomeMuted: Color(0xFF5FAE8D),
    chartExpenseMuted: Color(0xFFD08A8A),
    amberInk: Color(0xFF8A5A12),
    amberLine: Color(0xFFE3CFA0),
  );

  // Dark palette tuned to a mint-on-charcoal fintech look (sage accent, deep
  // green-black surfaces) to match the requested reference direction.
  static const dark = FinBudPalette(
    background: Color(0xFF0F1513),
    surface: Color(0xFF18211E),
    ink: Color(0xFFEDF4F1),
    muted: Color(0xFF9AA9A3),
    line: Color(0xFF2A3632),
    primary: Color(0xFF8ADCC0),
    primaryDeep: Color(0xFFB7EBDD),
    primarySoft: Color(0xFF1A3A32),
    income: Color(0xFF7DD9A8),
    expense: Color(0xFFF08A84),
    expenseSoft: Color(0xFF3A2424),
    amber: Color(0xFFE6B35A),
    amberSoft: Color(0xFF3A2F18),
    wash: Color(0xFF1D2825),
    chartIncomeMuted: Color(0xFF4F9E82),
    chartExpenseMuted: Color(0xFFA86A6A),
    amberInk: Color(0xFFF2CC7A),
    amberLine: Color(0xFF6A5426),
  );

  @override
  FinBudPalette copyWith({
    Color? background,
    Color? surface,
    Color? ink,
    Color? muted,
    Color? line,
    Color? primary,
    Color? primaryDeep,
    Color? primarySoft,
    Color? income,
    Color? expense,
    Color? expenseSoft,
    Color? amber,
    Color? amberSoft,
    Color? wash,
    Color? chartIncomeMuted,
    Color? chartExpenseMuted,
    Color? amberInk,
    Color? amberLine,
  }) {
    return FinBudPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      line: line ?? this.line,
      primary: primary ?? this.primary,
      primaryDeep: primaryDeep ?? this.primaryDeep,
      primarySoft: primarySoft ?? this.primarySoft,
      income: income ?? this.income,
      expense: expense ?? this.expense,
      expenseSoft: expenseSoft ?? this.expenseSoft,
      amber: amber ?? this.amber,
      amberSoft: amberSoft ?? this.amberSoft,
      wash: wash ?? this.wash,
      chartIncomeMuted: chartIncomeMuted ?? this.chartIncomeMuted,
      chartExpenseMuted: chartExpenseMuted ?? this.chartExpenseMuted,
      amberInk: amberInk ?? this.amberInk,
      amberLine: amberLine ?? this.amberLine,
    );
  }

  @override
  FinBudPalette lerp(ThemeExtension<FinBudPalette>? other, double t) {
    if (other is! FinBudPalette) return this;
    Color lerpColor(Color a, Color b) => Color.lerp(a, b, t)!;
    return FinBudPalette(
      background: lerpColor(background, other.background),
      surface: lerpColor(surface, other.surface),
      ink: lerpColor(ink, other.ink),
      muted: lerpColor(muted, other.muted),
      line: lerpColor(line, other.line),
      primary: lerpColor(primary, other.primary),
      primaryDeep: lerpColor(primaryDeep, other.primaryDeep),
      primarySoft: lerpColor(primarySoft, other.primarySoft),
      income: lerpColor(income, other.income),
      expense: lerpColor(expense, other.expense),
      expenseSoft: lerpColor(expenseSoft, other.expenseSoft),
      amber: lerpColor(amber, other.amber),
      amberSoft: lerpColor(amberSoft, other.amberSoft),
      wash: lerpColor(wash, other.wash),
      chartIncomeMuted: lerpColor(chartIncomeMuted, other.chartIncomeMuted),
      chartExpenseMuted: lerpColor(chartExpenseMuted, other.chartExpenseMuted),
      amberInk: lerpColor(amberInk, other.amberInk),
      amberLine: lerpColor(amberLine, other.amberLine),
    );
  }
}

extension FinBudPaletteContext on BuildContext {
  FinBudPalette get palette =>
      Theme.of(this).extension<FinBudPalette>() ?? FinBudPalette.light;
}

/// Readable foreground (white or near-black) on [background], for text on
/// arbitrary member/category colors.
Color contrastOnColor(Color background) =>
    ThemeData.estimateBrightnessForColor(background) == Brightness.dark
    ? Colors.white
    : const Color(0xFF121A17);

ThemeData buildAppTheme({Brightness brightness = Brightness.light}) {
  final dark = brightness == Brightness.dark;
  final palette = dark ? FinBudPalette.dark : FinBudPalette.light;
  final scheme = dark
      ? ColorScheme.dark(
          primary: palette.primary,
          onPrimary: const Color(0xFF06231C),
          primaryContainer: palette.primarySoft,
          onPrimaryContainer: palette.primaryDeep,
          secondary: palette.amber,
          onSecondary: const Color(0xFF3A2A00),
          surface: palette.surface,
          onSurface: palette.ink,
          error: palette.expense,
          onError: Colors.white,
          outline: palette.line,
        )
      : ColorScheme.light(
          primary: palette.primary,
          onPrimary: Colors.white,
          primaryContainer: palette.primarySoft,
          onPrimaryContainer: palette.primaryDeep,
          secondary: palette.amber,
          onSecondary: Colors.white,
          surface: palette.surface,
          onSurface: palette.ink,
          error: palette.expense,
          onError: Colors.white,
          outline: palette.line,
        );

  final base = ThemeData(
    brightness: brightness,
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.background,
  );

  return base.copyWith(
    extensions: [palette],
    textTheme: base.textTheme
        .apply(bodyColor: palette.ink, displayColor: palette.ink)
        .copyWith(
          // App type scale (matches the sizes screens already use).
          // Tabular figures keep money/dates aligned in columns.
          headlineMedium: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            height: 1.2,
            color: palette.ink,
          ),
          titleLarge: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
          titleMedium: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: palette.ink,
          ),
          bodyMedium: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: palette.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          bodySmall: TextStyle(
            fontSize: 12.5,
            height: 1.4,
            color: palette.muted,
          ),
          labelLarge: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: palette.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          labelSmall: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
            color: palette.muted,
          ),
        ),
    dividerColor: palette.line,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: palette.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.wash,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.expense),
      ),
      hintStyle: TextStyle(color: palette.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.primary,
        foregroundColor: dark ? const Color(0xFF06231C) : Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.ink,
        minimumSize: const Size.fromHeight(48),
        side: BorderSide(color: palette.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      side: BorderSide(color: palette.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: palette.ink,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: palette.primarySoft,
      height: 68,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11.5,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? palette.primary
              : palette.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected)
              ? palette.primary
              : palette.muted,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.ink,
      contentTextStyle: TextStyle(
        color: dark ? palette.background : Colors.white,
        fontSize: 14,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: palette.muted,
      textColor: palette.ink,
    ),
  );
}
