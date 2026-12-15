import 'package:flutter/material.dart';

class HuannongColors {
  static const Color huannongGreen = Color(0xFF00712F);
  static const Color huannongTeal = Color(0xFF176A5E);
  static const Color huannongGold = Color(0xFFB29873);
}

class CourseTone {
  final Color light;
  final Color onLight;
  final Color dark;
  final Color onDark;

  const CourseTone(this.light, this.onLight, this.dark, this.onDark);
}

final List<CourseTone> courseTones = [
  const CourseTone(
    Color(0xFFC6F2DC),
    Color(0xFF004C37),
    Color(0xFF21493A),
    Color(0xFF7FF2C6),
  ), // teal
  const CourseTone(
    Color(0xFFD9EAFF),
    Color(0xFF004571),
    Color(0xFF2B445D),
    Color(0xFFC4E0FF),
  ), // blue
  const CourseTone(
    Color(0xFFF1E3FF),
    Color(0xFF513082),
    Color(0xFF493C5D),
    Color(0xFFE8D5FF),
  ), // violet
  const CourseTone(
    Color(0xFFFFE1DF),
    Color(0xFF782625),
    Color(0xFF613634),
    Color(0xFFFFD2CF),
  ), // rose
  const CourseTone(
    Color(0xFFFFE3CD),
    Color(0xFF643700),
    Color(0xFF5C3B1A),
    Color(0xFFFFD5B1),
  ), // orange
  const CourseTone(
    Color(0xFFFDE7AC),
    Color(0xFF514000),
    Color(0xFF4E4115),
    Color(0xFFFFD965),
  ), // gold
  const CourseTone(
    Color(0xFFD4F0C6),
    Color(0xFF114D08),
    Color(0xFF31482A),
    Color(0xFFACEE97),
  ), // olive
  const CourseTone(
    Color(0xFFDFE8FF),
    Color(0xFF004186),
    Color(0xFF33425F),
    Color(0xFFCEDDFF),
  ), // indigo
];

const List<String> courseToneNames = [
  '青碧',
  '晴蓝',
  '藤紫',
  '珊瑚',
  '琥珀',
  '暖金',
  '青柠',
  '靛青',
];

CourseTone getCourseTone(String name, {int? overrideIndex}) {
  if (overrideIndex != null &&
      overrideIndex >= 0 &&
      overrideIndex < courseTones.length) {
    return courseTones[overrideIndex];
  }
  final code = name.trim().hashCode.abs();
  return courseTones[code % courseTones.length];
}

class AppTheme {
  static const ColorScheme defaultLightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF005622),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: HuannongColors.huannongGreen,
    onPrimaryContainer: Color(0xFFC9FFCC),
    secondary: Color(0xFF446647),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFC5EDC5),
    onSecondaryContainer: Color(0xFF2C4D30),
    tertiary: Color(0xFF7B581B),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFFFDDAF),
    onTertiaryContainer: Color(0xFF281800),
    error: Color(0xFFBA1A1A),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF93000A),
    surface: Color(0xFFF6FBF1),
    onSurface: Color(0xFF181D17),
    surfaceDim: Color(0xFFD6DCD2),
    surfaceBright: Color(0xFFF6FBF1),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF0F5EC),
    surfaceContainer: Color(0xFFEAEFE6),
    surfaceContainerHigh: Color(0xFFE5EAE0),
    surfaceContainerHighest: Color(0xFFDFE4DB),
    onSurfaceVariant: Color(0xFF3F493E),
    outline: Color(0xFF6F7A6D),
    outlineVariant: Color(0xFFBECABB),
    inverseSurface: Color(0xFF2C322C),
    onInverseSurface: Color(0xFFEDF2E9),
    inversePrimary: Color(0xFF7DDB8B),
  );

  static const ColorScheme defaultDarkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF7DDB8B),
    onPrimary: Color(0xFF003914),
    primaryContainer: HuannongColors.huannongGreen,
    onPrimaryContainer: Color(0xFFC9FFCC),
    secondary: Color(0xFFAAD0AA),
    onSecondary: Color(0xFF16371C),
    secondaryContainer: Color(0xFF2F5033),
    onSecondaryContainer: Color(0xFFC5EDC5),
    tertiary: Color(0xFFEDBF78),
    onTertiary: Color(0xFF432C00),
    tertiaryContainer: Color(0xFF604103),
    onTertiaryContainer: Color(0xFFFFDDAF),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Color(0xFF0F150F),
    onSurface: Color(0xFFDFE4DB),
    surfaceDim: Color(0xFF0F150F),
    surfaceBright: Color(0xFF353B34),
    surfaceContainerLowest: Color(0xFF0A0F0A),
    surfaceContainerLow: Color(0xFF181D17),
    surfaceContainer: Color(0xFF1C211B),
    surfaceContainerHigh: Color(0xFF262B25),
    surfaceContainerHighest: Color(0xFF313630),
    onSurfaceVariant: Color(0xFFBECABB),
    outline: Color(0xFF899487),
    outlineVariant: Color(0xFF3F493E),
    inverseSurface: Color(0xFFDFE4DB),
    onInverseSurface: Color(0xFF2C322C),
    inversePrimary: Color(0xFF006E2D),
  );

  static ThemeData light([ColorScheme? dynamicScheme]) =>
      _build(dynamicScheme ?? defaultLightScheme);
  static ThemeData dark([ColorScheme? dynamicScheme]) =>
      _build(dynamicScheme ?? defaultDarkScheme);

  /// 按钮按住时圆角收紧。[radius] 为空时平时是全圆角。
  static WidgetStateProperty<OutlinedBorder> buttonShape([double? radius]) =>
      WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.pressed)
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius == null ? 12 : 8),
              )
            : radius == null
            ? const StadiumBorder()
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius),
              ),
      );

  static ThemeData _build(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        color: scheme.surfaceContainerLow,
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      // 底栏：选中项用华农绿实心胶囊 + 浅色图标，标签加粗用主色；未选中保持中性灰绿。
      // 之前指示器是深绿而图标仍是深色，几乎看不清。
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(shape: buttonShape()),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(shape: buttonShape()),
      ),
      // 启用 2024 版进度条样式（圆头、断开的轨道）。
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        // ignore: deprecated_member_use
        year2023: false,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
