import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/calc/zonas.dart';
import 'package:queimai/core/models/amostra.dart';
import 'package:queimai/core/models/perfil.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/storage/perfil_store.dart';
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
    this._perfilStore,
    Perfil? perfil,
    this._activeRoute,
    this._activeWorkout,
    this._gradeDifficultyScale = 1.0,
    this._loopRoute = true,
    this._enableWakelock = true,
  }) : _fallbackPerfil = perfil ?? const Perfil() {
    _bikeSub = _bleManager.bikeDataStream.listen(_onBikeData);
    _hrSub = _bleManager.heartRateStream.listen(_onHeartRateData);
    _bleManager.addListener(_onBleStateChanged);
    _perfilStore?.addListener(notifyListeners);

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
  final PerfilStore? _perfilStore;
  final Perfil _fallbackPerfil;
  final RouteTrack? _activeRoute;
  final WorkoutPlan? _activeWorkout;
  final double _gradeDifficultyScale;
  final bool _loopRoute;
  final bool _enableWakelock;

  double _smoothedGradePercent = 0.0;
  int _lastLapNumber = 1;
  int _workoutElapsedSeconds = 0;
  double _workoutBiasScale = 1.0;
  int? _lastWorkoutBlockIndex;
  int? _lastWorkoutSentWatts;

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

  final List<Amostra> _amostras = [];

  BleManager get bleManager => _bleManager;
  Perfil get perfil => _perfilStore?.perfil ?? _fallbackPerfil;
  RouteTrack? get activeRoute => _activeRoute;
  bool get hasActiveRoute => _activeRoute != null;
  WorkoutPlan? get activeWorkout => _activeWorkout;
  bool get hasActiveWorkout => _activeWorkout != null;
  double get gradeDifficultyScale => _gradeDifficultyScale;
  bool get loopRoute => _loopRoute;
  double get workoutBiasScale => _workoutBiasScale;

  RoutePosition? get routePosition =>
      _activeRoute?.positionAt(_distanceKm * 1000.0, loop: _loopRoute);

  /// Current effective road grade (%) sent to the trainer (after difficulty scale).
  double get currentRouteGradePercent {
    final pos = routePosition;
    if (pos == null || pos.finished) return 0.0;
    return pos.gradePercent * _gradeDifficultyScale;
  }

  /// Live snapshot of the structured workout execution.
  WorkoutProgress? get workoutProgress => _activeWorkout?.stateAt(
        elapsedSeconds: _workoutElapsedSeconds,
        ftpW: perfil.ftpW,
        biasScale: _workoutBiasScale,
      );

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

  /// Recorded 1 Hz telemetry samples for `.FIT` export.
  List<Amostra> get amostras => List.unmodifiable(_amostras);

  PowerZone? get currentPowerZone =>
      ZonasCalc.powerZone(powerW: _currentPowerW, ftpW: perfil.ftpW);

  HeartRateZone? get currentHeartRateZone => _currentHeartRateBpm == null
      ? null
      : ZonasCalc.heartRateZone(
          bpm: _currentHeartRateBpm!,
          maxHr: perfil.fcMax,
        );

  int get ftpPercent =>
      perfil.ftpW <= 0 ? 0 : ((_currentPowerW / perfil.ftpW) * 100).round();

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
    if (_activeWorkout != null) {
      _syncWorkoutErg(force: true);
    }
    notifyListeners();
  }

  /// Adjusts structured workout ERG intensity bias (e.g. -0.05 or +0.05).
  void adjustWorkoutBias(double delta) {
    if (_activeWorkout == null) return;
    _workoutBiasScale = (_workoutBiasScale + delta).clamp(0.70, 1.30);
    _syncWorkoutErg(force: true);
    notifyListeners();
  }

  /// Skips directly to the beginning of the next structured workout block.
  void skipWorkoutBlock() {
    final workout = _activeWorkout;
    if (workout == null) return;
    final progress = workoutProgress;
    if (progress == null || progress.finished) return;

    final nextIndex = progress.blockIndex + 1;
    if (nextIndex >= workout.blocks.length) {
      _workoutElapsedSeconds = workout.totalDurationSeconds;
    } else {
      _workoutElapsedSeconds = workout.startSecondOfBlock(nextIndex);
    }
    HapticFeedback.lightImpact();
    _syncWorkoutErg(force: true);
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
      atividadeNome: _activeRoute?.name ?? _activeWorkout?.name,
    );
  }

  /// Resets the current ride session back to idle and zeroes counters.
  void resetSession() {
    _sessionState = RideSessionState.idle;
    _startedAt = null;
    _smoothedGradePercent = 0.0;
    _lastLapNumber = 1;
    _workoutElapsedSeconds = 0;
    _lastWorkoutBlockIndex = null;
    _lastWorkoutSentWatts = null;
    _amostras.clear();
    _tickTimer?.cancel();
    _tickTimer = null;
    _setWakelock(false);
    if (_activeRoute != null) {
      unawaited(_bleManager.clearSimulationGrade());
    }
    if (_activeWorkout != null && _bleManager.ergEnabled) {
      unawaited(_bleManager.setErgEnabled(false));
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
        efficiency: perfil.eficiencia,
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

      // Advance structured workout timeline only while actively pedaling.
      if (_activeWorkout != null) {
        final total = _activeWorkout.totalDurationSeconds;
        if (_workoutElapsedSeconds < total) {
          _workoutElapsedSeconds += 1;
        }
        _syncWorkoutErg();
      }
    }

    // Send smoothly ramped grade (%) to the smart trainer while simulating a route.
    if (_activeRoute != null) {
      final pos = routePosition;
      if (pos != null && pos.lapNumber > _lastLapNumber) {
        _lastLapNumber = pos.lapNumber;
        HapticFeedback.mediumImpact();
      }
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

    // Record 1 Hz sample for local `.FIT` activity export.
    final routePos = routePosition;
    _amostras.add(
      Amostra(
        timestamp: DateTime.now(),
        tSeg: _elapsedSeconds,
        potenciaW: _currentPowerW,
        cadenciaRpm: _currentCadenceRpm,
        velocidadeKmh: _currentSpeedKmh,
        distanciaM: _distanceKm * 1000.0,
        fcBpm: _currentHeartRateBpm,
        lat: routePos?.lat,
        lon: routePos?.lon,
        altitudeM: (_activeRoute != null && _activeRoute.hasElevationData)
            ? routePos?.elevationM
            : null,
      ),
    );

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

  void _syncWorkoutErg({bool force = false}) {
    final progress = workoutProgress;
    if (progress == null) return;

    // Haptic cues on last 3 seconds of a block & on block transitions
    if (_lastWorkoutBlockIndex != null &&
        _lastWorkoutBlockIndex != progress.blockIndex) {
      HapticFeedback.mediumImpact();
    } else if (!progress.finished &&
        progress.blockRemainingSeconds > 0 &&
        progress.blockRemainingSeconds <= 3) {
      HapticFeedback.selectionClick();
    }
    _lastWorkoutBlockIndex = progress.blockIndex;

    final targetW = progress.targetWatts;
    if (!force &&
        _lastWorkoutSentWatts == targetW &&
        _bleManager.ergEnabled) {
      return;
    }
    _lastWorkoutSentWatts = targetW;

    unawaited(_sendWorkoutErg(targetW));
  }

  Future<void> _sendWorkoutErg(int targetWatts) async {
    await _bleManager.setErgTargetPower(targetWatts);
    if (!_bleManager.ergEnabled) {
      await _bleManager.setErgEnabled(true);
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _bikeSub?.cancel();
    _hrSub?.cancel();
    _bleManager.removeListener(_onBleStateChanged);
    _perfilStore?.removeListener(notifyListeners);
    if (_activeRoute != null) {
      unawaited(_bleManager.clearSimulationGrade());
    }
    if (_activeWorkout != null && _bleManager.ergEnabled) {
      unawaited(_bleManager.setErgEnabled(false));
    }
    _setWakelock(false);
    super.dispose();
  }
}
