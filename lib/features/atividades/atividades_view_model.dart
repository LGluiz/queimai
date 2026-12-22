import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/routes/route_parser.dart';
import 'package:queimai/core/routes/sample_routes.dart';
import 'package:queimai/core/storage/workout_store.dart';
import 'package:queimai/core/workouts/sample_workouts.dart';
import 'package:queimai/core/workouts/workout_encoder.dart';
import 'package:queimai/core/workouts/workout_parser.dart';

enum AtividadesTab {
  rotas,
  treinos,
}

/// How the smart trainer resistance should be controlled when riding a Route map.
enum RouteResistanceOption {
  /// Follow the route's real elevation slopes (50% / 75% / 100%).
  elevation,

  /// Hold a user-selected manual ERG target power (W) on the route map.
  ergManual,

  /// Execute a structured ERG workout on top of the route map.
  ergWorkout,
}

/// ViewModel for [AtividadesScreen]: manages GPS routes (`.gpx`/`.fit`),
/// structured ERG workouts (presets + custom saved via [WorkoutStore] + imported),
/// and freely combining a Route map with elevation, manual ERG, or a Workout.
class AtividadesViewModel extends ChangeNotifier {
  AtividadesViewModel({
    AtividadesTab initialTab = AtividadesTab.rotas,
    WorkoutStore? workoutStore,
    String? initialRouteId,
    String? initialWorkoutId,
  })  : _activeTab = initialTab,
        _workoutStore = workoutStore ?? WorkoutStore(),
        _ownsWorkoutStore = workoutStore == null,
        _initialWorkoutId = initialWorkoutId,
        _routes = SampleRoutes.all(),
        _presetWorkouts = SampleWorkouts.all() {
    _selectedRoute = _routes.firstWhere(
      (r) => r.id == initialRouteId,
      orElse: () => _routes.first,
    );
    if (initialRouteId != null) {
      _expandedRouteId = _selectedRoute.id;
    }
    _rebuildWorkoutsList();
    _selectedWorkout = _workouts.firstWhere(
      (w) => w.id == initialWorkoutId,
      orElse: () => _workouts.first,
    );
    if (initialWorkoutId != null) {
      _expandedWorkoutId = _selectedWorkout.id;
    }
    _pairedWorkout = _selectedWorkout;
    unawaited(loadCustomWorkouts());
  }

  final WorkoutStore _workoutStore;
  final bool _ownsWorkoutStore;
  final String? _initialWorkoutId;
  final List<WorkoutPlan> _presetWorkouts;
  final List<WorkoutPlan> _importedWorkouts = [];
  bool _disposed = false;

  AtividadesTab _activeTab;
  final List<RouteTrack> _routes;
  late RouteTrack _selectedRoute;
  String? _expandedRouteId;
  double _difficultyScale = 1.0;
  bool _loopRoute = true;
  RouteResistanceOption _routeResistanceOption =
      RouteResistanceOption.elevation;
  int _routeManualErgWatts = 180;
  late WorkoutPlan _pairedWorkout;

  final List<WorkoutPlan> _workouts = [];
  late WorkoutPlan _selectedWorkout;
  String? _expandedWorkoutId;
  bool _pairMapWithWorkout = false;
  RouteTrack? _pairedRouteForWorkout;

  bool _isImporting = false;
  String? _statusMessage;
  bool _isError = false;

  AtividadesTab get activeTab => _activeTab;
  List<RouteTrack> get routes => List.unmodifiable(_routes);
  RouteTrack get selectedRoute => _selectedRoute;
  String? get expandedRouteId => _expandedRouteId;
  double get difficultyScale => _difficultyScale;
  bool get loopRoute => _loopRoute;
  RouteResistanceOption get routeResistanceOption => _routeResistanceOption;
  int get routeManualErgWatts => _routeManualErgWatts;
  WorkoutPlan get pairedWorkout => _pairedWorkout;

  List<WorkoutPlan> get workouts => List.unmodifiable(_workouts);
  WorkoutPlan get selectedWorkout => _selectedWorkout;
  String? get expandedWorkoutId => _expandedWorkoutId;
  bool get pairMapWithWorkout => _pairMapWithWorkout;
  RouteTrack? get pairedRouteForWorkout => _pairedRouteForWorkout;

  bool get isImporting => _isImporting;
  String? get statusMessage => _statusMessage;
  bool get isError => _isError;

  Future<void> loadCustomWorkouts() async {
    await _workoutStore.load();
    if (_disposed) return;
    _rebuildWorkoutsList();
    if (_initialWorkoutId != null) {
      final match = _workouts
          .where((w) => w.id == _initialWorkoutId)
          .firstOrNull;
      if (match != null) {
        _selectedWorkout = match;
        _expandedWorkoutId = match.id;
      }
    }
    notifyListeners();
  }

  void _rebuildWorkoutsList() {
    final prevSelectedId = _workouts.isNotEmpty ? _selectedWorkout.id : null;
    final prevPairedId = _workouts.isNotEmpty ? _pairedWorkout.id : null;

    _workouts
      ..clear()
      ..addAll(_workoutStore.customWorkouts)
      ..addAll(_importedWorkouts)
      ..addAll(_presetWorkouts);

    if (prevSelectedId != null) {
      _selectedWorkout = _workouts.firstWhere(
        (w) => w.id == prevSelectedId,
        orElse: () => _workouts.first,
      );
    }
    if (prevPairedId != null) {
      _pairedWorkout = _workouts.firstWhere(
        (w) => w.id == prevPairedId,
        orElse: () => _workouts.first,
      );
    }
  }

  /// Saves a newly created or edited custom workout permanently and selects it.
  Future<void> saveCustomWorkout(WorkoutPlan workout) async {
    await _workoutStore.saveWorkout(workout);
    if (_disposed) return;
    _rebuildWorkoutsList();
    final saved = _workouts.firstWhere(
      (w) => w.id == workout.id,
      orElse: () => _workouts.first,
    );
    _selectedWorkout = saved;
    _expandedWorkoutId = saved.id;
    _pairedWorkout = saved;
    final mins = (saved.totalDurationSeconds / 60).round();
    _statusMessage =
        'Treino "${saved.name}" salvo ($mins min · ${saved.blocks.length} blocos).';
    _isError = false;
    notifyListeners();
  }

  /// Deletes a saved custom workout by [id].
  Future<void> deleteCustomWorkout(String id) async {
    await _workoutStore.deleteWorkout(id);
    if (_disposed) return;
    _rebuildWorkoutsList();
    if (_expandedWorkoutId == id) {
      _expandedWorkoutId = null;
    }
    _statusMessage = 'Treino personalizado excluído.';
    _isError = false;
    notifyListeners();
  }

  /// Exports a workout plan as a `.zwo` XML file to Downloads / Save dialog.
  Future<void> exportWorkoutToZwo(WorkoutPlan workout) async {
    if (_isImporting) return;
    _isImporting = true;
    _statusMessage = null;
    _isError = false;
    notifyListeners();

    try {
      final msg = await WorkoutEncoder.exportZwoToDevice(workout);
      if (msg != null) {
        _statusMessage = msg;
        _isError = false;
      }
    } catch (e) {
      _statusMessage = 'Erro ao exportar .ZWO: $e';
      _isError = true;
    } finally {
      _isImporting = false;
      if (!_disposed) notifyListeners();
    }
  }

  void setTab(AtividadesTab tab) {
    if (_activeTab == tab) return;
    _activeTab = tab;
    _statusMessage = null;
    _isError = false;
    notifyListeners();
  }

  void selectRoute(RouteTrack route) {
    _selectedRoute = route;
    _expandedRouteId = route.id;
    _statusMessage = null;
    _isError = false;
    notifyListeners();
  }

  /// Toggles the inline preview accordion for [route] in vertical/compact layouts.
  void toggleRouteAccordion(RouteTrack route) {
    if (_expandedRouteId == route.id) {
      _expandedRouteId = null;
    } else {
      _selectedRoute = route;
      _expandedRouteId = route.id;
    }
    _statusMessage = null;
    _isError = false;
    notifyListeners();
  }

  void setDifficultyScale(double scale) {
    _difficultyScale = scale.clamp(0.25, 1.0);
    notifyListeners();
  }

  void setLoopRoute(bool value) {
    if (_loopRoute == value) return;
    _loopRoute = value;
    notifyListeners();
  }

  void setRouteResistanceOption(RouteResistanceOption option) {
    if (_routeResistanceOption == option) return;
    _routeResistanceOption = option;
    notifyListeners();
  }

  void setRouteManualErgWatts(int watts) {
    final clamped = watts.clamp(50, 600);
    if (_routeManualErgWatts == clamped) return;
    _routeManualErgWatts = clamped;
    notifyListeners();
  }

  void adjustRouteManualErgWatts(int deltaW) {
    setRouteManualErgWatts(_routeManualErgWatts + deltaW);
  }

  void setPairedWorkout(WorkoutPlan workout) {
    if (_pairedWorkout.id == workout.id) return;
    _pairedWorkout = workout;
    notifyListeners();
  }

  void setPairMapWithWorkout(bool value) {
    if (_pairMapWithWorkout == value) return;
    _pairMapWithWorkout = value;
    notifyListeners();
  }

  void setPairedRouteForWorkout(RouteTrack? route) {
    if (_pairedRouteForWorkout?.id == route?.id) return;
    _pairedRouteForWorkout = route;
    notifyListeners();
  }

  void selectWorkout(WorkoutPlan workout) {
    _selectedWorkout = workout;
    _expandedWorkoutId = workout.id;
    _statusMessage = null;
    _isError = false;
    notifyListeners();
  }

  /// Toggles the inline preview accordion for [workout] in vertical/compact layouts.
  void toggleWorkoutAccordion(WorkoutPlan workout) {
    if (_expandedWorkoutId == workout.id) {
      _expandedWorkoutId = null;
    } else {
      _selectedWorkout = workout;
      _expandedWorkoutId = workout.id;
    }
    _statusMessage = null;
    _isError = false;
    notifyListeners();
  }

  /// Opens the native file picker to import a `.gpx` or `.fit` route file.
  Future<void> importRouteFile() async {
    if (_isImporting) return;
    _isImporting = true;
    _statusMessage = null;
    _isError = false;
    notifyListeners();

    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Selecionar rota (.gpx ou .fit)',
        type: FileType.custom,
        allowedExtensions: const ['gpx', 'fit'],
      );

      if (files.isEmpty) return;

      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        _statusMessage = 'Não foi possível ler o arquivo selecionado.';
        _isError = true;
        return;
      }

      final track = RouteParser.parseBytes(
        bytes: bytes,
        fileName: file.name,
      );

      _routes.insert(0, track);
      _selectedRoute = track;
      _expandedRouteId = track.id;
      _statusMessage = track.hasElevationData
          ? 'Rota "${track.name}" importada (${track.totalDistanceKm.toStringAsFixed(1)} km · +${track.elevationGainM.round()} m).'
          : 'Rota "${track.name}" importada sem dados de altimetria — o mapa funcionará com inclinação 0% (dica: prefira o .GPX para subidas).';
      _isError = false;
    } catch (e) {
      _statusMessage = 'Erro ao importar rota: $e';
      _isError = true;
    } finally {
      _isImporting = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Opens the native file picker to import a structured `.zwo`, `.mrc`,
  /// `.erg`, or `.fit` workout file.
  Future<void> importWorkoutFile() async {
    if (_isImporting) return;
    _isImporting = true;
    _statusMessage = null;
    _isError = false;
    notifyListeners();

    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Selecionar treino (.zwo, .mrc, .erg ou .fit)',
        type: FileType.custom,
        allowedExtensions: const ['zwo', 'mrc', 'erg', 'fit'],
      );

      if (files.isEmpty) return;

      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        _statusMessage = 'Não foi possível ler o arquivo de treino.';
        _isError = true;
        return;
      }

      final plan = WorkoutParser.parseBytes(
        bytes: bytes,
        fileName: file.name,
      );

      _importedWorkouts.insert(0, plan);
      _rebuildWorkoutsList();
      _selectedWorkout = plan;
      _expandedWorkoutId = plan.id;
      _pairedWorkout = plan;
      final mins = (plan.totalDurationSeconds / 60).round();
      _statusMessage =
          'Treino "${plan.name}" importado ($mins min · ${plan.blocks.length} blocos).';
      _isError = false;
    } catch (e) {
      _statusMessage = 'Erro ao importar treino: $e';
      _isError = true;
    } finally {
      _isImporting = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ownsWorkoutStore) {
      _workoutStore.dispose();
    }
    super.dispose();
  }
}
