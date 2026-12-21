import 'dart:typed_data';

/// Standard Dynastream / Garmin ANT+ USB dongle identifiers.
abstract final class AntUsbIds {
  static const int vendorDynastream = 0x0FCF;
  static const int productAntUsb2 = 0x1008;
  static const int productAntUsbM = 0x1009;
  static const List<int> supportedProductIds = [productAntUsb2, productAntUsbM];
}

/// Decoded ANT serial frame (`0xA4 <len> <msgId> <data...> <checksum>`).
class AntFrame {
  const AntFrame({
    required this.msgId,
    required this.data,
  });

  final int msgId;
  final Uint8List data;
}

/// Parsed ANT+ FE-C (Fitness Equipment Control — device type 0x11) data page.
class AntFecReading {
  const AntFecReading({
    this.speedKmh,
    this.cadenceRpm,
    this.powerW,
    this.heartRateBpm,
    this.distanceMetersRollover,
    this.deviceNumber,
    required this.timestamp,
  });

  final double? speedKmh;
  final double? cadenceRpm;
  final int? powerW;
  final int? heartRateBpm;
  final int? distanceMetersRollover;
  final int? deviceNumber;
  final DateTime timestamp;
}

/// Parsed ANT+ Heart Rate Monitor (device type 0x78) broadcast.
class AntHrmReading {
  const AntHrmReading({
    required this.bpm,
    this.deviceNumber,
    required this.timestamp,
  });

  final int bpm;
  final int? deviceNumber;
  final DateTime timestamp;
}

/// Parsed ANT+ Bicycle Power (device type 0x0B) standard power-only page 0x10.
class AntBikePowerReading {
  const AntBikePowerReading({
    required this.powerW,
    this.cadenceRpm,
    this.deviceNumber,
    required this.timestamp,
  });

  final int powerW;
  final double? cadenceRpm;
  final int? deviceNumber;
  final DateTime timestamp;
}

/// Pure-Dart ANT+ framing, channel setup commands, FE-C ERG control commands,
/// and broadcast payload parsers (FE-C 0x11, HRM 0x78, Bike Power 0x0B).
abstract final class AntProtocol {
  static const int syncByte = 0xA4;

  // ANT Message IDs
  static const int msgChannelEvent = 0x40;
  static const int msgUnassignChannel = 0x41;
  static const int msgAssignChannel = 0x42;
  static const int msgChannelPeriod = 0x43;
  static const int msgSearchTimeout = 0x44;
  static const int msgChannelRfFreq = 0x45;
  static const int msgSetNetworkKey = 0x46;
  static const int msgSystemReset = 0x4A;
  static const int msgOpenChannel = 0x4B;
  static const int msgCloseChannel = 0x4C;
  static const int msgBroadcastData = 0x4E;
  static const int msgAcknowledgedData = 0x4F;
  static const int msgChannelId = 0x51;
  static const int msgEnableExtended = 0x66;
  static const int msgStartupMessage = 0x6F;

  // ANT+ Radio & Public Network Key
  static const int antPlusRfFrequency = 57; // 2457 MHz
  static const List<int> antPlusNetworkKey = [
    0xB9,
    0xA5,
    0x21,
    0xFB,
    0xBD,
    0x72,
    0xC3,
    0x45,
  ];

  // ANT+ Device Types & Channel Periods
  static const int deviceTypeFec = 0x11; // 17 — Fitness Equipment (Smart Trainer)
  static const int deviceTypeHrm = 0x78; // 120 — Heart Rate Monitor
  static const int deviceTypeBikePower = 0x0B; // 11 — Bicycle Power

  static const int periodFec = 8192; // 4.00 Hz
  static const int periodHrm = 8070; // ~4.06 Hz
  static const int periodBikePower = 8182; // ~4.005 Hz

  // Assigned hardware channels on the ANT+ USB stick
  static const int channelFec = 0;
  static const int channelHrm = 1;
  static const int channelBikePower = 2;

  /// Encodes an ANT serial message with `0xA4` sync and XOR checksum.
  static Uint8List encodeFrame(int msgId, List<int> data) {
    final frame = Uint8List(data.length + 4);
    frame[0] = syncByte;
    frame[1] = data.length;
    frame[2] = msgId;
    var checksum = syncByte ^ data.length ^ msgId;
    for (var i = 0; i < data.length; i++) {
      final b = data[i] & 0xFF;
      frame[3 + i] = b;
      checksum ^= b;
    }
    frame[data.length + 3] = checksum & 0xFF;
    return frame;
  }

  static Uint8List systemReset() => encodeFrame(msgSystemReset, [0x00]);

  static Uint8List setAntPlusNetworkKey({int network = 0}) =>
      encodeFrame(msgSetNetworkKey, [network, ...antPlusNetworkKey]);

  static Uint8List enableExtendedMessages() =>
      encodeFrame(msgEnableExtended, [0x00, 0x01]);

  /// Returns the command sequence to open a wildcard bidirectional slave channel
  /// listening for [deviceType] at [period].
  static List<Uint8List> buildOpenSlaveChannelSequence({
    required int channel,
    required int deviceType,
    required int period,
    int network = 0,
  }) {
    return [
      // Assign bidirectional slave receive channel (0x00)
      encodeFrame(msgAssignChannel, [channel, 0x00, network]),
      // Wildcard device number (0), matching deviceType, wildcard transmission type (0)
      encodeFrame(msgChannelId, [channel, 0x00, 0x00, deviceType, 0x00]),
      // ANT+ RF frequency: 2457 MHz (57)
      encodeFrame(msgChannelRfFreq, [channel, antPlusRfFrequency]),
      // Channel period (uint16 LE)
      encodeFrame(msgChannelPeriod, [channel, period & 0xFF, (period >> 8) & 0xFF]),
      // Infinite search timeout (0xFF)
      encodeFrame(msgSearchTimeout, [channel, 0xFF]),
      // Open channel
      encodeFrame(msgOpenChannel, [channel]),
    ];
  }

  static Uint8List closeChannel(int channel) =>
      encodeFrame(msgCloseChannel, [channel]);

  static Uint8List unassignChannel(int channel) =>
      encodeFrame(msgUnassignChannel, [channel]);

  /// Builds ANT+ FE-C Page 49 (`0x31`) Target Power (ERG mode) acknowledged packet.
  ///
  /// Resolution is 0.25 W (`raw = watts * 4`, uint16 little-endian).
  static Uint8List buildFecTargetPower({
    required int targetWatts,
    int channel = channelFec,
  }) {
    final clamped = targetWatts.clamp(40, 1000);
    final rawQuarterWatts = clamped * 4;
    return encodeFrame(msgAcknowledgedData, [
      channel,
      0x31, // Page 49: Target Power
      0xFF,
      0xFF,
      0xFF,
      0xFF,
      0xFF,
      rawQuarterWatts & 0xFF,
      (rawQuarterWatts >> 8) & 0xFF,
    ]);
  }

  /// Builds ANT+ FE-C Page 51 (`0x33`) Track Resistance with [gradePercent]
  /// (`-20%` to `+25%`, resolution `0.01%` with `+200%` offset).
  static Uint8List buildFecTrackResistance({
    required double gradePercent,
    double crr = 0.004,
    int channel = channelFec,
  }) {
    final clampedGrade = gradePercent.clamp(-20.0, 25.0);
    final rawGrade = ((clampedGrade + 200.0) * 100.0).round().clamp(0, 40000);
    final rawCrr = (crr / 0.00005).round().clamp(0, 254);
    return encodeFrame(msgAcknowledgedData, [
      channel,
      0x33, // Page 51: Track Resistance
      0xFF,
      0xFF,
      0xFF,
      0xFF,
      rawGrade & 0xFF,
      (rawGrade >> 8) & 0xFF,
      rawCrr,
    ]);
  }

  /// Builds ANT+ FE-C Page 51 (`0x33`) Track Resistance at 0.00% grade to cleanly
  /// release ERG mode back to free-ride resistance.
  static Uint8List buildFecReleaseErg({int channel = channelFec}) {
    return buildFecTrackResistance(gradePercent: 0.0, channel: channel);
  }

  /// Extracts extended device number when Extended Messages (0x66) are enabled
  /// (`data` length >= 14 and flag byte bit 7 == 1).
  static int? extractExtendedDeviceNumber(Uint8List frameData) {
    if (frameData.length >= 14 && (frameData[9] & 0x80) != 0) {
      return frameData[10] | (frameData[11] << 8);
    }
    return null;
  }

  /// Parses an ANT+ FE-C broadcast/acknowledged 8-byte payload (Page 0x10 or 0x19).
  static AntFecReading? parseFecPayload(
    List<int> payload, {
    int? deviceNumber,
    DateTime? timestamp,
  }) {
    if (payload.length < 8) return null;
    final page = payload[0];
    final now = timestamp ?? DateTime.now();

    if (page == 0x10) {
      // Page 16: General FE Data
      final rawSpeed = payload[4] | (payload[5] << 8);
      final speedKmh = rawSpeed == 0xFFFF ? null : rawSpeed * 0.0036;
      final rawHr = payload[6];
      final hrBpm = (rawHr == 0xFF || rawHr == 0) ? null : rawHr;
      final capabilities = payload[7];
      final distanceEnabled = (capabilities & 0x04) != 0;

      return AntFecReading(
        speedKmh: speedKmh,
        heartRateBpm: hrBpm,
        distanceMetersRollover: distanceEnabled ? payload[3] : null,
        deviceNumber: deviceNumber,
        timestamp: now,
      );
    }

    if (page == 0x19) {
      // Page 25: Specific Trainer / Stationary Bike Data
      final rawCadence = payload[2];
      final cadenceRpm = rawCadence == 0xFF ? null : rawCadence.toDouble();
      final rawPower = payload[5] | ((payload[6] & 0x0F) << 8);
      final powerW = rawPower == 0xFFF ? null : rawPower;

      return AntFecReading(
        cadenceRpm: cadenceRpm,
        powerW: powerW,
        deviceNumber: deviceNumber,
        timestamp: now,
      );
    }

    return null;
  }

  /// Parses an ANT+ Heart Rate Monitor 8-byte payload (device type 0x78).
  static AntHrmReading? parseHrmPayload(
    List<int> payload, {
    int? deviceNumber,
    DateTime? timestamp,
  }) {
    if (payload.length < 8) return null;
    final bpm = payload[7];
    if (bpm <= 0) return null;
    return AntHrmReading(
      bpm: bpm,
      deviceNumber: deviceNumber,
      timestamp: timestamp ?? DateTime.now(),
    );
  }

  /// Parses an ANT+ Bicycle Power 8-byte payload (Page 0x10 Standard Power-Only).
  static AntBikePowerReading? parseBikePowerPayload(
    List<int> payload, {
    int? deviceNumber,
    DateTime? timestamp,
  }) {
    if (payload.length < 8 || payload[0] != 0x10) return null;
    final rawCadence = payload[3];
    final cadenceRpm = rawCadence == 0xFF ? null : rawCadence.toDouble();
    final powerW = payload[6] | (payload[7] << 8);
    return AntBikePowerReading(
      powerW: powerW,
      cadenceRpm: cadenceRpm,
      deviceNumber: deviceNumber,
      timestamp: timestamp ?? DateTime.now(),
    );
  }
}

/// Stateful stream deframer that reassembles chunked USB bulk reads into
/// validated [AntFrame] instances.
class AntFrameParser {
  final List<int> _buffer = [];

  List<AntFrame> feed(List<int> bytes) {
    _buffer.addAll(bytes);
    final frames = <AntFrame>[];

    while (_buffer.isNotEmpty) {
      final syncIndex = _buffer.indexOf(AntProtocol.syncByte);
      if (syncIndex < 0) {
        _buffer.clear();
        break;
      }
      if (syncIndex > 0) {
        _buffer.removeRange(0, syncIndex);
      }
      if (_buffer.length < 4) {
        break;
      }

      final length = _buffer[1];
      final totalLen = length + 4;
      if (length > 64) {
        // Corrupt sync byte; skip and resynchronize.
        _buffer.removeAt(0);
        continue;
      }
      if (_buffer.length < totalLen) {
        break;
      }

      var checksum = 0;
      for (var i = 0; i < totalLen - 1; i++) {
        checksum ^= _buffer[i];
      }
      if ((checksum & 0xFF) != _buffer[totalLen - 1]) {
        // Invalid checksum; advance past sync byte and resync.
        _buffer.removeAt(0);
        continue;
      }

      final msgId = _buffer[2];
      final data = Uint8List.fromList(_buffer.sublist(3, 3 + length));
      _buffer.removeRange(0, totalLen);
      frames.add(AntFrame(msgId: msgId, data: data));
    }

    return frames;
  }

  void clear() => _buffer.clear();
}
