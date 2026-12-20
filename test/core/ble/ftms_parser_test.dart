import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ble/ftms_parser.dart';

void main() {
  group('FtmsParser.parseIndoorBikeData (0x2AD2)', () {
    test('parses typical FTMS trainer packet (speed + cadence + power)', () {
      // Flags: 0x0044 -> Bit 0=0 (Speed present), Bit 2=1 (Cadence), Bit 6=1 (Power)
      // Speed: 32.50 km/h -> 3250 = 0x0CB2 (LE: 0xB2, 0x0C)
      // Cadence: 88.5 rpm -> 177 = 0x00B1 (LE: 0xB1, 0x00)
      // Power: 215 W -> 0x00D7 (LE: 0xD7, 0x00)
      const bytes = [0x44, 0x00, 0xB2, 0x0C, 0xB1, 0x00, 0xD7, 0x00];

      final parsed = FtmsParser.parseIndoorBikeData(bytes);

      expect(parsed, isNotNull);
      expect(parsed!.instantaneousSpeedKmh, closeTo(32.50, 0.001));
      expect(parsed.instantaneousCadenceRpm, closeTo(88.5, 0.001));
      expect(parsed.instantaneousPowerW, 215);
      expect(parsed.totalDistanceMeters, isNull);
      expect(parsed.heartRateBpm, isNull);
    });

    test('respects inverted Bit 0 (More Data = 1 omits instantaneous speed)', () {
      // Flags: 0x0045 -> Bit 0=1 (no speed), Bit 2=1 (cadence), Bit 6=1 (power)
      // Cadence: 90.0 rpm -> 180 = 0x00B4
      // Power: 180 W -> 0x00B4
      const bytes = [0x45, 0x00, 0xB4, 0x00, 0xB4, 0x00];

      final parsed = FtmsParser.parseIndoorBikeData(bytes);

      expect(parsed, isNotNull);
      expect(parsed!.instantaneousSpeedKmh, isNull);
      expect(parsed.instantaneousCadenceRpm, closeTo(90.0, 0.001));
      expect(parsed.instantaneousPowerW, 180);
    });

    test('parses uint24 distance > 65535 m, signed fields, energy, HR, time', () {
      // Flags: speed(bit0=0) + distance(bit4) + resistance(bit5) + power(bit6)
      //        + energy(bit8) + hr(bit9) + met(bit10) + elapsed(bit11)
      // 0x0010 | 0x0020 | 0x0040 | 0x0100 | 0x0200 | 0x0400 | 0x0800 = 0x0F70
      final buffer = BytesBuilder();
      // Flags = 0x0F70 (LE)
      buffer.add([0x70, 0x0F]);
      // Speed = 25.00 km/h (2500 = 0x09C4)
      buffer.add([0xC4, 0x09]);
      // Distance = 70000 m = 0x011170 (LE uint24: 0x70, 0x11, 0x01)
      buffer.add([0x70, 0x11, 0x01]);
      // Resistance = -5 (sint16 LE: 0xFB, 0xFF)
      buffer.add([0xFB, 0xFF]);
      // Power = 250 W (0x00FA)
      buffer.add([0xFA, 0x00]);
      // Energy: total=320 kcal (0x0140), perHour=0xFFFF (unavail), perMin=12
      buffer.add([0x40, 0x01, 0xFF, 0xFF, 0x0C]);
      // Heart rate = 152 bpm
      buffer.add([152]);
      // MET = 8.5 -> 85
      buffer.add([85]);
      // Elapsed time = 1800 s (0x0708)
      buffer.add([0x08, 0x07]);

      final parsed = FtmsParser.parseIndoorBikeData(buffer.toBytes());

      expect(parsed, isNotNull);
      expect(parsed!.instantaneousSpeedKmh, closeTo(25.0, 0.001));
      expect(parsed.totalDistanceMeters, 70000);
      expect(parsed.resistanceLevel, -5);
      expect(parsed.instantaneousPowerW, 250);
      expect(parsed.totalEnergyKcal, 320);
      expect(parsed.energyPerHourKcal, isNull);
      expect(parsed.energyPerMinuteKcal, 12);
      expect(parsed.heartRateBpm, 152);
      expect(parsed.metabolicEquivalent, closeTo(8.5, 0.001));
      expect(parsed.elapsedTimeSeconds, 1800);
    });

    test('round-trips encodeIndoorBikeData -> parseIndoorBikeData', () {
      final encoded = FtmsParser.encodeIndoorBikeData(
        speedKmh: 34.25,
        cadenceRpm: 92.5,
        totalDistanceMeters: 12345,
        powerW: 245,
      );

      final parsed = FtmsParser.parseIndoorBikeData(encoded);

      expect(parsed, isNotNull);
      expect(parsed!.instantaneousSpeedKmh, closeTo(34.25, 0.01));
      expect(parsed.instantaneousCadenceRpm, closeTo(92.5, 0.01));
      expect(parsed.totalDistanceMeters, 12345);
      expect(parsed.instantaneousPowerW, 245);
    });

    test('handles empty, 1-byte, and truncated packets safely', () {
      expect(FtmsParser.parseIndoorBikeData([]), isNull);
      expect(FtmsParser.parseIndoorBikeData([0x44]), isNull);

      // Claims speed + cadence + power, but only sends speed bytes.
      final truncated = FtmsParser.parseIndoorBikeData([0x44, 0x00, 0xE8, 0x03]);
      expect(truncated, isNotNull);
      expect(truncated!.instantaneousSpeedKmh, closeTo(10.0, 0.01));
      expect(truncated.instantaneousCadenceRpm, isNull);
      expect(truncated.instantaneousPowerW, isNull);
    });
  });
}
