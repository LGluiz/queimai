import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/routes/route_parser.dart';
import 'package:queimai/core/routes/sample_routes.dart';
import 'package:queimai/core/workouts/sample_workouts.dart';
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
/// structured ERG workouts (`.zwo`/`.mrc`/`.erg`/`.fit`), and freely combining
/// a Route map with either elevation simulation, manual ERG, or a Workout.
class AtividadesViewModel extends ChangeNotifier {
  AtividadesViewModel({AtividadesTab initialTab = AtividadesTab.rotas})
      : _activeTab = initialTab,
        _routes = SampleRoutes.all(),
        _workouts = SampleWorkouts.all() {
    _selectedRoute = _routes.first;
    _selectedWorkout = _workouts.first;
    _pairedWorkout = _workouts.first;
  }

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

  final List<WorkoutPlan> _workouts;
  late WorkoutPlan _selectedWorkout;
  String? _expandedWorkoutId;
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
  RouteTrack? get pairedRouteForWorkout => _pairedRouteForWorkout;

  bool get isImporting => _isImporting;
  String? get statusMessage => _statusMessage;
  bool get isError => _isError;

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
      notifyListeners();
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

      _workouts.insert(0, plan);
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
      notifyListeners();
    }
  }
}
