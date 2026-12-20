import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ble/heart_rate_parser.dart';

void main() {
  group('HeartRateParser.parse (0x2A37)', () {
    test('parses uint8 heart rate with sensor contact detected', () {
      // Flags: 0x06 (uint8 format, contact supported & detected), BPM = 148
      final parsed = HeartRateParser.parse([0x06, 148]);

      expect(parsed, isNotNull);
      expect(parsed!.bpm, 148);
      expect(parsed.sensorContactSupported, isTrue);
      expect(parsed.sensorContactDetected, isTrue);
      expect(parsed.energyExpendedKj, isNull);
      expect(parsed.rrIntervalsMs, isEmpty);
    });

    test('parses uint16 heart rate with energy expended and RR intervals', () {
      // Flags: 0x01 (uint16) | 0x08 (energy) | 0x10 (RR) = 0x19
      // BPM: 162 -> 0x00A2 (LE: 0xA2, 0x00)
      // Energy: 42 kJ -> 0x002A (LE: 0x2A, 0x00)
      // RR: 512 (500 ms) -> 0x0200 (LE: 0x00, 0x02)
      const bytes = [0x19, 0xA2, 0x00, 0x2A, 0x00, 0x00, 0x02];

      final parsed = HeartRateParser.parse(bytes);

      expect(parsed, isNotNull);
      expect(parsed!.bpm, 162);
      expect(parsed.energyExpendedKj, 42);
      expect(parsed.rrIntervalsMs, hasLength(1));
      expect(parsed.rrIntervalsMs.first, closeTo(500.0, 0.01));
    });

    test('round-trips encodeBpm -> parse', () {
      final bytes = HeartRateParser.encodeBpm(136);
      final parsed = HeartRateParser.parse(bytes);

      expect(parsed, isNotNull);
      expect(parsed!.bpm, 136);
    });

    test('returns null for short or truncated packets', () {
      expect(HeartRateParser.parse([]), isNull);
      expect(HeartRateParser.parse([0x00]), isNull);
      // Flag declares uint16 BPM, but only 1 value byte provided.
      expect(HeartRateParser.parse([0x01, 0x80]), isNull);
    });
  });
}
