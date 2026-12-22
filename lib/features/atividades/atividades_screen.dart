import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/atividades/atividades_view_model.dart';
import 'package:queimai/features/pedalando/pedalando_screen.dart';
import 'package:queimai/features/pedalando/pedalando_view_model.dart';
import 'package:queimai/features/perfil/perfil_screen.dart';
import 'package:queimai/widgets/route_elevation_canvas.dart';
import 'package:queimai/widgets/route_map_canvas.dart';
import 'package:queimai/widgets/status_chip.dart';
import 'package:queimai/widgets/workout_chart_canvas.dart';

/// Dedicated screen with two tabs:
/// 1. **Rotas (Mapa)**: browse/import `.gpx`/`.fit` routes and ride them with
///    elevation simulation, fixed manual ERG power, or a paired ERG workout.
/// 2. **Treinos (ERG)**: browse/import `.zwo`/`.mrc`/`.erg`/`.fit` workouts and
///    optionally pair them with any route map.
class AtividadesScreen extends StatefulWidget {
  const AtividadesScreen({
    super.key,
    required this.bleManager,
    required this.historyStore,
    required this.perfilStore,
    this.initialTab = AtividadesTab.rotas,
  });

  final BleManager bleManager;
  final TreinoHistoryStore historyStore;
  final PerfilStore perfilStore;
  final AtividadesTab initialTab;

  @override
  State<AtividadesScreen> createState() => _AtividadesScreenState();
}

class _AtividadesScreenState extends State<AtividadesScreen> {
  late final AtividadesViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = AtividadesViewModel(initialTab: widget.initialTab);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _startRouteSession(
    BuildContext context, {
    required RouteTrack route,
    bool withSimulator = false,
  }) {
    if (withSimulator && !widget.bleManager.isTrainerConnected) {
      widget.bleManager.startSimulator();
    }

    final option = _viewModel.routeResistanceOption;
    final initialMode = switch (option) {
      RouteResistanceOption.elevation => RideControlMode.routeSimulation,
      RouteResistanceOption.ergManual => RideControlMode.ergManual,
      RouteResistanceOption.ergWorkout => RideControlMode.ergWorkout,
    };

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PedalandoScreen(
          bleManager: widget.bleManager,
          historyStore: widget.historyStore,
          perfilStore: widget.perfilStore,
          activeRoute: route,
          activeWorkout: option == RouteResistanceOption.ergWorkout
              ? _viewModel.pairedWorkout
              : null,
          gradeDifficultyScale: _viewModel.difficultyScale,
          loopRoute: _viewModel.loopRoute,
          initialControlMode: initialMode,
          initialManualErgWatts: option == RouteResistanceOption.ergManual
              ? _viewModel.routeManualErgWatts
              : null,
        ),
      ),
    );
  }

  void _startWorkoutSession(
    BuildContext context, {
    required WorkoutPlan workout,
    bool withSimulator = false,
  }) {
    if (withSimulator && !widget.bleManager.isTrainerConnected) {
      widget.bleManager.startSimulator();
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PedalandoScreen(
          bleManager: widget.bleManager,
          historyStore: widget.historyStore,
          perfilStore: widget.perfilStore,
          activeRoute: _viewModel.pairedRouteForWorkout,
          activeWorkout: workout,
          gradeDifficultyScale: _viewModel.difficultyScale,
          loopRoute: _viewModel.loopRoute,
          initialControlMode: RideControlMode.ergWorkout,
        ),
      ),
    );
  }

  void _openPerfil(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PerfilScreen(perfilStore: widget.perfilStore),
      ),
    );
  }

  String _routePrimaryLabel() {
    return switch (_viewModel.routeResistanceOption) {
      RouteResistanceOption.elevation => 'Simular rota',
      RouteResistanceOption.ergManual =>
        'Pedalar (${_viewModel.routeManualErgWatts} W)',
      RouteResistanceOption.ergWorkout => 'Rota + Treino',
    };
  }

  IconData _routePrimaryIcon() {
    return switch (_viewModel.routeResistanceOption) {
      RouteResistanceOption.elevation => Icons.route_rounded,
      RouteResistanceOption.ergManual => Icons.tune_rounded,
      RouteResistanceOption.ergWorkout => Icons.fitness_center_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Atividades',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Perfil e FTP',
            onPressed: () => _openPerfil(context),
            icon: const Icon(Icons.person_outline_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _viewModel,
          widget.perfilStore,
          widget.bleManager,
        ]),
        builder: (context, _) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final isSplitLayout = constraints.maxWidth >= 760;
              if (isSplitLayout) {
                return _buildSplitLayout(context, constraints);
              }
              return _buildPortraitAccordionLayout(context);
            },
          );
        },
      ),
    );
  }

  Widget _buildStatusBanner() {
    if (_viewModel.statusMessage == null) return const SizedBox.shrink();
    final color =
        _viewModel.isError ? QueimaiTheme.danger : QueimaiTheme.success;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(
          _viewModel.statusMessage!,
          style: const TextStyle(fontSize: 12.5),
        ),
      ),
    );
  }

  Widget _buildPortraitAccordionLayout(BuildContext context) {
    final isRotas = _viewModel.activeTab == AtividadesTab.rotas;
    final perfil = widget.perfilStore.perfil;
    final showSimulatorBtn = !widget.bleManager.isTrainerConnected;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
          children: [
            _TabSwitcher(
              activeTab: _viewModel.activeTab,
              onSelect: _viewModel.setTab,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ImportActionButton(
                    isRotas: isRotas,
                    isImporting: _viewModel.isImporting,
                    onPressed: isRotas
                        ? _viewModel.importRouteFile
                        : _viewModel.importWorkoutFile,
                  ),
                ),
                if (!isRotas) ...[
                  const SizedBox(width: 8),
                  _FtpQuickPill(
                    ftpW: perfil.ftpW,
                    onTap: () => _openPerfil(context),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            _buildStatusBanner(),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 8, top: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isRotas
                          ? 'ROTAS DISPONÍVEIS (${_viewModel.routes.length})'
                          : 'TREINOS DISPONÍVEIS (${_viewModel.workouts.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Toque para prévia',
                    style: TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            if (isRotas)
              ..._viewModel.routes.map((route) {
                final expanded = _viewModel.expandedRouteId == route.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _RouteAccordionCard(
                    route: route,
                    ftpW: perfil.ftpW,
                    expanded: expanded,
                    resistanceOption: _viewModel.routeResistanceOption,
                    difficultyScale: _viewModel.difficultyScale,
                    manualErgWatts: _viewModel.routeManualErgWatts,
                    workouts: _viewModel.workouts,
                    pairedWorkout: _viewModel.pairedWorkout,
                    loopRoute: _viewModel.loopRoute,
                    primaryLabel: _routePrimaryLabel(),
                    primaryIcon: _routePrimaryIcon(),
                    showSimulatorButton: showSimulatorBtn,
                    onToggle: () => _viewModel.toggleRouteAccordion(route),
                    onResistanceOptionChanged:
                        _viewModel.setRouteResistanceOption,
                    onDifficultyChanged: _viewModel.setDifficultyScale,
                    onManualErgWattsChanged: _viewModel.setRouteManualErgWatts,
                    onPairedWorkoutChanged: _viewModel.setPairedWorkout,
                    onLoopChanged: _viewModel.setLoopRoute,
                    onStartRoute: () => _startRouteSession(
                      context,
                      route: route,
                    ),
                    onStartSimulator: () => _startRouteSession(
                      context,
                      route: route,
                      withSimulator: true,
                    ),
                  ),
                );
              })
            else
              ..._viewModel.workouts.map((workout) {
                final expanded = _viewModel.expandedWorkoutId == workout.id;
                final estKcal = workout.estimatedKcal(
                  ftpW: perfil.ftpW,
                  efficiency: perfil.eficiencia,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _WorkoutAccordionCard(
                    workout: workout,
                    ftpW: perfil.ftpW,
                    estimatedKcal: estKcal,
                    expanded: expanded,
                    routes: _viewModel.routes,
                    pairedRoute: _viewModel.pairedRouteForWorkout,
                    showSimulatorButton: showSimulatorBtn,
                    onToggle: () => _viewModel.toggleWorkoutAccordion(workout),
                    onPairedRouteChanged: _viewModel.setPairedRouteForWorkout,
                    onStartWorkout: () => _startWorkoutSession(
                      context,
                      workout: workout,
                    ),
                    onStartSimulator: () => _startWorkoutSession(
                      context,
                      workout: workout,
                      withSimulator: true,
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildSplitLayout(BuildContext context, BoxConstraints constraints) {
    final isRotas = _viewModel.activeTab == AtividadesTab.rotas;
    final perfil = widget.perfilStore.perfil;
    final showSimulatorBtn = !widget.bleManager.isTrainerConnected;
    final isCompactHeight = constraints.maxHeight < 520;
    final mapHeight = isCompactHeight
        ? 144.0
        : (constraints.maxHeight * 0.31).clamp(190.0, 280.0);
    final chartHeight = isCompactHeight
        ? 105.0
        : (constraints.maxHeight * 0.25).clamp(140.0, 210.0);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            isCompactHeight ? 4 : 8,
            18,
            isCompactHeight ? 10 : 16,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 320,
                    child: _TabSwitcher(
                      activeTab: _viewModel.activeTab,
                      onSelect: _viewModel.setTab,
                    ),
                  ),
                  const Spacer(),
                  if (!isRotas) ...[
                    _FtpQuickPill(
                      ftpW: perfil.ftpW,
                      onTap: () => _openPerfil(context),
                    ),
                    const SizedBox(width: 10),
                  ],
                  _ImportActionButton(
                    isRotas: isRotas,
                    isImporting: _viewModel.isImporting,
                    compact: true,
                    onPressed: isRotas
                        ? _viewModel.importRouteFile
                        : _viewModel.importWorkoutFile,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildStatusBanner(),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left pane: All available routes / workouts
                    Expanded(
                      flex: 42,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 2, bottom: 8),
                            child: Text(
                              isRotas
                                  ? 'ROTAS DISPONÍVEIS (${_viewModel.routes.length})'
                                  : 'TREINOS DISPONÍVEIS (${_viewModel.workouts.length})',
                              style: const TextStyle(
                                color: QueimaiTheme.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ListView.separated(
                              padding: const EdgeInsets.only(bottom: 12),
                              itemCount: isRotas
                                  ? _viewModel.routes.length
                                  : _viewModel.workouts.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                if (isRotas) {
                                  final route = _viewModel.routes[index];
                                  final selected =
                                      route.id == _viewModel.selectedRoute.id;
                                  return _RouteListCard(
                                    route: route,
                                    selected: selected,
                                    onTap: () => _viewModel.selectRoute(route),
                                  );
                                } else {
                                  final workout = _viewModel.workouts[index];
                                  final selected = workout.id ==
                                      _viewModel.selectedWorkout.id;
                                  return _WorkoutListCard(
                                    workout: workout,
                                    ftpW: perfil.ftpW,
                                    selected: selected,
                                    onTap: () =>
                                        _viewModel.selectWorkout(workout),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Right pane: Live detail preview + resistance mode + dual buttons
                    Expanded(
                      flex: 58,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: isRotas
                            ? _RouteDetailPanel(
                                route: _viewModel.selectedRoute,
                                ftpW: perfil.ftpW,
                                mapHeight: mapHeight,
                                resistanceOption:
                                    _viewModel.routeResistanceOption,
                                difficultyScale: _viewModel.difficultyScale,
                                manualErgWatts: _viewModel.routeManualErgWatts,
                                workouts: _viewModel.workouts,
                                pairedWorkout: _viewModel.pairedWorkout,
                                loopRoute: _viewModel.loopRoute,
                                primaryLabel: _routePrimaryLabel(),
                                primaryIcon: _routePrimaryIcon(),
                                showSimulatorButton: showSimulatorBtn,
                                onResistanceOptionChanged:
                                    _viewModel.setRouteResistanceOption,
                                onDifficultyChanged:
                                    _viewModel.setDifficultyScale,
                                onManualErgWattsChanged:
                                    _viewModel.setRouteManualErgWatts,
                                onPairedWorkoutChanged:
                                    _viewModel.setPairedWorkout,
                                onLoopChanged: _viewModel.setLoopRoute,
                                onStartRoute: () => _startRouteSession(
                                  context,
                                  route: _viewModel.selectedRoute,
                                ),
                                onStartSimulator: () => _startRouteSession(
                                  context,
                                  route: _viewModel.selectedRoute,
                                  withSimulator: true,
                                ),
                              )
                            : _WorkoutDetailPanel(
                                workout: _viewModel.selectedWorkout,
                                ftpW: perfil.ftpW,
                                estimatedKcal: _viewModel.selectedWorkout
                                    .estimatedKcal(
                                      ftpW: perfil.ftpW,
                                      efficiency: perfil.eficiencia,
                                    ),
                                chartHeight: chartHeight,
                                routes: _viewModel.routes,
                                pairedRoute: _viewModel.pairedRouteForWorkout,
                                showSimulatorButton: showSimulatorBtn,
                                onPairedRouteChanged:
                                    _viewModel.setPairedRouteForWorkout,
                                onStartWorkout: () => _startWorkoutSession(
                                  context,
                                  workout: _viewModel.selectedWorkout,
                                ),
                                onStartSimulator: () => _startWorkoutSession(
                                  context,
                                  workout: _viewModel.selectedWorkout,
                                  withSimulator: true,
                                ),
                              ),
                      ),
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
}

class _TabSwitcher extends StatelessWidget {
  const _TabSwitcher({
    required this.activeTab,
    required this.onSelect,
  });

  final AtividadesTab activeTab;
  final ValueChanged<AtividadesTab> onSelect;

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
            child: _TabPill(
              label: 'Rotas (Mapa)',
              icon: Icons.route_rounded,
              selected: activeTab == AtividadesTab.rotas,
              onTap: () => onSelect(AtividadesTab.rotas),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _TabPill(
              label: 'Treinos (ERG)',
              icon: Icons.bar_chart_rounded,
              selected: activeTab == AtividadesTab.treinos,
              onTap: () => onSelect(AtividadesTab.treinos),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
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
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 17,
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

class _ImportActionButton extends StatelessWidget {
  const _ImportActionButton({
    required this.isRotas,
    required this.isImporting,
    required this.onPressed,
    this.compact = false,
  });

  final bool isRotas;
  final bool isImporting;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = isImporting
        ? 'Lendo...'
        : (isRotas ? 'Importar .GPX / .FIT' : 'Importar .ZWO / .MRC / .FIT');

    return OutlinedButton.icon(
      onPressed: isImporting ? null : onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 12),
        side: BorderSide(
          color: QueimaiTheme.primary.withValues(alpha: 0.45),
        ),
      ),
      icon: isImporting
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: QueimaiTheme.primary,
              ),
            )
          : const Icon(
              Icons.upload_file_rounded,
              size: 18,
              color: QueimaiTheme.primarySoft,
            ),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _FtpQuickPill extends StatelessWidget {
  const _FtpQuickPill({required this.ftpW, required this.onTap});

  final int ftpW;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: QueimaiTheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: QueimaiTheme.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.bolt_rounded,
                color: QueimaiTheme.primary,
                size: 18,
              ),
              const SizedBox(width: 4),
              Text(
                'FTP $ftpW W',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteAccordionCard extends StatelessWidget {
  const _RouteAccordionCard({
    required this.route,
    required this.ftpW,
    required this.expanded,
    required this.resistanceOption,
    required this.difficultyScale,
    required this.manualErgWatts,
    required this.workouts,
    required this.pairedWorkout,
    required this.loopRoute,
    required this.primaryLabel,
    required this.primaryIcon,
    required this.showSimulatorButton,
    required this.onToggle,
    required this.onResistanceOptionChanged,
    required this.onDifficultyChanged,
    required this.onManualErgWattsChanged,
    required this.onPairedWorkoutChanged,
    required this.onLoopChanged,
    required this.onStartRoute,
    required this.onStartSimulator,
  });

  final RouteTrack route;
  final int ftpW;
  final bool expanded;
  final RouteResistanceOption resistanceOption;
  final double difficultyScale;
  final int manualErgWatts;
  final List<WorkoutPlan> workouts;
  final WorkoutPlan pairedWorkout;
  final bool loopRoute;
  final String primaryLabel;
  final IconData primaryIcon;
  final bool showSimulatorButton;
  final VoidCallback onToggle;
  final ValueChanged<RouteResistanceOption> onResistanceOptionChanged;
  final ValueChanged<double> onDifficultyChanged;
  final ValueChanged<int> onManualErgWattsChanged;
  final ValueChanged<WorkoutPlan> onPairedWorkoutChanged;
  final ValueChanged<bool> onLoopChanged;
  final VoidCallback onStartRoute;
  final VoidCallback onStartSimulator;

  @override
  Widget build(BuildContext context) {
    final previewPos = route.positionAt(0);

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: expanded ? QueimaiTheme.primary : QueimaiTheme.border,
          width: expanded ? 1.6 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  _MiniRouteThumb(route: route),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          route.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${route.totalDistanceKm.toStringAsFixed(1)} km · ${route.hasElevationData ? '+${route.elevationGainM.round()} m' : 'Plano'} · ${route.sourceFormat}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: QueimaiTheme.textSecondary,
                            fontSize: 12,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: expanded
                          ? QueimaiTheme.primarySoft
                          : QueimaiTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !expanded
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        Container(
                          height: 164,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: QueimaiTheme.background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: QueimaiTheme.border),
                          ),
                          child: RouteMapCanvas(
                            route: route,
                            position: previewPos,
                            padding: 18,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 46,
                          width: double.infinity,
                          child: RouteElevationCanvas(
                            route: route,
                            position: previewPos,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _RouteMetricsRow(route: route),
                        const SizedBox(height: 10),
                        _CompactRouteSettings(
                          ftpW: ftpW,
                          resistanceOption: resistanceOption,
                          onResistanceOptionChanged: onResistanceOptionChanged,
                          scale: difficultyScale,
                          onChanged: onDifficultyChanged,
                          manualErgWatts: manualErgWatts,
                          onManualErgWattsChanged: onManualErgWattsChanged,
                          workouts: workouts,
                          pairedWorkout: pairedWorkout,
                          onPairedWorkoutChanged: onPairedWorkoutChanged,
                          loopRoute: loopRoute,
                          onLoopChanged: onLoopChanged,
                        ),
                        const SizedBox(height: 12),
                        _DualActionButtons(
                          primaryLabel: primaryLabel,
                          primaryIcon: primaryIcon,
                          simulatorLabel: 'Simulador',
                          showSimulatorButton: showSimulatorButton,
                          onPrimary: onStartRoute,
                          onSimulator: onStartSimulator,
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _WorkoutAccordionCard extends StatelessWidget {
  const _WorkoutAccordionCard({
    required this.workout,
    required this.ftpW,
    required this.estimatedKcal,
    required this.expanded,
    required this.routes,
    required this.pairedRoute,
    required this.showSimulatorButton,
    required this.onToggle,
    required this.onPairedRouteChanged,
    required this.onStartWorkout,
    required this.onStartSimulator,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;
  final bool expanded;
  final List<RouteTrack> routes;
  final RouteTrack? pairedRoute;
  final bool showSimulatorButton;
  final VoidCallback onToggle;
  final ValueChanged<RouteTrack?> onPairedRouteChanged;
  final VoidCallback onStartWorkout;
  final VoidCallback onStartSimulator;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: expanded ? QueimaiTheme.primary : QueimaiTheme.border,
          width: expanded ? 1.6 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  _MiniWorkoutThumb(workout: workout, ftpW: ftpW),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          workout.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${Treino.formatDuration(workout.totalDurationSeconds)} · ${workout.blocks.length} blocos · ~${estimatedKcal.round()} kcal',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: QueimaiTheme.textSecondary,
                            fontSize: 12,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: expanded
                          ? QueimaiTheme.primarySoft
                          : QueimaiTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !expanded
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 1),
                        const SizedBox(height: 10),
                        if (workout.description.isNotEmpty) ...[
                          Text(
                            workout.description,
                            style: const TextStyle(
                              color: QueimaiTheme.textSecondary,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Container(
                          height: 112,
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                          decoration: BoxDecoration(
                            color: QueimaiTheme.background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: QueimaiTheme.border),
                          ),
                          child: WorkoutChartCanvas(
                            workout: workout,
                            ftpW: ftpW,
                            elapsedSeconds: workout.totalDurationSeconds,
                            showPlayhead: false,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _WorkoutMetricsRow(
                          workout: workout,
                          estimatedKcal: estimatedKcal,
                        ),
                        const SizedBox(height: 10),
                        _WorkoutMapSelector(
                          routes: routes,
                          selectedRoute: pairedRoute,
                          onSelect: onPairedRouteChanged,
                        ),
                        const SizedBox(height: 12),
                        _DualActionButtons(
                          primaryLabel: pairedRoute == null
                              ? 'Iniciar treino'
                              : 'Treino + Mapa',
                          primaryIcon: Icons.fitness_center_rounded,
                          simulatorLabel: 'Simulador',
                          showSimulatorButton: showSimulatorButton,
                          onPrimary: onStartWorkout,
                          onSimulator: onStartSimulator,
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RouteListCard extends StatelessWidget {
  const _RouteListCard({
    required this.route,
    required this.selected,
    required this.onTap,
  });

  final RouteTrack route;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      color: selected
          ? QueimaiTheme.primary.withValues(alpha: 0.12)
          : QueimaiTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? QueimaiTheme.primary : QueimaiTheme.border,
          width: selected ? 1.8 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              _MiniRouteThumb(route: route),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      route.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${route.totalDistanceKm.toStringAsFixed(1)} km · ${route.hasElevationData ? '+${route.elevationGainM.round()} m' : 'Plano'} · ${route.sourceFormat}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 12,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: selected
                    ? QueimaiTheme.primarySoft
                    : QueimaiTheme.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkoutListCard extends StatelessWidget {
  const _WorkoutListCard({
    required this.workout,
    required this.ftpW,
    required this.selected,
    required this.onTap,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      color: selected
          ? QueimaiTheme.primary.withValues(alpha: 0.12)
          : QueimaiTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? QueimaiTheme.primary : QueimaiTheme.border,
          width: selected ? 1.8 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              _MiniWorkoutThumb(workout: workout, ftpW: ftpW),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workout.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${Treino.formatDuration(workout.totalDurationSeconds)} · ${workout.blocks.length} blocos · ${workout.sourceFormat}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 12,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: selected
                    ? QueimaiTheme.primarySoft
                    : QueimaiTheme.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteDetailPanel extends StatelessWidget {
  const _RouteDetailPanel({
    required this.route,
    required this.ftpW,
    required this.mapHeight,
    required this.resistanceOption,
    required this.difficultyScale,
    required this.manualErgWatts,
    required this.workouts,
    required this.pairedWorkout,
    required this.loopRoute,
    required this.primaryLabel,
    required this.primaryIcon,
    required this.showSimulatorButton,
    required this.onResistanceOptionChanged,
    required this.onDifficultyChanged,
    required this.onManualErgWattsChanged,
    required this.onPairedWorkoutChanged,
    required this.onLoopChanged,
    required this.onStartRoute,
    required this.onStartSimulator,
  });

  final RouteTrack route;
  final int ftpW;
  final double mapHeight;
  final RouteResistanceOption resistanceOption;
  final double difficultyScale;
  final int manualErgWatts;
  final List<WorkoutPlan> workouts;
  final WorkoutPlan pairedWorkout;
  final bool loopRoute;
  final String primaryLabel;
  final IconData primaryIcon;
  final bool showSimulatorButton;
  final ValueChanged<RouteResistanceOption> onResistanceOptionChanged;
  final ValueChanged<double> onDifficultyChanged;
  final ValueChanged<int> onManualErgWattsChanged;
  final ValueChanged<WorkoutPlan> onPairedWorkoutChanged;
  final ValueChanged<bool> onLoopChanged;
  final VoidCallback onStartRoute;
  final VoidCallback onStartSimulator;

  @override
  Widget build(BuildContext context) {
    final previewPos = route.positionAt(0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    route.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(
                  label: route.sourceFormat,
                  color: QueimaiTheme.primary,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              height: mapHeight,
              width: double.infinity,
              decoration: BoxDecoration(
                color: QueimaiTheme.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: QueimaiTheme.border),
              ),
              child: RouteMapCanvas(
                route: route,
                position: previewPos,
                padding: 20,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              width: double.infinity,
              child: RouteElevationCanvas(
                route: route,
                position: previewPos,
              ),
            ),
            const SizedBox(height: 12),
            _RouteMetricsRow(route: route),
            const SizedBox(height: 12),
            _CompactRouteSettings(
              ftpW: ftpW,
              resistanceOption: resistanceOption,
              onResistanceOptionChanged: onResistanceOptionChanged,
              scale: difficultyScale,
              onChanged: onDifficultyChanged,
              manualErgWatts: manualErgWatts,
              onManualErgWattsChanged: onManualErgWattsChanged,
              workouts: workouts,
              pairedWorkout: pairedWorkout,
              onPairedWorkoutChanged: onPairedWorkoutChanged,
              loopRoute: loopRoute,
              onLoopChanged: onLoopChanged,
            ),
            const SizedBox(height: 14),
            _DualActionButtons(
              primaryLabel: primaryLabel,
              primaryIcon: primaryIcon,
              simulatorLabel: 'Testar no simulador',
              showSimulatorButton: showSimulatorButton,
              onPrimary: onStartRoute,
              onSimulator: onStartSimulator,
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkoutDetailPanel extends StatelessWidget {
  const _WorkoutDetailPanel({
    required this.workout,
    required this.ftpW,
    required this.estimatedKcal,
    required this.chartHeight,
    required this.routes,
    required this.pairedRoute,
    required this.showSimulatorButton,
    required this.onPairedRouteChanged,
    required this.onStartWorkout,
    required this.onStartSimulator,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;
  final double chartHeight;
  final List<RouteTrack> routes;
  final RouteTrack? pairedRoute;
  final bool showSimulatorButton;
  final ValueChanged<RouteTrack?> onPairedRouteChanged;
  final VoidCallback onStartWorkout;
  final VoidCallback onStartSimulator;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    workout.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(
                  label: workout.sourceFormat,
                  color: QueimaiTheme.primary,
                ),
              ],
            ),
            if (workout.description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                workout.description,
                style: const TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              height: chartHeight,
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
              decoration: BoxDecoration(
                color: QueimaiTheme.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: QueimaiTheme.border),
              ),
              child: WorkoutChartCanvas(
                workout: workout,
                ftpW: ftpW,
                elapsedSeconds: workout.totalDurationSeconds,
                showPlayhead: false,
              ),
            ),
            const SizedBox(height: 12),
            _WorkoutMetricsRow(
              workout: workout,
              estimatedKcal: estimatedKcal,
            ),
            const SizedBox(height: 12),
            _WorkoutMapSelector(
              routes: routes,
              selectedRoute: pairedRoute,
              onSelect: onPairedRouteChanged,
            ),
            const SizedBox(height: 14),
            _DualActionButtons(
              primaryLabel: pairedRoute == null
                  ? 'Iniciar treino (ERG)'
                  : 'Iniciar treino + mapa',
              primaryIcon: Icons.fitness_center_rounded,
              simulatorLabel: 'Testar no simulador',
              showSimulatorButton: showSimulatorButton,
              onPrimary: onStartWorkout,
              onSimulator: onStartSimulator,
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniRouteThumb extends StatelessWidget {
  const _MiniRouteThumb({required this.route});

  final RouteTrack route;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 44,
      decoration: BoxDecoration(
        color: QueimaiTheme.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: RouteMapCanvas(
        route: route,
        position: route.positionAt(0),
        padding: 6,
        showMarkers: false,
        showGrid: false,
      ),
    );
  }
}

class _MiniWorkoutThumb extends StatelessWidget {
  const _MiniWorkoutThumb({required this.workout, required this.ftpW});

  final WorkoutPlan workout;
  final int ftpW;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 44,
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 3),
      decoration: BoxDecoration(
        color: QueimaiTheme.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: WorkoutChartCanvas(
        workout: workout,
        ftpW: ftpW,
        elapsedSeconds: workout.totalDurationSeconds,
        showPlayhead: false,
      ),
    );
  }
}

class _RouteMetricsRow extends StatelessWidget {
  const _RouteMetricsRow({required this.route});

  final RouteTrack route;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _PreviewMetric(
            label: 'Distância',
            value: '${route.totalDistanceKm.toStringAsFixed(1)} km',
          ),
        ),
        Expanded(
          child: _PreviewMetric(
            label: 'Subida acum.',
            value: route.hasElevationData
                ? '+${route.elevationGainM.round()} m'
                : 'Sem altim.',
          ),
        ),
        Expanded(
          child: _PreviewMetric(
            label: 'Incl. máx.',
            value: route.hasElevationData
                ? '${route.maxGradePercent.toStringAsFixed(1)}%'
                : '0%',
          ),
        ),
      ],
    );
  }
}

class _WorkoutMetricsRow extends StatelessWidget {
  const _WorkoutMetricsRow({
    required this.workout,
    required this.estimatedKcal,
  });

  final WorkoutPlan workout;
  final double estimatedKcal;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _PreviewMetric(
            label: 'Duração',
            value: Treino.formatDuration(workout.totalDurationSeconds),
          ),
        ),
        Expanded(
          child: _PreviewMetric(
            label: 'Blocos',
            value: '${workout.blocks.length}',
          ),
        ),
        Expanded(
          child: _PreviewMetric(
            label: 'Gasto est.',
            value: '~${estimatedKcal.round()} kcal',
          ),
        ),
      ],
    );
  }
}

class _PreviewMetric extends StatelessWidget {
  const _PreviewMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: QueimaiTheme.textSecondary,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

/// Compact inline route settings:
/// - Choose resistance control: Altimetria (SIM) | ERG Fixo | Treino ERG
/// - Contextual sub-controls (50/75/100%, manual watts, or workout selector)
/// - Loop / Circuito switch
class _CompactRouteSettings extends StatelessWidget {
  const _CompactRouteSettings({
    required this.ftpW,
    required this.resistanceOption,
    required this.onResistanceOptionChanged,
    required this.scale,
    required this.onChanged,
    required this.manualErgWatts,
    required this.onManualErgWattsChanged,
    required this.workouts,
    required this.pairedWorkout,
    required this.onPairedWorkoutChanged,
    required this.loopRoute,
    required this.onLoopChanged,
  });

  final int ftpW;
  final RouteResistanceOption resistanceOption;
  final ValueChanged<RouteResistanceOption> onResistanceOptionChanged;
  final double scale;
  final ValueChanged<double> onChanged;
  final int manualErgWatts;
  final ValueChanged<int> onManualErgWattsChanged;
  final List<WorkoutPlan> workouts;
  final WorkoutPlan pairedWorkout;
  final ValueChanged<WorkoutPlan> onPairedWorkoutChanged;
  final bool loopRoute;
  final ValueChanged<bool> onLoopChanged;

  static const _scaleOptions = [
    (0.5, '50% Leve'),
    (0.75, '75%'),
    (1.0, '100% Real'),
  ];

  static const _ergPresets = [140, 180, 210, 250];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: QueimaiTheme.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CONTROLE DO ROLO',
            style: TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _modeChip(
                label: 'Altimetria',
                icon: Icons.terrain_rounded,
                selected: resistanceOption == RouteResistanceOption.elevation,
                onTap: () =>
                    onResistanceOptionChanged(RouteResistanceOption.elevation),
              ),
              _modeChip(
                label: 'ERG Fixo',
                icon: Icons.tune_rounded,
                selected: resistanceOption == RouteResistanceOption.ergManual,
                onTap: () =>
                    onResistanceOptionChanged(RouteResistanceOption.ergManual),
              ),
              _modeChip(
                label: 'Treino ERG',
                icon: Icons.bar_chart_rounded,
                selected: resistanceOption == RouteResistanceOption.ergWorkout,
                onTap: () =>
                    onResistanceOptionChanged(RouteResistanceOption.ergWorkout),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (resistanceOption == RouteResistanceOption.elevation)
            Row(
              children: [
                const Text(
                  'SUBIDAS',
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _scaleOptions.map((opt) {
                      final selected = (scale - opt.$1).abs() < 0.01;
                      return ChoiceChip(
                        label: Text(
                          opt.$2,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        selected: selected,
                        selectedColor:
                            QueimaiTheme.primary.withValues(alpha: 0.25),
                        onSelected: (_) => onChanged(opt.$1),
                      );
                    }).toList(),
                  ),
                ),
              ],
            )
          else if (resistanceOption == RouteResistanceOption.ergManual)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton.outlined(
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          onManualErgWattsChanged(manualErgWatts - 10),
                      icon: const Icon(Icons.remove_rounded, size: 18),
                      tooltip: '-10 W',
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: QueimaiTheme.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: QueimaiTheme.primary.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          'Alvo $manualErgWatts W',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          onManualErgWattsChanged(manualErgWatts + 10),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      tooltip: '+10 W',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _ergPresets.map((w) {
                    return ChoiceChip(
                      label: Text(
                        '$w W',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      selected: manualErgWatts == w,
                      selectedColor:
                          QueimaiTheme.primary.withValues(alpha: 0.25),
                      onSelected: (_) => onManualErgWattsChanged(w),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Velocidade no mapa continua respeitando a inclinação real da rota.',
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TREINO COMBINADO NO MAPA',
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 8),
                _WorkoutPreviewPickerGrid(
                  workouts: workouts,
                  selectedWorkout: pairedWorkout,
                  ftpW: ftpW,
                  onSelect: onPairedWorkoutChanged,
                ),
              ],
            ),
          const Divider(height: 16),
          Row(
            children: [
              const Icon(
                Icons.loop_rounded,
                size: 17,
                color: QueimaiTheme.textSecondary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Circuito (repetir voltas)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Switch.adaptive(
                value: loopRoute,
                activeTrackColor: QueimaiTheme.primary,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: onLoopChanged,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _modeChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 15,
        color: selected ? QueimaiTheme.primarySoft : QueimaiTheme.textSecondary,
      ),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      selected: selected,
      selectedColor: QueimaiTheme.primary.withValues(alpha: 0.25),
      onSelected: (_) => onTap(),
    );
  }
}

/// Visual picker for ERG workouts inside a Route preview:
/// - Compact / portrait width: 1 card per row (title + stats on top, workout
///   bar chart preview below).
/// - Wide / horizontal / tablet width: responsive 2-column grid side-by-side.
class _WorkoutPreviewPickerGrid extends StatelessWidget {
  const _WorkoutPreviewPickerGrid({
    required this.workouts,
    required this.selectedWorkout,
    required this.ftpW,
    required this.onSelect,
  });

  final List<WorkoutPlan> workouts;
  final WorkoutPlan selectedWorkout;
  final int ftpW;
  final ValueChanged<WorkoutPlan> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 430 ? 2 : 1;
        final rows = <Widget>[];

        for (var i = 0; i < workouts.length; i += columns) {
          final rowChildren = <Widget>[];
          for (var col = 0; col < columns; col++) {
            final idx = i + col;
            if (col > 0) rowChildren.add(const SizedBox(width: 8));
            if (idx < workouts.length) {
              final w = workouts[idx];
              rowChildren.add(
                Expanded(
                  child: _WorkoutPreviewCard(
                    workout: w,
                    ftpW: ftpW,
                    selected: w.id == selectedWorkout.id,
                    onTap: () => onSelect(w),
                  ),
                ),
              );
            } else {
              rowChildren.add(const Expanded(child: SizedBox.shrink()));
            }
          }
          if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
          rows.add(Row(children: rowChildren));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}

class _WorkoutPreviewCard extends StatelessWidget {
  const _WorkoutPreviewCard({
    required this.workout,
    required this.ftpW,
    required this.selected,
    required this.onTap,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? QueimaiTheme.primary.withValues(alpha: 0.14)
          : QueimaiTheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? QueimaiTheme.primary : QueimaiTheme.border,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      workout.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 16,
                    color: selected
                        ? QueimaiTheme.primary
                        : QueimaiTheme.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${Treino.formatDuration(workout.totalDurationSeconds)} · ${workout.blocks.length} blocos',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 11,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: 44,
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(5, 6, 5, 3),
                decoration: BoxDecoration(
                  color: QueimaiTheme.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: QueimaiTheme.border),
                ),
                child: WorkoutChartCanvas(
                  workout: workout,
                  ftpW: ftpW,
                  elapsedSeconds: workout.totalDurationSeconds,
                  showPlayhead: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Optional route map selector inside the Treinos (ERG) tab with visual route
/// previews (title on top, route map silhouette below), adapting cleanly between
/// 1-column mobile and 2-column grid on wider screens.
class _WorkoutMapSelector extends StatelessWidget {
  const _WorkoutMapSelector({
    required this.routes,
    required this.selectedRoute,
    required this.onSelect,
  });

  final List<RouteTrack> routes;
  final RouteTrack? selectedRoute;
  final ValueChanged<RouteTrack?> onSelect;

  @override
  Widget build(BuildContext context) {
    final noMapSelected = selectedRoute == null;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: QueimaiTheme.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'MAPA DE FUNDO (OPCIONAL)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text(
                  'Sem mapa',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                selected: noMapSelected,
                selectedColor: QueimaiTheme.primary.withValues(alpha: 0.25),
                onSelected: (_) => onSelect(null),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 430 ? 2 : 1;
              final rows = <Widget>[];

              for (var i = 0; i < routes.length; i += columns) {
                final rowChildren = <Widget>[];
                for (var col = 0; col < columns; col++) {
                  final idx = i + col;
                  if (col > 0) rowChildren.add(const SizedBox(width: 8));
                  if (idx < routes.length) {
                    final r = routes[idx];
                    rowChildren.add(
                      Expanded(
                        child: _RouteMiniPreviewCard(
                          route: r,
                          selected: selectedRoute?.id == r.id,
                          onTap: () => onSelect(r),
                        ),
                      ),
                    );
                  } else {
                    rowChildren.add(const Expanded(child: SizedBox.shrink()));
                  }
                }
                if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
                rows.add(Row(children: rowChildren));
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RouteMiniPreviewCard extends StatelessWidget {
  const _RouteMiniPreviewCard({
    required this.route,
    required this.selected,
    required this.onTap,
  });

  final RouteTrack route;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? QueimaiTheme.primary.withValues(alpha: 0.14)
          : QueimaiTheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? QueimaiTheme.primary : QueimaiTheme.border,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      route.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 16,
                    color: selected
                        ? QueimaiTheme.primary
                        : QueimaiTheme.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${route.totalDistanceKm.toStringAsFixed(1)} km · ${route.hasElevationData ? '+${route.elevationGainM.round()} m' : 'Plano'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 11,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: 48,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: QueimaiTheme.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: QueimaiTheme.border),
                ),
                child: RouteMapCanvas(
                  route: route,
                  position: route.positionAt(0),
                  padding: 8,
                  showMarkers: false,
                  showGrid: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DualActionButtons extends StatelessWidget {
  const _DualActionButtons({
    required this.primaryLabel,
    required this.primaryIcon,
    required this.simulatorLabel,
    required this.showSimulatorButton,
    required this.onPrimary,
    required this.onSimulator,
  });

  final String primaryLabel;
  final IconData primaryIcon;
  final String simulatorLabel;
  final bool showSimulatorButton;
  final VoidCallback onPrimary;
  final VoidCallback onSimulator;

  @override
  Widget build(BuildContext context) {
    final primaryBtn = FilledButton.icon(
      onPressed: onPrimary,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      icon: Icon(primaryIcon, size: 19),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          primaryLabel,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ),
    );

    if (!showSimulatorButton) {
      return SizedBox(width: double.infinity, child: primaryBtn);
    }

    return Row(
      children: [
        Expanded(child: primaryBtn),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onSimulator,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            icon: const Icon(
              Icons.bolt_rounded,
              size: 19,
              color: QueimaiTheme.primarySoft,
            ),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                simulatorLabel,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
