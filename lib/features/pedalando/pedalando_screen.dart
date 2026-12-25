import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/fit/fit_encoder.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/conectar/conectar_screen.dart';
import 'package:queimai/features/pedalando/pedalando_view_model.dart';
import 'package:queimai/features/resumo/resumo_screen.dart';
import 'package:queimai/widgets/hold_repeat_button.dart';
import 'package:queimai/widgets/hold_to_confirm_button.dart';
import 'package:queimai/widgets/live_route_map_view.dart';
import 'package:queimai/widgets/numero_grande.dart';
import 'package:queimai/widgets/route_elevation_canvas.dart';
import 'package:queimai/widgets/status_chip.dart';
import 'package:queimai/widgets/workout_chart_canvas.dart';

/// Main live cycling computer screen.
///
/// Supports 4 clean orthogonal ride configurations:
/// 1. Free Ride (no route, no workout)
/// 2. Route Map (live toggle between Altimetria SIM and fixed ERG without conflict)
/// 3. Structured ERG Workout (standalone)
/// 4. Combined Route Map + Structured ERG Workout (Zwift-style cockpit!)
///
/// Adapts layout dynamically between Portrait/mobile and Landscape/tablet.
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
  late final PageController _pageController;
  final ValueNotifier<int> _currentPage = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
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
    _pageController.dispose();
    _currentPage.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    _currentPage.value = index;
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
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

  Color _gradeColor(double grade) {
    if (grade >= 4.0) return QueimaiTheme.danger;
    if (grade >= 1.5) return QueimaiTheme.warning;
    if (grade <= -1.5) return const Color(0xFF38BDF8);
    return QueimaiTheme.success;
  }

  @override
  Widget build(BuildContext context) {
    final hasRoute = _viewModel.hasActiveRoute;
    final hasWorkout = _viewModel.hasActiveWorkout;
    final hasCombined = _viewModel.hasCombinedRouteAndWorkout;
    final hasMultiPages = hasRoute || hasWorkout;
    final screenSize = MediaQuery.sizeOf(context);
    final isShortLandscape =
        screenSize.width > screenSize.height && screenSize.height < 500;

    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final isLocked = _viewModel.sessionState != RideSessionState.idle;
        final isMapExpanded = hasRoute && _viewModel.isMapExpanded;
        final titleText = hasCombined
            ? '${_viewModel.activeRoute!.name} · ${_viewModel.activeWorkout!.name}'
            : (hasRoute
                  ? _viewModel.activeRoute!.name
                  : (hasWorkout
                        ? _viewModel.activeWorkout!.name
                        : 'Pedalando'));

        return PopScope(
          canPop: !isLocked && !isMapExpanded,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && isMapExpanded) {
              _viewModel.setMapExpanded(false);
            }
          },
          child: Scaffold(
            appBar: isMapExpanded
                ? null
                : AppBar(
                    toolbarHeight: isShortLandscape ? 42 : 52,
                    automaticallyImplyLeading: !isLocked,
                    title: Text(
                      titleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isShortLandscape ? 16 : 18.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    actions: [
                      IconButton(
                        tooltip: 'Configurações e sensores',
                        onPressed: () => _openConectar(context),
                        icon: const Icon(Icons.settings_rounded),
                      ),
                    ],
                  ),
            body: isMapExpanded
                ? _buildFullscreenMapBody(context)
                : LayoutBuilder(
              builder: (context, constraints) {
                final isWideLandscape =
                    constraints.maxWidth >= 700 &&
                    constraints.maxWidth > constraints.maxHeight;

                if (isWideLandscape) {
                  if (hasCombined) {
                    return _buildCombinedLandscapeDashboard(
                      context,
                      constraints,
                    );
                  }
                  if (hasRoute) {
                    return _buildRouteLandscapeDashboard(context, constraints);
                  }
                  if (hasWorkout) {
                    return _buildWorkoutLandscapeDashboard(
                      context,
                      constraints,
                    );
                  }
                  return _buildFreeRideLandscapeDashboard(context, constraints);
                }

                // Portrait / mobile (or portrait tablet)
                if (!hasMultiPages) {
                  return _buildPortraitMetricsPage(context, constraints);
                }

                final tabs = hasCombined
                    ? const [
                        _SwitcherTab('Mapa', Icons.route_rounded),
                        _SwitcherTab('Treino', Icons.bar_chart_rounded),
                        _SwitcherTab('Dados', Icons.speed_rounded),
                      ]
                    : [
                        _SwitcherTab(
                          hasRoute ? 'Mapa da rota' : 'Treino (ERG)',
                          hasRoute
                              ? Icons.route_rounded
                              : Icons.bar_chart_rounded,
                        ),
                        const _SwitcherTab('Dados', Icons.speed_rounded),
                      ];

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: ValueListenableBuilder<int>(
                            valueListenable: _currentPage,
                            builder: (context, pageIndex, _) {
                              return _RidePageSwitcher(
                                tabs: tabs,
                                currentIndex: pageIndex,
                                onSelect: _goToPage,
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: PageView(
                        controller: _pageController,
                        onPageChanged: (index) => _currentPage.value = index,
                        children: [
                          if (hasCombined) ...[
                            _buildPortraitRouteMapPage(context),
                            _buildPortraitWorkoutPage(context),
                            _buildPortraitMetricsPage(context, constraints),
                          ] else if (hasRoute) ...[
                            _buildPortraitRouteMapPage(context),
                            _buildPortraitMetricsPage(context, constraints),
                          ] else ...[
                            _buildPortraitWorkoutPage(context),
                            _buildPortraitMetricsPage(context, constraints),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildFullscreenMapBody(BuildContext context) {
    final route = _viewModel.activeRoute!;
    final pos = _viewModel.routePosition ?? route.positionAt(0);
    final hasWorkout = _viewModel.hasActiveWorkout;
    final workout = _viewModel.activeWorkout;
    final workoutProgress = _viewModel.workoutProgress;
    final ble = _viewModel.bleManager;
    final powerColor = QueimaiTheme.colorForPowerZone(
      _viewModel.currentPowerZone,
    );
    final hrZone = _viewModel.currentHeartRateZone;
    final hrColor = QueimaiTheme.colorForHeartRateZone(hrZone);
    final grade = _viewModel.rawRouteGradePercent;
    final gradeColor = _gradeColor(grade);
    final isManualErg = _viewModel.controlMode == RideControlMode.ergManual;
    final isWorkoutControl =
        _viewModel.controlMode == RideControlMode.ergWorkout;
    final isFreeControl = _viewModel.controlMode == RideControlMode.free;
    final safePadding = MediaQuery.paddingOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isShort = constraints.maxHeight < 520;
        final isUltraShort = constraints.maxHeight < 430;
        final isWide = constraints.maxWidth >= 660;

        final ftpW = _viewModel.perfil.ftpW;
        final nextBlock = workoutProgress?.nextBlock;
        final nextWatts = nextBlock?.targetWattsAt(
          progressInBlock: 0.0,
          ftpW: ftpW,
          biasScale: _viewModel.workoutBiasScale,
        );
        final biasPct = (_viewModel.workoutBiasScale * 100).round();

        return Stack(
          children: [
            Positioned.fill(
              child: LiveRouteMapView(
                key: ValueKey('fullscreen_map_${_viewModel.mapResetGeneration}'),
                route: route,
                position: pos,
                loopRoute: _viewModel.loopRoute,
                mapStyle: _viewModel.mapStyle,
                cameraMode: _viewModel.mapCameraMode,
                onChangeMapStyle: _viewModel.setMapStyle,
                onChangeCameraMode: _viewModel.setMapCameraMode,
                isExpanded: true,
                onExpandMap: _viewModel.toggleMapExpanded,
              ),
            ),
            // Top centered floating telemetry + optional structured workout HUD
            Positioned(
              top: safePadding.top + (isShort ? 4 : 8),
              left: 10 + safePadding.left,
              right: 10 + safePadding.right,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _FullscreenTelemetryHud(
                        route: route,
                        position: pos,
                        loopRoute: _viewModel.loopRoute,
                        powerW: _viewModel.currentPowerW,
                        ftpPercent: _viewModel.ftpPercent,
                        powerColor: powerColor,
                        gradePercent: grade,
                        gradeColor: gradeColor,
                        kcal: _viewModel.totalKcal,
                        speedKmh: _viewModel.currentSpeedKmh,
                        cadenceRpm: _viewModel.currentCadenceRpm.round(),
                        heartRateBpm: _viewModel.currentHeartRateBpm,
                        heartRateColor: _viewModel.currentHeartRateBpm != null
                            ? hrColor
                            : null,
                        activeSeconds: _viewModel.activeSeconds,
                        isWide: isWide,
                        compact: isShort,
                        onOpenSettings: () => _openConectar(context),
                      ),
                      if (hasWorkout &&
                          workout != null &&
                          workoutProgress != null) ...[
                        SizedBox(height: isShort ? 4 : 6),
                        _FullscreenWorkoutHud(
                          workout: workout,
                          progress: workoutProgress,
                          ftpW: ftpW,
                          biasScale: _viewModel.workoutBiasScale,
                          biasPct: biasPct,
                          currentCadenceRpm: _viewModel.currentCadenceRpm,
                          nextBlock: nextBlock,
                          nextWatts: nextWatts,
                          isWorkoutControl: isWorkoutControl,
                          isFreeMode: isFreeControl,
                          difficultyScale: _viewModel.gradeDifficultyScale,
                          isWide: isWide,
                          compact: isShort,
                          onSelectWorkoutErg: () =>
                              _viewModel.setRideControlMode(
                                RideControlMode.ergWorkout,
                              ),
                          onSelectElevation: () =>
                              _viewModel.setRideControlMode(
                                RideControlMode.routeSimulation,
                              ),
                          onCycleDifficulty: _cycleDifficultyScale,
                          onDecreaseBias: () =>
                              _viewModel.adjustWorkoutBias(-0.05),
                          onIncreaseBias: () =>
                              _viewModel.adjustWorkoutBias(0.05),
                          onSkipBlock: _viewModel.skipWorkoutBlock,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            // Bottom centered floating elevation + mode + ride action controls
            // Positioned cleanly above LiveRouteMapView's bottom overlay buttons.
            Positioned(
              left: 10 + safePadding.left,
              right: 10 + safePadding.right,
              bottom: safePadding.bottom + 48,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 660),
                  child: Container(
                    padding: EdgeInsets.all(isShort ? 6 : 8),
                    decoration: BoxDecoration(
                      color: QueimaiTheme.background.withValues(alpha: 0.86),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.42),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!(isUltraShort && hasWorkout)) ...[
                          Container(
                            height: isShort ? 26 : 36,
                            padding: const EdgeInsets.fromLTRB(6, 3, 6, 2),
                            decoration: BoxDecoration(
                              color: QueimaiTheme.surface.withValues(
                                alpha: 0.85,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: QueimaiTheme.border),
                            ),
                            child: RouteElevationCanvas(
                              route: route,
                              position: pos,
                            ),
                          ),
                          SizedBox(height: isShort ? 5 : 6),
                        ],
                        if (!hasWorkout) ...[
                          _RouteLiveControlBar(
                            isErgMode: isManualErg,
                            manualErgTargetW: _viewModel.manualErgTargetW,
                            difficultyScale: _viewModel.gradeDifficultyScale,
                            onSelectElevation: () =>
                                _viewModel.setRideControlMode(
                                  RideControlMode.routeSimulation,
                                ),
                            onSelectErg: () => _viewModel.setRideControlMode(
                              RideControlMode.ergManual,
                            ),
                            onCycleDifficulty: _cycleDifficultyScale,
                            onAdjustErg: _viewModel.adjustManualErgPower,
                            compact: true,
                          ),
                          SizedBox(height: isShort ? 5 : 6),
                        ],
                        if (ble.isSimulatorActive &&
                            !isManualErg &&
                            !hasWorkout &&
                            !isShort) ...[
                          _SimulatorControlsCard(
                            bleManager: ble,
                            compact: true,
                          ),
                          const SizedBox(height: 6),
                        ],
                        _RideActionBar(
                          state: _viewModel.sessionState,
                          onStartOrResume: _viewModel.startOrResume,
                          onPause: _viewModel.pause,
                          onFinish: () => _finishRide(context),
                          height: isShort ? 38 : 44,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // LANDSCAPE / TABLET DASHBOARDS
  // ---------------------------------------------------------------------------

  /// Unified Zwift-style cockpit when riding a Route Map + ERG Workout together.
  Widget _buildCombinedLandscapeDashboard(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final route = _viewModel.activeRoute!;
    final pos = _viewModel.routePosition ?? route.positionAt(0);
    final workout = _viewModel.activeWorkout!;
    final progress = _viewModel.workoutProgress!;
    final ftpW = _viewModel.perfil.ftpW;
    final zoneColor = QueimaiTheme.colorForPowerZone(progress.targetZone);
    final powerColor = QueimaiTheme.colorForPowerZone(
      _viewModel.currentPowerZone,
    );
    final hrZone = _viewModel.currentHeartRateZone;
    final hrColor = QueimaiTheme.colorForHeartRateZone(hrZone);
    final grade = _viewModel.rawRouteGradePercent;
    final gradeColor = _gradeColor(grade);
    final nextBlock = progress.nextBlock;
    final nextWatts = nextBlock?.targetWattsAt(
      progressInBlock: 0.0,
      ftpW: ftpW,
      biasScale: _viewModel.workoutBiasScale,
    );
    final biasPct = (_viewModel.workoutBiasScale * 100).round();
    final isCompactHeight = constraints.maxHeight < 500;
    final isWorkoutControl =
        _viewModel.controlMode == RideControlMode.ergWorkout;
    final isFreeControl = _viewModel.controlMode == RideControlMode.free;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1520),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            isCompactHeight ? 4 : 8,
            16,
            isCompactHeight ? 8 : 14,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left 58%: Route Map + Elevation + Workout Interval Chart + Bias/Skip
              Expanded(
                flex: 58,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 60,
                      child: _HeroRouteMapCard(
                        route: route,
                        position: pos,
                        loopRoute: _viewModel.loopRoute,
                        heartRateBpm: _viewModel.currentHeartRateBpm,
                        activeSeconds: _viewModel.activeSeconds,
                        kcal: _viewModel.totalKcal,
                        mapStyle: _viewModel.mapStyle,
                        cameraMode: _viewModel.mapCameraMode,
                        onChangeMapStyle: _viewModel.setMapStyle,
                        onChangeCameraMode: _viewModel.setMapCameraMode,
                        onExpandMap: _viewModel.toggleMapExpanded,
                        mapResetGeneration: _viewModel.mapResetGeneration,
                        compact: isCompactHeight,
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 5 : 8),
                    Container(
                      height: isCompactHeight ? 36 : 48,
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 3),
                      decoration: BoxDecoration(
                        color: QueimaiTheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: QueimaiTheme.border),
                      ),
                      child: RouteElevationCanvas(route: route, position: pos),
                    ),
                    SizedBox(height: isCompactHeight ? 5 : 8),
                    Expanded(
                      flex: 32,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                        decoration: BoxDecoration(
                          color: QueimaiTheme.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: QueimaiTheme.border),
                        ),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: WorkoutChartCanvas(
                                workout: workout,
                                ftpW: ftpW,
                                elapsedSeconds: progress.elapsedSeconds,
                                biasScale: _viewModel.workoutBiasScale,
                              ),
                            ),
                            Positioned(
                              left: 2,
                              top: 0,
                              child: StatusChip(
                                label:
                                    'Treino ${(progress.overallProgress * 100).round()}%',
                                color: zoneColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 5 : 8),
                    _WorkoutBiasSkipRow(
                      biasPct: biasPct,
                      finished: progress.finished,
                      onDecreaseBias: () => _viewModel.adjustWorkoutBias(-0.05),
                      onIncreaseBias: () => _viewModel.adjustWorkoutBias(0.05),
                      onSkipBlock: _viewModel.skipWorkoutBlock,
                      height: isCompactHeight ? 36 : 42,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              // Right 42%: Interval hero + Mode pill + Telemetry + Action bar
              Expanded(
                flex: 42,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _WorkoutIntervalBanner(
                              workout: workout,
                              progress: progress,
                              zoneColor: zoneColor,
                              currentCadenceRpm: _viewModel.currentCadenceRpm,
                              nextBlock: nextBlock,
                              nextWatts: nextWatts,
                              compact: true,
                            ),
                            SizedBox(height: isCompactHeight ? 6 : 8),
                            // Quick mode switch: ERG Workout vs Altimetria
                            _CombinedModeSwitchBar(
                              isWorkoutControl: isWorkoutControl,
                              isFreeMode: isFreeControl,
                              difficultyScale: _viewModel.gradeDifficultyScale,
                              onSelectWorkoutErg: () =>
                                  _viewModel.setRideControlMode(
                                    RideControlMode.ergWorkout,
                                  ),
                              onSelectElevation: () =>
                                  _viewModel.setRideControlMode(
                                    RideControlMode.routeSimulation,
                                  ),
                              onCycleDifficulty: _cycleDifficultyScale,
                            ),
                            SizedBox(height: isCompactHeight ? 6 : 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _CompactHeroMetricTile(
                                    label: 'ATUAL',
                                    value: '${_viewModel.currentPowerW}',
                                    unit: 'W',
                                    subtitle: '${_viewModel.ftpPercent}% FTP',
                                    accentColor: powerColor,
                                    valueFontSize: isCompactHeight ? 30 : 38,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _CompactHeroMetricTile(
                                    label: isWorkoutControl
                                        ? 'ALVO ERG'
                                        : (isFreeControl
                                              ? 'MODO'
                                              : 'INCLINAÇÃO'),
                                    value: isWorkoutControl
                                        ? '${progress.targetWatts}'
                                        : (isFreeControl
                                              ? 'Livre'
                                              : '${grade >= 0 ? '+' : ''}${grade.toStringAsFixed(1)}'),
                                    unit: isWorkoutControl
                                        ? 'W'
                                        : (isFreeControl ? '' : '%'),
                                    subtitle: isWorkoutControl
                                        ? 'Incl. ${grade >= 0 ? '+' : ''}${grade.toStringAsFixed(1)}%'
                                        : (isFreeControl
                                              ? 'Treino concluído · solto'
                                              : 'Alvo ${progress.targetWatts} W'),
                                    accentColor: isWorkoutControl
                                        ? zoneColor
                                        : (isFreeControl
                                              ? QueimaiTheme.success
                                              : gradeColor),
                                    valueFontSize: isCompactHeight ? 30 : 38,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 6 : 8),
                            _CalorieHighlightCard(
                              kcal: _viewModel.totalKcal,
                              kj: _viewModel.totalKj,
                              compact: true,
                            ),
                            SizedBox(height: isCompactHeight ? 6 : 8),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Velocidade',
                                    value: _viewModel.currentSpeedKmh
                                        .toStringAsFixed(1),
                                    unit: 'km/h',
                                    valueFontSize: isCompactHeight ? 22 : 26,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Cadência',
                                    value: _viewModel.currentCadenceRpm
                                        .round()
                                        .toString(),
                                    unit: 'rpm',
                                    valueFontSize: isCompactHeight ? 22 : 26,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 6 : 8),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Batimento',
                                    value:
                                        _viewModel.currentHeartRateBpm
                                            ?.toString() ??
                                        '--',
                                    unit: 'bpm',
                                    accentColor:
                                        _viewModel.currentHeartRateBpm != null
                                            ? hrColor
                                            : null,
                                    valueFontSize: isCompactHeight ? 22 : 26,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Tempo ativo',
                                    value: PedalandoViewModel.formatDuration(
                                      _viewModel.activeSeconds,
                                    ),
                                    valueFontSize: isCompactHeight ? 22 : 26,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 6 : 10),
                    _RideActionBar(
                      state: _viewModel.sessionState,
                      onStartOrResume: _viewModel.startOrResume,
                      onPause: _viewModel.pause,
                      onFinish: () => _finishRide(context),
                      height: isCompactHeight ? 42 : 50,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRouteLandscapeDashboard(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final route = _viewModel.activeRoute!;
    final pos = _viewModel.routePosition ?? route.positionAt(0);
    final powerColor = QueimaiTheme.colorForPowerZone(
      _viewModel.currentPowerZone,
    );
    final hrZone = _viewModel.currentHeartRateZone;
    final hrColor = QueimaiTheme.colorForHeartRateZone(hrZone);
    final grade = _viewModel.rawRouteGradePercent;
    final gradeColor = _gradeColor(grade);
    final isCompactHeight = constraints.maxHeight < 500;
    final ble = _viewModel.bleManager;
    final isManualErg = _viewModel.controlMode == RideControlMode.ergManual;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1520),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            isCompactHeight ? 4 : 8,
            16,
            isCompactHeight ? 8 : 14,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left 60%: Huge virtual GPS Route Map + Elevation profile
              Expanded(
                flex: 60,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _HeroRouteMapCard(
                        route: route,
                        position: pos,
                        loopRoute: _viewModel.loopRoute,
                        heartRateBpm: _viewModel.currentHeartRateBpm,
                        activeSeconds: _viewModel.activeSeconds,
                        kcal: _viewModel.totalKcal,
                        mapStyle: _viewModel.mapStyle,
                        cameraMode: _viewModel.mapCameraMode,
                        onChangeMapStyle: _viewModel.setMapStyle,
                        onChangeCameraMode: _viewModel.setMapCameraMode,
                        onExpandMap: _viewModel.toggleMapExpanded,
                        mapResetGeneration: _viewModel.mapResetGeneration,
                        compact: isCompactHeight,
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 6 : 10),
                    Container(
                      height: isCompactHeight ? 48 : 74,
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                      decoration: BoxDecoration(
                        color: QueimaiTheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: QueimaiTheme.border),
                      ),
                      child: RouteElevationCanvas(route: route, position: pos),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              // Right 40%: Live Altimetria/ERG toggle + telemetry + ride controls
              Expanded(
                flex: 40,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _RouteLiveControlBar(
                              isErgMode: isManualErg,
                              manualErgTargetW: _viewModel.manualErgTargetW,
                              difficultyScale: _viewModel.gradeDifficultyScale,
                              onSelectElevation: () =>
                                  _viewModel.setRideControlMode(
                                    RideControlMode.routeSimulation,
                                  ),
                              onSelectErg: () => _viewModel.setRideControlMode(
                                RideControlMode.ergManual,
                              ),
                              onCycleDifficulty: _cycleDifficultyScale,
                              onAdjustErg: _viewModel.adjustManualErgPower,
                              compact: isCompactHeight,
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 10),
                            Row(
                              children: [
                                Expanded(
                                  flex: 58,
                                  child: _CompactHeroMetricTile(
                                    label: isManualErg
                                        ? 'POTÊNCIA (ERG ${_viewModel.manualErgTargetW}W)'
                                        : 'POTÊNCIA',
                                    value: '${_viewModel.currentPowerW}',
                                    unit: 'W',
                                    subtitle:
                                        '${_viewModel.ftpPercent}% FTP · Méd ${_viewModel.avgPowerW} W',
                                    accentColor: powerColor,
                                    valueFontSize: isCompactHeight ? 34 : 44,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 42,
                                  child: _CompactHeroMetricTile(
                                    label: 'INCLINAÇÃO',
                                    value:
                                        '${grade >= 0 ? '+' : ''}${grade.toStringAsFixed(1)}',
                                    unit: '%',
                                    subtitle: isManualErg
                                        ? 'Física real (ERG)'
                                        : 'Rolo ${(_viewModel.gradeDifficultyScale * 100).round()}%',
                                    accentColor: gradeColor,
                                    valueFontSize: isCompactHeight ? 30 : 38,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 10),
                            _CalorieHighlightCard(
                              kcal: _viewModel.totalKcal,
                              kj: _viewModel.totalKj,
                              compact: true,
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 10),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Velocidade',
                                    value: _viewModel.currentSpeedKmh
                                        .toStringAsFixed(1),
                                    unit: 'km/h',
                                    valueFontSize: isCompactHeight ? 24 : 28,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Cadência',
                                    value: _viewModel.currentCadenceRpm
                                        .round()
                                        .toString(),
                                    unit: 'rpm',
                                    valueFontSize: isCompactHeight ? 24 : 28,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 10),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Batimento',
                                    value:
                                        _viewModel.currentHeartRateBpm
                                            ?.toString() ??
                                        '--',
                                    unit: 'bpm',
                                    accentColor:
                                        _viewModel.currentHeartRateBpm != null
                                            ? hrColor
                                            : null,
                                    valueFontSize: isCompactHeight ? 24 : 28,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Tempo ativo',
                                    value: PedalandoViewModel.formatDuration(
                                      _viewModel.activeSeconds,
                                    ),
                                    valueFontSize: isCompactHeight ? 24 : 28,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                            if (ble.isSimulatorActive && !isManualErg) ...[
                              const SizedBox(height: 8),
                              _SimulatorControlsCard(
                                bleManager: ble,
                                compact: true,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 6 : 10),
                    _RideActionBar(
                      state: _viewModel.sessionState,
                      onStartOrResume: _viewModel.startOrResume,
                      onPause: _viewModel.pause,
                      onFinish: () => _finishRide(context),
                      height: isCompactHeight ? 44 : 52,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkoutLandscapeDashboard(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final workout = _viewModel.activeWorkout!;
    final progress = _viewModel.workoutProgress!;
    final ftpW = _viewModel.perfil.ftpW;
    final zoneColor = QueimaiTheme.colorForPowerZone(progress.targetZone);
    final powerColor = QueimaiTheme.colorForPowerZone(
      _viewModel.currentPowerZone,
    );
    final hrZone = _viewModel.currentHeartRateZone;
    final hrColor = QueimaiTheme.colorForHeartRateZone(hrZone);
    final nextBlock = progress.nextBlock;
    final nextWatts = nextBlock?.targetWattsAt(
      progressInBlock: 0.0,
      ftpW: ftpW,
      biasScale: _viewModel.workoutBiasScale,
    );
    final biasPct = (_viewModel.workoutBiasScale * 100).round();
    final isCompactHeight = constraints.maxHeight < 500;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1520),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            isCompactHeight ? 4 : 8,
            16,
            isCompactHeight ? 8 : 14,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 58,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WorkoutIntervalBanner(
                      workout: workout,
                      progress: progress,
                      zoneColor: zoneColor,
                      currentCadenceRpm: _viewModel.currentCadenceRpm,
                      nextBlock: nextBlock,
                      nextWatts: nextWatts,
                      compact: isCompactHeight,
                    ),
                    SizedBox(height: isCompactHeight ? 6 : 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
                        decoration: BoxDecoration(
                          color: QueimaiTheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: QueimaiTheme.border),
                        ),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: WorkoutChartCanvas(
                                workout: workout,
                                ftpW: ftpW,
                                elapsedSeconds: progress.elapsedSeconds,
                                biasScale: _viewModel.workoutBiasScale,
                              ),
                            ),
                            Positioned(
                              left: 4,
                              top: 0,
                              child: StatusChip(
                                label:
                                    '${(progress.overallProgress * 100).round()}% concluído',
                                color: QueimaiTheme.primary,
                              ),
                            ),
                            if (_viewModel.currentHeartRateBpm != null)
                              Positioned(
                                right: 4,
                                top: 0,
                                child: StatusChip(
                                  label: '${_viewModel.currentHeartRateBpm} bpm',
                                  color: QueimaiTheme.danger,
                                  icon: Icons.favorite_rounded,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 6 : 10),
                    _WorkoutBiasSkipRow(
                      biasPct: biasPct,
                      finished: progress.finished,
                      onDecreaseBias: () => _viewModel.adjustWorkoutBias(-0.05),
                      onIncreaseBias: () => _viewModel.adjustWorkoutBias(0.05),
                      onSkipBlock: _viewModel.skipWorkoutBlock,
                      height: isCompactHeight ? 38 : 44,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 42,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _CompactHeroMetricTile(
                                    label: 'ATUAL',
                                    value: '${_viewModel.currentPowerW}',
                                    unit: 'W',
                                    subtitle: '${_viewModel.ftpPercent}% FTP',
                                    accentColor: powerColor,
                                    valueFontSize: isCompactHeight ? 34 : 44,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _CompactHeroMetricTile(
                                    label: progress.finished
                                        ? 'MODO'
                                        : 'ALVO ERG',
                                    value: progress.finished
                                        ? 'Livre'
                                        : '${progress.targetWatts}',
                                    unit: progress.finished ? '' : 'W',
                                    subtitle: progress.finished
                                        ? 'Treino concluído'
                                        : progress.targetZone.code,
                                    accentColor: progress.finished
                                        ? QueimaiTheme.success
                                        : zoneColor,
                                    valueFontSize: isCompactHeight ? 34 : 44,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 10),
                            _CalorieHighlightCard(
                              kcal: _viewModel.totalKcal,
                              kj: _viewModel.totalKj,
                              compact: true,
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 10),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Cadência',
                                    value: _viewModel.currentCadenceRpm
                                        .round()
                                        .toString(),
                                    unit: 'rpm',
                                    valueFontSize: isCompactHeight ? 24 : 28,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Batimento',
                                    value:
                                        _viewModel.currentHeartRateBpm
                                            ?.toString() ??
                                        '--',
                                    unit: 'bpm',
                                    accentColor:
                                        _viewModel.currentHeartRateBpm != null
                                            ? hrColor
                                            : null,
                                    valueFontSize: isCompactHeight ? 24 : 28,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 10),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Velocidade',
                                    value: _viewModel.currentSpeedKmh
                                        .toStringAsFixed(1),
                                    unit: 'km/h',
                                    valueFontSize: isCompactHeight ? 22 : 26,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Distância',
                                    value: _viewModel.distanceKm
                                        .toStringAsFixed(2),
                                    unit: 'km',
                                    valueFontSize: isCompactHeight ? 22 : 26,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 10),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Tempo ativo',
                                    value: PedalandoViewModel.formatDuration(
                                      _viewModel.activeSeconds,
                                    ),
                                    valueFontSize: isCompactHeight ? 22 : 26,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Média / Máx',
                                    value: '${_viewModel.avgPowerW}',
                                    unit: 'W',
                                    subtitle: 'Máx ${_viewModel.maxPowerW} W',
                                    valueFontSize: isCompactHeight ? 22 : 26,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 6 : 10),
                    _RideActionBar(
                      state: _viewModel.sessionState,
                      onStartOrResume: _viewModel.startOrResume,
                      onPause: _viewModel.pause,
                      onFinish: () => _finishRide(context),
                      height: isCompactHeight ? 44 : 52,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFreeRideLandscapeDashboard(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final ble = _viewModel.bleManager;
    final powerZone = _viewModel.currentPowerZone;
    final powerColor = QueimaiTheme.colorForPowerZone(powerZone);
    final hrZone = _viewModel.currentHeartRateZone;
    final hrColor = QueimaiTheme.colorForHeartRateZone(hrZone);
    final isCompactHeight = constraints.maxHeight < 500;
    final isTablet = constraints.maxHeight >= 560;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1480),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            isCompactHeight ? 4 : 10,
            16,
            isCompactHeight ? 8 : 16,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 48,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ConnectionStatusRow(
                        bleManager: ble,
                        onTapConnect: () => _openConectar(context),
                        compact: isCompactHeight,
                      ),
                      SizedBox(height: isCompactHeight ? 8 : 12),
                      _PowerHeroCard(
                        powerW: _viewModel.currentPowerW,
                        avgPowerW: _viewModel.avgPowerW,
                        maxPowerW: _viewModel.maxPowerW,
                        ftpPercent: _viewModel.ftpPercent,
                        zoneLabel: powerZone == null
                            ? 'Sem potência'
                            : '${powerZone.code} · ${powerZone.label}',
                        zoneColor: powerColor,
                        autoPaused: _viewModel.isAutoPausedByZeroPower,
                        compact: isCompactHeight,
                        largeTablet: isTablet,
                      ),
                      SizedBox(height: isCompactHeight ? 8 : 12),
                      _CalorieHighlightCard(
                        kcal: _viewModel.totalKcal,
                        kj: _viewModel.totalKj,
                        compact: isCompactHeight,
                      ),
                      if (ble.ergEnabled) ...[
                        SizedBox(height: isCompactHeight ? 8 : 12),
                        _ErgLiveControlCard(
                          bleManager: ble,
                          compact: isCompactHeight,
                        ),
                      ] else if (ble.isSimulatorActive) ...[
                        SizedBox(height: isCompactHeight ? 8 : 12),
                        _SimulatorControlsCard(
                          bleManager: ble,
                          compact: isCompactHeight,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 52,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Cadência',
                                    value: _viewModel.currentCadenceRpm
                                        .round()
                                        .toString(),
                                    unit: 'rpm',
                                    subtitle:
                                        'Média ${_viewModel.avgCadenceRpm} rpm',
                                    valueFontSize: isTablet ? 40 : 28,
                                    compact: isCompactHeight,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Batimento',
                                    value:
                                        _viewModel.currentHeartRateBpm
                                            ?.toString() ??
                                        '--',
                                    unit: 'bpm',
                                    accentColor:
                                        _viewModel.currentHeartRateBpm != null
                                            ? hrColor
                                            : null,
                                    subtitle: hrZone != null
                                        ? '${hrZone.code} · ${hrZone.label}'
                                        : 'Cinta opcional',
                                    valueFontSize: isTablet ? 40 : 28,
                                    compact: isCompactHeight,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 12),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Velocidade',
                                    value: _viewModel.currentSpeedKmh
                                        .toStringAsFixed(1),
                                    unit: 'km/h',
                                    valueFontSize: isTablet ? 36 : 26,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Distância',
                                    value: _viewModel.distanceKm
                                        .toStringAsFixed(2),
                                    unit: 'km',
                                    valueFontSize: isTablet ? 36 : 26,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 8 : 12),
                            Row(
                              children: [
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Tempo ativo',
                                    value: PedalandoViewModel.formatDuration(
                                      _viewModel.activeSeconds,
                                    ),
                                    subtitle:
                                        'Total ${PedalandoViewModel.formatDuration(_viewModel.elapsedSeconds)}',
                                    valueFontSize: isTablet ? 34 : 26,
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: NumeroGrande(
                                    label: 'Média / Máx',
                                    value: '${_viewModel.avgPowerW}',
                                    unit: 'W',
                                    subtitle: 'Máx ${_viewModel.maxPowerW} W',
                                    valueFontSize: isTablet ? 34 : 26,
                                    compact: true,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 8 : 12),
                    _RideActionBar(
                      state: _viewModel.sessionState,
                      onStartOrResume: _viewModel.startOrResume,
                      onPause: _viewModel.pause,
                      onFinish: () => _finishRide(context),
                      height: isCompactHeight ? 46 : 54,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PORTRAIT / MOBILE PAGES
  // ---------------------------------------------------------------------------

  Widget _buildPortraitWorkoutPage(BuildContext context) {
    final workout = _viewModel.activeWorkout!;
    final progress = _viewModel.workoutProgress!;
    final ftpW = _viewModel.perfil.ftpW;
    final zoneColor = QueimaiTheme.colorForPowerZone(progress.targetZone);
    final powerColor = QueimaiTheme.colorForPowerZone(
      _viewModel.currentPowerZone,
    );
    final nextBlock = progress.nextBlock;
    final nextWatts = nextBlock?.targetWattsAt(
      progressInBlock: 0.0,
      ftpW: ftpW,
      biasScale: _viewModel.workoutBiasScale,
    );
    final biasPct = (_viewModel.workoutBiasScale * 100).round();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'ATUAL',
                      value: '${_viewModel.currentPowerW} W',
                      accentColor: powerColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompactMetricChip(
                      label: progress.finished ? 'MODO' : 'ALVO ERG',
                      value: progress.finished
                          ? 'Livre'
                          : '${progress.targetWatts} W',
                      accentColor: progress.finished
                          ? QueimaiTheme.success
                          : zoneColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'CADÊNCIA',
                      value: '${_viewModel.currentCadenceRpm.round()} rpm',
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'CALORIAS',
                      value: '${_viewModel.totalKcal.round()} kcal',
                      accentColor: QueimaiTheme.primarySoft,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _WorkoutIntervalBanner(
                workout: workout,
                progress: progress,
                zoneColor: zoneColor,
                currentCadenceRpm: _viewModel.currentCadenceRpm,
                nextBlock: nextBlock,
                nextWatts: nextWatts,
                compact: true,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                  decoration: BoxDecoration(
                    color: QueimaiTheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: QueimaiTheme.border),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: WorkoutChartCanvas(
                          workout: workout,
                          ftpW: ftpW,
                          elapsedSeconds: progress.elapsedSeconds,
                          biasScale: _viewModel.workoutBiasScale,
                        ),
                      ),
                      Positioned(
                        left: 4,
                        top: 0,
                        child: StatusChip(
                          label:
                              '${(progress.overallProgress * 100).round()}% · ${PedalandoViewModel.formatDuration(_viewModel.activeSeconds)}',
                          color: QueimaiTheme.primary,
                        ),
                      ),
                      if (_viewModel.currentHeartRateBpm != null)
                        Positioned(
                          right: 4,
                          top: 0,
                          child: StatusChip(
                            label: '${_viewModel.currentHeartRateBpm} bpm',
                            color: QueimaiTheme.danger,
                            icon: Icons.favorite_rounded,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _WorkoutBiasSkipRow(
                biasPct: biasPct,
                finished: progress.finished,
                onDecreaseBias: () => _viewModel.adjustWorkoutBias(-0.05),
                onIncreaseBias: () => _viewModel.adjustWorkoutBias(0.05),
                onSkipBlock: _viewModel.skipWorkoutBlock,
                height: 40,
              ),
              const SizedBox(height: 10),
              _RideActionBar(
                state: _viewModel.sessionState,
                onStartOrResume: _viewModel.startOrResume,
                onPause: _viewModel.pause,
                onFinish: () => _finishRide(context),
                height: 48,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPortraitRouteMapPage(BuildContext context) {
    final route = _viewModel.activeRoute!;
    final pos = _viewModel.routePosition ?? route.positionAt(0);
    final powerColor = QueimaiTheme.colorForPowerZone(
      _viewModel.currentPowerZone,
    );
    final grade = _viewModel.rawRouteGradePercent;
    final gradeColor = _gradeColor(grade);
    final hasWorkout = _viewModel.hasActiveWorkout;
    final workoutProgress = _viewModel.workoutProgress;
    final isManualErg = _viewModel.controlMode == RideControlMode.ergManual;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compact 4-metric top telemetry bar
              Row(
                children: [
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'POTÊNCIA',
                      value: '${_viewModel.currentPowerW} W',
                      accentColor: powerColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'INCLIN.',
                      value:
                          '${grade >= 0 ? '+' : ''}${grade.toStringAsFixed(1)}%',
                      accentColor: gradeColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'VELOC.',
                      value:
                          '${_viewModel.currentSpeedKmh.toStringAsFixed(1)} km/h',
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'CADÊNCIA',
                      value: '${_viewModel.currentCadenceRpm.round()} rpm',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // When riding Map + Workout, show compact ERG interval HUD strip!
              // When riding Map only, show live Altimetria <-> ERG switcher bar!
              if (hasWorkout && workoutProgress != null) ...[
                _MiniWorkoutHudStrip(
                  progress: workoutProgress,
                  totalBlocks: _viewModel.activeWorkout!.blocks.length,
                  isWorkoutControl:
                      _viewModel.controlMode == RideControlMode.ergWorkout,
                  isFreeMode: _viewModel.controlMode == RideControlMode.free,
                  onTapWorkout: () => _goToPage(1),
                ),
                const SizedBox(height: 6),
              ] else ...[
                _RouteLiveControlBar(
                  isErgMode: isManualErg,
                  manualErgTargetW: _viewModel.manualErgTargetW,
                  difficultyScale: _viewModel.gradeDifficultyScale,
                  onSelectElevation: () => _viewModel.setRideControlMode(
                    RideControlMode.routeSimulation,
                  ),
                  onSelectErg: () => _viewModel.setRideControlMode(
                    RideControlMode.ergManual,
                  ),
                  onCycleDifficulty: _cycleDifficultyScale,
                  onAdjustErg: _viewModel.adjustManualErgPower,
                  compact: true,
                ),
                const SizedBox(height: 6),
              ],
              Expanded(
                child: _HeroRouteMapCard(
                  route: route,
                  position: pos,
                  loopRoute: _viewModel.loopRoute,
                  heartRateBpm: _viewModel.currentHeartRateBpm,
                  activeSeconds: _viewModel.activeSeconds,
                  kcal: _viewModel.totalKcal,
                  mapStyle: _viewModel.mapStyle,
                  cameraMode: _viewModel.mapCameraMode,
                  onChangeMapStyle: _viewModel.setMapStyle,
                  onChangeCameraMode: _viewModel.setMapCameraMode,
                  onExpandMap: _viewModel.toggleMapExpanded,
                  mapResetGeneration: _viewModel.mapResetGeneration,
                  compact: false,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: 50,
                padding: const EdgeInsets.fromLTRB(10, 5, 10, 4),
                decoration: BoxDecoration(
                  color: QueimaiTheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: QueimaiTheme.border),
                ),
                child: RouteElevationCanvas(
                  route: route,
                  position: pos,
                ),
              ),
              const SizedBox(height: 8),
              _RideActionBar(
                state: _viewModel.sessionState,
                onStartOrResume: _viewModel.startOrResume,
                onPause: _viewModel.pause,
                onFinish: () => _finishRide(context),
                height: 48,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPortraitMetricsPage(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final ble = _viewModel.bleManager;
    final powerZone = _viewModel.currentPowerZone;
    final powerColor = QueimaiTheme.colorForPowerZone(powerZone);
    final hrZone = _viewModel.currentHeartRateZone;
    final hrColor = QueimaiTheme.colorForHeartRateZone(hrZone);
    final isCompactMobile = constraints.maxHeight < 780;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                children: [
                  _ConnectionStatusRow(
                    bleManager: ble,
                    onTapConnect: () => _openConectar(context),
                    compact: isCompactMobile,
                  ),
                  SizedBox(height: isCompactMobile ? 10 : 12),
                  _PowerHeroCard(
                    powerW: _viewModel.currentPowerW,
                    avgPowerW: _viewModel.avgPowerW,
                    maxPowerW: _viewModel.maxPowerW,
                    ftpPercent: _viewModel.ftpPercent,
                    zoneLabel: powerZone == null
                        ? 'Sem potência'
                        : '${powerZone.code} · ${powerZone.label}',
                    zoneColor: powerColor,
                    autoPaused: _viewModel.isAutoPausedByZeroPower,
                    compact: isCompactMobile,
                  ),
                  SizedBox(height: isCompactMobile ? 10 : 12),
                  _CalorieHighlightCard(
                    kcal: _viewModel.totalKcal,
                    kj: _viewModel.totalKj,
                    compact: isCompactMobile,
                  ),
                  SizedBox(height: isCompactMobile ? 10 : 12),
                  Row(
                    children: [
                      Expanded(
                        child: NumeroGrande(
                          label: 'Cadência',
                          value: _viewModel.currentCadenceRpm
                              .round()
                              .toString(),
                          unit: 'rpm',
                          subtitle: 'Média ${_viewModel.avgCadenceRpm} rpm',
                          valueFontSize: isCompactMobile ? 30 : 34,
                          compact: isCompactMobile,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: NumeroGrande(
                          label: 'Batimento',
                          value:
                              _viewModel.currentHeartRateBpm?.toString() ??
                              '--',
                          unit: 'bpm',
                          accentColor: _viewModel.currentHeartRateBpm != null
                              ? hrColor
                              : null,
                          subtitle: hrZone != null
                              ? '${hrZone.code} · ${hrZone.label}'
                              : 'Cinta opcional',
                          valueFontSize: isCompactMobile ? 30 : 34,
                          compact: isCompactMobile,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: isCompactMobile ? 10 : 12),
                  Row(
                    children: [
                      Expanded(
                        child: NumeroGrande(
                          label: 'Velocidade',
                          value: _viewModel.currentSpeedKmh.toStringAsFixed(1),
                          unit: 'km/h',
                          valueFontSize: isCompactMobile ? 26 : 30,
                          compact: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: NumeroGrande(
                          label: 'Distância',
                          value: _viewModel.distanceKm.toStringAsFixed(2),
                          unit: 'km',
                          valueFontSize: isCompactMobile ? 26 : 30,
                          compact: true,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: isCompactMobile ? 10 : 12),
                  Row(
                    children: [
                      Expanded(
                        child: NumeroGrande(
                          label: 'Tempo ativo',
                          value: PedalandoViewModel.formatDuration(
                            _viewModel.activeSeconds,
                          ),
                          subtitle:
                              'Total ${PedalandoViewModel.formatDuration(_viewModel.elapsedSeconds)}',
                          valueFontSize: isCompactMobile ? 24 : 28,
                          compact: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: NumeroGrande(
                          label: 'Média / Máx',
                          value: '${_viewModel.avgPowerW}',
                          unit: 'W',
                          subtitle: 'Máx ${_viewModel.maxPowerW} W',
                          valueFontSize: isCompactMobile ? 24 : 28,
                          compact: true,
                        ),
                      ),
                    ],
                  ),
                  if (ble.ergEnabled) ...[
                    const SizedBox(height: 10),
                    _ErgLiveControlCard(
                      bleManager: ble,
                      compact: isCompactMobile,
                    ),
                  ] else if (ble.isSimulatorActive) ...[
                    const SizedBox(height: 10),
                    _SimulatorControlsCard(
                      bleManager: ble,
                      compact: isCompactMobile,
                    ),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                child: _RideActionBar(
                  state: _viewModel.sessionState,
                  onStartOrResume: _viewModel.startOrResume,
                  onPause: _viewModel.pause,
                  onFinish: () => _finishRide(context),
                  height: 52,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live compact control bar on the Route Map screen allowing instant 1-tap
/// switching between Altimetria (SIM) and Potência Fixa (ERG) with +/-10 W.
class _RouteLiveControlBar extends StatelessWidget {
  const _RouteLiveControlBar({
    required this.isErgMode,
    required this.manualErgTargetW,
    required this.difficultyScale,
    required this.onSelectElevation,
    required this.onSelectErg,
    required this.onCycleDifficulty,
    required this.onAdjustErg,
    this.compact = false,
  });

  final bool isErgMode;
  final int manualErgTargetW;
  final double difficultyScale;
  final VoidCallback onSelectElevation;
  final VoidCallback onSelectErg;
  final VoidCallback onCycleDifficulty;
  final ValueChanged<int> onAdjustErg;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scalePct = (difficultyScale * 100).round();

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 8,
        vertical: compact ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isErgMode
              ? QueimaiTheme.primary.withValues(alpha: 0.45)
              : QueimaiTheme.border,
        ),
      ),
      child: Row(
        children: [
          _InlineModePill(
            label: 'Altimetria',
            selected: !isErgMode,
            onTap: onSelectElevation,
          ),
          const SizedBox(width: 4),
          _InlineModePill(
            label: 'ERG',
            selected: isErgMode,
            onTap: onSelectErg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: isErgMode
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: 40,
                        child: HoldRepeatButton(
                          onStep: () => onAdjustErg(-10),
                          label: '-10',
                          height: 32,
                          fontSize: 11.5,
                          horizontalPadding: 2,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$manualErgTargetW W',
                            style: const TextStyle(
                              color: QueimaiTheme.primarySoft,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              fontFeatures: QueimaiTheme.tabularFigures,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 40,
                        child: HoldRepeatButton(
                          onStep: () => onAdjustErg(10),
                          label: '+10',
                          filled: true,
                          height: 32,
                          fontSize: 11.5,
                          horizontalPadding: 2,
                        ),
                      ),
                    ],
                  )
                : Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      onTap: onCycleDifficulty,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: QueimaiTheme.background,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: QueimaiTheme.border),
                        ),
                        child: Text(
                          'Subidas $scalePct%',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: QueimaiTheme.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _CombinedModeSwitchBar extends StatelessWidget {
  const _CombinedModeSwitchBar({
    required this.isWorkoutControl,
    this.isFreeMode = false,
    required this.difficultyScale,
    required this.onSelectWorkoutErg,
    required this.onSelectElevation,
    required this.onCycleDifficulty,
  });

  final bool isWorkoutControl;
  final bool isFreeMode;
  final double difficultyScale;
  final VoidCallback onSelectWorkoutErg;
  final VoidCallback onSelectElevation;
  final VoidCallback onCycleDifficulty;

  @override
  Widget build(BuildContext context) {
    final scalePct = (difficultyScale * 100).round();
    final isElevation = !isWorkoutControl && !isFreeMode;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isFreeMode
              ? QueimaiTheme.success.withValues(alpha: 0.45)
              : QueimaiTheme.border,
        ),
      ),
      child: Row(
        children: [
          _InlineModePill(
            label: 'Treino ERG',
            selected: isWorkoutControl,
            onTap: onSelectWorkoutErg,
          ),
          const SizedBox(width: 4),
          _InlineModePill(
            label: 'Altimetria',
            selected: isElevation,
            onTap: onSelectElevation,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: isFreeMode
                  ? const Text(
                      'Modo livre',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: QueimaiTheme.success,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    )
                  : isElevation
                      ? InkWell(
                          onTap: onCycleDifficulty,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Text(
                              'Subidas $scalePct%',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: QueimaiTheme.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        )
                      : const Text(
                          'Física real',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: QueimaiTheme.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineModePill extends StatelessWidget {
  const _InlineModePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? QueimaiTheme.primary.withValues(alpha: 0.22)
          : QueimaiTheme.background,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? QueimaiTheme.primary : QueimaiTheme.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? QueimaiTheme.textPrimary
                  : QueimaiTheme.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact ERG interval strip shown on top of the Route Map in portrait when
/// riding a combined Route + ERG Workout.
class _MiniWorkoutHudStrip extends StatelessWidget {
  const _MiniWorkoutHudStrip({
    required this.progress,
    required this.totalBlocks,
    required this.isWorkoutControl,
    this.isFreeMode = false,
    required this.onTapWorkout,
  });

  final WorkoutProgress progress;
  final int totalBlocks;
  final bool isWorkoutControl;
  final bool isFreeMode;
  final VoidCallback onTapWorkout;

  @override
  Widget build(BuildContext context) {
    final zoneColor = progress.finished && isFreeMode
        ? QueimaiTheme.success
        : QueimaiTheme.colorForPowerZone(progress.targetZone);
    final chipLabel = progress.finished && isFreeMode
        ? 'MODO LIVRE'
        : (isWorkoutControl ? 'ERG ${progress.targetWatts} W' : 'SIM');
    return Material(
      color: QueimaiTheme.surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTapWorkout,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: zoneColor.withValues(alpha: 0.55),
              width: 1.4,
            ),
          ),
          child: Row(
            children: [
              StatusChip(
                label: chipLabel,
                color: zoneColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      progress.finished
                          ? 'Treino concluído · Modo livre'
                          : progress.block.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      progress.targetCadenceRpm != null
                          ? 'Bloco ${progress.blockIndex + 1}/$totalBlocks · Alvo ${progress.targetCadenceRpm} rpm'
                          : 'Bloco ${progress.blockIndex + 1}/$totalBlocks',
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 10.5,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                PedalandoViewModel.formatDuration(
                  progress.blockRemainingSeconds,
                ),
                style: TextStyle(
                  color: zoneColor,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: QueimaiTheme.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroRouteMapCard extends StatelessWidget {
  const _HeroRouteMapCard({
    required this.route,
    required this.position,
    required this.loopRoute,
    required this.heartRateBpm,
    required this.activeSeconds,
    required this.kcal,
    required this.mapStyle,
    required this.cameraMode,
    required this.onChangeMapStyle,
    required this.onChangeCameraMode,
    this.onExpandMap,
    this.mapResetGeneration = 0,
    required this.compact,
  });

  final RouteTrack route;
  final RoutePosition position;
  final bool loopRoute;
  final int? heartRateBpm;
  final int activeSeconds;
  final double kcal;
  final LiveMapStyle mapStyle;
  final LiveMapCameraMode cameraMode;
  final ValueChanged<LiveMapStyle> onChangeMapStyle;
  final ValueChanged<LiveMapCameraMode> onChangeCameraMode;
  final VoidCallback? onExpandMap;
  final int mapResetGeneration;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final completedPct = (position.progress * 100.0).clamp(0.0, 100.0);
    final remainingPct = ((1.0 - position.progress) * 100.0).clamp(0.0, 100.0);
    final remainingKm = ((route.totalDistanceM - position.distanceM) / 1000.0)
        .clamp(0.0, 9999.0);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: QueimaiTheme.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: LiveRouteMapView(
                    key: ValueKey('card_map_$mapResetGeneration'),
                    route: route,
                    position: position,
                    loopRoute: loopRoute,
                    mapStyle: mapStyle,
                    cameraMode: cameraMode,
                    onChangeMapStyle: onChangeMapStyle,
                    onChangeCameraMode: onChangeCameraMode,
                    onExpandMap: onExpandMap,
                    compact: compact,
                  ),
                ),
                Positioned(
                  left: 10,
                  top: 10,
                  child: StatusChip(
                    label: loopRoute
                        ? 'Volta ${position.lapNumber} · ${completedPct.toStringAsFixed(0)}%'
                        : '${completedPct.toStringAsFixed(0)}% percorrido',
                    color: QueimaiTheme.primary,
                    icon: loopRoute
                        ? Icons.loop_rounded
                        : Icons.my_location_rounded,
                  ),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!compact) ...[
                        StatusChip(
                          label: '${kcal.round()} kcal',
                          color: QueimaiTheme.primarySoft,
                          icon: Icons.local_fire_department_rounded,
                        ),
                      ],
                      if (heartRateBpm != null) ...[
                        if (!compact) const SizedBox(width: 6),
                        StatusChip(
                          label: '$heartRateBpm bpm',
                          color: QueimaiTheme.danger,
                          icon: Icons.favorite_rounded,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              12,
              compact ? 6 : 8,
              12,
              compact ? 6 : 8,
            ),
            decoration: const BoxDecoration(
              color: QueimaiTheme.surfaceElevated,
              border: Border(top: BorderSide(color: QueimaiTheme.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        position.finished
                            ? 'Rota concluída!'
                            : '${(position.distanceM / 1000.0).toStringAsFixed(2)} / ${route.totalDistanceKm.toStringAsFixed(1)} km',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                    ),
                    Text(
                      PedalandoViewModel.formatDuration(activeSeconds),
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      position.finished
                          ? '100%'
                          : 'Faltam ${remainingPct.toStringAsFixed(0)}% (${remainingKm.toStringAsFixed(1)} km)',
                      style: const TextStyle(
                        color: QueimaiTheme.primarySoft,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: completedPct / 100.0,
                    minHeight: 4,
                    backgroundColor: const Color(0xFF282E3E),
                    color: QueimaiTheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkoutIntervalBanner extends StatelessWidget {
  const _WorkoutIntervalBanner({
    required this.workout,
    required this.progress,
    required this.zoneColor,
    required this.currentCadenceRpm,
    required this.nextBlock,
    required this.nextWatts,
    required this.compact,
  });

  final WorkoutPlan workout;
  final WorkoutProgress progress;
  final Color zoneColor;
  final double currentCadenceRpm;
  final WorkoutBlock? nextBlock;
  final int? nextWatts;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final targetCad = progress.targetCadenceRpm;
    final cadDiff = targetCad != null
        ? (currentCadenceRpm.round() - targetCad)
        : 0;
    final cadInRange = targetCad != null &&
        currentCadenceRpm > 0 &&
        cadDiff.abs() <= 5;
    final cadColor = targetCad == null
        ? QueimaiTheme.textSecondary
        : (cadInRange
              ? QueimaiTheme.success
              : (currentCadenceRpm > 0
                    ? QueimaiTheme.warning
                    : QueimaiTheme.primarySoft));
    final cadHint = targetCad == null
        ? ''
        : (currentCadenceRpm <= 0
              ? '$targetCad rpm'
              : (cadInRange
                    ? '$targetCad rpm ✓'
                    : (cadDiff < 0
                          ? '↑ $targetCad rpm'
                          : '↓ $targetCad rpm')));
    return Container(
      padding: EdgeInsets.all(compact ? 11 : 14),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: zoneColor.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  progress.finished
                      ? 'Treino concluído · Modo livre'
                      : progress.block.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 14.5 : 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (!progress.finished && targetCad != null) ...[
                StatusChip(
                  label: cadHint,
                  color: cadColor,
                  icon: Icons.speed_rounded,
                ),
                const SizedBox(width: 5),
              ],
              StatusChip(
                label: progress.finished
                    ? 'Modo livre'
                    : (targetCad != null && compact
                          ? progress.targetZone.code
                          : '${progress.targetZone.code} · ${progress.targetZone.label}'),
                color: progress.finished ? QueimaiTheme.success : zoneColor,
              ),
            ],
          ),
          SizedBox(height: compact ? 5 : 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    PedalandoViewModel.formatDuration(
                      progress.blockRemainingSeconds,
                    ),
                    style: TextStyle(
                      color: zoneColor,
                      fontSize: compact ? 40 : 50,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                      fontFeatures: QueimaiTheme.tabularFigures,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Bloco ${progress.blockIndex + 1}/${workout.blocks.length}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: QueimaiTheme.tabularFigures,
                    ),
                  ),
                  Text(
                    'Restam ${PedalandoViewModel.formatDuration(progress.totalRemainingSeconds)}',
                    style: const TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 11.5,
                      fontFeatures: QueimaiTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (nextBlock != null) ...[
            SizedBox(height: compact ? 4 : 6),
            Text(
              'Próximo: ${nextBlock!.label} · $nextWatts W (${PedalandoViewModel.formatDuration(nextBlock!.durationSeconds)})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: QueimaiTheme.textSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                fontFeatures: QueimaiTheme.tabularFigures,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WorkoutBiasSkipRow extends StatelessWidget {
  const _WorkoutBiasSkipRow({
    required this.biasPct,
    required this.finished,
    required this.onDecreaseBias,
    required this.onIncreaseBias,
    required this.onSkipBlock,
    this.height = 42,
  });

  final int biasPct;
  final bool finished;
  final VoidCallback onDecreaseBias;
  final VoidCallback onIncreaseBias;
  final VoidCallback onSkipBlock;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: onDecreaseBias,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, height),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: const FittedBox(fit: BoxFit.scaleDown, child: Text('-5%')),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: QueimaiTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: QueimaiTheme.border),
          ),
          child: Text(
            '$biasPct%',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: OutlinedButton(
            onPressed: onIncreaseBias,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, height),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: const FittedBox(fit: BoxFit.scaleDown, child: Text('+5%')),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: OutlinedButton.icon(
            onPressed: finished ? null : onSkipBlock,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, height),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            icon: const Icon(Icons.skip_next_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Pular bloco'),
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactHeroMetricTile extends StatelessWidget {
  const _CompactHeroMetricTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.subtitle,
    required this.accentColor,
    this.valueFontSize = 40,
  });

  final String label;
  final String value;
  final String unit;
  final String subtitle;
  final Color accentColor;
  final double valueFontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: accentColor,
                      fontSize: valueFontSize,
                      fontWeight: FontWeight.w900,
                      height: 0.95,
                      fontFeatures: QueimaiTheme.tabularFigures,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: const TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitcherTab {
  const _SwitcherTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _RidePageSwitcher extends StatelessWidget {
  const _RidePageSwitcher({
    required this.tabs,
    required this.currentIndex,
    required this.onSelect,
  });

  final List<_SwitcherTab> tabs;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: _SwitcherPill(
                label: tabs[i].label,
                icon: tabs[i].icon,
                selected: currentIndex == i,
                onTap: () => onSelect(i),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SwitcherPill extends StatelessWidget {
  const _SwitcherPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? QueimaiTheme.primary.withValues(alpha: 0.2)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected
                    ? QueimaiTheme.primarySoft
                    : QueimaiTheme.textSecondary,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? QueimaiTheme.textPrimary
                        : QueimaiTheme.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactMetricChip extends StatelessWidget {
  const _CompactMetricChip({
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: accentColor != null
              ? accentColor!.withValues(alpha: 0.45)
              : QueimaiTheme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: accentColor ?? QueimaiTheme.textPrimary,
                fontSize: 15.5,
                fontWeight: FontWeight.w900,
                fontFeatures: QueimaiTheme.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConnectionStatusRow extends StatelessWidget {
  const _ConnectionStatusRow({
    required this.bleManager,
    required this.onTapConnect,
    this.compact = false,
  });

  final BleManager bleManager;
  final VoidCallback onTapConnect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon, protocolTag) = switch (bleManager.trainerStatus) {
      BleConnectionStatus.connected when bleManager.isAntActive => (
        bleManager.connectedTrainerName ?? 'Rolo ANT+ conectado',
        const Color(0xFF38BDF8),
        Icons.settings_input_antenna_rounded,
        'ANT+',
      ),
      BleConnectionStatus.connected when bleManager.isSimulatorActive => (
        bleManager.connectedTrainerName ?? 'Simulador ativo',
        QueimaiTheme.primary,
        Icons.bolt_rounded,
        'SIM',
      ),
      BleConnectionStatus.connected => (
        bleManager.connectedTrainerName ?? 'Rolo conectado',
        QueimaiTheme.success,
        Icons.bluetooth_connected_rounded,
        'BLE',
      ),
      BleConnectionStatus.reconnecting => (
        'Reconectando ao rolo... (dados preservados)',
        QueimaiTheme.warning,
        Icons.sync_rounded,
        null,
      ),
      BleConnectionStatus.connecting => (
        'Conectando ao rolo...',
        QueimaiTheme.warning,
        Icons.bluetooth_searching_rounded,
        null,
      ),
      BleConnectionStatus.disconnected => (
        'Sem rolo conectado — toque para conectar',
        QueimaiTheme.textSecondary,
        Icons.settings_rounded,
        null,
      ),
    };

    return InkWell(
      onTap: onTapConnect,
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: compact ? 7 : 9,
        ),
        decoration: BoxDecoration(
          color: QueimaiTheme.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ),
            if (protocolTag != null) ...[
              const SizedBox(width: 6),
              StatusChip(label: protocolTag, color: color),
            ],
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: QueimaiTheme.textSecondary,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class _PowerHeroCard extends StatelessWidget {
  const _PowerHeroCard({
    required this.powerW,
    required this.avgPowerW,
    required this.maxPowerW,
    required this.ftpPercent,
    required this.zoneLabel,
    required this.zoneColor,
    required this.autoPaused,
    this.compact = false,
    this.largeTablet = false,
  });

  final int powerW;
  final int avgPowerW;
  final int maxPowerW;
  final int ftpPercent;
  final String zoneLabel;
  final Color zoneColor;
  final bool autoPaused;
  final bool compact;
  final bool largeTablet;

  @override
  Widget build(BuildContext context) {
    final fontSize = largeTablet ? 80.0 : (compact ? 56.0 : 66.0);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: EdgeInsets.all(compact ? 14 : (largeTablet ? 22 : 17)),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: zoneColor.withValues(alpha: 0.55), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'POTÊNCIA',
                style: TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: StatusChip(label: zoneLabel, color: zoneColor),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '$powerW',
                          style: TextStyle(
                            color: powerW > 0
                                ? zoneColor
                                : QueimaiTheme.textPrimary,
                            fontSize: fontSize,
                            fontWeight: FontWeight.w900,
                            height: 0.95,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'W',
                      style: TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: compact ? 22 : 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$ftpPercent% FTP',
                style: TextStyle(
                  color: zoneColor,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          Text(
            autoPaused
                ? 'Pedal parado (auto-pausa)'
                : 'Média $avgPowerW W · Máx $maxPowerW W',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _CalorieHighlightCard extends StatelessWidget {
  const _CalorieHighlightCard({
    required this.kcal,
    required this.kj,
    this.compact = false,
  });

  final double kcal;
  final double kj;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 16,
        vertical: compact ? 10 : 13,
      ),
      decoration: BoxDecoration(
        color: QueimaiTheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: QueimaiTheme.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            color: QueimaiTheme.primary,
            size: compact ? 26 : 32,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CALORIAS QUEIMADAS',
                  style: TextStyle(
                    color: QueimaiTheme.primarySoft,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 1),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          kcal.toStringAsFixed(1),
                          style: TextStyle(
                            color: QueimaiTheme.textPrimary,
                            fontSize: compact ? 26 : 32,
                            fontWeight: FontWeight.w900,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'kcal',
                      style: TextStyle(
                        color: QueimaiTheme.primarySoft,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${kj.toStringAsFixed(1)} kJ',
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErgLiveControlCard extends StatelessWidget {
  const _ErgLiveControlCard({
    required this.bleManager,
    this.compact = false,
  });

  final BleManager bleManager;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: QueimaiTheme.primary.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const StatusChip(
                label: 'ERG',
                color: QueimaiTheme.primary,
                icon: Icons.tune_rounded,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alvo ${bleManager.ergTargetPowerW} W',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                    if (bleManager.ergStatusMessage != null)
                      Text(
                        bleManager.ergStatusMessage!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: QueimaiTheme.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 10 : 12),
          Row(
            children: [
              Expanded(
                child: HoldRepeatButton(
                  onStep: () => bleManager.adjustErgTargetPower(-10),
                  icon: Icons.remove_rounded,
                  label: '10 W',
                  filled: false,
                  height: compact ? 46 : 52,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: HoldRepeatButton(
                  onStep: () => bleManager.adjustErgTargetPower(10),
                  icon: Icons.add_rounded,
                  label: '10 W',
                  filled: true,
                  height: compact ? 46 : 52,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SimulatorControlsCard extends StatelessWidget {
  const _SimulatorControlsCard({
    required this.bleManager,
    this.compact = false,
  });

  final BleManager bleManager;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: compact ? 6 : 8,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.bolt_rounded,
              color: QueimaiTheme.primary,
              size: 19,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Simulador: ${bleManager.simulatorBasePowerW} W base',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ),
            IconButton.outlined(
              visualDensity: compact ? VisualDensity.compact : null,
              onPressed: () => bleManager.adjustSimulatorPower(-25),
              icon: const Icon(Icons.remove_rounded, size: 18),
              tooltip: '-25 W',
            ),
            const SizedBox(width: 6),
            IconButton.outlined(
              visualDensity: compact ? VisualDensity.compact : null,
              onPressed: () => bleManager.adjustSimulatorPower(25),
              icon: const Icon(Icons.add_rounded, size: 18),
              tooltip: '+25 W',
            ),
          ],
        ),
      ),
    );
  }
}

class _RideActionBar extends StatelessWidget {
  const _RideActionBar({
    required this.state,
    required this.onStartOrResume,
    required this.onPause,
    required this.onFinish,
    this.height = 52,
  });

  final RideSessionState state;
  final VoidCallback onStartOrResume;
  final VoidCallback onPause;
  final VoidCallback onFinish;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isRiding = state == RideSessionState.riding;

    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: isRiding ? onPause : onStartOrResume,
            style: FilledButton.styleFrom(
              minimumSize: Size(0, height),
            ),
            icon: Icon(
              isRiding ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
            label: Text(
              switch (state) {
                RideSessionState.idle => 'Iniciar treino',
                RideSessionState.riding => 'Pausar',
                RideSessionState.paused => 'Retomar',
              },
            ),
          ),
        ),
        if (state != RideSessionState.idle) ...[
          const SizedBox(width: 10),
          Expanded(
            child: HoldToConfirmButton(
              onConfirmed: onFinish,
              label: 'Finalizar',
              holdingLabel: 'Segurando...',
              quickTapHint: 'Segure 2s',
              icon: Icons.flag_rounded,
              holdDuration: const Duration(seconds: 2),
              height: height,
            ),
          ),
        ],
      ],
    );
  }
}

/// Centered floating telemetry HUD shown over the fullscreen map.
/// Displays Power, Grade, Calories, Speed, Cadence, Heart Rate, Time, and
/// live route progress without blocking the central map area.
class _FullscreenTelemetryHud extends StatelessWidget {
  const _FullscreenTelemetryHud({
    required this.route,
    required this.position,
    required this.loopRoute,
    required this.powerW,
    required this.ftpPercent,
    required this.powerColor,
    required this.gradePercent,
    required this.gradeColor,
    required this.kcal,
    required this.speedKmh,
    required this.cadenceRpm,
    required this.heartRateBpm,
    required this.heartRateColor,
    required this.activeSeconds,
    required this.isWide,
    required this.compact,
    required this.onOpenSettings,
  });

  final RouteTrack route;
  final RoutePosition position;
  final bool loopRoute;
  final int powerW;
  final int ftpPercent;
  final Color powerColor;
  final double gradePercent;
  final Color gradeColor;
  final double kcal;
  final double speedKmh;
  final int cadenceRpm;
  final int? heartRateBpm;
  final Color? heartRateColor;
  final int activeSeconds;
  final bool isWide;
  final bool compact;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final completedPct = (position.progress * 100.0).clamp(0.0, 100.0);
    final remainingKm = ((route.totalDistanceM - position.distanceM) / 1000.0)
        .clamp(0.0, 9999.0);

    final powerTile = _FloatingHudMetric(
      label: 'POTÊNCIA',
      value: '$powerW',
      unit: 'W',
      accentColor: powerColor,
      compact: compact,
    );
    final gradeTile = _FloatingHudMetric(
      label: 'INCLIN.',
      value: '${gradePercent >= 0 ? '+' : ''}${gradePercent.toStringAsFixed(1)}',
      unit: '%',
      accentColor: gradeColor,
      compact: compact,
    );
    final kcalTile = _FloatingHudMetric(
      label: 'CALORIAS',
      value: '${kcal.round()}',
      unit: 'kcal',
      accentColor: QueimaiTheme.primarySoft,
      compact: compact,
    );
    final speedTile = _FloatingHudMetric(
      label: 'VELOC.',
      value: speedKmh.toStringAsFixed(1),
      unit: 'km/h',
      compact: compact,
    );
    final cadenceTile = _FloatingHudMetric(
      label: 'CADÊNCIA',
      value: '$cadenceRpm',
      unit: 'rpm',
      compact: compact,
    );
    final hrTile = _FloatingHudMetric(
      label: 'BATIMENTO',
      value: heartRateBpm?.toString() ?? '--',
      unit: 'bpm',
      accentColor: heartRateColor,
      compact: compact,
    );
    final timeTile = _FloatingHudMetric(
      label: 'TEMPO',
      value: PedalandoViewModel.formatDuration(activeSeconds),
      compact: compact,
    );

    return Container(
      padding: EdgeInsets.fromLTRB(
        10,
        compact ? 6 : 8,
        10,
        compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: QueimaiTheme.background.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.42),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header strip: Route progress + % FTP + Settings shortcut
          Row(
            children: [
              StatusChip(
                label: loopRoute
                    ? 'Volta ${position.lapNumber} · ${completedPct.toStringAsFixed(0)}%'
                    : '${completedPct.toStringAsFixed(0)}%',
                color: QueimaiTheme.primary,
                icon: loopRoute
                    ? Icons.loop_rounded
                    : Icons.my_location_rounded,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  position.finished
                      ? '${route.name} · Concluída!'
                      : '${(position.distanceM / 1000.0).toStringAsFixed(2)} / ${route.totalDistanceKm.toStringAsFixed(1)} km · Faltam ${remainingKm.toStringAsFixed(1)} km · $ftpPercent% FTP',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: 'Configurações e sensores',
                child: InkWell(
                  onTap: onOpenSettings,
                  borderRadius: BorderRadius.circular(999),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.settings_rounded,
                      size: 16,
                      color: QueimaiTheme.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 5 : 7),
          if (isWide)
            Row(
              children: [
                Expanded(child: powerTile),
                const _HudVerticalDivider(),
                Expanded(child: gradeTile),
                const _HudVerticalDivider(),
                Expanded(child: kcalTile),
                const _HudVerticalDivider(),
                Expanded(child: speedTile),
                const _HudVerticalDivider(),
                Expanded(child: cadenceTile),
                const _HudVerticalDivider(),
                Expanded(child: hrTile),
                const _HudVerticalDivider(),
                Expanded(child: timeTile),
              ],
            )
          else ...[
            Row(
              children: [
                Expanded(child: powerTile),
                const _HudVerticalDivider(),
                Expanded(child: gradeTile),
                const _HudVerticalDivider(),
                Expanded(child: speedTile),
                const _HudVerticalDivider(),
                Expanded(child: cadenceTile),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Divider(
                height: 1,
                color: Colors.white.withValues(alpha: 0.09),
              ),
            ),
            Row(
              children: [
                Expanded(child: kcalTile),
                const _HudVerticalDivider(),
                Expanded(child: hrTile),
                const _HudVerticalDivider(),
                Expanded(child: timeTile),
              ],
            ),
          ],
          SizedBox(height: compact ? 5 : 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: completedPct / 100.0,
              minHeight: 3,
              backgroundColor: const Color(0xFF282E3E),
              color: QueimaiTheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingHudMetric extends StatelessWidget {
  const _FloatingHudMetric({
    required this.label,
    required this.value,
    this.unit,
    this.accentColor,
    required this.compact,
  });

  final String label;
  final String value;
  final String? unit;
  final Color? accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: QueimaiTheme.textSecondary,
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: accentColor ?? QueimaiTheme.textPrimary,
                  fontSize: compact ? 15 : 17.5,
                  fontWeight: FontWeight.w900,
                  height: 1.05,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 2),
                Text(
                  unit!,
                  style: const TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _HudVerticalDivider extends StatelessWidget {
  const _HudVerticalDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 24,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: Colors.white.withValues(alpha: 0.1),
    );
  }
}

/// Floating structured workout HUD rendered over the fullscreen map when
/// riding a combined Route + ERG Workout.
class _FullscreenWorkoutHud extends StatelessWidget {
  const _FullscreenWorkoutHud({
    required this.workout,
    required this.progress,
    required this.ftpW,
    required this.biasScale,
    required this.biasPct,
    required this.currentCadenceRpm,
    required this.nextBlock,
    required this.nextWatts,
    required this.isWorkoutControl,
    this.isFreeMode = false,
    required this.difficultyScale,
    required this.isWide,
    required this.compact,
    required this.onSelectWorkoutErg,
    required this.onSelectElevation,
    required this.onCycleDifficulty,
    required this.onDecreaseBias,
    required this.onIncreaseBias,
    required this.onSkipBlock,
  });

  final WorkoutPlan workout;
  final WorkoutProgress progress;
  final int ftpW;
  final double biasScale;
  final int biasPct;
  final double currentCadenceRpm;
  final WorkoutBlock? nextBlock;
  final int? nextWatts;
  final bool isWorkoutControl;
  final bool isFreeMode;
  final double difficultyScale;
  final bool isWide;
  final bool compact;
  final VoidCallback onSelectWorkoutErg;
  final VoidCallback onSelectElevation;
  final VoidCallback onCycleDifficulty;
  final VoidCallback onDecreaseBias;
  final VoidCallback onIncreaseBias;
  final VoidCallback onSkipBlock;

  @override
  Widget build(BuildContext context) {
    final accentColor = progress.finished && isFreeMode
        ? QueimaiTheme.success
        : QueimaiTheme.colorForPowerZone(progress.targetZone);
    final chipLabel = progress.finished && isFreeMode
        ? 'MODO LIVRE'
        : (isWorkoutControl
              ? 'ERG ${progress.targetWatts} W'
              : 'Alvo ${progress.targetWatts} W');
    final targetCad = progress.targetCadenceRpm;
    final cadDiff = targetCad != null
        ? (currentCadenceRpm.round() - targetCad)
        : 0;
    final cadInRange = targetCad != null &&
        currentCadenceRpm > 0 &&
        cadDiff.abs() <= 5;
    final cadColor = targetCad == null
        ? QueimaiTheme.textSecondary
        : (cadInRange
              ? QueimaiTheme.success
              : (currentCadenceRpm > 0
                    ? QueimaiTheme.warning
                    : QueimaiTheme.primarySoft));
    final cadHint = targetCad == null
        ? ''
        : (currentCadenceRpm <= 0
              ? '$targetCad rpm'
              : (cadInRange
                    ? '$targetCad rpm ✓'
                    : (cadDiff < 0 ? '↑ $targetCad rpm' : '↓ $targetCad rpm')));

    return Container(
      padding: EdgeInsets.fromLTRB(
        10,
        compact ? 6 : 8,
        10,
        compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: QueimaiTheme.background.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.55),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.42),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StatusChip(
                label: chipLabel,
                color: accentColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      progress.finished
                          ? 'Treino concluído · Modo livre'
                          : progress.block.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 12.5 : 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      progress.finished
                          ? 'ERG liberado — continue pedalando livremente'
                          : 'Bloco ${progress.blockIndex + 1}/${workout.blocks.length} · Restam ${PedalandoViewModel.formatDuration(progress.totalRemainingSeconds)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              if (!progress.finished && targetCad != null) ...[
                const SizedBox(width: 6),
                StatusChip(
                  label: cadHint,
                  color: cadColor,
                  icon: Icons.speed_rounded,
                ),
              ],
              const SizedBox(width: 8),
              Text(
                PedalandoViewModel.formatDuration(
                  progress.blockRemainingSeconds,
                ),
                style: TextStyle(
                  color: accentColor,
                  fontSize: compact ? 22 : 26,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 4 : 6),
          SizedBox(
            height: compact ? 28 : 42,
            child: WorkoutChartCanvas(
              workout: workout,
              ftpW: ftpW,
              elapsedSeconds: progress.elapsedSeconds,
              biasScale: biasScale,
            ),
          ),
          if (nextBlock != null && !compact) ...[
            const SizedBox(height: 4),
            Text(
              'Próximo: ${nextBlock!.label} · $nextWatts W (${PedalandoViewModel.formatDuration(nextBlock!.durationSeconds)})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: QueimaiTheme.textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                fontFeatures: QueimaiTheme.tabularFigures,
              ),
            ),
          ],
          SizedBox(height: compact ? 5 : 6),
          if (isWide)
            Row(
              children: [
                Expanded(
                  flex: 48,
                  child: _CombinedModeSwitchBar(
                    isWorkoutControl: isWorkoutControl,
                    isFreeMode: isFreeMode,
                    difficultyScale: difficultyScale,
                    onSelectWorkoutErg: onSelectWorkoutErg,
                    onSelectElevation: onSelectElevation,
                    onCycleDifficulty: onCycleDifficulty,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 52,
                  child: _WorkoutBiasSkipRow(
                    biasPct: biasPct,
                    finished: progress.finished,
                    onDecreaseBias: onDecreaseBias,
                    onIncreaseBias: onIncreaseBias,
                    onSkipBlock: onSkipBlock,
                    height: compact ? 32 : 36,
                  ),
                ),
              ],
            )
          else ...[
            _CombinedModeSwitchBar(
              isWorkoutControl: isWorkoutControl,
              isFreeMode: isFreeMode,
              difficultyScale: difficultyScale,
              onSelectWorkoutErg: onSelectWorkoutErg,
              onSelectElevation: onSelectElevation,
              onCycleDifficulty: onCycleDifficulty,
            ),
            const SizedBox(height: 5),
            _WorkoutBiasSkipRow(
              biasPct: biasPct,
              finished: progress.finished,
              onDecreaseBias: onDecreaseBias,
              onIncreaseBias: onIncreaseBias,
              onSkipBlock: onSkipBlock,
              height: compact ? 32 : 36,
            ),
          ],
        ],
      ),
    );
  }
}
