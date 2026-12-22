import 'dart:math' as math;

/// Realistic road cycling physics engine (power balance + inertia).
///
/// Computes virtual speed from measured pedal power, road grade (%), and total
/// rider + bike mass using the classic force balance model:
///   P_wheel = v * (F_gravity + F_rolling + F_aero)
/// where:
///   F_gravity = m * g * sin(atan(grade))
///   F_rolling = m * g * cos(atan(grade)) * Crr
///   F_aero    = 0.5 * rho * CdA * v^2
abstract final class CyclingPhysics {
  static const double gravity = 9.80665; // m/s^2
  static const double airDensity = 1.225; // kg/m^3 (sea level, 15°C)
  static const double defaultBikeWeightKg = 8.5;
  static const double defaultCrr = 0.004; // road tire on asphalt
  static const double defaultCda = 0.32; // road bike, hands on hoods (m^2)
  static const double drivetrainEfficiency = 0.97;

  static const double _maxDriveForceN = 320.0;
  static const double _maxVirtualSpeedMs = 28.0; // ~100.8 km/h safety cap

  /// Net resistive force (N) at speed [speedMs] (positive opposes forward motion,
  /// negative pushes the bike forward on steep descents).
  static double resistiveForceN({
    required double speedMs,
    required double gradePercent,
    required double totalMassKg,
    double crr = defaultCrr,
    double cda = defaultCda,
  }) {
    final slope = gradePercent.clamp(-20.0, 25.0) / 100.0;
    final theta = math.atan(slope);
    final fGravity = totalMassKg * gravity * math.sin(theta);
    final fRolling = totalMassKg * gravity * math.cos(theta) * crr;
    final v = speedMs.clamp(0.0, _maxVirtualSpeedMs);
    final fAero = 0.5 * airDensity * cda * v * v;
    return fGravity + fRolling + fAero;
  }

  /// Computes steady-state equilibrium speed (km/h) for a constant [powerW]
  /// on a road with [gradePercent] slope and [riderWeightKg].
  ///
  /// When [powerW] is 0:
  /// - On flat/uphill (or gentle descents where gravity <= rolling resistance),
  ///   returns 0 km/h.
  /// - On steeper descents (e.g. -5%), returns the terminal coasting speed
  ///   where aerodynamic drag balances gravity minus rolling resistance.
  static double steadyStateSpeedKmh({
    required double powerW,
    required double gradePercent,
    required double riderWeightKg,
    double bikeWeightKg = defaultBikeWeightKg,
    double crr = defaultCrr,
    double cda = defaultCda,
  }) {
    final totalMass = (riderWeightKg + bikeWeightKg).clamp(40.0, 200.0);
    final wheelPower = math.max(0.0, powerW) * drivetrainEfficiency;

    if (wheelPower <= 0.0) {
      final fStatic = resistiveForceN(
        speedMs: 0.0,
        gradePercent: gradePercent,
        totalMassKg: totalMass,
        crr: crr,
        cda: cda,
      );
      if (fStatic >= 0.0) return 0.0;
      final aeroCoeff = 0.5 * airDensity * cda;
      final coastMs = math.sqrt((-fStatic) / aeroCoeff);
      return coastMs.clamp(0.0, _maxVirtualSpeedMs) * 3.6;
    }

    // Bisection on monotonic g(v) = v * resistiveForce(v) - wheelPower = 0
    var low = 0.0;
    var high = _maxVirtualSpeedMs;
    for (var i = 0; i < 36; i++) {
      final mid = (low + high) * 0.5;
      final requiredPower =
          mid *
          resistiveForceN(
            speedMs: mid,
            gradePercent: gradePercent,
            totalMassKg: totalMass,
            crr: crr,
            cda: cda,
          );
      if (requiredPower < wheelPower) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return ((low + high) * 0.5) * 3.6;
  }

  /// Advances virtual speed (m/s) smoothly over [dtSeconds] with realistic
  /// mass inertia (so speed ramps smoothly on climbs, descents, and sprints).
  ///
  /// When [powerW] == 0:
  /// - If [allowDownhillCoasting] is true and the bike is already moving on a
  ///   steep descent where gravity exceeds rolling resistance, the bike coasts
  ///   naturally down the hill.
  /// - If stationary (`currentSpeedMs <= 0.05`) and [powerW] == 0, stays at 0
  ///   so the bike does not roll away before the rider starts pedaling.
  static double stepSpeedMs({
    required double currentSpeedMs,
    required double powerW,
    required double gradePercent,
    required double riderWeightKg,
    double dtSeconds = 1.0,
    double bikeWeightKg = defaultBikeWeightKg,
    bool allowDownhillCoasting = true,
  }) {
    final totalMass = (riderWeightKg + bikeWeightKg).clamp(40.0, 200.0);
    final wheelPower = math.max(0.0, powerW) * drivetrainEfficiency;
    var v = currentSpeedMs.clamp(0.0, _maxVirtualSpeedMs);

    if (wheelPower <= 0.0 && v <= 0.05) {
      return 0.0;
    }

    // Sub-step integration for numerical stability even at low speeds.
    const subSteps = 5;
    final subDt = dtSeconds / subSteps;

    for (var i = 0; i < subSteps; i++) {
      final fResist = resistiveForceN(
        speedMs: v,
        gradePercent: gradePercent,
        totalMassKg: totalMass,
      );

      if (wheelPower <= 0.0) {
        if (!allowDownhillCoasting && fResist < 0.0) {
          // Gentle braking when coasting is disabled.
          v = math.max(0.0, v - 1.5 * subDt);
          continue;
        }
        // Natural deceleration (or gravity acceleration on steep descents).
        var accel = -fResist / totalMass;
        // Mild extra rolling/brake settle below 1.8 m/s on flat/uphill so speed
        // reaches a clean 0 instead of crawling forever.
        if (fResist > 0.0 && v < 1.8) {
          accel -= 0.45;
        }
        v = (v + accel * subDt).clamp(0.0, _maxVirtualSpeedMs);
        if (v <= 0.05 && fResist >= 0.0) {
          v = 0.0;
          break;
        }
      } else {
        final effectiveV = math.max(v, 1.0);
        final fDrive = (wheelPower / effectiveV).clamp(0.0, _maxDriveForceN);
        final accel = (fDrive - fResist) / totalMass;
        v = (v + accel * subDt).clamp(0.0, _maxVirtualSpeedMs);
      }
    }

    return v;
  }
}
