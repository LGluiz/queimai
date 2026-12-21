import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/routes/route_parser.dart';
import 'package:queimai/core/routes/sample_routes.dart';

/// ViewModel for [AtividadesScreen]: imports `.gpx` / `.fit` route files,
/// holds selected route + trainer slope difficulty, and exposes status messages.
class AtividadesViewModel extends ChangeNotifier {
  AtividadesViewModel() : _selectedRoute = SampleRoutes.serraDemo() {
    _routes.add(_selectedRoute);
  }

  final List<RouteTrack> _routes = [];
  RouteTrack _selectedRoute;
  double _difficultyScale = 1.0; // 1.0 = 100% real grade
  bool _isImporting = false;
  String? _statusMessage;
  bool _isError = false;

  List<RouteTrack> get routes => List.unmodifiable(_routes);
  RouteTrack get selectedRoute => _selectedRoute;
  double get difficultyScale => _difficultyScale;
  bool get isImporting => _isImporting;
  String? get statusMessage => _statusMessage;
  bool get isError => _isError;

  void selectRoute(RouteTrack route) {
    _selectedRoute = route;
    _statusMessage = null;
    _isError = false;
    notifyListeners();
  }

  void setDifficultyScale(double scale) {
    _difficultyScale = scale.clamp(0.25, 1.0);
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

      if (files.isEmpty) {
        return;
      }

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
}
