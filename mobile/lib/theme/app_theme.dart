import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  static const primary = Color(0xFF2E9D63), light = Color(0xFFA8E6B2), mint = Color(0xFFDDF7E5), soft = Color(0xFFF1FBF3), dark = Color(0xFF145A3A), tech = Color(0xFF43C98B);
  static const text = Color(0xFF18352A), muted = Color(0xFF5C7065), background = Color(0xFFF7FCF8), line = Color(0xFFDCEBE1);

  /// Hijau yang cukup gelap untuk teks putih (kontras 4,9:1).
  static const action = Color(0xFF1F7F4D);
  static const danger = Color(0xFFC23B31), warning = Color(0xFFB26A00), info = Color(0xFF2B7FD1), neutral = Color(0xFF6B7280);

  /// Warna wadah mengikuti kebiasaan pemilahan di Indonesia.
  static const category = {'ORGANIK': primary, 'ANORGANIK': info, 'RESIDU': neutral, 'B3': Color(0xFFD1453B)};
}

class Space {
  static const page = EdgeInsets.fromLTRB(20, 16, 20, 32);
  static const radius = 14.0;
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.primary).copyWith(primary: AppColors.action, onPrimary: Colors.white, primaryContainer: AppColors.mint, onPrimaryContainer: AppColors.dark, secondary: AppColors.primary, secondaryContainer: AppColors.mint, onSecondaryContainer: AppColors.dark, surface: Colors.white, onSurface: AppColors.text, onSurfaceVariant: AppColors.muted, surfaceContainerLow: Colors.white, surfaceContainerHigh: Colors.white, error: AppColors.danger, outlineVariant: AppColors.line, outline: const Color(0xFF9DB3A6));
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Space.radius));
  const font = 'PlusJakartaSans';
  return ThemeData(
    colorScheme: scheme, fontFamily: font, scaffoldBackgroundColor: AppColors.background, splashFactory: InkSparkle.splashFactory,
    textTheme: const TextTheme(
      headlineMedium: TextStyle(fontSize: 27, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -.6), headlineSmall: TextStyle(fontSize: 22, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -.4),
      titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -.2), titleMedium: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700), bodyLarge: TextStyle(fontSize: 15.5, height: 1.5), bodyMedium: TextStyle(fontSize: 14.5, height: 1.45), labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ).apply(bodyColor: AppColors.text, displayColor: AppColors.text),
    appBarTheme: const AppBarTheme(systemOverlayStyle: SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark, statusBarBrightness: Brightness.light, systemStatusBarContrastEnforced: false), backgroundColor: AppColors.background, foregroundColor: AppColors.text, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0, centerTitle: false, titleTextStyle: TextStyle(fontFamily: font, color: AppColors.text, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -.3)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 50), shape: shape, textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w700))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 50), shape: shape, side: const BorderSide(color: Color(0xFFB9D3C3)), foregroundColor: AppColors.dark, textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w700))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: AppColors.action, textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15), border: OutlineInputBorder(borderRadius: BorderRadius.circular(Space.radius)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Space.radius), borderSide: const BorderSide(color: Color(0xFFC6DACD))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Space.radius), borderSide: const BorderSide(color: AppColors.primary, width: 2))),
    chipTheme: ChipThemeData(backgroundColor: Colors.white, selectedColor: AppColors.mint, side: const BorderSide(color: AppColors.line), shape: const StadiumBorder(), labelStyle: const TextStyle(fontFamily: font, fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.text), checkmarkColor: AppColors.dark),
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1, thickness: 1), listTileTheme: const ListTileThemeData(iconColor: AppColors.action),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: AppColors.text, contentTextStyle: TextStyle(fontFamily: font, fontSize: 14, color: Colors.white)),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent), bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    tabBarTheme: const TabBarThemeData(labelColor: AppColors.dark, unselectedLabelColor: AppColors.muted, indicatorColor: AppColors.primary, labelStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w700), unselectedLabelStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w600)),
  );
}
