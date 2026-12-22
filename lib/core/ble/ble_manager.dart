import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:queimai/core/ant/ant_session.dart';
import 'package:queimai/core/ant/ant_usb_transport.dart';
import 'package:queimai/core/ant/libusb_ant_transport.dart';
import 'package:queimai/core/ble/ble_device_store.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/ble/ble_uuids.dart';
import 'package:queimai/core/ble/ftms_control.dart';
import 'package:queimai/core/ble/ftms_parser.dart';
import 'package:queimai/core/ble/heart_rate_parser.dart';
import 'package:queimai/core/calc/cycling_physics.dart';

/// Mutually exclusive hardware resistance control mode active on the smart trainer.
enum TrainerControlMode {
  /// No resistance override (trainer runs free / default curve).
  none,

  /// Trainer holds a target power in watts (FTMS 0x05 / ANT+ FE-C 0x31).
  erg,

  /// Trainer simulates a road gradient in % (FTMS 0x11 / ANT+ FE-C 0x33).
  simulation,
}

/// Central sensor manager for Bluetooth LE FTMS smart trainers (0x1826 / 0x2AD2),
/// BLE Heart Rate monitors (0x180D / 0x2A37), Desktop USB ANT+ sticks
/// (FE-C 0x11 / HRM 0x78 / Bike Power 0x0B), plus a built-in ride simulator.
class BleManager extends ChangeNotifier {
  BleManager({
    BleDeviceStore? store,
    AntUsbTransport? antTransport,
    bool enableDesktopAnt = true,
  })  : _store = store ?? BleDeviceStore(),
        _antTransport =
            antTransport ?? (enableDesktopAnt ? createDesktopAntTransport() : null);

  static const Duration _packetStaleTimeout = Duration(seconds: 3);
  static const Duration _reconnectInterval = Duration(seconds: 3);
  static const int _maxReconnectAttempts = 10;

  final BleDeviceStore _store;
  final AntUsbTransport? _antTransport;

  AntSession? _antSession;
  StreamSubscription<IndoorBikeData>? _antBikeSub;
  StreamSubscription<HeartRateData>? _antHrSub;
  bool _antActive = false;
  bool _antBusy = false;
  String? _antStickName;
  String? _antStatusMessage;

  bool _initialized = false;
  bool _disposed = false;
  bool _bleSupported = false;
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  bool _isScanning = false;
  bool _scanAllDevices = false;
  String? _lastError;

  final Map<String, BluetoothDevice> _discoveredRawDevices = {};
  final Map<String, DiscoveredBleDevice> _discoveredDevices = {};

  SavedBleDevice? _lastTrainer;
  SavedBleDevice? _lastHeartRate;
  bool _lastUseAnt = false;
  bool _autoReconnectBlePending = false;

  BluetoothDevice? _trainerDevice;
  String? _connectedTrainerName;
  BleConnectionStatus _trainerStatus = BleConnectionStatus.disconnected;
  bool _trainerManualDisconnect = false;
  int _trainerReconnectAttempts = 0;
  Timer? _trainerReconnectTimer;
  StreamSubscription<BluetoothConnectionState>? _trainerStateSub;
  StreamSubscription<List<int>>? _trainerDataSub;
  BluetoothCharacteristic? _controlPointChar;
  StreamSubscription<List<int>>? _controlPointSub;
  Completer<FtmsControlResponse>? _pendingControlResponse;
  bool _hasControlGranted = false;

  TrainerControlMode _controlMode = TrainerControlMode.none;
  int _ergTargetPowerW = 150;
  bool _ergBusy = false;
  String? _ergStatusMessage;
  Timer? _ergSendDebounceTimer;

  double _simulatedGradePercent = 0.0;
  double? _lastSentGradePercent;

  BluetoothDevice? _hrDevice;
  String? _connectedHrName;
  BleConnectionStatus _hrStatus = BleConnectionStatus.disconnected;
  bool _hrManualDisconnect = false;
  int _hrReconnectAttempts = 0;
  Timer? _hrReconnectTimer;
  StreamSubscription<BluetoothConnectionState>? _hrStateSub;
  StreamSubscription<List<int>>? _hrDataSub;

  IndoorBikeData? _latestBikeData;
  HeartRateData? _latestHeartRateData;
  DateTime? _lastTrainerPacketAt;
  DateTime? _lastHrPacketAt;
  Timer? _stalenessTimer;

  bool _simulatorActive = false;
  Timer? _simulatorTimer;
  int _simulatorTick = 0;
  double _simulatorSpeedMs = 0;
  double _simulatorDistanceMeters = 0;
  int _simulatorBasePowerW = 175;

  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  StreamSubscription<bool>? _scanningSub;
  StreamSubscription<List<ScanResult>>? _scanResultsSub;

  final StreamController<IndoorBikeData> _bikeDataController =
      StreamController<IndoorBikeData>.broadcast();
  final StreamController<HeartRateData> _hrDataController =
      StreamController<HeartRateData>.broadcast();

  bool get initialized => _initialized;
  bool get bleSupported => _bleSupported;
  BluetoothAdapterState get adapterState => _adapterState;
  bool get isBluetoothOn => _adapterState == BluetoothAdapterState.on;
  bool get isScanning => _isScanning;
  bool get scanAllDevices => _scanAllDevices;
  String? get lastError => _lastError;

  SavedBleDevice? get lastTrainer => _lastTrainer;
  SavedBleDevice? get lastHeartRate => _lastHeartRate;

  BleConnectionStatus get trainerStatus => _trainerStatus;
  BleConnectionStatus get heartRateStatus => _hrStatus;
  String? get connectedTrainerName => _connectedTrainerName;
  String? get connectedHeartRateName => _connectedHrName;

  bool get isTrainerConnected =>
      _trainerStatus == BleConnectionStatus.connected;
  bool get isHeartRateConnected => _hrStatus == BleConnectionStatus.connected;
  bool get isSimulatorActive => _simulatorActive;
  int get simulatorBasePowerW => _simulatorBasePowerW;

  /// True on Desktop (macOS, Windows, Linux) where USB ANT+ sticks are supported.
  bool get isAntDesktopSupported => _antTransport != null;
  bool get isAntActive => _antActive;
  bool get isAntBusy => _antBusy;
  String? get antStickName => _antStickName;
  String? get antStatusMessage => _antStatusMessage;
  int? get antTrainerDeviceId =>
      _antSession?.fecDeviceNumber ?? _antSession?.powerDeviceNumber;
  int? get antHrDeviceId => _antSession?.hrmDeviceNumber;

  /// Whether the connected trainer (BLE FTMS 0x2AD9, ANT+ FE-C, or Simulator)
  /// supports ERG target power control.
  bool get supportsErgControl =>
      _simulatorActive ||
      _antActive ||
      (_controlPointChar != null && isTrainerConnected);

  /// Current mutually-exclusive hardware resistance control mode.
  TrainerControlMode get controlMode => _controlMode;

  /// Optional ERG mode (seguir potência alvo) — disabled by default.
  bool get ergEnabled => _controlMode == TrainerControlMode.erg;
  int get ergTargetPowerW => _ergTargetPowerW;
  bool get ergBusy => _ergBusy;
  String? get ergStatusMessage => _ergStatusMessage;
  bool get gradeSimActive => _controlMode == TrainerControlMode.simulation;
  double get simulatedGradePercent => _simulatedGradePercent;

  IndoorBikeData? get latestBikeData => _latestBikeData;
  HeartRateData? get latestHeartRateData => _latestHeartRateData;

  /// Stream of parsed FTMS Indoor Bike Data packets (including staleness zeroes).
  Stream<IndoorBikeData> get bikeDataStream => _bikeDataController.stream;

  /// Stream of parsed Heart Rate Measurement packets.
  Stream<HeartRateData> get heartRateStream => _hrDataController.stream;

  /// Discovered BLE peripherals sorted by FTMS/HR match first, then RSSI.
  List<DiscoveredBleDevice> get discoveredDevices {
    final list = _discoveredDevices.values.toList();
    list.sort((a, b) {
      final aKnown = (a.isFtms || a.isHeartRate) ? 1 : 0;
      final bKnown = (b.isFtms || b.isHeartRate) ? 1 : 0;
      if (aKnown != bKnown) return bKnown.compareTo(aKnown);
      return b.rssi.compareTo(a.rssi);
    });
    return list;
  }

  /// Initializes BLE listeners, loads saved devices, and optionally attempts
  /// to reconnect the last known trainer immediately.
  Future<void> initialize({bool autoReconnectLast = false}) async {
    if (_initialized) return;
    _initialized = true;

    _lastTrainer = await _store.loadLastTrainer();
    _lastHeartRate = await _store.loadLastHeartRate();
    _lastUseAnt = await _store.loadLastUseAnt();
    _autoReconnectBlePending = autoReconnectLast;

    _stalenessTimer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => _checkStaleness(),
    );

    if (autoReconnectLast && isAntDesktopSupported && _lastUseAnt) {
      unawaited(connectAntUsb(silent: true));
    }

    try {
      _bleSupported = await FlutterBluePlus.isSupported;
      if (_bleSupported) {
        _adapterState = FlutterBluePlus.adapterStateNow;
        _adapterSub = FlutterBluePlus.adapterState.listen((state) {
          _adapterState = state;
          if (state != BluetoothAdapterState.on && _isScanning) {
            _isScanning = false;
          }
          if (state == BluetoothAdapterState.on && _autoReconnectBlePending) {
            _triggerBleAutoReconnectOnce();
          }
          notifyListeners();
        });

        _scanningSub = FlutterBluePlus.isScanning.listen((scanning) {
          _isScanning = scanning;
          notifyListeners();
        });

        _scanResultsSub = FlutterBluePlus.scanResults.listen(_onScanResults);
      }
    } catch (e) {
      _bleSupported = false;
      if (!isAntDesktopSupported) {
        _lastError = 'Bluetooth indisponível neste dispositivo.';
      }
    }

    notifyListeners();

    if (_autoReconnectBlePending &&
        _bleSupported &&
        _adapterState == BluetoothAdapterState.on) {
      _triggerBleAutoReconnectOnce();
    }
  }

  void _triggerBleAutoReconnectOnce() {
    if (!_autoReconnectBlePending) return;
    _autoReconnectBlePending = false;

    if (!isAntActive &&
        !_antBusy &&
        !isSimulatorActive &&
        _trainerStatus == BleConnectionStatus.disconnected &&
        _lastTrainer != null) {
      unawaited(reconnectLastTrainer(silent: true));
    }
    if (!isAntActive &&
        !isSimulatorActive &&
        _hrStatus == BleConnectionStatus.disconnected &&
        _lastHeartRate != null) {
      unawaited(reconnectLastHeartRate(silent: true));
    }
  }

  void setScanAllDevices(bool value) {
    if (_scanAllDevices == value) return;
    _scanAllDevices = value;
    notifyListeners();
  }

  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    notifyListeners();
  }

  /// Starts BLE scan for FTMS trainers (0x1826) and Heart Rate straps (0x180D).
  Future<void> startScan({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    _lastError = null;
    if (!_bleSupported) {
      _lastError = 'Bluetooth LE não é suportado neste dispositivo.';
      notifyListeners();
      return;
    }
    if (_adapterState != BluetoothAdapterState.on) {
      _lastError = 'Ative o Bluetooth do aparelho para buscar sensores.';
      notifyListeners();
      return;
    }

    _discoveredDevices.clear();
    _discoveredRawDevices.clear();
    notifyListeners();

    try {
      await FlutterBluePlus.stopScan();
      await FlutterBluePlus.startScan(
        withServices: _scanAllDevices
            ? const []
            : [BleUuids.ftmsService, BleUuids.heartRateService],
        timeout: timeout,
      );
    } catch (e) {
      _lastError = 'Não foi possível iniciar a busca Bluetooth: $e';
      notifyListeners();
    }
  }

  Future<void> stopScan() async {
    if (!_bleSupported) return;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {
      // Ignore stop scan errors if already stopped.
    }
  }

  void _onScanResults(List<ScanResult> results) {
    var changed = false;
    for (final result in results) {
      final device = result.device;
      final id = device.remoteId.str;
      final advName = result.advertisementData.advName.trim();
      final platformName = device.platformName.trim();
      final resolvedName = advName.isNotEmpty
          ? advName
          : (platformName.isNotEmpty ? platformName : '');

      final serviceUuids = result.advertisementData.serviceUuids;
      final isFtms = serviceUuids.contains(BleUuids.ftmsService);
      final isHeartRate = serviceUuids.contains(BleUuids.heartRateService);

      if (!_scanAllDevices && !isFtms && !isHeartRate) {
        continue;
      }
      if (_scanAllDevices && resolvedName.isEmpty && !isFtms && !isHeartRate) {
        continue;
      }

      final displayName = resolvedName.isNotEmpty
          ? resolvedName
          : (isFtms
                ? 'Rolo FTMS ($id)'
                : (isHeartRate ? 'Cinta Cardíaca ($id)' : 'Dispositivo $id'));

      _discoveredRawDevices[id] = device;
      _discoveredDevices[id] = DiscoveredBleDevice(
        id: id,
        name: displayName,
        rssi: result.rssi,
        isFtms: isFtms,
        isHeartRate: isHeartRate,
      );
      changed = true;
    }

    if (changed) {
      notifyListeners();
    }
  }

  /// Connects to a discovered device as an FTMS trainer.
  Future<bool> connectTrainerById(
    String deviceId, {
    String? name,
    bool silent = false,
  }) async {
    stopSimulator();
    if (_antActive) {
      await disconnectAntUsb();
    }
    if (!silent) {
      _lastError = null;
    }
    _trainerManualDisconnect = false;
    _trainerReconnectTimer?.cancel();
    _trainerReconnectAttempts = 0;

    final device =
        _discoveredRawDevices[deviceId] ?? BluetoothDevice.fromId(deviceId);
    final label = name ??
        _discoveredDevices[deviceId]?.name ??
        (device.platformName.isNotEmpty ? device.platformName : 'Rolo FTMS');

    return _connectTrainerDevice(device, label, silent: silent);
  }

  /// Reconnects to the last remembered FTMS trainer.
  Future<bool> reconnectLastTrainer({bool silent = false}) async {
    final saved = _lastTrainer;
    if (saved == null) return false;
    return connectTrainerById(saved.id, name: saved.name, silent: silent);
  }

  Future<bool> _connectTrainerDevice(
    BluetoothDevice device,
    String label, {
    bool silent = false,
  }) async {
    await stopScan();
    await _cleanupTrainerSubscriptions();

    _trainerDevice = device;
    _connectedTrainerName = label;
    _trainerStatus = BleConnectionStatus.connecting;
    notifyListeners();

    try {
      await device.connect(
        autoConnect: false,
        timeout: Duration(seconds: silent ? 6 : 10),
      );

      final services = await device.discoverServices();
      final ftmsService = services
          .where((s) => s.uuid == BleUuids.ftmsService)
          .firstOrNull;

      if (ftmsService == null) {
        await device.disconnect();
        _trainerStatus = BleConnectionStatus.disconnected;
        _connectedTrainerName = null;
        if (!silent) {
          _lastError =
              '$label não expõe o serviço FTMS (0x1826). Verifique se é um rolo compatível.';
        }
        notifyListeners();
        return false;
      }

      final indoorBikeChar = ftmsService.characteristics
          .where((c) => c.uuid == BleUuids.indoorBikeData)
          .firstOrNull;

      if (indoorBikeChar == null) {
        await device.disconnect();
        _trainerStatus = BleConnectionStatus.disconnected;
        _connectedTrainerName = null;
        if (!silent) {
          _lastError =
              '$label não possui a característica Indoor Bike Data (0x2AD2).';
        }
        notifyListeners();
        return false;
      }

      await indoorBikeChar.setNotifyValue(true);
      _trainerDataSub = indoorBikeChar.onValueReceived.listen(
        _onRawIndoorBikeData,
      );

      // Optional FTMS Control Point (0x2AD9) for ERG mode.
      final controlPointChar = ftmsService.characteristics
          .where((c) => c.uuid == BleUuids.ftmsControlPoint)
          .firstOrNull;
      if (controlPointChar != null) {
        _controlPointChar = controlPointChar;
        _hasControlGranted = false;
        try {
          await controlPointChar.setNotifyValue(true);
          _controlPointSub = controlPointChar.onValueReceived.listen(
            _onControlPointIndication,
          );
        } catch (_) {
          // Some trainers allow writes even if indicate subscription throws.
        }
      }

      _trainerStateSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected &&
            !_trainerManualDisconnect) {
          _scheduleTrainerReconnect(device, label);
        }
      });

      _trainerStatus = BleConnectionStatus.connected;
      _trainerReconnectAttempts = 0;
      _lastTrainer = SavedBleDevice(
        id: device.remoteId.str,
        name: label,
        kind: BleSensorKind.trainer,
      );
      _lastUseAnt = false;
      await _store.saveLastUseAnt(false);
      await _store.saveLastTrainer(id: device.remoteId.str, name: label);
      notifyListeners();

      // Re-apply active control mode automatically after reconnect.
      if (ergEnabled && _controlPointChar != null) {
        unawaited(_applyErgTargetToTrainer());
      } else if (gradeSimActive && _controlPointChar != null) {
        _lastSentGradePercent = null;
        unawaited(setSimulationGrade(_simulatedGradePercent));
      }
      return true;
    } catch (e) {
      _trainerStatus = BleConnectionStatus.disconnected;
      _connectedTrainerName = null;
      if (!silent) {
        _lastError = 'Falha ao conectar em $label: $e';
      }
      notifyListeners();
      return false;
    }
  }

  void _scheduleTrainerReconnect(BluetoothDevice device, String label) {
    if (_trainerManualDisconnect || _simulatorActive) return;

    _trainerDataSub?.cancel();
    _trainerDataSub = null;
    _trainerStatus = BleConnectionStatus.reconnecting;
    _emitZeroBikeData();
    notifyListeners();

    _trainerReconnectTimer?.cancel();
    _trainerReconnectTimer = Timer(_reconnectInterval, () async {
      if (_trainerManualDisconnect || _simulatorActive) return;
      if (_trainerReconnectAttempts >= _maxReconnectAttempts) {
        _trainerStatus = BleConnectionStatus.disconnected;
        _lastError = 'Conexão com $label perdida. Toque para reconectar.';
        notifyListeners();
        return;
      }
      _trainerReconnectAttempts += 1;
      final ok = await _connectTrainerDevice(device, label);
      if (!ok && !_trainerManualDisconnect && !_simulatorActive) {
        _scheduleTrainerReconnect(device, label);
      }
    });
  }

  Future<void> disconnectTrainer() async {
    _trainerManualDisconnect = true;
    _trainerReconnectTimer?.cancel();
    await _cleanupTrainerSubscriptions();

    final device = _trainerDevice;
    _trainerDevice = null;
    if (device != null) {
      try {
        await device.disconnect();
      } catch (_) {}
    }

    _trainerStatus = BleConnectionStatus.disconnected;
    _connectedTrainerName = null;
    _latestBikeData = null;
    _lastTrainerPacketAt = null;
    notifyListeners();
  }

  Future<void> _cleanupTrainerSubscriptions() async {
    await _trainerDataSub?.cancel();
    _trainerDataSub = null;
    await _trainerStateSub?.cancel();
    _trainerStateSub = null;
    await _controlPointSub?.cancel();
    _controlPointSub = null;
    _controlPointChar = null;
    _hasControlGranted = false;
    _pendingControlResponse = null;
  }

  // ---------------------------------------------------------------------------
  // Optional ERG Mode via FTMS Control Point (0x2AD9) or Simulator
  // ---------------------------------------------------------------------------

  /// Sends a simulated road slope (%) to the connected smart trainer
  /// (BLE FTMS `0x11` or ANT+ FE-C Page `0x33`) or updates the built-in
  /// simulator's climbing physics. Switches hardware control cleanly to
  /// [TrainerControlMode.simulation].
  Future<void> setSimulationGrade(double gradePercent) async {
    final clamped = gradePercent.clamp(-10.0, 18.0);
    final switchedMode = _controlMode != TrainerControlMode.simulation;
    if (switchedMode) {
      _ergSendDebounceTimer?.cancel();
      _controlMode = TrainerControlMode.simulation;
      _ergStatusMessage = null;
      _lastSentGradePercent = null;
    }
    _simulatedGradePercent = clamped;

    // Avoid redundant radio writes when grade changed by less than 0.1%.
    if (!switchedMode &&
        _lastSentGradePercent != null &&
        (_lastSentGradePercent! - clamped).abs() < 0.1) {
      return;
    }
    _lastSentGradePercent = clamped;
    notifyListeners();

    if (_simulatorActive) {
      return;
    }

    if (_antActive && _antSession != null) {
      try {
        await _antSession!.setTrackGrade(clamped);
      } catch (_) {}
      return;
    }

    final char = _controlPointChar;
    if (char != null && isTrainerConnected) {
      try {
        if (!_hasControlGranted) {
          await _writeControlCommand(char, FtmsControl.requestControl());
          _hasControlGranted = true;
          await _writeControlCommand(char, FtmsControl.startOrResume());
        }
        await _writeControlCommand(
          char,
          FtmsControl.setSimulationParameters(gradePercent: clamped),
        );
      } catch (_) {}
    }
  }

  /// Clears active slope simulation and resets trainer grade back to 0%.
  Future<void> clearSimulationGrade() async {
    if (_controlMode != TrainerControlMode.simulation) return;
    _controlMode = TrainerControlMode.none;
    _simulatedGradePercent = 0.0;
    _lastSentGradePercent = null;
    notifyListeners();

    if (_antActive && _antSession != null) {
      try {
        await _antSession!.setTrackGrade(0.0);
      } catch (_) {}
      return;
    }

    final char = _controlPointChar;
    if (char != null && isTrainerConnected) {
      try {
        await _writeControlCommand(
          char,
          FtmsControl.setSimulationParameters(gradePercent: 0.0),
        );
      } catch (_) {}
    }
  }

  /// Enables or disables optional ERG mode ("seguir potência").
  Future<void> setErgEnabled(bool enabled) async {
    if (ergEnabled == enabled) return;
    _ergSendDebounceTimer?.cancel();
    if (enabled) {
      _controlMode = TrainerControlMode.erg;
      _simulatedGradePercent = 0.0;
      _lastSentGradePercent = null;
    } else if (_controlMode == TrainerControlMode.erg) {
      _controlMode = TrainerControlMode.none;
    }
    _ergStatusMessage = null;
    notifyListeners();

    if (_simulatorActive) {
      if (enabled) {
        _simulatorBasePowerW = _ergTargetPowerW;
        _ergStatusMessage = 'ERG ativo no simulador: $_ergTargetPowerW W';
      } else {
        _ergStatusMessage = null;
      }
      notifyListeners();
      return;
    }

    if (_antActive && _antSession != null) {
      if (enabled) {
        await _applyErgTargetToAnt();
      } else {
        await _releaseErgFromAnt();
      }
      return;
    }

    if (!isTrainerConnected) {
      if (enabled) {
        _ergStatusMessage =
            'ERG pré-ativado ($_ergTargetPowerW W) — será enviado ao conectar o rolo.';
        notifyListeners();
      }
      return;
    }

    if (_controlPointChar == null) {
      _ergStatusMessage =
          'Este rolo não expõe Control Point FTMS (0x2AD9) para modo ERG.';
      notifyListeners();
      return;
    }

    if (enabled) {
      await _applyErgTargetToTrainer();
    } else {
      await _releaseErgFromTrainer();
    }
  }

  /// Sets the ERG target power in watts and sends it to the trainer if ERG is active.
  Future<void> setErgTargetPower(int watts) async {
    final clamped = watts.clamp(
      FtmsControl.minTargetPowerW,
      FtmsControl.maxTargetPowerW,
    );
    if (_ergTargetPowerW == clamped &&
        (!ergEnabled || _ergStatusMessage != null)) {
      return;
    }
    _ergTargetPowerW = clamped;

    if (_simulatorActive && ergEnabled) {
      _simulatorBasePowerW = clamped;
      _ergStatusMessage = 'ERG ativo no simulador: $_ergTargetPowerW W';
      notifyListeners();
      return;
    }

    notifyListeners();

    if (ergEnabled && _antActive && _antSession != null) {
      _ergSendDebounceTimer?.cancel();
      _ergSendDebounceTimer = Timer(
        const Duration(milliseconds: 160),
        () => unawaited(_applyErgTargetToAnt()),
      );
      return;
    }

    if (ergEnabled && isTrainerConnected && _controlPointChar != null) {
      _ergSendDebounceTimer?.cancel();
      _ergSendDebounceTimer = Timer(
        const Duration(milliseconds: 160),
        () => unawaited(_applyErgTargetToTrainer()),
      );
    }
  }

  /// Nudges ERG target power up or down by [deltaW] (e.g. -10 W or +10 W).
  Future<void> adjustErgTargetPower(int deltaW) async {
    await setErgTargetPower(_ergTargetPowerW + deltaW);
  }

  Future<void> _applyErgTargetToTrainer() async {
    final char = _controlPointChar;
    if (char == null || !isTrainerConnected) return;

    _ergBusy = true;
    _ergStatusMessage = 'Enviando alvo de $_ergTargetPowerW W...';
    notifyListeners();

    try {
      if (!_hasControlGranted) {
        final reqRes = await _writeControlCommand(
          char,
          FtmsControl.requestControl(),
        );
        if (reqRes != null && !reqRes.isSuccess) {
          _ergStatusMessage =
              'Rolo recusou controle FTMS: ${reqRes.result.message}';
          return;
        }
        _hasControlGranted = true;
        // Start/Resume helps trainers like ThinkRider/Wahoo engage ERG immediately.
        await _writeControlCommand(char, FtmsControl.startOrResume());
      }

      final targetRes = await _writeControlCommand(
        char,
        FtmsControl.setTargetPower(_ergTargetPowerW),
      );

      if (targetRes == null || targetRes.isSuccess) {
        _ergStatusMessage = 'ERG ativo: seguindo $_ergTargetPowerW W';
      } else {
        _ergStatusMessage =
            'Falha ao definir $_ergTargetPowerW W: ${targetRes.result.message}';
      }
    } catch (e) {
      _ergStatusMessage = 'Erro ao enviar comando ERG: $e';
    } finally {
      _ergBusy = false;
      notifyListeners();
    }
  }

  Future<void> _releaseErgFromTrainer() async {
    final char = _controlPointChar;
    if (char == null || !isTrainerConnected) return;

    _ergBusy = true;
    notifyListeners();
    try {
      await _writeControlCommand(char, FtmsControl.reset());
      _hasControlGranted = false;
      _ergStatusMessage = null;
    } catch (_) {
      _ergStatusMessage = null;
    } finally {
      _ergBusy = false;
      notifyListeners();
    }
  }

  Future<FtmsControlResponse?> _writeControlCommand(
    BluetoothCharacteristic char,
    Uint8List payload,
  ) async {
    final completer = Completer<FtmsControlResponse>();
    _pendingControlResponse = completer;

    await char.write(payload, withoutResponse: false);

    try {
      return await completer.future.timeout(const Duration(milliseconds: 1800));
    } on TimeoutException {
      return null;
    } finally {
      if (identical(_pendingControlResponse, completer)) {
        _pendingControlResponse = null;
      }
    }
  }

  void _onControlPointIndication(List<int> rawBytes) {
    final parsed = FtmsControl.parseResponse(rawBytes);
    if (parsed == null) return;
    final pending = _pendingControlResponse;
    if (pending != null && !pending.isCompleted) {
      pending.complete(parsed);
    }
  }

  /// Connects to a discovered device as a Heart Rate monitor (0x180D / 0x2A37).
  Future<bool> connectHeartRateById(
    String deviceId, {
    String? name,
    bool silent = false,
  }) async {
    if (!silent) {
      _lastError = null;
    }
    _hrManualDisconnect = false;
    _hrReconnectTimer?.cancel();
    _hrReconnectAttempts = 0;

    final device =
        _discoveredRawDevices[deviceId] ?? BluetoothDevice.fromId(deviceId);
    final label = name ??
        _discoveredDevices[deviceId]?.name ??
        (device.platformName.isNotEmpty
            ? device.platformName
            : 'Cinta Cardíaca');

    return _connectHeartRateDevice(device, label, silent: silent);
  }

  Future<bool> reconnectLastHeartRate({bool silent = false}) async {
    final saved = _lastHeartRate;
    if (saved == null) return false;
    return connectHeartRateById(saved.id, name: saved.name, silent: silent);
  }

  Future<bool> _connectHeartRateDevice(
    BluetoothDevice device,
    String label, {
    bool silent = false,
  }) async {
    await stopScan();
    await _cleanupHrSubscriptions();

    _hrDevice = device;
    _connectedHrName = label;
    _hrStatus = BleConnectionStatus.connecting;
    notifyListeners();

    try {
      await device.connect(
        autoConnect: false,
        timeout: Duration(seconds: silent ? 6 : 10),
      );

      final services = await device.discoverServices();
      final hrService = services
          .where((s) => s.uuid == BleUuids.heartRateService)
          .firstOrNull;

      if (hrService == null) {
        await device.disconnect();
        _hrStatus = BleConnectionStatus.disconnected;
        _connectedHrName = null;
        if (!silent) {
          _lastError = '$label não expõe o serviço Heart Rate (0x180D).';
        }
        notifyListeners();
        return false;
      }

      final hrChar = hrService.characteristics
          .where((c) => c.uuid == BleUuids.heartRateMeasurement)
          .firstOrNull;

      if (hrChar == null) {
        await device.disconnect();
        _hrStatus = BleConnectionStatus.disconnected;
        _connectedHrName = null;
        if (!silent) {
          _lastError =
              '$label não possui a característica Heart Rate Measurement (0x2A37).';
        }
        notifyListeners();
        return false;
      }

      await hrChar.setNotifyValue(true);
      _hrDataSub = hrChar.onValueReceived.listen(_onRawHeartRateData);

      _hrStateSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected &&
            !_hrManualDisconnect) {
          _scheduleHrReconnect(device, label);
        }
      });

      _hrStatus = BleConnectionStatus.connected;
      _hrReconnectAttempts = 0;
      _lastHeartRate = SavedBleDevice(
        id: device.remoteId.str,
        name: label,
        kind: BleSensorKind.heartRate,
      );
      await _store.saveLastHeartRate(id: device.remoteId.str, name: label);
      notifyListeners();
      return true;
    } catch (e) {
      _hrStatus = BleConnectionStatus.disconnected;
      _connectedHrName = null;
      if (!silent) {
        _lastError = 'Falha ao conectar na cinta $label: $e';
      }
      notifyListeners();
      return false;
    }
  }

  void _scheduleHrReconnect(BluetoothDevice device, String label) {
    if (_hrManualDisconnect || _simulatorActive) return;

    _hrDataSub?.cancel();
    _hrDataSub = null;
    _hrStatus = BleConnectionStatus.reconnecting;
    notifyListeners();

    _hrReconnectTimer?.cancel();
    _hrReconnectTimer = Timer(_reconnectInterval, () async {
      if (_hrManualDisconnect || _simulatorActive) return;
      if (_hrReconnectAttempts >= _maxReconnectAttempts) {
        _hrStatus = BleConnectionStatus.disconnected;
        notifyListeners();
        return;
      }
      _hrReconnectAttempts += 1;
      final ok = await _connectHeartRateDevice(device, label);
      if (!ok && !_hrManualDisconnect && !_simulatorActive) {
        _scheduleHrReconnect(device, label);
      }
    });
  }

  Future<void> disconnectHeartRate() async {
    _hrManualDisconnect = true;
    _hrReconnectTimer?.cancel();
    await _cleanupHrSubscriptions();

    final device = _hrDevice;
    _hrDevice = null;
    if (device != null) {
      try {
        await device.disconnect();
      } catch (_) {}
    }

    _hrStatus = BleConnectionStatus.disconnected;
    _connectedHrName = null;
    _latestHeartRateData = null;
    _lastHrPacketAt = null;
    notifyListeners();
  }

  Future<void> _cleanupHrSubscriptions() async {
    await _hrDataSub?.cancel();
    _hrDataSub = null;
    await _hrStateSub?.cancel();
    _hrStateSub = null;
  }

  void _onRawIndoorBikeData(List<int> bytes) {
    final parsed = FtmsParser.parseIndoorBikeData(bytes);
    if (parsed == null) return;
    _onParsedIndoorBikeData(parsed);
  }

  void _onParsedIndoorBikeData(IndoorBikeData parsed) {
    _lastTrainerPacketAt = parsed.timestamp;
    _latestBikeData = parsed;
    _bikeDataController.add(parsed);

    // Some trainers relay heart rate inside 0x2AD2 / FE-C when no dedicated HR strap is connected.
    if (parsed.heartRateBpm != null &&
        parsed.heartRateBpm! > 0 &&
        !isHeartRateConnected) {
      final relayedHr = HeartRateData(
        bpm: parsed.heartRateBpm!,
        sensorContactSupported: false,
        sensorContactDetected: false,
        timestamp: parsed.timestamp,
      );
      _lastHrPacketAt = parsed.timestamp;
      _latestHeartRateData = relayedHr;
      _hrDataController.add(relayedHr);
    }

    notifyListeners();
  }

  void _onRawHeartRateData(List<int> bytes) {
    final parsed = HeartRateParser.parse(bytes);
    if (parsed == null) return;
    _onParsedHeartRateData(parsed);
  }

  void _onParsedHeartRateData(HeartRateData parsed) {
    _lastHrPacketAt = parsed.timestamp;
    _latestHeartRateData = parsed;
    _hrDataController.add(parsed);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Desktop ANT+ USB (FE-C smart trainer + HRM + Bike Power)
  // ---------------------------------------------------------------------------

  /// Connects to an attached ANT+ USB dongle (0x0FCF:0x1008 / 0x1009) on
  /// macOS, Windows, or Linux and listens for FE-C trainers, Power Meters, and
  /// ANT+ Heart Rate monitors simultaneously.
  Future<bool> connectAntUsb({bool silent = false}) async {
    final transport = _antTransport;
    if (transport == null) {
      if (!silent) {
        _lastError =
            'ANT+ USB está disponível apenas no Desktop (macOS, Windows e Linux).';
      }
      notifyListeners();
      return false;
    }

    stopSimulator();
    if (!silent) {
      _lastError = null;
    }
    _antBusy = true;
    _antStatusMessage = 'Abrindo dongle ANT+ USB...';
    notifyListeners();

    try {
      await _cleanupAntSubscriptions();
      final session = AntSession(transport: transport);
      final info = await session.start();

      _antSession = session;
      _antActive = true;
      _lastUseAnt = true;
      await _store.saveLastUseAnt(true);
      _antStickName = info.name;
      _antStatusMessage =
          '${info.name} ativo — ouvindo rolo FE-C e cinta ANT+. Dê uma girada no pedal.';

      _trainerStatus = BleConnectionStatus.connected;
      _connectedTrainerName = 'ANT+ (${info.name})';

      _antBikeSub = session.bikeDataStream.listen((data) {
        final devId = session.fecDeviceNumber ?? session.powerDeviceNumber;
        if (devId != null) {
          _connectedTrainerName = session.fecDeviceNumber != null
              ? 'Rolo ANT+ FE-C #$devId'
              : 'Medidor ANT+ #$devId';
          _antStatusMessage = 'Recebendo dados do sensor ANT+ #$devId';
        }
        _onParsedIndoorBikeData(data);
      });

      _antHrSub = session.heartRateStream.listen((hr) {
        final hrId = session.hrmDeviceNumber;
        _hrStatus = BleConnectionStatus.connected;
        _connectedHrName =
            hrId != null ? 'Cinta ANT+ #$hrId' : 'Cinta ANT+ HRM';
        _onParsedHeartRateData(hr);
      });

      if (ergEnabled) {
        unawaited(_applyErgTargetToAnt());
      } else if (gradeSimActive) {
        _lastSentGradePercent = null;
        unawaited(setSimulationGrade(_simulatedGradePercent));
      }

      notifyListeners();
      return true;
    } catch (e) {
      _antActive = false;
      _antStickName = null;
      _antStatusMessage = null;
      if (!silent) {
        _lastError = 'ANT+ USB: $e';
      }
      notifyListeners();
      return false;
    } finally {
      _antBusy = false;
      notifyListeners();
    }
  }

  Future<void> disconnectAntUsb({bool forgetPreference = true}) async {
    await _cleanupAntSubscriptions();
    if (forgetPreference) {
      _lastUseAnt = false;
      await _store.saveLastUseAnt(false);
    }
    if (_antActive) {
      _antActive = false;
      _antStickName = null;
      _antStatusMessage = null;
      _trainerStatus = BleConnectionStatus.disconnected;
      _connectedTrainerName = null;
      _latestBikeData = null;
      _lastTrainerPacketAt = null;
      if (_hrDevice == null) {
        _hrStatus = BleConnectionStatus.disconnected;
        _connectedHrName = null;
        _latestHeartRateData = null;
        _lastHrPacketAt = null;
      }
      notifyListeners();
    }
  }

  Future<void> _cleanupAntSubscriptions() async {
    await _antBikeSub?.cancel();
    _antBikeSub = null;
    await _antHrSub?.cancel();
    _antHrSub = null;
    final session = _antSession;
    _antSession = null;
    if (session != null) {
      await session.stop();
      session.dispose();
    }
  }

  Future<void> _applyErgTargetToAnt() async {
    final session = _antSession;
    if (session == null || !_antActive) return;

    _ergBusy = true;
    _ergStatusMessage = 'Enviando alvo ANT+ FE-C: $_ergTargetPowerW W...';
    notifyListeners();
    try {
      await session.setErgTargetPower(_ergTargetPowerW);
      _ergStatusMessage = 'ERG ANT+ FE-C ativo: seguindo $_ergTargetPowerW W';
    } catch (e) {
      _ergStatusMessage = 'Erro ao enviar ERG ANT+: $e';
    } finally {
      _ergBusy = false;
      notifyListeners();
    }
  }

  Future<void> _releaseErgFromAnt() async {
    final session = _antSession;
    if (session == null || !_antActive) return;

    _ergBusy = true;
    notifyListeners();
    try {
      await session.releaseErg();
      _ergStatusMessage = null;
    } catch (_) {
      _ergStatusMessage = null;
    } finally {
      _ergBusy = false;
      notifyListeners();
    }
  }

  void _checkStaleness() {
    final now = DateTime.now();
    var changed = false;

    if (isTrainerConnected && _lastTrainerPacketAt != null) {
      final elapsed = now.difference(_lastTrainerPacketAt!);
      final currentPower = _latestBikeData?.instantaneousPowerW ?? 0;
      final currentCadence = _latestBikeData?.instantaneousCadenceRpm ?? 0;
      final currentSpeed = _latestBikeData?.instantaneousSpeedKmh ?? 0;
      if (elapsed > _packetStaleTimeout &&
          (currentPower != 0 || currentCadence != 0 || currentSpeed != 0)) {
        _emitZeroBikeData(now: now);
        changed = true;
      }
    }

    if (isHeartRateConnected && _lastHrPacketAt != null) {
      final elapsed = now.difference(_lastHrPacketAt!);
      if (elapsed > const Duration(seconds: 5) &&
          _latestHeartRateData != null) {
        _latestHeartRateData = null;
        changed = true;
      }
    }

    if (changed) {
      notifyListeners();
    }
  }

  void _emitZeroBikeData({DateTime? now}) {
    final zero = IndoorBikeData.zero(timestamp: now);
    _latestBikeData = zero;
    _bikeDataController.add(zero);
  }

  // ---------------------------------------------------------------------------
  // Built-in FTMS + HR Simulator (exercises the real 0x2AD2 / 0x2A37 parsers)
  // ---------------------------------------------------------------------------

  /// Starts a realistic 1 Hz simulated trainer + HR strap so the app can be
  /// tested end-to-end without a physical trainer nearby.
  void startSimulator({int basePowerW = 175}) {
    _lastError = null;
    _simulatorActive = true;
    _simulatorBasePowerW = ergEnabled
        ? _ergTargetPowerW
        : basePowerW.clamp(50, 400);
    _simulatorTick = 0;
    _simulatorSpeedMs = CyclingPhysics.steadyStateSpeedKmh(
          powerW: _simulatorBasePowerW.toDouble(),
          gradePercent: gradeSimActive ? _simulatedGradePercent : 0.0,
          riderWeightKg: 75.0,
        ) /
        3.6;
    _simulatorDistanceMeters = 0;
    if (ergEnabled) {
      _ergStatusMessage = 'ERG ativo no simulador: $_ergTargetPowerW W';
    }

    _trainerManualDisconnect = true;
    _hrManualDisconnect = true;
    _trainerReconnectTimer?.cancel();
    _hrReconnectTimer?.cancel();
    _ergSendDebounceTimer?.cancel();

    _trainerStatus = BleConnectionStatus.connected;
    _connectedTrainerName = 'Simulador FTMS (Demo)';
    _hrStatus = BleConnectionStatus.connected;
    _connectedHrName = 'Cinta Simulada';

    _simulatorTimer?.cancel();
    _emitSimulatedPacket();
    _simulatorTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _emitSimulatedPacket(),
    );
    notifyListeners();
  }

  void adjustSimulatorPower(int deltaW) {
    if (!_simulatorActive) return;
    _simulatorBasePowerW = (_simulatorBasePowerW + deltaW).clamp(0, 500);
    notifyListeners();
  }

  void stopSimulator() {
    if (!_simulatorActive) return;
    _simulatorActive = false;
    _simulatorTimer?.cancel();
    _simulatorTimer = null;

    _trainerStatus = BleConnectionStatus.disconnected;
    _connectedTrainerName = null;
    _hrStatus = BleConnectionStatus.disconnected;
    _connectedHrName = null;
    _latestBikeData = null;
    _latestHeartRateData = null;
    _lastTrainerPacketAt = null;
    _lastHrPacketAt = null;
    notifyListeners();
  }

  void _emitSimulatedPacket() {
    _simulatorTick += 1;
    final wave = math.sin(_simulatorTick * 0.25);
    final int powerW;
    if (ergEnabled) {
      // Simulate ERG mode holding tightly around target power (±2 W).
      powerW = (_ergTargetPowerW + (wave * 2).round()).clamp(0, 1000);
    } else {
      powerW = _simulatorBasePowerW == 0
          ? 0
          : (_simulatorBasePowerW + (wave * 18).round()).clamp(0, 600);
    }
    final cadenceRpm = powerW == 0 ? 0.0 : (84.0 + wave * 5.0);
    final grade = gradeSimActive ? _simulatedGradePercent : 0.0;
    _simulatorSpeedMs = CyclingPhysics.stepSpeedMs(
      currentSpeedMs: _simulatorSpeedMs,
      powerW: powerW.toDouble(),
      gradePercent: grade,
      riderWeightKg: 75.0,
      dtSeconds: 1.0,
    );
    final speedKmh = _simulatorSpeedMs * 3.6;
    _simulatorDistanceMeters += _simulatorSpeedMs;

    final ftmsBytes = FtmsParser.encodeIndoorBikeData(
      speedKmh: speedKmh,
      cadenceRpm: cadenceRpm,
      totalDistanceMeters: _simulatorDistanceMeters.round(),
      powerW: powerW,
    );
    _onRawIndoorBikeData(ftmsBytes);

    final hrBpm = (118 + (powerW * 0.16) + (wave * 3)).round().clamp(65, 192);
    final hrBytes = HeartRateParser.encodeBpm(hrBpm);
    _onRawHeartRateData(hrBytes);
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tickTimerCleanup();
    super.dispose();
  }

  void _tickTimerCleanup() {
    _stalenessTimer?.cancel();
    _simulatorTimer?.cancel();
    _trainerReconnectTimer?.cancel();
    _hrReconnectTimer?.cancel();
    _ergSendDebounceTimer?.cancel();
    _adapterSub?.cancel();
    _scanningSub?.cancel();
    _scanResultsSub?.cancel();
    _trainerDataSub?.cancel();
    _trainerStateSub?.cancel();
    _controlPointSub?.cancel();
    _hrDataSub?.cancel();
    _hrStateSub?.cancel();
    _antBikeSub?.cancel();
    _antHrSub?.cancel();
    _antSession?.dispose();
    _bikeDataController.close();
    _hrDataController.close();
  }
}
