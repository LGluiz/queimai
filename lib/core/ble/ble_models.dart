/// Parsed telemetry from Bluetooth FTMS Indoor Bike Data characteristic (0x2AD2).
class IndoorBikeData {
  const IndoorBikeData({
    this.instantaneousSpeedKmh,
    this.averageSpeedKmh,
    this.instantaneousCadenceRpm,
    this.averageCadenceRpm,
    this.totalDistanceMeters,
    this.resistanceLevel,
    this.instantaneousPowerW,
    this.averagePowerW,
    this.totalEnergyKcal,
    this.energyPerHourKcal,
    this.energyPerMinuteKcal,
    this.heartRateBpm,
    this.metabolicEquivalent,
    this.elapsedTimeSeconds,
    this.remainingTimeSeconds,
    required this.timestamp,
  });

  /// Instantaneous speed in km/h (0.01 km/h resolution).
  final double? instantaneousSpeedKmh;

  /// Average speed in km/h (0.01 km/h resolution).
  final double? averageSpeedKmh;

  /// Instantaneous cadence in rpm (0.5 rpm resolution).
  final double? instantaneousCadenceRpm;

  /// Average cadence in rpm (0.5 rpm resolution).
  final double? averageCadenceRpm;

  /// Cumulative distance reported by the trainer in meters (uint24).
  final int? totalDistanceMeters;

  /// Raw resistance level (sint16).
  final int? resistanceLevel;

  /// Instantaneous power in watts (sint16).
  final int? instantaneousPowerW;

  /// Average power in watts (sint16).
  final int? averagePowerW;

  /// Cumulative energy reported by trainer in kcal (uint16, 0xFFFF = unavailable).
  final int? totalEnergyKcal;

  /// Energy per hour in kcal (uint16, 0xFFFF = unavailable).
  final int? energyPerHourKcal;

  /// Energy per minute in kcal (uint8, 0xFF = unavailable).
  final int? energyPerMinuteKcal;

  /// Heart rate relayed by the trainer in bpm (uint8).
  final int? heartRateBpm;

  /// Metabolic equivalent (0.1 MET resolution).
  final double? metabolicEquivalent;

  /// Elapsed time reported by the trainer in seconds (uint16).
  final int? elapsedTimeSeconds;

  /// Remaining time reported by the trainer in seconds (uint16).
  final int? remainingTimeSeconds;

  /// Local timestamp when the packet was received.
  final DateTime timestamp;

  /// Returns a zeroed packet representing a stalled/paused trainer (>3s without data).
  factory IndoorBikeData.zero({DateTime? timestamp}) {
    return IndoorBikeData(
      instantaneousSpeedKmh: 0,
      instantaneousCadenceRpm: 0,
      instantaneousPowerW: 0,
      timestamp: timestamp ?? DateTime.now(),
    );
  }
}

/// Parsed measurement from Bluetooth Heart Rate Measurement characteristic (0x2A37).
class HeartRateData {
  const HeartRateData({
    required this.bpm,
    required this.sensorContactSupported,
    required this.sensorContactDetected,
    this.energyExpendedKj,
    this.rrIntervalsMs = const [],
    required this.timestamp,
  });

  final int bpm;
  final bool sensorContactSupported;
  final bool sensorContactDetected;
  final int? energyExpendedKj;
  final List<double> rrIntervalsMs;
  final DateTime timestamp;
}

/// Connection lifecycle for a BLE peripheral (trainer or HR monitor).
enum BleConnectionStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
}

/// Type of supported cycling sensor.
enum BleSensorKind {
  trainer,
  heartRate,
}

/// A saved peripheral reference stored locally for fast reconnection.
class SavedBleDevice {
  const SavedBleDevice({
    required this.id,
    required this.name,
    required this.kind,
  });

  final String id;
  final String name;
  final BleSensorKind kind;
}

/// A device discovered during BLE scanning.
class DiscoveredBleDevice {
  const DiscoveredBleDevice({
    required this.id,
    required this.name,
    required this.rssi,
    required this.isFtms,
    required this.isHeartRate,
  });

  final String id;
  final String name;
  final int rssi;
  final bool isFtms;
  final bool isHeartRate;
}
