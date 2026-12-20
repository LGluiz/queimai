import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/calc/zonas.dart';

void main() {
  group('CaloriasCalc', () {
    test('30 min at 150 W equals 270 kJ and 270 kcal at 25% efficiency', () {
      final kj = CaloriasCalc.mechanicalKj(
        powerW: 150,
        elapsedSeconds: 30 * 60,
      );
      final kcal = CaloriasCalc.kjToKcal(kj);

      expect(kj, closeTo(270.0, 0.0001));
      expect(kcal, closeTo(270.0, 0.0001));
    });

    test('20% efficiency increases kcal relative to kJ by 1.25x', () {
      final kcal = CaloriasCalc.kcalFromPower(
        powerW: 200,
        elapsedSeconds: 1000,
        efficiency: 0.20,
      );
      // 200 W * 1000 s / 1000 = 200 kJ -> 200 * (0.25 / 0.20) = 250 kcal
      expect(kcal, closeTo(250.0, 0.0001));
    });

    test('zero or negative power produces zero calories', () {
      expect(
        CaloriasCalc.kcalFromPower(powerW: 0, elapsedSeconds: 60),
        0,
      );
      expect(
        CaloriasCalc.kcalFromPower(powerW: -50, elapsedSeconds: 60),
        0,
      );
    });
  });

  group('ZonasCalc', () {
    test('classifies power zones Z1 to Z6 accurately for FTP 200 W', () {
      expect(ZonasCalc.powerZone(powerW: 0, ftpW: 200), isNull);
      expect(ZonasCalc.powerZone(powerW: 100, ftpW: 200), PowerZone.z1);
      expect(ZonasCalc.powerZone(powerW: 140, ftpW: 200), PowerZone.z2);
      expect(ZonasCalc.powerZone(powerW: 170, ftpW: 200), PowerZone.z3);
      expect(ZonasCalc.powerZone(powerW: 200, ftpW: 200), PowerZone.z4);
      expect(ZonasCalc.powerZone(powerW: 230, ftpW: 200), PowerZone.z5);
      expect(ZonasCalc.powerZone(powerW: 260, ftpW: 200), PowerZone.z6);
    });

    test('classifies heart rate zones Z1 to Z5 and estimates max HR', () {
      expect(ZonasCalc.estimateMaxHr(30), 190);
      expect(ZonasCalc.heartRateZone(bpm: 0, maxHr: 190), isNull);
      expect(ZonasCalc.heartRateZone(bpm: 105, maxHr: 190), HeartRateZone.z1);
      expect(ZonasCalc.heartRateZone(bpm: 125, maxHr: 190), HeartRateZone.z2);
      expect(ZonasCalc.heartRateZone(bpm: 145, maxHr: 190), HeartRateZone.z3);
      expect(ZonasCalc.heartRateZone(bpm: 165, maxHr: 190), HeartRateZone.z4);
      expect(ZonasCalc.heartRateZone(bpm: 180, maxHr: 190), HeartRateZone.z5);
    });
  });
}
