import 'dart:typed_data';

import 'package:queimai/core/ble/ble_models.dart';

/// Pure-Dart parser for the Bluetooth SIG Heart Rate Measurement (0x2A37)
/// characteristic.
abstract final class HeartRateParser {
  static const int flagFormatUint16 = 1 << 0;
  static const int flagSensorContactDetected = 1 << 1;
  static const int flagSensorContactSupported = 1 << 2;
  static const int flagEnergyExpended = 1 << 3;
  static const int flagRrInterval = 1 << 4;

  /// Parses raw bytes from characteristic `0x2A37`.
  ///
  /// Returns `null` if the packet is too short for the indicated HR format.
  static HeartRateData? parse(
    List<int> rawBytes, {
    DateTime? timestamp,
  }) {
    if (rawBytes.length < 2) {
      return null;
    }

    final bytes = Uint8List.fromList(rawBytes);
    final data = ByteData.sublistView(bytes);
    final flags = data.getUint8(0);
    var offset = 1;

    final isUint16 = (flags & flagFormatUint16) != 0;
    final int bpm;
    if (isUint16) {
      if (offset + 2 > bytes.length) {
        return null;
      }
      bpm = data.getUint16(offset, Endian.little);
      offset += 2;
    } else {
      bpm = data.getUint8(offset);
      offset += 1;
    }

    final sensorContactSupported = (flags & flagSensorContactSupported) != 0;
    final sensorContactDetected =
        sensorContactSupported && (flags & flagSensorContactDetected) != 0;

    int? energyExpendedKj;
    if ((flags & flagEnergyExpended) != 0 && offset + 2 <= bytes.length) {
      energyExpendedKj = data.getUint16(offset, Endian.little);
      offset += 2;
    }

    final rrIntervalsMs = <double>[];
    if ((flags & flagRrInterval) != 0) {
      while (offset + 2 <= bytes.length) {
        final rawRr = data.getUint16(offset, Endian.little);
        // Resolution is 1/1024 second -> convert to milliseconds.
        rrIntervalsMs.add((rawRr / 1024.0) * 1000.0);
        offset += 2;
      }
    }

    return HeartRateData(
      bpm: bpm,
      sensorContactSupported: sensorContactSupported,
      sensorContactDetected: sensorContactDetected,
      energyExpendedKj: energyExpendedKj,
      rrIntervalsMs: rrIntervalsMs,
      timestamp: timestamp ?? DateTime.now(),
    );
  }

  /// Encodes a compact uint8 Heart Rate Measurement packet (for tests and simulator).
  static Uint8List encodeBpm(int bpm) {
    final clamped = bpm.clamp(0, 255);
    return Uint8List.fromList([
      flagSensorContactSupported | flagSensorContactDetected,
      clamped,
    ]);
  }
}
