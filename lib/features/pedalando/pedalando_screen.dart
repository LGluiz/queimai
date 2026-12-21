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
import 'package:queimai/widgets/numero_grande.dart';
import 'package:queimai/widgets/route_elevation_canvas.dart';
import 'package:queimai/widgets/route_map_canvas.dart';
import 'package:queimai/widgets/status_chip.dart';
import 'package:queimai/widgets/workout_chart_canvas.dart';

/// Main live cycling computer screen.
///
/// Adapts layout dynamically to screen orientation & size:
/// - **Portrait / mobile**: space-optimized layout with richer vertical telemetry,
///   larger map / workout chart, and pinned ride controls. When riding a route or
///   workout, provides a 2-page [PageView] (`Mapa`/`Treino` + full `Dados`).
/// - **Landscape / tablet**: uses full horizontal width as a unified side-by-side
///   cycling cockpit (route map or workout chart on the left, full live telemetry
///   + ride controls on the right — no tab switching required).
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
  });

  final BleManager bleManager;
  final TreinoHistoryStore historyStore;
  final PerfilStore? perfilStore;
  final RouteTrack? activeRoute;
  final WorkoutPlan? activeWorkout;
  final double gradeDifficultyScale;
  final bool loopRoute;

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
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _openConectar(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConectarScreen(bleManager: widget.bleManager),
      ),
    );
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
    final hasDualPages = hasRoute || hasWorkout;
    final screenSize = MediaQuery.sizeOf(context);
    final isShortLandscape =
        screenSize.width > screenSize.height && screenSize.height < 500;

    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final isLocked = _viewModel.sessionState != RideSessionState.idle;
        final titleText = hasRoute
            ? _viewModel.activeRoute!.name
            : (hasWorkout ? _viewModel.activeWorkout!.name : 'Pedalando');

        return PopScope(
          canPop: !isLocked,
          child: Scaffold(
            appBar: AppBar(
              toolbarHeight: isShortLandscape ? 42 : 52,
              automaticallyImplyLeading: !isLocked,
              title: Text(
                titleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isShortLandscape ? 16 : 19,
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
            body: LayoutBuilder(
              builder: (context, constraints) {
                final isWideLandscape =
                    constraints.maxWidth >= 700 &&
                    constraints.maxWidth > constraints.maxHeight;

                if (isWideLandscape) {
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
                if (!hasDualPages) {
                  return _buildPortraitMetricsPage(context, constraints);
                }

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
                                firstLabel:
                                    hasRoute ? 'Mapa da rota' : 'Treino (ERG)',
                                firstIcon: hasRoute
                                    ? Icons.route_rounded
                                    : Icons.bar_chart_rounded,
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
                          if (hasRoute)
                            _buildPortraitRouteMapPage(context)
                          else
                            _buildPortraitWorkoutPage(context),
                          _buildPortraitMetricsPage(context, constraints),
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

  // ---------------------------------------------------------------------------
  // LANDSCAPE / TABLET DASHBOARDS (Full-width side-by-side cockpit)
  // ---------------------------------------------------------------------------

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
    final grade = _viewModel.currentRouteGradePercent;
    final gradeColor = _gradeColor(grade);
    final isCompactHeight = constraints.maxHeight < 500;
    final ble = _viewModel.bleManager;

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
              // Right 40%: Live telemetry + ride controls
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
                            if (!isCompactHeight) ...[
                              _ConnectionStatusRow(
                                bleManager: ble,
                                onTapConnect: () => _openConectar(context),
                                compact: true,
                              ),
                              const SizedBox(height: 10),
                            ],
                            // Hero row: Power + Grade
                            Row(
                              children: [
                                Expanded(
                                  flex: 58,
                                  child: _CompactHeroMetricTile(
                                    label: 'POTÊNCIA',
                                    value: '${_viewModel.currentPowerW}',
                                    unit: 'W',
                                    subtitle:
                                        '${_viewModel.ftpPercent}% FTP · Méd ${_viewModel.avgPowerW} W',
                                    accentColor: powerColor,
                                    valueFontSize: isCompactHeight ? 36 : 46,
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
                                    subtitle:
                                        'Escala ${(_viewModel.gradeDifficultyScale * 100).round()}%',
                                    accentColor: gradeColor,
                                    valueFontSize: isCompactHeight ? 32 : 40,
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
                            if (ble.isSimulatorActive) ...[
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
              // Left 58%: Interval banner + Huge Workout Chart + Bias/Skip controls
              Expanded(
                flex: 58,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WorkoutIntervalBanner(
                      workout: workout,
                      progress: progress,
                      zoneColor: zoneColor,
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
              // Right 42%: Live ERG & cycling telemetry + Action bar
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
                                    label: 'ALVO ERG',
                                    value: '${progress.targetWatts}',
                                    unit: 'W',
                                    subtitle: progress.targetZone.code,
                                    accentColor: zoneColor,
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
              // Left 48%: Connection + Power Hero + Calories + ERG/Simulator controls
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
              // Right 52%: 2x3 telemetry grid + pinned Action Bar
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
  // PORTRAIT / MOBILE PAGES (Space-optimized vertical layouts)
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
              // 4-up compact live telemetry strip (adds Calories right in portrait!)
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
                      label: 'ALVO ERG',
                      value: '${progress.targetWatts} W',
                      accentColor: zoneColor,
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
              // Compact current interval hero card
              _WorkoutIntervalBanner(
                workout: workout,
                progress: progress,
                zoneColor: zoneColor,
                nextBlock: nextBlock,
                nextWatts: nextWatts,
                compact: true,
              ),
              const SizedBox(height: 8),
              // Expanded hero workout interval bar chart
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
    final grade = _viewModel.currentRouteGradePercent;
    final gradeColor = _gradeColor(grade);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compact 4-metric top telemetry bar (Power, Grade, Speed, Cadence)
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
              const SizedBox(height: 8),
              // Expanded hero map with integrated progress + time + kcal HUD
              Expanded(
                child: _HeroRouteMapCard(
                  route: route,
                  position: pos,
                  loopRoute: _viewModel.loopRoute,
                  heartRateBpm: _viewModel.currentHeartRateBpm,
                  activeSeconds: _viewModel.activeSeconds,
                  kcal: _viewModel.totalKcal,
                  compact: false,
                ),
              ),
              const SizedBox(height: 8),
              // Live elevation profile strip
              Container(
                height: 54,
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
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
            // Pinned ride action bar so Start / Pause / Finish are always 1 tap away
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

/// Full hero map card with integrated top status chips and bottom progress HUD
/// so the map maximizes usable vertical/horizontal area.
class _HeroRouteMapCard extends StatelessWidget {
  const _HeroRouteMapCard({
    required this.route,
    required this.position,
    required this.loopRoute,
    required this.heartRateBpm,
    required this.activeSeconds,
    required this.kcal,
    required this.compact,
  });

  final RouteTrack route;
  final RoutePosition position;
  final bool loopRoute;
  final int? heartRateBpm;
  final int activeSeconds;
  final double kcal;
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
                  child: RouteMapCanvas(
                    route: route,
                    position: position,
                    padding: compact ? 16 : 20,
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
          // Sleek integrated progress + distance + time strip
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
    required this.nextBlock,
    required this.nextWatts,
    required this.compact,
  });

  final WorkoutPlan workout;
  final WorkoutProgress progress;
  final Color zoneColor;
  final WorkoutBlock? nextBlock;
  final int? nextWatts;
  final bool compact;

  @override
  Widget build(BuildContext context) {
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
                      ? 'Treino concluído!'
                      : progress.block.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 14.5 : 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                label:
                    '${progress.targetZone.code} · ${progress.targetZone.label}',
                color: zoneColor,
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
                      fontSize: compact ? 42 : 50,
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

class _RidePageSwitcher extends StatelessWidget {
  const _RidePageSwitcher({
    required this.firstLabel,
    required this.firstIcon,
    required this.currentIndex,
    required this.onSelect,
  });

  final String firstLabel;
  final IconData firstIcon;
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
          Expanded(
            child: _SwitcherPill(
              label: firstLabel,
              icon: firstIcon,
              selected: currentIndex == 0,
              onTap: () => onSelect(0),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SwitcherPill(
              label: 'Dados',
              icon: Icons.speed_rounded,
              selected: currentIndex == 1,
              onTap: () => onSelect(1),
            ),
          ),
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
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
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
              const SizedBox(width: 6),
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
