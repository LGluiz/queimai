import 'dart:async';
import 'dart:typed_data';

import 'package:queimai/core/ant/ant_protocol.dart';
import 'package:queimai/core/ant/ant_usb_transport.dart';
import 'package:queimai/core/ble/ble_models.dart';

/// Manages an active ANT+ USB stick session: initializes the radio, opens
/// FE-C (smart trainer), HRM (heart rate), and Bike Power channels in parallel,
/// emits unified [IndoorBikeData] / [HeartRateData] streams, and sends FE-C
/// ERG target power commands.
class AntSession {
  AntSession({required this._transport});

  final AntUsbTransport _transport;
  final AntFrameParser _frameParser = AntFrameParser();

  StreamSubscription<Uint8List>? _bytesSub;
  final StreamController<IndoorBikeData> _bikeController =
      StreamController<IndoorBikeData>.broadcast();
  final StreamController<HeartRateData> _hrController =
      StreamController<HeartRateData>.broadcast();

  bool _active = false;
  AntUsbDeviceInfo? _deviceInfo;
  int? _fecDeviceNumber;
  int? _hrmDeviceNumber;
  int? _powerDeviceNumber;

  double? _lastSpeedKmh;
  double? _lastCadenceRpm;
  int? _lastPowerW;
  int? _lastDistanceRollover;
  int _accumulatedDistanceMeters = 0;

  bool get isActive => _active;
  AntUsbDeviceInfo? get deviceInfo => _deviceInfo;
  int? get fecDeviceNumber => _fecDeviceNumber;
  int? get hrmDeviceNumber => _hrmDeviceNumber;
  int? get powerDeviceNumber => _powerDeviceNumber;

  Stream<IndoorBikeData> get bikeDataStream => _bikeController.stream;
  Stream<HeartRateData> get heartRateStream => _hrController.stream;

  /// Opens the ANT+ USB stick, resets it, configures the ANT+ network key,
  /// and opens FE-C, HRM, and Bike Power slave channels.
  Future<AntUsbDeviceInfo> start() async {
    await stop();

    final info = await _transport.open();
    _deviceInfo = info;
    _active = true;
    _frameParser.clear();
    _fecDeviceNumber = null;
    _hrmDeviceNumber = null;
    _powerDeviceNumber = null;
    _lastSpeedKmh = null;
    _lastCadenceRpm = null;
    _lastPowerW = null;
    _lastDistanceRollover = null;
    _accumulatedDistanceMeters = 0;

    _bytesSub = _transport.incomingBytes.listen(_onIncomingBytes);

    try {
      await _transport.write(AntProtocol.systemReset());
      await Future<void>.delayed(const Duration(milliseconds: 550));

      await _writePaced(AntProtocol.setAntPlusNetworkKey());
      await _writePaced(AntProtocol.enableExtendedMessages());

      // Channel 0: FE-C Smart Trainer (0x11)
      for (final frame in AntProtocol.buildOpenSlaveChannelSequence(
        channel: AntProtocol.channelFec,
        deviceType: AntProtocol.deviceTypeFec,
        period: AntProtocol.periodFec,
      )) {
        await _writePaced(frame);
      }

      // Channel 1: Heart Rate Monitor (0x78)
      for (final frame in AntProtocol.buildOpenSlaveChannelSequence(
        channel: AntProtocol.channelHrm,
        deviceType: AntProtocol.deviceTypeHrm,
        period: AntProtocol.periodHrm,
      )) {
        await _writePaced(frame);
      }

      // Channel 2: Bicycle Power Meter (0x0B)
      for (final frame in AntProtocol.buildOpenSlaveChannelSequence(
        channel: AntProtocol.channelBikePower,
        deviceType: AntProtocol.deviceTypeBikePower,
        period: AntProtocol.periodBikePower,
      )) {
        await _writePaced(frame);
      }
    } catch (_) {
      await stop();
      rethrow;
    }

    return info;
  }

  /// Sends ANT+ FE-C Page 49 (`0x31`) Target Power (ERG mode) to the trainer.
  Future<void> setErgTargetPower(int targetWatts) async {
    if (!_active) return;
    await _transport.write(
      AntProtocol.buildFecTargetPower(targetWatts: targetWatts),
    );
  }

  /// Sends ANT+ FE-C Page 51 (`0x33`) Track Resistance grade (%) to the trainer.
  Future<void> setTrackGrade(double gradePercent) async {
    if (!_active) return;
    await _transport.write(
      AntProtocol.buildFecTrackResistance(gradePercent: gradePercent),
    );
  }

  /// Releases ERG mode on ANT+ FE-C via Page 51 (`0x33`) Track Resistance 0%.
  Future<void> releaseErg() async {
    if (!_active) return;
    await _transport.write(AntProtocol.buildFecReleaseErg());
  }

  Future<void> stop() async {
    final wasActive = _active;
    _active = false;

    if (wasActive) {
      for (final ch in const [
        AntProtocol.channelFec,
        AntProtocol.channelHrm,
        AntProtocol.channelBikePower,
      ]) {
        try {
          await _transport.write(AntProtocol.closeChannel(ch));
          await _transport.write(AntProtocol.unassignChannel(ch));
        } catch (_) {}
      }
    }

    await _bytesSub?.cancel();
    _bytesSub = null;
    try {
      await _transport.close();
    } catch (_) {}

    _deviceInfo = null;
    _fecDeviceNumber = null;
    _hrmDeviceNumber = null;
    _powerDeviceNumber = null;
  }

  Future<void> _writePaced(Uint8List frame) async {
    await _transport.write(frame);
    await Future<void>.delayed(const Duration(milliseconds: 55));
  }

  void _onIncomingBytes(Uint8List chunk) {
    final frames = _frameParser.feed(chunk);
    for (final frame in frames) {
      _handleFrame(frame);
    }
  }

  void _handleFrame(AntFrame frame) {
    if (frame.msgId != AntProtocol.msgBroadcastData &&
        frame.msgId != AntProtocol.msgAcknowledgedData) {
      return;
    }
    if (frame.data.length < 9) return;

    final channel = frame.data[0];
    final payload = frame.data.sublist(1, 9);
    final deviceNumber = AntProtocol.extractExtendedDeviceNumber(frame.data);

    switch (channel) {
      case AntProtocol.channelFec:
        _handleFec(payload, deviceNumber);
      case AntProtocol.channelHrm:
        _handleHrm(payload, deviceNumber);
      case AntProtocol.channelBikePower:
        _handleBikePower(payload, deviceNumber);
    }
  }

  void _handleFec(List<int> payload, int? deviceNumber) {
    final reading = AntProtocol.parseFecPayload(
      payload,
      deviceNumber: deviceNumber,
    );
    if (reading == null) return;

    if (deviceNumber != null && deviceNumber > 0) {
      _fecDeviceNumber = deviceNumber;
    }

    if (reading.speedKmh != null) {
      _lastSpeedKmh = reading.speedKmh;
    }
    if (reading.cadenceRpm != null) {
      _lastCadenceRpm = reading.cadenceRpm;
    }
    if (reading.powerW != null) {
      _lastPowerW = reading.powerW;
    }
    if (reading.distanceMetersRollover != null) {
      final current = reading.distanceMetersRollover!;
      if (_lastDistanceRollover != null) {
        final delta = (current - _lastDistanceRollover!) & 0xFF;
        if (delta > 0 && delta < 128) {
          _accumulatedDistanceMeters += delta;
        }
      }
      _lastDistanceRollover = current;
    }

    _bikeController.add(
      IndoorBikeData(
        instantaneousSpeedKmh: _lastSpeedKmh,
        instantaneousCadenceRpm: _lastCadenceRpm,
        instantaneousPowerW: _lastPowerW,
        totalDistanceMeters: _lastDistanceRollover != null
            ? _accumulatedDistanceMeters
            : null,
        heartRateBpm: reading.heartRateBpm,
        timestamp: reading.timestamp,
      ),
    );
  }

  void _handleHrm(List<int> payload, int? deviceNumber) {
    final reading = AntProtocol.parseHrmPayload(
      payload,
      deviceNumber: deviceNumber,
    );
    if (reading == null) return;

    if (deviceNumber != null && deviceNumber > 0) {
      _hrmDeviceNumber = deviceNumber;
    }

    _hrController.add(
      HeartRateData(
        bpm: reading.bpm,
        sensorContactSupported: false,
        sensorContactDetected: false,
        timestamp: reading.timestamp,
      ),
    );
  }

  void _handleBikePower(List<int> payload, int? deviceNumber) {
    // Prefer FE-C trainer data if an FE-C trainer is already actively reporting.
    if (_fecDeviceNumber != null) return;

    final reading = AntProtocol.parseBikePowerPayload(
      payload,
      deviceNumber: deviceNumber,
    );
    if (reading == null) return;

    if (deviceNumber != null && deviceNumber > 0) {
      _powerDeviceNumber = deviceNumber;
    }

    _lastPowerW = reading.powerW;
    if (reading.cadenceRpm != null) {
      _lastCadenceRpm = reading.cadenceRpm;
    }

    _bikeController.add(
      IndoorBikeData(
        instantaneousSpeedKmh: _lastSpeedKmh,
        instantaneousCadenceRpm: _lastCadenceRpm,
        instantaneousPowerW: _lastPowerW,
        timestamp: reading.timestamp,
      ),
    );
  }

  void dispose() {
    unawaited(stop());
    _bikeController.close();
    _hrController.close();
  }
}
