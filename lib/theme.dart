import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const brand = Color(0xFF00B8D9);
  static const brandDark = Color(0xFF0090AB);
  static const brandLight = Color(0xFFE0F7FB);
  static const text = Color(0xFF0F1B24);
  static const textMuted = Color(0xFF4A5A66);
  static const bg = Color(0xFFF4F7F9);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFD5DEE4);
  static const success = Color(0xFF12805C);
  static const successLight = Color(0xFFE3F6EE);
  static const warning = Color(0xFFB45F00);
  static const warningLight = Color(0xFFFFF2DC);
  static const danger = Color(0xFFC62828);
  static const dangerLight = Color(0xFFFDE8E8);
  static const grey = Color(0xFF8A99A5);
  static const neutral = Color(0xFFE8EDF1);
  static const white = Color(0xFFFFFFFF);
}

abstract final class Corner {
  static const double md = 12, lg = 18;
}

abstract final class Space {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24;
}

abstract final class FontSize {
  static const double sm = 14, md = 16, lg = 18, xl = 22, xxl = 28;
}

TextStyle textStyle(double size, {FontWeight weight = FontWeight.w400, Color color = AppColors.text}) =>
    TextStyle(fontSize: size, fontWeight: weight, color: color);

ThemeData buildTheme() {
  OutlineInputBorder border(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(Corner.md),
    borderSide: BorderSide(color: c, width: 1.5),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      primary: AppColors.brandDark,
      error: AppColors.danger,
      surface: AppColors.white,
    ),
    scaffoldBackgroundColor: AppColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.brand,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.white,
      hintStyle: const TextStyle(color: AppColors.grey),
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 16),
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.brandDark),
    ),
  );
}
