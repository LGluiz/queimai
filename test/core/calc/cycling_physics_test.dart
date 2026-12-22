import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/calc/cycling_physics.dart';

void main() {
  group('CyclingPhysics (power, slope, weight & inertia)', () {
    test('250 W for 75 kg rider produces realistic speeds across flat, climb, and descent', () {
      final flat = CyclingPhysics.steadyStateSpeedKmh(
        powerW: 250,
        gradePercent: 0.0,
        riderWeightKg: 75,
      );
      final climb6 = CyclingPhysics.steadyStateSpeedKmh(
        powerW: 250,
        gradePercent: 6.0,
        riderWeightKg: 75,
      );
      final climb10 = CyclingPhysics.steadyStateSpeedKmh(
        powerW: 250,
        gradePercent: 10.0,
        riderWeightKg: 75,
      );
      final descent5 = CyclingPhysics.steadyStateSpeedKmh(
        powerW: 250,
        gradePercent: -5.0,
        riderWeightKg: 75,
      );

      // Flat ~35–38 km/h
      expect(flat, inInclusiveRange(34.5, 38.0));
      // +6% climb ~14.5–17.0 km/h
      expect(climb6, inInclusiveRange(14.5, 17.0));
      // +10% climb ~9.5–11.5 km/h
      expect(climb10, inInclusiveRange(9.5, 11.5));
      // -5% descent pedaling 250 W ~56–62 km/h (much faster than 40 km/h!)
      expect(descent5, inInclusiveRange(56.0, 62.5));

      expect(descent5, greaterThan(flat));
      expect(flat, greaterThan(climb6));
      expect(climb6, greaterThan(climb10));
    });

    test('heavier rider climbs slower at the same wattage', () {
      final lightClimb = CyclingPhysics.steadyStateSpeedKmh(
        powerW: 250,
        gradePercent: 7.0,
        riderWeightKg: 60,
      );
      final heavyClimb = CyclingPhysics.steadyStateSpeedKmh(
        powerW: 250,
        gradePercent: 7.0,
        riderWeightKg: 95,
      );

      expect(lightClimb, greaterThan(heavyClimb + 3.0));
    });

    test('0 W coasts downhill on -5% descent when moving, but stops cleanly on flat/uphill', () {
      // Stationary bike at 0 W does not roll away before rider starts pedaling.
      final stationaryDescent = CyclingPhysics.stepSpeedMs(
        currentSpeedMs: 0.0,
        powerW: 0,
        gradePercent: -5.0,
        riderWeightKg: 75,
      );
      expect(stationaryDescent, 0.0);

      // Moving bike at 0 W on -5% descent coasts and speeds up naturally toward terminal velocity.
      var v = 8.0; // ~28.8 km/h
      for (var i = 0; i < 25; i++) {
        v = CyclingPhysics.stepSpeedMs(
          currentSpeedMs: v,
          powerW: 0,
          gradePercent: -5.0,
          riderWeightKg: 75,
        );
      }
      expect(v * 3.6, greaterThan(44.0));

      // Moving bike at 0 W on +4% climb decelerates cleanly to 0.
      var climbV = 5.0;
      for (var i = 0; i < 20; i++) {
        climbV = CyclingPhysics.stepSpeedMs(
          currentSpeedMs: climbV,
          powerW: 0,
          gradePercent: 4.0,
          riderWeightKg: 75,
        );
      }
      expect(climbV, 0.0);
    });

    test('stepSpeedMs converges smoothly toward steady-state speed', () {
      var v = 0.0;
      for (var i = 0; i < 60; i++) {
        v = CyclingPhysics.stepSpeedMs(
          currentSpeedMs: v,
          powerW: 250,
          gradePercent: 6.0,
          riderWeightKg: 75,
        );
      }
      final steady = CyclingPhysics.steadyStateSpeedKmh(
        powerW: 250,
        gradePercent: 6.0,
        riderWeightKg: 75,
      );
      expect(v * 3.6, closeTo(steady, 0.5));
    });
  });
}
