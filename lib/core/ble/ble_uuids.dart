import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Standard Bluetooth SIG GATT UUIDs for indoor cycling trainers (FTMS)
/// and Heart Rate monitors (HRS).
abstract final class BleUuids {
  /// Fitness Machine Service (FTMS) — 0x1826.
  static final Guid ftmsService = Guid('1826');

  /// FTMS Fitness Machine Feature (read) — 0x2ACC.
  static final Guid ftmsFeature = Guid('2ACC');

  /// FTMS Indoor Bike Data (notify) — 0x2AD2.
  static final Guid indoorBikeData = Guid('2AD2');

  /// FTMS Fitness Machine Control Point (write + indicate) — 0x2AD9.
  static final Guid ftmsControlPoint = Guid('2AD9');

  /// FTMS Fitness Machine Status (notify) — 0x2ADA.
  static final Guid ftmsStatus = Guid('2ADA');

  /// Heart Rate Service (HRS) — 0x180D.
  static final Guid heartRateService = Guid('180D');

  /// Heart Rate Measurement (notify) — 0x2A37.
  static final Guid heartRateMeasurement = Guid('2A37');
}
