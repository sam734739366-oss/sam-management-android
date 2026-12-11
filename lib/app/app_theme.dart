import 'package:flutter/material.dart';

/// ألوان سطح المكتب SAM v0.15.0 نفسها (src/renderer/css/theme.css).
/// أي تعديل هنا يجب أن يطابق قيم سطح المكتب حرفياً حتى تتشابه النسختان.
abstract final class SamColors {
  static const brand = Color(0xFF0F766E); // --brand
  static const brand700 = Color(0xFF115E59); // --brand-700
  static const brand600 = Color(0xFF0D9488); // --brand-600
  static const brand500 = Color(0xFF14B8A6); // --brand-500
  static const brand300 = Color(0xFF5EEAD4); // --brand-300
  static const brand200 = Color(0xFF99F6E4); // --brand-200
  static const brand100 = Color(0xFFCCFBF1); // --brand-100
  static const brand050 = Color(0xFFF0FDFA); // --brand-050

  static const accent = Color(0xFFB45309); // --accent
  static const accent600 = Color(0xFF92400E); // --accent-600
  static const accent300 = Color(0xFFFCD34D); // --accent-300
  static const accent100 = Color(0xFFFEF3C7); // --accent-100
  static const accent050 = Color(0xFFFFFBEB); // --accent-050

  static const ink = Color(0xFF132A2E); // --ink
  static const inkSoft = Color(0xFF33525A); // --ink-soft
  static const muted = Color(0xFF33525A); // accessible secondary text
  static const label = Color(0xFF2B444A); // --label-fg

  static const bg = Color(0xFFF2F6F4); // --bg
  static const paper = Color(0xFFF7FAF8); // --paper
  static const surface = Color(0xFFFFFFFF); // --surface
  static const surface2 = Color(0xFFF6FAF8); // --surface-2
  static const surface3 = Color(0xFFE9F2EE); // --surface-3

  static const line = Color(0xFFD3E2DC); // --line
  static const lineStrong = Color(0xFFA9C4BA); // --line-strong
  static const controlBorder = Color(0xFF78978D); // --control-border
  static const focus = Color(0xFF0D9488); // --focus
  static const info = Color(0xFF0E7490); // --info

  static const danger = Color(0xFFB91C1C); // --c-adjust
  static const ok = Color(0xFF15803D); // --c-ok
  static const warn = Color(0xFFA16207); // --c-warn

  /// ألوان أنواع المستندات كما في سطح المكتب.
  static const docPlain = Color(0xFF475569);
  static const docBuy = Color(0xFF0F766E);
  static const docSell = Color(0xFFB45309);
  static const docSaleReturn = Color(0xFF7C3AED);
  static const docPurchaseReturn = Color(0xFFBE123C);
  static const docMove = Color(0xFF4338CA);
  static const docProduce = Color(0xFF047857);
  static const docGateIn = Color(0xFF0E7490);
  static const docGateOut = Color(0xFF0369A1);
  static const docIssue = Color(0xFFC2410C);
  static const docAdjust = Color(0xFFB91C1C);
}

/// لون نوع المستند كما في سطح المكتب (متغيرات --c-*).
Color docKindColor(String kind) {
  switch (kind) {
    case 'purchase':
      return SamColors.docBuy;
    case 'sale':
      return SamColors.docSell;
    case 'sale_return':
      return SamColors.docSaleReturn;
    case 'purchase_return':
      return SamColors.docPurchaseReturn;
    case 'transfer':
      return SamColors.docMove;
    case 'prod_receipt':
    case 'prod_issue':
      return SamColors.docProduce;
    case 'gate_in':
      return SamColors.docGateIn;
    case 'gate_out':
      return SamColors.docGateOut;
    case 'adjustment':
      return SamColors.docAdjust;
    case 'tolling_in':
      return SamColors.docIssue;
    default:
      return SamColors.docPlain;
  }
}

/// ثيم التطبيق: نفس ألوان وخطوط سطح المكتب (Tajawal للنص، Cairo للعناوين).
ThemeData buildSamTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    // Use the darker brand shade so white labels stay readable at normal brightness.
    primary: SamColors.brand700,
    onPrimary: Colors.white,
    primaryContainer: SamColors.brand100,
    onPrimaryContainer: SamColors.brand700,
    secondary: SamColors.accent,
    onSecondary: Colors.white,
    secondaryContainer: SamColors.accent100,
    onSecondaryContainer: SamColors.accent600,
    tertiary: SamColors.info,
    onTertiary: Colors.white,
    tertiaryContainer: SamColors.brand050,
    onTertiaryContainer: SamColors.brand700,
    error: SamColors.danger,
    onError: Colors.white,
    errorContainer: Color(0xFFFEE2E2),
    onErrorContainer: Color(0xFF7F1D1D),
    surface: SamColors.surface,
    onSurface: SamColors.ink,
    onSurfaceVariant: SamColors.inkSoft,
    outline: SamColors.controlBorder,
    outlineVariant: SamColors.line,
    shadow: Color(0x1A132A2E),
    scrim: Color(0x80132A2E),
    inverseSurface: SamColors.ink,
    onInverseSurface: SamColors.paper,
    inversePrimary: SamColors.brand300,
    surfaceTint: Colors.transparent,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Tajawal',
    scaffoldBackgroundColor: SamColors.bg,
    splashFactory: InkSparkle.splashFactory,
  );

  final textTheme = base.textTheme
      .apply(
        fontFamily: 'Tajawal',
        bodyColor: SamColors.ink,
        displayColor: SamColors.ink,
      )
      .copyWith(
        // أحجام مقاربة لأحجام سطح المكتب مع بقاء النص مقروءاً على الجوال.
        displaySmall: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
        headlineMedium: const TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
        headlineSmall: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
        titleLarge: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
        titleMedium: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
        titleSmall: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        bodyLarge: const TextStyle(fontSize: 15, height: 1.45),
        bodyMedium: const TextStyle(fontSize: 14, height: 1.45),
        bodySmall: const TextStyle(
          fontSize: 12.5,
          height: 1.4,
          color: SamColors.muted,
        ),
        labelLarge: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
        labelMedium: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          height: 1.2,
        ),
        labelSmall: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          height: 1.2,
        ),
      )
      // نعيد ضبط الخط بعد copyWith لأن الأنماط الثابتة لا ترث عائلة الخط.
      .apply(
        fontFamily: 'Tajawal',
        bodyColor: SamColors.ink,
        displayColor: SamColors.ink,
      );

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: const AppBarTheme(
      backgroundColor: SamColors.surface,
      foregroundColor: SamColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: Color(0x14000000),
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: SamColors.ink,
      ),
      iconTheme: IconThemeData(color: SamColors.inkSoft),
    ),
    cardTheme: CardThemeData(
      color: SamColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: SamColors.line),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: SamColors.line,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SamColors.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      hintStyle: const TextStyle(color: SamColors.muted, fontSize: 13.5),
      labelStyle: const TextStyle(color: SamColors.label, fontSize: 14),
      floatingLabelStyle: const TextStyle(
        color: SamColors.brand700,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      errorStyle: const TextStyle(color: SamColors.danger, fontSize: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: SamColors.controlBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: SamColors.lineStrong),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: SamColors.focus, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: SamColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: SamColors.danger, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SamColors.brand700,
        foregroundColor: Colors.white,
        disabledBackgroundColor: SamColors.surface3,
        disabledForegroundColor: SamColors.ink,
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: SamColors.brand700,
        minimumSize: const Size(48, 42),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        side: const BorderSide(color: SamColors.lineStrong),
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: SamColors.brand700,
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: SamColors.inkSoft),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: SamColors.brand700,
      foregroundColor: Colors.white,
      elevation: 2,
      extendedTextStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: SamColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: SamColors.brand100,
      elevation: 2,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? SamColors.brand700 : SamColors.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? SamColors.brand700 : SamColors.muted,
        );
      }),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: SamColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: SamColors.inkSoft,
      textColor: SamColors.ink,
      subtitleTextStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 12.5,
        color: SamColors.muted,
      ),
      titleTextStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        color: SamColors.ink,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: SamColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titleTextStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: SamColors.ink,
      ),
      contentTextStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 14,
        height: 1.5,
        color: SamColors.inkSoft,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: SamColors.ink,
      contentTextStyle: const TextStyle(fontFamily: 'Tajawal', fontSize: 13.5),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: SamColors.surface3,
      selectedColor: SamColors.brand100,
      labelStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 12.5,
        color: SamColors.inkSoft,
      ),
      side: const BorderSide(color: SamColors.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: SamColors.brand700,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.white
            : SamColors.surface,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? SamColors.brand700
            : SamColors.lineStrong,
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: SamColors.brand700,
      unselectedLabelColor: SamColors.muted,
      indicatorColor: SamColors.brand700,
      labelStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}
