import 'package:flutter/material.dart';
import 'package:queimai/core/calc/zonas.dart';

/// Dark-first high-contrast theme designed for indoor cycling sessions.
abstract final class QueimaiTheme {
  static const Color background = Color(0xFF0B0C10);
  static const Color surface = Color(0xFF151821);
  static const Color surfaceElevated = Color(0xFF1E2230);
  static const Color border = Color(0xFF2B3142);

  static const Color primary = Color(0xFFFF5A1F);
  static const Color primarySoft = Color(0xFFFF7D47);
  static const Color textPrimary = Color(0xFFF6F7FB);
  static const Color textSecondary = Color(0xFF9AA3B8);

  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);

  /// Distinct high-contrast colors for cycling Power Zones (Z1–Z6).
  static Color colorForPowerZone(PowerZone? zone) {
    return switch (zone) {
      null => textSecondary,
      PowerZone.z1 => const Color(0xFF94A3B8),
      PowerZone.z2 => const Color(0xFF38BDF8),
      PowerZone.z3 => const Color(0xFF22C55E),
      PowerZone.z4 => const Color(0xFFFACC15),
      PowerZone.z5 => const Color(0xFFFF6B2C),
      PowerZone.z6 => const Color(0xFFEF4444),
    };
  }

  /// Distinct high-contrast colors for Heart Rate Zones (Z1–Z5).
  static Color colorForHeartRateZone(HeartRateZone? zone) {
    return switch (zone) {
      null => textSecondary,
      HeartRateZone.z1 => const Color(0xFF94A3B8),
      HeartRateZone.z2 => const Color(0xFF38BDF8),
      HeartRateZone.z3 => const Color(0xFF22C55E),
      HeartRateZone.z4 => const Color(0xFFF59E0B),
      HeartRateZone.z5 => const Color(0xFFEF4444),
    };
  }

  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  static ThemeData dark() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      primary: primary,
      surface: surface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: const BorderSide(color: border),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(color: border, thickness: 1),
    );
  }
}
