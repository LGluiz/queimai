import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/calc/zonas.dart';
import 'package:queimai/core/models/perfil.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

enum RideSessionState {
  idle,
  riding,
  paused,
}

/// ViewModel for the live cycling screen (Pedalando).
///
/// Integrates real-time FTMS + HR telemetry into active ride totals (kcal,
/// mechanical kJ, distance, averages/maximums) while preserving totals across
/// brief BLE drops and automatic reconnections.
class PedalandoViewModel extends ChangeNotifier {
  PedalandoViewModel({
    required this._bleManager,
    this._perfil = const Perfil(),
    this._activeRoute,
    this._gradeDifficultyScale = 1.0,
    this._enableWakelock = true,
  }) {
    _bikeSub = _bleManager.bikeDataStream.listen(_onBikeData);
    _hrSub = _bleManager.heartRateStream.listen(_onHeartRateData);
    _bleManager.addListener(_onBleStateChanged);

    // Seed with any already-received values when opening the ride screen.
    final latestBike = _bleManager.latestBikeData;
    if (latestBike != null) {
      _currentPowerW = latestBike.instantaneousPowerW ?? 0;
      _currentCadenceRpm = latestBike.instantaneousCadenceRpm ?? 0;
      _currentSpeedKmh = latestBike.instantaneousSpeedKmh ?? 0;
    }
    final latestHr = _bleManager.latestHeartRateData;
    if (latestHr != null) {
      _currentHeartRateBpm = latestHr.bpm;
    }
  }

  final BleManager _bleManager;
  final Perfil _perfil;
  final RouteTrack? _activeRoute;
  final double _gradeDifficultyScale;
  final bool _enableWakelock;

  double _smoothedGradePercent = 0.0;

  StreamSubscription<IndoorBikeData>? _bikeSub;
  StreamSubscription<HeartRateData>? _hrSub;
  Timer? _tickTimer;

  RideSessionState _sessionState = RideSessionState.idle;
  DateTime? _startedAt;

  int _currentPowerW = 0;
  double _currentCadenceRpm = 0;
  double _currentSpeedKmh = 0;
  int? _currentHeartRateBpm;

  int _elapsedSeconds = 0;
  int _activeSeconds = 0;
  double _totalKj = 0;
  double _totalKcal = 0;
  double _distanceKm = 0;

  int? _lastRawDistanceMeters;

  int _powerSamplesSum = 0;
  int _powerSamplesCount = 0;
  int _maxPowerW = 0;

  double _cadenceSamplesSum = 0;
  int _cadenceSamplesCount = 0;

  int _hrSamplesSum = 0;
  int _hrSamplesCount = 0;
  int _maxHeartRateBpm = 0;

  BleManager get bleManager => _bleManager;
  Perfil get perfil => _perfil;
  RouteTrack? get activeRoute => _activeRoute;
  bool get hasActiveRoute => _activeRoute != null;
  double get gradeDifficultyScale => _gradeDifficultyScale;

  RoutePosition? get routePosition =>
      _activeRoute?.positionAt(_distanceKm * 1000.0);

  /// Current effective road grade (%) sent to the trainer (after difficulty scale).
  double get currentRouteGradePercent =>
      (routePosition?.gradePercent ?? 0.0) * _gradeDifficultyScale;

  RideSessionState get sessionState => _sessionState;

  int get currentPowerW => _currentPowerW;
  double get currentCadenceRpm => _currentCadenceRpm;
  double get currentSpeedKmh => _currentSpeedKmh;
  int? get currentHeartRateBpm => _currentHeartRateBpm;

  int get elapsedSeconds => _elapsedSeconds;
  int get activeSeconds => _activeSeconds;
  double get totalKj => _totalKj;
  double get totalKcal => _totalKcal;
  double get distanceKm => _distanceKm;

  int get avgPowerW =>
      _powerSamplesCount == 0 ? 0 : (_powerSamplesSum / _powerSamplesCount).round();
  int get maxPowerW => _maxPowerW;

  int get avgCadenceRpm => _cadenceSamplesCount == 0
      ? 0
      : (_cadenceSamplesSum / _cadenceSamplesCount).round();

  int? get avgHeartRateBpm =>
      _hrSamplesCount == 0 ? null : (_hrSamplesSum / _hrSamplesCount).round();
  int? get maxHeartRateBpm => _maxHeartRateBpm == 0 ? null : _maxHeartRateBpm;

  PowerZone? get currentPowerZone =>
      ZonasCalc.powerZone(powerW: _currentPowerW, ftpW: _perfil.ftpW);

  HeartRateZone? get currentHeartRateZone => _currentHeartRateBpm == null
      ? null
      : ZonasCalc.heartRateZone(
          bpm: _currentHeartRateBpm!,
          maxHr: _perfil.fcMax,
        );

  int get ftpPercent =>
      _perfil.ftpW <= 0 ? 0 : ((_currentPowerW / _perfil.ftpW) * 100).round();

  bool get isAutoPausedByZeroPower =>
      _sessionState == RideSessionState.riding && _currentPowerW <= 0;

  /// Starts or resumes the ride session and keeps the screen awake.
  void startOrResume() {
    if (_sessionState == RideSessionState.riding) return;
    _startedAt ??= DateTime.now();
    _sessionState = RideSessionState.riding;
    _lastRawDistanceMeters = null;
    _setWakelock(true);

    _tickTimer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onSecondTick(),
    );
    notifyListeners();
  }

  /// Pauses active accumulation without losing accumulated stats.
  void pause() {
    if (_sessionState != RideSessionState.riding) return;
    _sessionState = RideSessionState.paused;
    _lastRawDistanceMeters = null;
    notifyListeners();
  }

  /// Builds a completed [Treino] snapshot from the current session metrics.
  Treino buildTreino() {
    final now = DateTime.now();
    return Treino(
      id: now.microsecondsSinceEpoch.toString(),
      inicio: _startedAt ?? now,
      fim: now,
      duracaoAtivaSeg: _activeSeconds,
      duracaoTotalSeg: _elapsedSeconds,
      distanciaKm: _distanceKm,
      potenciaMediaW: avgPowerW,
      potenciaMaxW: _maxPowerW,
      cadenciaMediaRpm: avgCadenceRpm,
      fcMediaBpm: avgHeartRateBpm,
      fcMaxBpm: maxHeartRateBpm,
      kcal: _totalKcal,
      kj: _totalKj,
      ergAlvoW: _bleManager.ergEnabled ? _bleManager.ergTargetPowerW : null,
    );
  }

  /// Resets the current ride session back to idle and zeroes counters.
  void resetSession() {
    _sessionState = RideSessionState.idle;
    _startedAt = null;
    _smoothedGradePercent = 0.0;
    _tickTimer?.cancel();
    _tickTimer = null;
    _setWakelock(false);
    if (_activeRoute != null) {
      unawaited(_bleManager.clearSimulationGrade());
    }

    _elapsedSeconds = 0;
    _activeSeconds = 0;
    _totalKj = 0;
    _totalKcal = 0;
    _distanceKm = 0;
    _lastRawDistanceMeters = null;
    _powerSamplesSum = 0;
    _powerSamplesCount = 0;
    _maxPowerW = 0;
    _cadenceSamplesSum = 0;
    _cadenceSamplesCount = 0;
    _hrSamplesSum = 0;
    _hrSamplesCount = 0;
    _maxHeartRateBpm = 0;
    notifyListeners();
  }

  void _onBleStateChanged() {
    // Re-sync instantaneous metrics if disconnected/reconnecting.
    if (!_bleManager.isTrainerConnected && !_bleManager.isSimulatorActive) {
      _currentPowerW = 0;
      _currentCadenceRpm = 0;
      _currentSpeedKmh = 0;
      _lastRawDistanceMeters = null;
    }
    if (!_bleManager.isHeartRateConnected &&
        !_bleManager.isSimulatorActive &&
        _bleManager.latestHeartRateData == null) {
      _currentHeartRateBpm = null;
    }
    notifyListeners();
  }

  void _onBikeData(IndoorBikeData data) {
    final power = data.instantaneousPowerW;
    if (power != null) {
      _currentPowerW = power < 0 ? 0 : power;
    }
    if (data.instantaneousCadenceRpm != null) {
      _currentCadenceRpm = data.instantaneousCadenceRpm!;
    }
    if (data.instantaneousSpeedKmh != null) {
      _currentSpeedKmh = data.instantaneousSpeedKmh!;
    }

    // Auto-start when user starts pedaling from idle!
    if (_sessionState == RideSessionState.idle && _currentPowerW > 0) {
      startOrResume();
    }

    // Integrate monotonic FTMS total distance when provided by the trainer.
    final rawDist = data.totalDistanceMeters;
    if (rawDist != null && _sessionState == RideSessionState.riding) {
      if (_lastRawDistanceMeters != null && rawDist >= _lastRawDistanceMeters!) {
        final deltaMeters = rawDist - _lastRawDistanceMeters!;
        if (deltaMeters > 0 && deltaMeters < 500) {
          _distanceKm += deltaMeters / 1000.0;
        }
      }
      _lastRawDistanceMeters = rawDist;
    }

    notifyListeners();
  }

  void _onHeartRateData(HeartRateData data) {
    _currentHeartRateBpm = data.bpm > 0 ? data.bpm : null;
    notifyListeners();
  }

  void _onSecondTick() {
    if (_sessionState != RideSessionState.riding) return;

    _elapsedSeconds += 1;

    // Pauses (0 W) do not count toward active time or calories.
    if (_currentPowerW > 0) {
      _activeSeconds += 1;

      final kj = CaloriasCalc.mechanicalKj(
        powerW: _currentPowerW,
        elapsedSeconds: 1.0,
      );
      _totalKj += kj;
      _totalKcal += CaloriasCalc.kjToKcal(
        kj,
        efficiency: _perfil.eficiencia,
      );

      _powerSamplesSum += _currentPowerW;
      _powerSamplesCount += 1;
      if (_currentPowerW > _maxPowerW) {
        _maxPowerW = _currentPowerW;
      }

      if (_currentCadenceRpm > 0) {
        _cadenceSamplesSum += _currentCadenceRpm;
        _cadenceSamplesCount += 1;
      }

      // Fallback distance integration from speed when trainer omits 0x2AD2 distance.
      if (_lastRawDistanceMeters == null && _currentSpeedKmh > 0) {
        _distanceKm += _currentSpeedKmh / 3600.0;
      }
    }

    // Send smoothly ramped grade (%) to the smart trainer while simulating a route.
    if (_activeRoute != null) {
      final targetGrade = currentRouteGradePercent;
      _smoothedGradePercent += (targetGrade - _smoothedGradePercent) * 0.45;
      if ((targetGrade - _smoothedGradePercent).abs() < 0.15) {
        _smoothedGradePercent = targetGrade;
      }
      unawaited(_bleManager.setSimulationGrade(_smoothedGradePercent));
    }

    final hr = _currentHeartRateBpm;
    if (hr != null && hr > 0) {
      _hrSamplesSum += hr;
      _hrSamplesCount += 1;
      if (hr > _maxHeartRateBpm) {
        _maxHeartRateBpm = hr;
      }
    }

    notifyListeners();
  }

  void _setWakelock(bool enabled) {
    if (!_enableWakelock) return;
    try {
      if (enabled) {
        unawaited(WakelockPlus.enable());
      } else {
        unawaited(WakelockPlus.disable());
      }
    } catch (_) {
      // Ignore wakelock errors on unsupported platforms or tests.
    }
  }

  static String formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _bikeSub?.cancel();
    _hrSub?.cancel();
    _bleManager.removeListener(_onBleStateChanged);
    if (_activeRoute != null) {
      unawaited(_bleManager.clearSimulationGrade());
    }
    _setWakelock(false);
    super.dispose();
  }
}
