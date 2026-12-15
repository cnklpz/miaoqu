import 'package:flutter/material.dart';

/// 主人界面：浅色、黑白、无渐变。
ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF111111),
    onPrimary: Colors.white,
    primaryContainer: Color(0xFFEDEDED),
    onPrimaryContainer: Color(0xFF111111),
    secondary: Color(0xFF444444),
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFE6E6E6),
    onSecondaryContainer: Color(0xFF111111),
    tertiary: Color(0xFF666666),
    onTertiary: Colors.white,
    error: Color(0xFFB00020),
    onError: Colors.white,
    surface: Colors.white,
    onSurface: Color(0xFF111111),
    onSurfaceVariant: Color(0xFF666666),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Color(0xFFFAFAFA),
    surfaceContainer: Color(0xFFF5F5F5),
    surfaceContainerHigh: Color(0xFFF0F0F0),
    surfaceContainerHighest: Color(0xFFEBEBEB),
    outline: Color(0xFFD6D6D6),
    outlineVariant: Color(0xFFE8E8E8),
    shadow: Colors.black,
    inverseSurface: Color(0xFF111111),
    onInverseSurface: Colors.white,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: const Color(0xFFF7F7F7));
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFF7F7F7),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ).copyWith(
      // 从主题字体派生，标题和正文用同一套字体回退
      titleTextStyle: base.textTheme.titleLarge?.copyWith(color: const Color(0xFF111111), fontSize: 20, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE6E6E6))),
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFFEAEAEA), space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: base.textTheme.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: const Color(0xFF111111),
        side: const BorderSide(color: Color(0xFFD0D0D0)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Colors.white,
      selectedColor: const Color(0xFF111111),
      labelStyle: base.textTheme.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w400),
      secondaryLabelStyle: base.textTheme.labelLarge?.copyWith(color: Colors.white),
      checkmarkColor: Colors.white,
      side: const BorderSide(color: Color(0xFFD6D6D6)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: Color(0xFF111111),
      inactiveTrackColor: Color(0xFFDDDDDD),
      thumbColor: Color(0xFF111111),
      overlayColor: Color(0x14000000),
      valueIndicatorColor: Color(0xFF111111),
      showValueIndicator: ShowValueIndicator.onDrag,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : const Color(0xFF999999)),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? const Color(0xFF111111) : const Color(0xFFE6E6E6)),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? const Color(0xFF111111) : Colors.white),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : const Color(0xFF111111)),
        side: WidgetStateProperty.all(const BorderSide(color: Color(0xFFD0D0D0))),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xFF111111),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}

/// 布局断点
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 840;
