import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/fit/fit_encoder.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/features/conectar/conectar_screen.dart';
import 'package:queimai/features/pedalando/fullscreen_zwift_hud.dart';
import 'package:queimai/features/pedalando/pedalando_view_model.dart';
import 'package:queimai/features/resumo/resumo_screen.dart';
import 'package:queimai/widgets/live_route_map_view.dart';

/// Main live cycling computer screen.
///
/// Unified fullscreen Zwift-style floating HUD across all 4 ride configurations:
/// 1. Route Map (always fullscreen map + floating left power/zone card, top-center HUD, top-right minimap & elevation)
/// 2. Route Map + Structured ERG Workout (always fullscreen map + left workout stages, top-center HUD with animated stage load bar, top-right minimap/elevation/workout)
/// 3. Structured ERG Workout (giant fullscreen centered workout chart + floating Zwift HUD & controls)
/// 4. Free Ride (dark zone-glow ambient canvas + floating Zwift HUD & controls)
class PedalandoScreen extends StatefulWidget {
  const PedalandoScreen({
    super.key,
    required this.bleManager,
    required this.historyStore,
    this.perfilStore,
    this.activeRoute,
    this.activeWorkout,
    this.gradeDifficultyScale = 1.0,
    this.loopRoute = true,
    this.initialControlMode,
    this.initialManualErgWatts,
  });

  final BleManager bleManager;
  final TreinoHistoryStore historyStore;
  final PerfilStore? perfilStore;
  final RouteTrack? activeRoute;
  final WorkoutPlan? activeWorkout;
  final double gradeDifficultyScale;
  final bool loopRoute;
  final RideControlMode? initialControlMode;
  final int? initialManualErgWatts;

  @override
  State<PedalandoScreen> createState() => _PedalandoScreenState();
}

class _PedalandoScreenState extends State<PedalandoScreen> {
  late final PedalandoViewModel _viewModel;
  final ValueNotifier<bool> _floatingMenuOpen = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _viewModel = PedalandoViewModel(
      bleManager: widget.bleManager,
      perfilStore: widget.perfilStore,
      activeRoute: widget.activeRoute,
      activeWorkout: widget.activeWorkout,
      gradeDifficultyScale: widget.gradeDifficultyScale,
      loopRoute: widget.loopRoute,
      initialControlMode: widget.initialControlMode,
      initialManualErgWatts: widget.initialManualErgWatts,
    );
  }

  @override
  void dispose() {
    _floatingMenuOpen.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  void _openConectar(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConectarScreen(bleManager: widget.bleManager),
      ),
    );
  }

  void _cycleDifficultyScale() {
    final current = _viewModel.gradeDifficultyScale;
    final next = current < 0.62 ? 0.75 : (current < 0.88 ? 1.0 : 0.5);
    _viewModel.setGradeDifficultyScale(next);
  }

  Future<void> _finishRide(BuildContext context) async {
    _floatingMenuOpen.value = false;
    var treino = _viewModel.buildTreino();
    final amostras = _viewModel.amostras;

    try {
      final fitPath = await FitEncoder.saveActivityToDevice(
        treino: treino,
        amostras: amostras,
      );
      treino = treino.copyWith(fitFilePath: fitPath);
    } catch (_) {
      // Ignore file-system errors in test/unsupported environments.
    }

    await widget.historyStore.addTreino(treino);
    _viewModel.resetSession();

    if (!context.mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ResumoScreen(
          treino: treino,
          historyStore: widget.historyStore,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasRoute = _viewModel.hasActiveRoute;

    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final isLocked = _viewModel.sessionState != RideSessionState.idle;
        final route = _viewModel.activeRoute;
        final pos =
            hasRoute ? (_viewModel.routePosition ?? route!.positionAt(0)) : null;

        final hud = FullscreenZwiftHud(
          viewModel: _viewModel,
          menuOpenNotifier: _floatingMenuOpen,
          onStartOrResume: _viewModel.startOrResume,
          onPause: _viewModel.pause,
          onFinish: () => _finishRide(context),
          onOpenSettings: () => _openConectar(context),
          onCycleDifficulty: _cycleDifficultyScale,
        );

        return PopScope(
          canPop: !isLocked,
          child: Scaffold(
            body: hasRoute
                ? Stack(
                    children: [
                      Positioned.fill(
                        child: LiveRouteMapView(
                          route: route!,
                          position: pos!,
                          loopRoute: _viewModel.loopRoute,
                          mapStyle: _viewModel.mapStyle,
                          cameraMode: _viewModel.mapCameraMode,
                          onChangeMapStyle: _viewModel.setMapStyle,
                          onChangeCameraMode: _viewModel.setMapCameraMode,
                        ),
                      ),
                      Positioned.fill(child: hud),
                    ],
                  )
                : hud,
          ),
        );
      },
    );
  }
}
