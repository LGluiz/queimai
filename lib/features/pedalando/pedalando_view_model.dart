import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/calc/cycling_physics.dart';
import 'package:queimai/core/calc/zonas.dart';
import 'package:queimai/core/models/amostra.dart';
import 'package:queimai/core/models/perfil.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/widgets/live_route_map_view.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

enum RideSessionState {
  idle,
  riding,
  paused,
}

/// Active resistance control mode for the current ride session.
///
/// Completely decoupled from whether a route map is displayed:
/// a rider can ride on a map using real road slope ([routeSimulation]),
/// fixed target watts ([ergManual]), or a structured workout ([ergWorkout]).
enum RideControlMode {
  /// No automatic trainer resistance override (free ride without route).
  free,

  /// Trainer simulates the active route's road gradient (SIM mode).
  routeSimulation,

  /// Trainer holds a user-chosen manual ERG target power in watts.
  ergManual,

  /// Trainer automatically follows the active structured workout's ERG blocks.
  ergWorkout,
}

/// ViewModel for the live cycling screen (Pedalando).
///
/// Integrates real-time FTMS / ANT+ + HR telemetry, a single conflict-free
/// [RideControlMode] state machine, and [CyclingPhysics] virtual speed/distance
/// whenever a route map is active (so climbing/descending speed always matches
/// real wattage, rider weight, and road slope — even in ERG mode!).
class PedalandoViewModel extends ChangeNotifier {
  PedalandoViewModel({
    required this._bleManager,
    this._perfilStore,
    Perfil? perfil,
    this._activeRoute,
    this._activeWorkout,
    double gradeDifficultyScale = 1.0,
    this._loopRoute = true,
    RideControlMode? initialControlMode,
    int? initialManualErgWatts,
    this._enableWakelock = true,
  })  : _fallbackPerfil = perfil ?? const Perfil(),
        _gradeDifficultyScale = gradeDifficultyScale.clamp(0.25, 1.0) {
    _controlMode = _resolveInitialControlMode(initialControlMode);
    _manualErgTargetW = (initialManualErgWatts ?? _bleManager.ergTargetPowerW)
        .clamp(30, 1200);

    _bikeSub = _bleManager.bikeDataStream.listen(_onBikeData);
    _hrSub = _bleManager.heartRateStream.listen(_onHeartRateData);
    _bleManager.addListener(_onBleStateChanged);
    _perfilStore?.addListener(notifyListeners);

    // Seed with any already-received values when opening the ride screen.
    final latestBike = _bleManager.latestBikeData;
    if (latestBike != null) {
      _currentPowerW = latestBike.instantaneousPowerW ?? 0;
      _currentCadenceRpm = latestBike.instantaneousCadenceRpm ?? 0;
      _rawTrainerSpeedKmh = latestBike.instantaneousSpeedKmh ?? 0;
    }
    final latestHr = _bleManager.latestHeartRateData;
    if (latestHr != null) {
      _currentHeartRateBpm = latestHr.bpm;
    }

    // Defer initial ERG sync to a microtask so BleManager.notifyListeners()
    // never fires synchronously while the widget tree is locked in initState().
    if (_controlMode == RideControlMode.ergManual) {
      scheduleMicrotask(() {
        if (!_disposed && _controlMode == RideControlMode.ergManual) {
          _applyManualErgMode(force: true);
        }
      });
    }
  }

  final BleManager _bleManager;
  final PerfilStore? _perfilStore;
  final Perfil _fallbackPerfil;
  final RouteTrack? _activeRoute;
  final WorkoutPlan? _activeWorkout;
  double _gradeDifficultyScale;
  final bool _loopRoute;
  final bool _enableWakelock;

  bool _disposed = false;
  late RideControlMode _controlMode;
  late int _manualErgTargetW;
  bool _syncingControlToBle = false;

  LiveMapStyle _mapStyle = LiveMapStyle.darkStreets;
  LiveMapCameraMode _mapCameraMode = LiveMapCameraMode.fitRoute;
  bool _isMapExpanded = false;
  int _mapResetGeneration = 0;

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
  double _rawTrainerSpeedKmh = 0;
  double _virtualSpeedMs = 0;
  int? _currentHeartRateBpm;

  int _elapsedSeconds = 0;
  int _activeSeconds = 0;
  double _totalKj = 0;
  double _totalKcal = 0;
  double _distanceKm = 0;
  double _elevationGainM = 0;
  double? _lastElevationM;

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
  bool get hasCombinedRouteAndWorkout =>
      _activeRoute != null && _activeWorkout != null;

  RideControlMode get controlMode => _controlMode;
  int get manualErgTargetW => _manualErgTargetW;
  double get gradeDifficultyScale => _gradeDifficultyScale;
  bool get loopRoute => _loopRoute;
  double get workoutBiasScale => _workoutBiasScale;
  LiveMapStyle get mapStyle => _mapStyle;
  LiveMapCameraMode get mapCameraMode => _mapCameraMode;
  bool get isMapExpanded => _isMapExpanded;
  int get mapResetGeneration => _mapResetGeneration;

  void setMapStyle(LiveMapStyle style) {
    if (_mapStyle == style) return;
    _mapStyle = style;
    notifyListeners();
  }

  void setMapCameraMode(LiveMapCameraMode mode) {
    if (_mapCameraMode == mode) return;
    _mapCameraMode = mode;
    notifyListeners();
  }

  void setMapExpanded(bool expanded) {
    if (_isMapExpanded == expanded) return;
    _isMapExpanded = expanded;
    _mapResetGeneration += 1;
    notifyListeners();
  }

  void toggleMapExpanded() {
    _isMapExpanded = !_isMapExpanded;
    _mapResetGeneration += 1;
    notifyListeners();
  }

  RoutePosition? get routePosition =>
      _activeRoute?.positionAt(_distanceKm * 1000.0, loop: _loopRoute);

  /// Real road slope (%) at the rider's current position on the active route.
  /// Always used by [CyclingPhysics] so speed reflects real climbs and descents
  /// regardless of trainer difficulty or ERG mode.
  double get rawRouteGradePercent {
    final pos = routePosition;
    if (pos == null || pos.finished) return 0.0;
    return pos.gradePercent;
  }

  /// Effective road grade (%) sent to the smart trainer brake when in
  /// [RideControlMode.routeSimulation] (after difficulty scale).
  double get currentRouteGradePercent =>
      rawRouteGradePercent * _gradeDifficultyScale;

  /// Live snapshot of the structured workout execution.
  WorkoutProgress? get workoutProgress => _activeWorkout?.stateAt(
        elapsedSeconds: _workoutElapsedSeconds,
        ftpW: perfil.ftpW,
        biasScale: _workoutBiasScale,
      );

  RideSessionState get sessionState => _sessionState;

  int get currentPowerW => _currentPowerW;
  double get currentCadenceRpm => _currentCadenceRpm;

  /// Displayed live speed in km/h.
  /// When riding a route map, computed from [CyclingPhysics] (power + weight +
  /// real road grade) so uphill/downhill speed is always physically realistic.
  double get currentSpeedKmh =>
      _activeRoute != null ? (_virtualSpeedMs * 3.6) : _rawTrainerSpeedKmh;

  int? get currentHeartRateBpm => _currentHeartRateBpm;

  int get elapsedSeconds => _elapsedSeconds;
  int get activeSeconds => _activeSeconds;
  double get totalKj => _totalKj;
  double get totalKcal => _totalKcal;
  double get distanceKm => _distanceKm;
  double get elevationGainM => _elevationGainM;

  int get avgPowerW => _powerSamplesCount == 0
      ? 0
      : (_powerSamplesSum / _powerSamplesCount).round();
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

  /// Live estimated Training Stress Score (TSS) accumulated in this session.
  int get liveTss {
    final ftp = perfil.ftpW;
    if (ftp <= 0 || _activeSeconds <= 0 || avgPowerW <= 0) return 0;
    final intensityFactor = avgPowerW / ftp;
    return ((_activeSeconds / 3600.0) *
            intensityFactor *
            intensityFactor *
            100.0)
        .round();
  }

  bool get isAutoPausedByZeroPower =>
      _sessionState == RideSessionState.riding && _currentPowerW <= 0;

  RideControlMode _resolveInitialControlMode(RideControlMode? requested) {
    if (_activeWorkout != null) {
      if (requested == RideControlMode.routeSimulation &&
          _activeRoute != null) {
        return RideControlMode.routeSimulation;
      }
      if (requested == RideControlMode.ergManual) {
        return RideControlMode.ergManual;
      }
      return RideControlMode.ergWorkout;
    }
    if (_activeRoute != null) {
      if (requested == RideControlMode.ergManual) {
        return RideControlMode.ergManual;
      }
      return RideControlMode.routeSimulation;
    }
    if (requested == RideControlMode.ergManual || _bleManager.ergEnabled) {
      return RideControlMode.ergManual;
    }
    return RideControlMode.free;
  }

  /// Switches the trainer resistance control mode cleanly mid-ride without
  /// ever letting slope simulation overwrite ERG (or vice-versa).
  void setRideControlMode(RideControlMode mode) {
    if (mode == RideControlMode.routeSimulation && _activeRoute == null) return;
    if (mode == RideControlMode.ergWorkout &&
        (_activeWorkout == null || (workoutProgress?.finished ?? false))) {
      return;
    }
    if (_controlMode == mode) return;

    _controlMode = mode;
    switch (mode) {
      case RideControlMode.routeSimulation:
        _smoothedGradePercent = currentRouteGradePercent;
        _runBleSync(() {
          unawaited(_bleManager.setSimulationGrade(_smoothedGradePercent));
        });
      case RideControlMode.ergManual:
        // If switching from SIM while pedaling and target is still default,
        // keep user's target or seed nicely if needed.
        _applyManualErgMode(force: true);
      case RideControlMode.ergWorkout:
        _syncWorkoutErg(force: true);
      case RideControlMode.free:
        _runBleSync(() {
          unawaited(_bleManager.clearSimulationGrade());
          if (_bleManager.ergEnabled) {
            unawaited(_bleManager.setErgEnabled(false));
          }
        });
    }
    notifyListeners();
  }

  /// Updates trainer climbing realism (50%, 75%, 100%) on the fly.
  void setGradeDifficultyScale(double scale) {
    final clamped = scale.clamp(0.25, 1.0);
    if ((_gradeDifficultyScale - clamped).abs() < 0.001) return;
    _gradeDifficultyScale = clamped;
    if (_controlMode == RideControlMode.routeSimulation &&
        _sessionState == RideSessionState.riding) {
      _smoothedGradePercent = currentRouteGradePercent;
      _runBleSync(() {
        unawaited(_bleManager.setSimulationGrade(_smoothedGradePercent));
      });
    }
    notifyListeners();
  }

  /// Adjusts manual ERG target power (in watts) and immediately syncs the trainer.
  void adjustManualErgPower(int deltaW) {
    setManualErgTargetPower(_manualErgTargetW + deltaW);
  }

  /// Sets manual ERG target power in watts.
  void setManualErgTargetPower(int watts) {
    final clamped = watts.clamp(30, 1200);
    _manualErgTargetW = clamped;
    if (_controlMode == RideControlMode.ergManual) {
      _applyManualErgMode(force: true);
    }
    notifyListeners();
  }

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

    switch (_controlMode) {
      case RideControlMode.ergWorkout:
        _syncWorkoutErg(force: true);
      case RideControlMode.ergManual:
        _applyManualErgMode(force: true);
      case RideControlMode.routeSimulation:
        _smoothedGradePercent = currentRouteGradePercent;
        _runBleSync(() {
          unawaited(_bleManager.setSimulationGrade(_smoothedGradePercent));
        });
      case RideControlMode.free:
        break;
    }

    notifyListeners();
  }

  /// Adjusts structured workout ERG intensity bias (e.g. -0.05 or +0.05).
  void adjustWorkoutBias(double delta) {
    if (_activeWorkout == null) return;
    _workoutBiasScale = (_workoutBiasScale + delta).clamp(0.70, 1.30);
    if (_controlMode == RideControlMode.ergWorkout) {
      _syncWorkoutErg(force: true);
    }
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
    if (_controlMode == RideControlMode.ergWorkout) {
      _syncWorkoutErg(force: true);
    }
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
    final String? activityName;
    if (_activeRoute != null && _activeWorkout != null) {
      activityName = '${_activeWorkout.name} · ${_activeRoute.name}';
    } else {
      activityName = _activeRoute?.name ?? _activeWorkout?.name;
    }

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
      atividadeNome: activityName,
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
    _virtualSpeedMs = 0.0;
    _amostras.clear();
    _tickTimer?.cancel();
    _tickTimer = null;
    _setWakelock(false);
    _runBleSync(() {
      if (_bleManager.gradeSimActive) {
        unawaited(_bleManager.clearSimulationGrade());
      }
      if ((_activeWorkout != null || _controlMode == RideControlMode.ergManual) &&
          _bleManager.ergEnabled) {
        unawaited(_bleManager.setErgEnabled(false));
      }
    });

    _elapsedSeconds = 0;
    _activeSeconds = 0;
    _totalKj = 0;
    _totalKcal = 0;
    _distanceKm = 0;
    _elevationGainM = 0;
    _lastElevationM = null;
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

  void _runBleSync(VoidCallback action) {
    _syncingControlToBle = true;
    try {
      action();
    } finally {
      _syncingControlToBle = false;
    }
  }

  void _onBleStateChanged() {
    // Re-sync instantaneous metrics if disconnected/reconnecting.
    if (!_bleManager.isTrainerConnected && !_bleManager.isSimulatorActive) {
      _currentPowerW = 0;
      _currentCadenceRpm = 0;
      _rawTrainerSpeedKmh = 0;
      _lastRawDistanceMeters = null;
    }
    if (!_bleManager.isHeartRateConnected &&
        !_bleManager.isSimulatorActive &&
        _bleManager.latestHeartRateData == null) {
      _currentHeartRateBpm = null;
    }

    // Reconcile external ERG changes made from ConectarScreen so the route
    // loop NEVER fights a user who enabled ERG in Settings!
    if (!_syncingControlToBle) {
      if (_bleManager.ergEnabled) {
        _manualErgTargetW = _bleManager.ergTargetPowerW;
        if (_controlMode == RideControlMode.routeSimulation ||
            _controlMode == RideControlMode.free) {
          _controlMode = RideControlMode.ergManual;
        }
      } else if (_controlMode == RideControlMode.ergManual) {
        _controlMode = _activeRoute != null
            ? RideControlMode.routeSimulation
            : RideControlMode.free;
      }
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
      _rawTrainerSpeedKmh = data.instantaneousSpeedKmh!;
    }

    // Auto-start when user starts pedaling from idle!
    if (_sessionState == RideSessionState.idle && _currentPowerW > 0) {
      startOrResume();
    }

    // Only integrate raw FTMS trainer distance when NOT riding a virtual route
    // (when a route is active, CyclingPhysics drives virtual speed & distance).
    if (_activeRoute == null) {
      final rawDist = data.totalDistanceMeters;
      if (rawDist != null && _sessionState == RideSessionState.riding) {
        if (_lastRawDistanceMeters != null &&
            rawDist >= _lastRawDistanceMeters!) {
          final deltaMeters = rawDist - _lastRawDistanceMeters!;
          if (deltaMeters > 0 && deltaMeters < 500) {
            _distanceKm += deltaMeters / 1000.0;
          }
        }
        _lastRawDistanceMeters = rawDist;
      }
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

    // 1. Virtual Cycling Physics whenever a route map is active.
    if (_activeRoute != null) {
      final roadGrade = rawRouteGradePercent;
      _virtualSpeedMs = CyclingPhysics.stepSpeedMs(
        currentSpeedMs: _virtualSpeedMs,
        powerW: _currentPowerW.toDouble(),
        gradePercent: roadGrade,
        riderWeightKg: perfil.pesoKg,
        dtSeconds: 1.0,
        allowDownhillCoasting: true,
      );
      _distanceKm += _virtualSpeedMs / 1000.0;

      final pos = routePosition;
      if (pos != null) {
        if (pos.lapNumber > _lastLapNumber) {
          _lastLapNumber = pos.lapNumber;
          HapticFeedback.mediumImpact();
        }
        if (_activeRoute.hasElevationData) {
          final ele = pos.elevationM;
          if (_lastElevationM != null && ele > _lastElevationM!) {
            final gain = ele - _lastElevationM!;
            if (gain < 50.0) {
              _elevationGainM += gain;
            }
          }
          _lastElevationM = ele;
        }
      }
    }

    // 2. Active effort stats (pauses / downhill coasting at 0 W do not add kcal).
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

      // Fallback distance integration from speed when riding without a route
      // and trainer omits 0x2AD2 distance.
      if (_activeRoute == null &&
          _lastRawDistanceMeters == null &&
          _rawTrainerSpeedKmh > 0) {
        _distanceKm += _rawTrainerSpeedKmh / 3600.0;
      }

      // Advance structured workout timeline while actively pedaling in workout mode.
      if (_activeWorkout != null &&
          _controlMode == RideControlMode.ergWorkout) {
        final total = _activeWorkout.totalDurationSeconds;
        if (_workoutElapsedSeconds < total) {
          _workoutElapsedSeconds += 1;
        }
      }
    }

    // 3. Single conflict-free hardware resistance dispatch.
    switch (_controlMode) {
      case RideControlMode.routeSimulation:
        if (_activeRoute != null) {
          final targetGrade = currentRouteGradePercent;
          _smoothedGradePercent += (targetGrade - _smoothedGradePercent) * 0.45;
          if ((targetGrade - _smoothedGradePercent).abs() < 0.15) {
            _smoothedGradePercent = targetGrade;
          }
          _runBleSync(() {
            unawaited(_bleManager.setSimulationGrade(_smoothedGradePercent));
          });
        }
      case RideControlMode.ergWorkout:
        if (_activeWorkout != null) {
          _syncWorkoutErg();
        }
      case RideControlMode.ergManual:
        if (!_bleManager.ergEnabled ||
            _bleManager.ergTargetPowerW != _manualErgTargetW) {
          _applyManualErgMode(force: false);
        }
      case RideControlMode.free:
        break;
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
        velocidadeKmh: currentSpeedKmh,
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

  void _applyManualErgMode({required bool force}) {
    _runBleSync(() {
      unawaited(_sendManualErg(_manualErgTargetW, force: force));
    });
  }

  Future<void> _sendManualErg(int targetWatts, {required bool force}) async {
    if (force || _bleManager.ergTargetPowerW != targetWatts) {
      await _bleManager.setErgTargetPower(targetWatts);
    }
    if (!_bleManager.ergEnabled) {
      await _bleManager.setErgEnabled(true);
    }
  }

  void _syncWorkoutErg({bool force = false}) {
    final progress = workoutProgress;
    if (progress == null) return;

    // When the structured workout finishes, automatically switch to free ride
    // mode and release trainer ERG power lock so the rider can keep pedaling.
    if (progress.finished) {
      _releaseWorkoutToFreeMode();
      return;
    }

    // Haptic cues on last 3 seconds of a block & on block transitions
    if (_lastWorkoutBlockIndex != null &&
        _lastWorkoutBlockIndex != progress.blockIndex) {
      HapticFeedback.mediumImpact();
    } else if (progress.blockRemainingSeconds > 0 &&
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

    _runBleSync(() {
      unawaited(_sendWorkoutErg(targetW));
    });
  }

  void _releaseWorkoutToFreeMode() {
    final wasWorkoutMode = _controlMode == RideControlMode.ergWorkout;
    _controlMode = RideControlMode.free;
    _lastWorkoutSentWatts = null;
    if (wasWorkoutMode) {
      HapticFeedback.heavyImpact();
    }
    _runBleSync(() {
      if (_bleManager.ergEnabled) {
        unawaited(_bleManager.setErgEnabled(false));
      }
      if (_bleManager.gradeSimActive) {
        unawaited(_bleManager.clearSimulationGrade());
      }
    });
  }

  Future<void> _sendWorkoutErg(int targetWatts) async {
    await _bleManager.setErgTargetPower(targetWatts);
    if (!_bleManager.ergEnabled) {
      await _bleManager.setErgEnabled(true);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _tickTimer?.cancel();
    _bikeSub?.cancel();
    _hrSub?.cancel();
    _bleManager.removeListener(_onBleStateChanged);
    _perfilStore?.removeListener(notifyListeners);
    final shouldClearSim = _bleManager.gradeSimActive;
    final shouldReleaseErg =
        (_activeWorkout != null || _controlMode == RideControlMode.ergManual) &&
        _bleManager.ergEnabled;
    if (shouldClearSim || shouldReleaseErg) {
      // Defer releasing trainer control to a microtask so BleManager does not
      // call notifyListeners() while Flutter's widget tree is locked in dispose().
      scheduleMicrotask(() {
        if (shouldClearSim && _bleManager.gradeSimActive) {
          unawaited(_bleManager.clearSimulationGrade());
        }
        if (shouldReleaseErg && _bleManager.ergEnabled) {
          unawaited(_bleManager.setErgEnabled(false));
        }
      });
    }
    _setWakelock(false);
    super.dispose();
  }
}
