import 'dart:typed_data';

import 'package:queimai/core/ble/ble_models.dart';

/// Pure-Dart parser for the Bluetooth SIG FTMS Indoor Bike Data (0x2AD2)
/// characteristic.
///
/// Follows GATT Specification Supplement (FTMS v1.0) bitfield order:
/// - Bit 0 (0x0001): More Data (INVERTED — when 0, Instantaneous Speed is present)
/// - Bit 1 (0x0002): Average Speed Present (uint16, 0.01 km/h)
/// - Bit 2 (0x0004): Instantaneous Cadence Present (uint16, 0.5 rpm)
/// - Bit 3 (0x0008): Average Cadence Present (uint16, 0.5 rpm)
/// - Bit 4 (0x0010): Total Distance Present (uint24, 1 m)
/// - Bit 5 (0x0020): Resistance Level Present (sint16)
/// - Bit 6 (0x0040): Instantaneous Power Present (sint16, 1 W)
/// - Bit 7 (0x0080): Average Power Present (sint16, 1 W)
/// - Bit 8 (0x0100): Expended Energy Present (uint16 + uint16 + uint8)
/// - Bit 9 (0x0200): Heart Rate Present (uint8, 1 bpm)
/// - Bit 10 (0x0400): Metabolic Equivalent Present (uint8, 0.1 MET)
/// - Bit 11 (0x0800): Elapsed Time Present (uint16, 1 s)
/// - Bit 12 (0x1000): Remaining Time Present (uint16, 1 s)
abstract final class FtmsParser {
  static const int flagMoreData = 1 << 0;
  static const int flagAverageSpeed = 1 << 1;
  static const int flagInstantaneousCadence = 1 << 2;
  static const int flagAverageCadence = 1 << 3;
  static const int flagTotalDistance = 1 << 4;
  static const int flagResistanceLevel = 1 << 5;
  static const int flagInstantaneousPower = 1 << 6;
  static const int flagAveragePower = 1 << 7;
  static const int flagExpendedEnergy = 1 << 8;
  static const int flagHeartRate = 1 << 9;
  static const int flagMetabolicEquivalent = 1 << 10;
  static const int flagElapsedTime = 1 << 11;
  static const int flagRemainingTime = 1 << 12;

  /// Parses raw bytes from characteristic `0x2AD2`.
  ///
  /// Returns `null` if the packet has fewer than 2 bytes (cannot read flags).
  /// Gracefully stops parsing if a trainer sends a truncated trailing field.
  static IndoorBikeData? parseIndoorBikeData(
    List<int> rawBytes, {
    DateTime? timestamp,
  }) {
    if (rawBytes.length < 2) {
      return null;
    }

    final bytes = Uint8List.fromList(rawBytes);
    final data = ByteData.sublistView(bytes);
    final flags = data.getUint16(0, Endian.little);
    var offset = 2;

    bool hasBytes(int count) => offset + count <= bytes.length;

    double? instantaneousSpeedKmh;
    double? averageSpeedKmh;
    double? instantaneousCadenceRpm;
    double? averageCadenceRpm;
    int? totalDistanceMeters;
    int? resistanceLevel;
    int? instantaneousPowerW;
    int? averagePowerW;
    int? totalEnergyKcal;
    int? energyPerHourKcal;
    int? energyPerMinuteKcal;
    int? heartRateBpm;
    double? metabolicEquivalent;
    int? elapsedTimeSeconds;
    int? remainingTimeSeconds;

    // Bit 0 is INVERTED: 0 means Instantaneous Speed is present.
    if ((flags & flagMoreData) == 0 && hasBytes(2)) {
      instantaneousSpeedKmh = data.getUint16(offset, Endian.little) * 0.01;
      offset += 2;
    }

    if ((flags & flagAverageSpeed) != 0 && hasBytes(2)) {
      averageSpeedKmh = data.getUint16(offset, Endian.little) * 0.01;
      offset += 2;
    }

    if ((flags & flagInstantaneousCadence) != 0 && hasBytes(2)) {
      instantaneousCadenceRpm = data.getUint16(offset, Endian.little) * 0.5;
      offset += 2;
    }

    if ((flags & flagAverageCadence) != 0 && hasBytes(2)) {
      averageCadenceRpm = data.getUint16(offset, Endian.little) * 0.5;
      offset += 2;
    }

    if ((flags & flagTotalDistance) != 0 && hasBytes(3)) {
      totalDistanceMeters =
          bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16);
      offset += 3;
    }

    if ((flags & flagResistanceLevel) != 0 && hasBytes(2)) {
      resistanceLevel = data.getInt16(offset, Endian.little);
      offset += 2;
    }

    if ((flags & flagInstantaneousPower) != 0 && hasBytes(2)) {
      instantaneousPowerW = data.getInt16(offset, Endian.little);
      offset += 2;
    }

    if ((flags & flagAveragePower) != 0 && hasBytes(2)) {
      averagePowerW = data.getInt16(offset, Endian.little);
      offset += 2;
    }

    if ((flags & flagExpendedEnergy) != 0 && hasBytes(5)) {
      final totalRaw = data.getUint16(offset, Endian.little);
      final perHourRaw = data.getUint16(offset + 2, Endian.little);
      final perMinuteRaw = data.getUint8(offset + 4);
      totalEnergyKcal = totalRaw == 0xFFFF ? null : totalRaw;
      energyPerHourKcal = perHourRaw == 0xFFFF ? null : perHourRaw;
      energyPerMinuteKcal = perMinuteRaw == 0xFF ? null : perMinuteRaw;
      offset += 5;
    }

    if ((flags & flagHeartRate) != 0 && hasBytes(1)) {
      heartRateBpm = data.getUint8(offset);
      offset += 1;
    }

    if ((flags & flagMetabolicEquivalent) != 0 && hasBytes(1)) {
      metabolicEquivalent = data.getUint8(offset) * 0.1;
      offset += 1;
    }

    if ((flags & flagElapsedTime) != 0 && hasBytes(2)) {
      elapsedTimeSeconds = data.getUint16(offset, Endian.little);
      offset += 2;
    }

    if ((flags & flagRemainingTime) != 0 && hasBytes(2)) {
      remainingTimeSeconds = data.getUint16(offset, Endian.little);
      offset += 2;
    }

    return IndoorBikeData(
      instantaneousSpeedKmh: instantaneousSpeedKmh,
      averageSpeedKmh: averageSpeedKmh,
      instantaneousCadenceRpm: instantaneousCadenceRpm,
      averageCadenceRpm: averageCadenceRpm,
      totalDistanceMeters: totalDistanceMeters,
      resistanceLevel: resistanceLevel,
      instantaneousPowerW: instantaneousPowerW,
      averagePowerW: averagePowerW,
      totalEnergyKcal: totalEnergyKcal,
      energyPerHourKcal: energyPerHourKcal,
      energyPerMinuteKcal: energyPerMinuteKcal,
      heartRateBpm: heartRateBpm,
      metabolicEquivalent: metabolicEquivalent,
      elapsedTimeSeconds: elapsedTimeSeconds,
      remainingTimeSeconds: remainingTimeSeconds,
      timestamp: timestamp ?? DateTime.now(),
    );
  }

  /// Encodes a standard FTMS Indoor Bike Data packet (speed, cadence, distance,
  /// power). Useful for tests and the built-in ride simulator.
  static Uint8List encodeIndoorBikeData({
    required double speedKmh,
    required double cadenceRpm,
    required int totalDistanceMeters,
    required int powerW,
  }) {
    final flags =
        flagInstantaneousCadence | flagTotalDistance | flagInstantaneousPower;
    final buffer = Uint8List(11);
    final data = ByteData.sublistView(buffer);

    data.setUint16(0, flags, Endian.little);
    data.setUint16(2, (speedKmh * 100).round().clamp(0, 0xFFFF), Endian.little);
    data.setUint16(4, (cadenceRpm * 2).round().clamp(0, 0xFFFF), Endian.little);

    final clampedDistance = totalDistanceMeters.clamp(0, 0xFFFFFF);
    buffer[6] = clampedDistance & 0xFF;
    buffer[7] = (clampedDistance >> 8) & 0xFF;
    buffer[8] = (clampedDistance >> 16) & 0xFF;

    data.setInt16(9, powerW.clamp(-32768, 32767), Endian.little);
    return buffer;
  }
}
