import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/config/app_config.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/atividades/atividades_view_model.dart';
import 'package:queimai/features/criar_treino/criar_treino_screen.dart';
import 'package:queimai/features/pedalando/pedalando_screen.dart';
import 'package:queimai/features/pedalando/pedalando_view_model.dart';
import 'package:queimai/features/perfil/perfil_screen.dart';
import 'package:queimai/widgets/route_elevation_canvas.dart';
import 'package:queimai/widgets/route_map_preview.dart';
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
    this.initialRouteId,
    this.initialWorkoutId,
  });

  final BleManager bleManager;
  final TreinoHistoryStore historyStore;
  final PerfilStore perfilStore;
  final AtividadesTab initialTab;
  final String? initialRouteId;
  final String? initialWorkoutId;

  @override
  State<AtividadesScreen> createState() => _AtividadesScreenState();
}

class _AtividadesScreenState extends State<AtividadesScreen> {
  late final AtividadesViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = AtividadesViewModel(
      initialTab: widget.initialTab,
      initialRouteId: widget.initialRouteId,
      initialWorkoutId: widget.initialWorkoutId,
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _startRouteSession(
    BuildContext context, {
    required RouteTrack route,
    bool withSimulator = false,
  }) async {
    final option = _viewModel.routeResistanceOption;
    WorkoutPlan? chosenWorkout;

    if (option == RouteResistanceOption.ergWorkout) {
      chosenWorkout = await showDialog<WorkoutPlan>(
        context: context,
        builder: (_) => _SelectWorkoutDialog(
          workouts: _viewModel.workouts,
          ftpW: widget.perfilStore.perfil.ftpW,
          efficiency: widget.perfilStore.perfil.eficiencia,
          initialSelectedId: _viewModel.pairedWorkout.id,
        ),
      );
      if (chosenWorkout == null || !context.mounted) return;
      _viewModel.setPairedWorkout(chosenWorkout);
    }

    if (withSimulator && !widget.bleManager.isTrainerConnected) {
      widget.bleManager.startSimulator();
    }

    final initialMode = switch (option) {
      RouteResistanceOption.elevation => RideControlMode.routeSimulation,
      RouteResistanceOption.ergManual => RideControlMode.ergManual,
      RouteResistanceOption.ergWorkout => RideControlMode.ergWorkout,
    };

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PedalandoScreen(
          bleManager: widget.bleManager,
          historyStore: widget.historyStore,
          perfilStore: widget.perfilStore,
          activeRoute: route,
          activeWorkout: chosenWorkout,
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

  Future<void> _startWorkoutSession(
    BuildContext context, {
    required WorkoutPlan workout,
    bool withSimulator = false,
  }) async {
    RouteTrack? chosenRoute;

    if (_viewModel.pairMapWithWorkout) {
      chosenRoute = await showDialog<RouteTrack>(
        context: context,
        builder: (_) => _SelectRouteDialog(
          routes: _viewModel.routes,
          initialSelectedId: _viewModel.pairedRouteForWorkout?.id,
        ),
      );
      if (chosenRoute == null || !context.mounted) return;
      _viewModel.setPairedRouteForWorkout(chosenRoute);
    }

    if (withSimulator && !widget.bleManager.isTrainerConnected) {
      widget.bleManager.startSimulator();
    }

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PedalandoScreen(
          bleManager: widget.bleManager,
          historyStore: widget.historyStore,
          perfilStore: widget.perfilStore,
          activeRoute: chosenRoute,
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

  Future<void> _openWorkoutBuilder(
    BuildContext context, {
    WorkoutPlan? editingWorkout,
  }) async {
    final result = await Navigator.of(context).push<WorkoutPlan>(
      MaterialPageRoute<WorkoutPlan>(
        builder: (_) => CriarTreinoScreen(
          perfilStore: widget.perfilStore,
          initialWorkout: editingWorkout,
        ),
      ),
    );
    if (result != null) {
      await _viewModel.saveCustomWorkout(result);
    }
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
    final showSimulatorBtn =
        AppConfig.showSimulatorShortcuts &&
        !widget.bleManager.isTrainerConnected;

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
                if (!isRotas) ...[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openWorkoutBuilder(context),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Criar treino',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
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
                    pairMapWithWorkout: _viewModel.pairMapWithWorkout,
                    showSimulatorButton: showSimulatorBtn,
                    onToggle: () => _viewModel.toggleWorkoutAccordion(workout),
                    onPairMapChanged: _viewModel.setPairMapWithWorkout,
                    onEditWorkout: workout.isCustom
                        ? () => _openWorkoutBuilder(
                            context,
                            editingWorkout: workout,
                          )
                        : null,
                    onExportZwo: () => _viewModel.exportWorkoutToZwo(workout),
                    onDeleteWorkout: workout.isCustom
                        ? () => _viewModel.deleteCustomWorkout(workout.id)
                        : null,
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
    final showSimulatorBtn =
        AppConfig.showSimulatorShortcuts &&
        !widget.bleManager.isTrainerConnected;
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
                    width: constraints.maxWidth < 920 ? 250 : 320,
                    child: _TabSwitcher(
                      activeTab: _viewModel.activeTab,
                      onSelect: _viewModel.setTab,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isRotas) ...[
                              FilledButton.icon(
                                onPressed: () => _openWorkoutBuilder(context),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                ),
                                icon: const Icon(Icons.add_rounded, size: 19),
                                label: const Text(
                                  'Criar treino',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _FtpQuickPill(
                                ftpW: perfil.ftpW,
                                onTap: () => _openPerfil(context),
                              ),
                              const SizedBox(width: 8),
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
                      ),
                    ),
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
                                pairMapWithWorkout:
                                    _viewModel.pairMapWithWorkout,
                                showSimulatorButton: showSimulatorBtn,
                                onPairMapChanged:
                                    _viewModel.setPairMapWithWorkout,
                                onEditWorkout:
                                    _viewModel.selectedWorkout.isCustom
                                    ? () => _openWorkoutBuilder(
                                        context,
                                        editingWorkout:
                                            _viewModel.selectedWorkout,
                                      )
                                    : null,
                                onExportZwo: () => _viewModel
                                    .exportWorkoutToZwo(
                                      _viewModel.selectedWorkout,
                                    ),
                                onDeleteWorkout:
                                    _viewModel.selectedWorkout.isCustom
                                    ? () => _viewModel.deleteCustomWorkout(
                                        _viewModel.selectedWorkout.id,
                                      )
                                    : null,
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
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: QueimaiTheme.background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: QueimaiTheme.border),
                          ),
                          child: RouteMapPreview(
                            route: route,
                            padding: 20,
                            showMarkers: true,
                            strokeWidth: 4.0,
                            showAttribution: true,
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
    required this.pairMapWithWorkout,
    required this.showSimulatorButton,
    required this.onToggle,
    required this.onPairMapChanged,
    required this.onExportZwo,
    this.onEditWorkout,
    this.onDeleteWorkout,
    required this.onStartWorkout,
    required this.onStartSimulator,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;
  final bool expanded;
  final bool pairMapWithWorkout;
  final bool showSimulatorButton;
  final VoidCallback onToggle;
  final ValueChanged<bool> onPairMapChanged;
  final VoidCallback onExportZwo;
  final VoidCallback? onEditWorkout;
  final VoidCallback? onDeleteWorkout;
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
                        const SizedBox(height: 8),
                        _WorkoutManageActionsRow(
                          isCustom: workout.isCustom,
                          onEdit: onEditWorkout,
                          onExportZwo: onExportZwo,
                          onDelete: onDeleteWorkout,
                        ),
                        const SizedBox(height: 10),
                        _PairMapToggleBox(
                          enabled: pairMapWithWorkout,
                          onChanged: onPairMapChanged,
                        ),
                        const SizedBox(height: 12),
                        _DualActionButtons(
                          primaryLabel: pairMapWithWorkout
                              ? 'Treino + Mapa'
                              : 'Iniciar treino',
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
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: QueimaiTheme.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: QueimaiTheme.border),
              ),
              child: RouteMapPreview(
                route: route,
                padding: 22,
                showMarkers: true,
                strokeWidth: 4.2,
                showAttribution: true,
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
    required this.pairMapWithWorkout,
    required this.showSimulatorButton,
    required this.onPairMapChanged,
    required this.onExportZwo,
    this.onEditWorkout,
    this.onDeleteWorkout,
    required this.onStartWorkout,
    required this.onStartSimulator,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;
  final double chartHeight;
  final bool pairMapWithWorkout;
  final bool showSimulatorButton;
  final ValueChanged<bool> onPairMapChanged;
  final VoidCallback onExportZwo;
  final VoidCallback? onEditWorkout;
  final VoidCallback? onDeleteWorkout;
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
            const SizedBox(height: 8),
            _WorkoutManageActionsRow(
              isCustom: workout.isCustom,
              onEdit: onEditWorkout,
              onExportZwo: onExportZwo,
              onDelete: onDeleteWorkout,
            ),
            const SizedBox(height: 12),
            _PairMapToggleBox(
              enabled: pairMapWithWorkout,
              onChanged: onPairMapChanged,
            ),
            const SizedBox(height: 14),
            _DualActionButtons(
              primaryLabel: pairMapWithWorkout
                  ? 'Iniciar treino + mapa'
                  : 'Iniciar treino (ERG)',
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
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: QueimaiTheme.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: RouteMapPreview(
        route: route,
        padding: 6,
        showMarkers: false,
        strokeWidth: 2.4,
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: QueimaiTheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: QueimaiTheme.primary.withValues(alpha: 0.35),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 16,
                    color: QueimaiTheme.primarySoft,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ao iniciar, você escolherá qual treino ERG rodar neste mapa.',
                      style: TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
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

/// Lightweight toggle inside Workout preview cards: when enabled, starting
/// the workout opens [_SelectRouteDialog] on demand (so 100+ routes are never
/// rendered inside every accordion card).
class _PairMapToggleBox extends StatelessWidget {
  const _PairMapToggleBox({
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: QueimaiTheme.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enabled
              ? QueimaiTheme.primary.withValues(alpha: 0.45)
              : QueimaiTheme.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.route_rounded,
            size: 18,
            color: enabled
                ? QueimaiTheme.primarySoft
                : QueimaiTheme.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pedalar em um mapa',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                Text(
                  enabled
                      ? 'Você escolherá a pista ao iniciar o treino.'
                      : 'Opcional · acompanhar o treino em uma rota virtual.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: enabled,
            activeTrackColor: QueimaiTheme.primary,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// On-demand lazy dialog to pick a Workout (with visual bar chart preview)
/// right before starting a combined Route + ERG Workout session.
class _SelectWorkoutDialog extends StatelessWidget {
  const _SelectWorkoutDialog({
    required this.workouts,
    required this.ftpW,
    required this.efficiency,
    this.initialSelectedId,
  });

  final List<WorkoutPlan> workouts;
  final int ftpW;
  final double efficiency;
  final String? initialSelectedId;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: QueimaiTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: QueimaiTheme.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.bar_chart_rounded,
                    color: QueimaiTheme.primarySoft,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Escolher treino ERG',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              const Text(
                'Toque no treino para iniciar no mapa escolhido:',
                style: TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: workouts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final w = workouts[index];
                    final estKcal = w.estimatedKcal(
                      ftpW: ftpW,
                      efficiency: efficiency,
                    );
                    final isPrev = w.id == initialSelectedId;
                    return _WorkoutPreviewCard(
                      workout: w,
                      ftpW: ftpW,
                      estimatedKcal: estKcal,
                      selected: isPrev,
                      onTap: () => Navigator.of(context).pop(w),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// On-demand lazy dialog to pick a Route map (with visual map silhouette preview)
/// right before starting a combined ERG Workout + Map session.
class _SelectRouteDialog extends StatelessWidget {
  const _SelectRouteDialog({
    required this.routes,
    this.initialSelectedId,
  });

  final List<RouteTrack> routes;
  final String? initialSelectedId;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: QueimaiTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: QueimaiTheme.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.route_rounded,
                    color: QueimaiTheme.primarySoft,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Escolher mapa da pista',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              const Text(
                'Toque no mapa onde deseja pedalar este treino:',
                style: TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: routes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final r = routes[index];
                    final isPrev = r.id == initialSelectedId;
                    return _RouteMiniPreviewCard(
                      route: r,
                      selected: isPrev,
                      onTap: () => Navigator.of(context).pop(r),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkoutPreviewCard extends StatelessWidget {
  const _WorkoutPreviewCard({
    required this.workout,
    required this.ftpW,
    required this.estimatedKcal,
    required this.selected,
    required this.onTap,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? QueimaiTheme.primary.withValues(alpha: 0.14)
          : QueimaiTheme.background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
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
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                    label: workout.isCustom ? 'MEU' : workout.sourceFormat,
                    color: workout.isCustom
                        ? QueimaiTheme.success
                        : QueimaiTheme.primary,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${Treino.formatDuration(workout.totalDurationSeconds)} · ${workout.blocks.length} blocos · ~${estimatedKcal.round()} kcal',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 11.5,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 52,
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 3),
                decoration: BoxDecoration(
                  color: QueimaiTheme.surface,
                  borderRadius: BorderRadius.circular(10),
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
                height: 64,
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: QueimaiTheme.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: QueimaiTheme.border),
                ),
                child: RouteMapPreview(
                  route: route,
                  padding: 10,
                  showMarkers: false,
                  strokeWidth: 2.8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkoutManageActionsRow extends StatelessWidget {
  const _WorkoutManageActionsRow({
    required this.isCustom,
    required this.onExportZwo,
    this.onEdit,
    this.onDelete,
  });

  final bool isCustom;
  final VoidCallback onExportZwo;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        if (isCustom && onEdit != null)
          OutlinedButton.icon(
            onPressed: onEdit,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            icon: const Icon(Icons.edit_rounded, size: 15),
            label: const Text('Editar', style: TextStyle(fontSize: 12)),
          ),
        OutlinedButton.icon(
          onPressed: onExportZwo,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          icon: const Icon(Icons.download_rounded, size: 15),
          label: const Text('Exportar .ZWO', style: TextStyle(fontSize: 12)),
        ),
        if (isCustom && onDelete != null)
          OutlinedButton.icon(
            onPressed: onDelete,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              foregroundColor: QueimaiTheme.danger,
              side: BorderSide(
                color: QueimaiTheme.danger.withValues(alpha: 0.4),
              ),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 15),
            label: const Text('Excluir', style: TextStyle(fontSize: 12)),
          ),
      ],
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
