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
/// When simulating a route ([activeRoute]) or executing a structured ERG
/// workout ([activeWorkout]), displays a horizontal [PageView] where Page 1
/// focuses on the route map / workout interval chart and Page 2 shows full
/// cycling computer telemetry.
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

  @override
  Widget build(BuildContext context) {
    final hasRoute = _viewModel.hasActiveRoute;
    final hasWorkout = _viewModel.hasActiveWorkout;
    final hasDualPages = hasRoute || hasWorkout;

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
              automaticallyImplyLeading: !isLocked,
              title: Text(
                titleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              actions: [
                IconButton(
                  tooltip: 'Configurações e sensores',
                  onPressed: () => _openConectar(context),
                  icon: const Icon(Icons.settings_rounded),
                ),
              ],
            ),
            body: !hasDualPages
                ? _buildMetricsPage(context)
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 720),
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
                              _buildRouteMapPage(context)
                            else
                              _buildWorkoutPage(context),
                            _buildMetricsPage(context),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _buildWorkoutPage(BuildContext context) {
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
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compact live telemetry strip
              Row(
                children: [
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'ATUAL',
                      value: '${_viewModel.currentPowerW} W',
                      accentColor: powerColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'ALVO ERG',
                      value: '${progress.targetWatts} W',
                      accentColor: zoneColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'CADÊNCIA',
                      value: '${_viewModel.currentCadenceRpm.round()} rpm',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Current interval hero card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: QueimaiTheme.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: zoneColor.withValues(alpha: 0.55),
                    width: 1.6,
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
                            style: const TextStyle(
                              fontSize: 16,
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
                    const SizedBox(height: 8),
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
                                fontSize: 54,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                                fontFeatures: QueimaiTheme.tabularFigures,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Bloco ${progress.blockIndex + 1}/${workout.blocks.length}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                fontFeatures: QueimaiTheme.tabularFigures,
                              ),
                            ),
                            Text(
                              'Restam ${PedalandoViewModel.formatDuration(progress.totalRemainingSeconds)}',
                              style: const TextStyle(
                                color: QueimaiTheme.textSecondary,
                                fontSize: 12,
                                fontFeatures: QueimaiTheme.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (nextBlock != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Próximo: ${nextBlock.label} · $nextWatts W (${PedalandoViewModel.formatDuration(nextBlock.durationSeconds)})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: QueimaiTheme.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Hero workout interval bar chart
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
              const SizedBox(height: 10),
              // Intensity bias & skip block strip
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _viewModel.adjustWorkoutBias(-0.05),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('-5%'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    height: 44,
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
                      onPressed: () => _viewModel.adjustWorkoutBias(0.05),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('+5%'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: progress.finished
                          ? null
                          : _viewModel.skipWorkoutBlock,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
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
              ),
              const SizedBox(height: 12),
              _RideActionBar(
                state: _viewModel.sessionState,
                onStartOrResume: _viewModel.startOrResume,
                onPause: _viewModel.pause,
                onFinish: () => _finishRide(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRouteMapPage(BuildContext context) {
    final route = _viewModel.activeRoute!;
    final pos = _viewModel.routePosition ?? route.positionAt(0);
    final powerZone = _viewModel.currentPowerZone;
    final powerColor = QueimaiTheme.colorForPowerZone(powerZone);
    final grade = _viewModel.currentRouteGradePercent;
    final remainingPct = ((1.0 - pos.progress) * 100.0).clamp(0.0, 100.0);
    final completedPct = (pos.progress * 100.0).clamp(0.0, 100.0);
    final remainingKm =
        ((route.totalDistanceM - pos.distanceM) / 1000.0).clamp(0.0, 9999.0);

    final gradeColor = grade >= 4.0
        ? QueimaiTheme.danger
        : (grade >= 1.5
              ? QueimaiTheme.warning
              : (grade <= -1.5 ? const Color(0xFF38BDF8) : QueimaiTheme.success));

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compact top telemetry bar
              Row(
                children: [
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'POTÊNCIA',
                      value: '${_viewModel.currentPowerW} W',
                      accentColor: powerColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'INCLINAÇÃO',
                      value:
                          '${grade >= 0 ? '+' : ''}${grade.toStringAsFixed(1)}%',
                      accentColor: gradeColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CompactMetricChip(
                      label: 'VELOCIDADE',
                      value:
                          '${_viewModel.currentSpeedKmh.toStringAsFixed(1)} km/h',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Progress & position bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: QueimaiTheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: QueimaiTheme.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pos.finished
                                ? 'Rota concluída!'
                                : '${(pos.distanceM / 1000.0).toStringAsFixed(2)} / ${route.totalDistanceKm.toStringAsFixed(1)} km',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              fontFeatures: QueimaiTheme.tabularFigures,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          pos.finished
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
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: completedPct / 100.0,
                        minHeight: 5,
                        backgroundColor: const Color(0xFF282E3E),
                        color: QueimaiTheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Hero virtual GPS route map (gray -> fills with color as you ride!)
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: QueimaiTheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: QueimaiTheme.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RouteMapCanvas(
                          route: route,
                          position: pos,
                          padding: 26,
                        ),
                      ),
                      Positioned(
                        left: 12,
                        top: 12,
                        child: StatusChip(
                          label: _viewModel.loopRoute
                              ? 'Volta ${pos.lapNumber} · ${completedPct.toStringAsFixed(0)}%'
                              : '${completedPct.toStringAsFixed(0)}% percorrido',
                          color: QueimaiTheme.primary,
                          icon: _viewModel.loopRoute
                              ? Icons.loop_rounded
                              : Icons.my_location_rounded,
                        ),
                      ),
                      if (_viewModel.currentHeartRateBpm != null)
                        Positioned(
                          right: 12,
                          top: 12,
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
              const SizedBox(height: 10),
              // Live elevation profile strip
              Container(
                height: 64,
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
              const SizedBox(height: 12),
              _RideActionBar(
                state: _viewModel.sessionState,
                onStartOrResume: _viewModel.startOrResume,
                onPause: _viewModel.pause,
                onFinish: () => _finishRide(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricsPage(BuildContext context) {
    final ble = _viewModel.bleManager;
    final powerZone = _viewModel.currentPowerZone;
    final powerColor = QueimaiTheme.colorForPowerZone(powerZone);
    final hrZone = _viewModel.currentHeartRateZone;
    final hrColor = QueimaiTheme.colorForHeartRateZone(hrZone);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _ConnectionStatusRow(
              bleManager: ble,
              onTapConnect: () => _openConectar(context),
            ),
            const SizedBox(height: 14),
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
            ),
            const SizedBox(height: 12),
            _CalorieHighlightCard(
              kcal: _viewModel.totalKcal,
              kj: _viewModel.totalKj,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: NumeroGrande(
                    label: 'Cadência',
                    value: _viewModel.currentCadenceRpm.round().toString(),
                    unit: 'rpm',
                    subtitle: 'Média ${_viewModel.avgCadenceRpm} rpm',
                    valueFontSize: 34,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumeroGrande(
                    label: 'Batimento',
                    value: _viewModel.currentHeartRateBpm?.toString() ?? '--',
                    unit: 'bpm',
                    accentColor: _viewModel.currentHeartRateBpm != null
                        ? hrColor
                        : null,
                    subtitle: hrZone != null
                        ? '${hrZone.code} · ${hrZone.label}'
                        : 'Cinta opcional',
                    valueFontSize: 34,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: NumeroGrande(
                    label: 'Velocidade',
                    value: _viewModel.currentSpeedKmh.toStringAsFixed(1),
                    unit: 'km/h',
                    valueFontSize: 30,
                    compact: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumeroGrande(
                    label: 'Distância',
                    value: _viewModel.distanceKm.toStringAsFixed(2),
                    unit: 'km',
                    valueFontSize: 30,
                    compact: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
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
                    valueFontSize: 28,
                    compact: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumeroGrande(
                    label: 'Média / Máx',
                    value: '${_viewModel.avgPowerW}',
                    unit: 'W',
                    subtitle: 'Máx ${_viewModel.maxPowerW} W',
                    valueFontSize: 28,
                    compact: true,
                  ),
                ),
              ],
            ),
            if (ble.ergEnabled) ...[
              const SizedBox(height: 14),
              _ErgLiveControlCard(bleManager: ble),
            ] else if (ble.isSimulatorActive) ...[
              const SizedBox(height: 14),
              _SimulatorControlsCard(bleManager: ble),
            ],
            const SizedBox(height: 18),
            _RideActionBar(
              state: _viewModel.sessionState,
              onStartOrResume: _viewModel.startOrResume,
              onPause: _viewModel.pause,
              onFinish: () => _finishRide(context),
            ),
          ],
        ),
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
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(14),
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
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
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
                    fontSize: 13,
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(12),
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
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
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
                fontSize: 17,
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
  });

  final BleManager bleManager;
  final VoidCallback onTapConnect;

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
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: QueimaiTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            if (protocolTag != null) ...[
              const SizedBox(width: 8),
              StatusChip(label: protocolTag, color: color),
            ],
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: QueimaiTheme.textSecondary,
              size: 20,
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
  });

  final int powerW;
  final int avgPowerW;
  final int maxPowerW;
  final int ftpPercent;
  final String zoneLabel;
  final Color zoneColor;
  final bool autoPaused;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(22),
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
                  fontSize: 12,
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
          const SizedBox(height: 10),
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
                            fontSize: 72,
                            fontWeight: FontWeight.w900,
                            height: 0.95,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'W',
                      style: TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$ftpPercent% FTP',
                style: TextStyle(
                  color: zoneColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            autoPaused
                ? 'Pedal parado (auto-pausa)'
                : 'Média $avgPowerW W · Máx $maxPowerW W',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 13,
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
  });

  final double kcal;
  final double kj;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: QueimaiTheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: QueimaiTheme.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            color: QueimaiTheme.primary,
            size: 34,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CALORIAS QUEIMADAS',
                  style: TextStyle(
                    color: QueimaiTheme.primarySoft,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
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
                          style: const TextStyle(
                            color: QueimaiTheme.textPrimary,
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'kcal',
                      style: TextStyle(
                        color: QueimaiTheme.primarySoft,
                        fontSize: 15,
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
              fontSize: 14,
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
  const _ErgLiveControlCard({required this.bleManager});

  final BleManager bleManager;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(18),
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
                        fontSize: 18,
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
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: HoldRepeatButton(
                  onStep: () => bleManager.adjustErgTargetPower(-10),
                  icon: Icons.remove_rounded,
                  label: '10 W',
                  filled: false,
                  height: 54,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: HoldRepeatButton(
                  onStep: () => bleManager.adjustErgTargetPower(10),
                  icon: Icons.add_rounded,
                  label: '10 W',
                  filled: true,
                  height: 54,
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
  const _SimulatorControlsCard({required this.bleManager});

  final BleManager bleManager;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(
              Icons.bolt_rounded,
              color: QueimaiTheme.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Simulador: ${bleManager.simulatorBasePowerW} W base',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ),
            IconButton.outlined(
              onPressed: () => bleManager.adjustSimulatorPower(-25),
              icon: const Icon(Icons.remove_rounded),
              tooltip: '-25 W',
            ),
            const SizedBox(width: 6),
            IconButton.outlined(
              onPressed: () => bleManager.adjustSimulatorPower(25),
              icon: const Icon(Icons.add_rounded),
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
  });

  final RideSessionState state;
  final VoidCallback onStartOrResume;
  final VoidCallback onPause;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final isRiding = state == RideSessionState.riding;

    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: isRiding ? onPause : onStartOrResume,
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
          const SizedBox(width: 12),
          Expanded(
            child: HoldToConfirmButton(
              onConfirmed: onFinish,
              label: 'Finalizar',
              holdingLabel: 'Segurando...',
              quickTapHint: 'Segure 2s',
              icon: Icons.flag_rounded,
              holdDuration: const Duration(seconds: 2),
              height: 54,
            ),
          ),
        ],
      ],
    );
  }
}
