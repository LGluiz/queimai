/// Pure-Dart energy and calorie calculations from mechanical cycling power.
///
/// Formula (from docs/PLANO.md):
///   energy (kJ) = power (W) * elapsed (s) / 1000
///   kcal = kJ * (0.25 / efficiency)
///
/// With the default human gross mechanical efficiency of 25% (0.25),
/// 1 kJ of mechanical work equals 1 kcal burned (the industry standard
/// approximation used by cycling computers).
abstract final class CaloriasCalc {
  static const double defaultEfficiency = 0.25;
  static const double minEfficiency = 0.20;
  static const double maxEfficiency = 0.25;

  /// Mechanical energy in kJ generated at [powerW] over [elapsedSeconds].
  static double mechanicalKj({
    required int powerW,
    required double elapsedSeconds,
  }) {
    if (powerW <= 0 || elapsedSeconds <= 0) {
      return 0;
    }
    return (powerW * elapsedSeconds) / 1000.0;
  }

  /// Converts mechanical work in [kilojoules] to metabolic kilocalories.
  ///
  /// At 0.25 efficiency (default), 1 kJ ≈ 1 kcal.
  /// At 0.20 efficiency, 1 kJ ≈ 1.25 kcal.
  static double kjToKcal(
    double kilojoules, {
    double efficiency = defaultEfficiency,
  }) {
    if (kilojoules <= 0) {
      return 0;
    }
    final safeEfficiency = efficiency.clamp(minEfficiency, maxEfficiency);
    return kilojoules * (0.25 / safeEfficiency);
  }

  /// Direct convenience: kcal burned at [powerW] over [elapsedSeconds].
  static double kcalFromPower({
    required int powerW,
    required double elapsedSeconds,
    double efficiency = defaultEfficiency,
  }) {
    final kj = mechanicalKj(powerW: powerW, elapsedSeconds: elapsedSeconds);
    return kjToKcal(kj, efficiency: efficiency);
  }
}
