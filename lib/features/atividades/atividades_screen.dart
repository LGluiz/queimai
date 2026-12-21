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
import 'package:queimai/features/perfil/perfil_screen.dart';
import 'package:queimai/widgets/route_elevation_canvas.dart';
import 'package:queimai/widgets/route_map_canvas.dart';
import 'package:queimai/widgets/status_chip.dart';
import 'package:queimai/widgets/workout_chart_canvas.dart';

/// Dedicated screen with two tabs:
/// 1. **Rotas**: browse/import `.gpx`/`.fit` routes and simulate real elevation slopes.
/// 2. **Treinos**: browse/import `.zwo`/`.mrc`/`.erg`/`.fit` workouts and ride them
///    with automatic ERG power control.
///
/// Layout adapts cleanly between:
/// - **Portrait / mobile**: all routes or workouts shown immediately as expandable
///   accordion cards with inline preview, compact settings, and side-by-side actions.
/// - **Landscape / tablet**: full-width master-detail split view with the complete
///   list on the left and the rich interactive preview + actions on the right.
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

  void _startRouteSimulation(
    BuildContext context, {
    required RouteTrack route,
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
          activeRoute: route,
          gradeDifficultyScale: _viewModel.difficultyScale,
          loopRoute: _viewModel.loopRoute,
        ),
      ),
    );
  }

  void _startWorkout(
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
          activeWorkout: workout,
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

  /// Vertical / mobile layout:
  /// All routes or workouts are visible immediately; tapping any item expands
  /// its inline accordion preview with compact settings and side-by-side buttons.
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
                    expanded: expanded,
                    difficultyScale: _viewModel.difficultyScale,
                    loopRoute: _viewModel.loopRoute,
                    showSimulatorButton: showSimulatorBtn,
                    onToggle: () => _viewModel.toggleRouteAccordion(route),
                    onDifficultyChanged: _viewModel.setDifficultyScale,
                    onLoopChanged: _viewModel.setLoopRoute,
                    onStartRoute: () => _startRouteSimulation(
                      context,
                      route: route,
                    ),
                    onStartSimulator: () => _startRouteSimulation(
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
                    showSimulatorButton: showSimulatorBtn,
                    onToggle: () => _viewModel.toggleWorkoutAccordion(workout),
                    onStartWorkout: () => _startWorkout(
                      context,
                      workout: workout,
                    ),
                    onStartSimulator: () => _startWorkout(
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

  /// Landscape / tablet layout:
  /// Uses full horizontal screen width with a compact top toolbar and a
  /// side-by-side master (list of all routes/workouts) + detail preview pane.
  Widget _buildSplitLayout(BuildContext context, BoxConstraints constraints) {
    final isRotas = _viewModel.activeTab == AtividadesTab.rotas;
    final perfil = widget.perfilStore.perfil;
    final showSimulatorBtn = !widget.bleManager.isTrainerConnected;
    final isCompactHeight = constraints.maxHeight < 520;
    final mapHeight = isCompactHeight
        ? 150.0
        : (constraints.maxHeight * 0.34).clamp(200.0, 300.0);
    final chartHeight = isCompactHeight
        ? 110.0
        : (constraints.maxHeight * 0.28).clamp(150.0, 230.0);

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
              // Compact horizontal toolbar: Tabs + FTP pill + Import action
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
                    // Right pane: Live detail preview + compact settings + side-by-side buttons
                    Expanded(
                      flex: 58,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: isRotas
                            ? _RouteDetailPanel(
                                route: _viewModel.selectedRoute,
                                mapHeight: mapHeight,
                                difficultyScale: _viewModel.difficultyScale,
                                loopRoute: _viewModel.loopRoute,
                                showSimulatorButton: showSimulatorBtn,
                                onDifficultyChanged:
                                    _viewModel.setDifficultyScale,
                                onLoopChanged: _viewModel.setLoopRoute,
                                onStartRoute: () => _startRouteSimulation(
                                  context,
                                  route: _viewModel.selectedRoute,
                                ),
                                onStartSimulator: () => _startRouteSimulation(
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
                                showSimulatorButton: showSimulatorBtn,
                                onStartWorkout: () => _startWorkout(
                                  context,
                                  workout: _viewModel.selectedWorkout,
                                ),
                                onStartSimulator: () => _startWorkout(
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
        minimumSize: Size(0, compact ? 44 : 44),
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

/// Expandable accordion card for a Route in portrait/mobile view.
class _RouteAccordionCard extends StatelessWidget {
  const _RouteAccordionCard({
    required this.route,
    required this.expanded,
    required this.difficultyScale,
    required this.loopRoute,
    required this.showSimulatorButton,
    required this.onToggle,
    required this.onDifficultyChanged,
    required this.onLoopChanged,
    required this.onStartRoute,
    required this.onStartSimulator,
  });

  final RouteTrack route;
  final bool expanded;
  final double difficultyScale;
  final bool loopRoute;
  final bool showSimulatorButton;
  final VoidCallback onToggle;
  final ValueChanged<double> onDifficultyChanged;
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
                          height: 168,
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
                          scale: difficultyScale,
                          onChanged: onDifficultyChanged,
                          loopRoute: loopRoute,
                          onLoopChanged: onLoopChanged,
                        ),
                        const SizedBox(height: 12),
                        _DualActionButtons(
                          primaryLabel: 'Simular rota',
                          primaryIcon: Icons.route_rounded,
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

/// Expandable accordion card for a Workout (ERG) in portrait/mobile view.
class _WorkoutAccordionCard extends StatelessWidget {
  const _WorkoutAccordionCard({
    required this.workout,
    required this.ftpW,
    required this.estimatedKcal,
    required this.expanded,
    required this.showSimulatorButton,
    required this.onToggle,
    required this.onStartWorkout,
    required this.onStartSimulator,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;
  final bool expanded;
  final bool showSimulatorButton;
  final VoidCallback onToggle;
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
                        const SizedBox(height: 12),
                        _DualActionButtons(
                          primaryLabel: 'Iniciar treino',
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

/// Master list tile for split-view (landscape / tablet) Routes.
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

/// Master list tile for split-view (landscape / tablet) Workouts.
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

/// Detail preview card on the right pane of landscape / tablet split view.
class _RouteDetailPanel extends StatelessWidget {
  const _RouteDetailPanel({
    required this.route,
    required this.mapHeight,
    required this.difficultyScale,
    required this.loopRoute,
    required this.showSimulatorButton,
    required this.onDifficultyChanged,
    required this.onLoopChanged,
    required this.onStartRoute,
    required this.onStartSimulator,
  });

  final RouteTrack route;
  final double mapHeight;
  final double difficultyScale;
  final bool loopRoute;
  final bool showSimulatorButton;
  final ValueChanged<double> onDifficultyChanged;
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
              height: 54,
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
              scale: difficultyScale,
              onChanged: onDifficultyChanged,
              loopRoute: loopRoute,
              onLoopChanged: onLoopChanged,
            ),
            const SizedBox(height: 14),
            _DualActionButtons(
              primaryLabel: 'Simular rota',
              primaryIcon: Icons.route_rounded,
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

/// Detail preview card on the right pane of landscape / tablet split view for Workouts.
class _WorkoutDetailPanel extends StatelessWidget {
  const _WorkoutDetailPanel({
    required this.workout,
    required this.ftpW,
    required this.estimatedKcal,
    required this.chartHeight,
    required this.showSimulatorButton,
    required this.onStartWorkout,
    required this.onStartSimulator,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;
  final double chartHeight;
  final bool showSimulatorButton;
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
            const SizedBox(height: 14),
            _DualActionButtons(
              primaryLabel: 'Iniciar treino (ERG)',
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

/// Compact inline route settings: 50% / 75% / 100% realism + Loop/Circuito switch.
class _CompactRouteSettings extends StatelessWidget {
  const _CompactRouteSettings({
    required this.scale,
    required this.onChanged,
    required this.loopRoute,
    required this.onLoopChanged,
  });

  final double scale;
  final ValueChanged<double> onChanged;
  final bool loopRoute;
  final ValueChanged<bool> onLoopChanged;

  static const _options = [
    (0.5, '50% Leve'),
    (0.75, '75%'),
    (1.0, '100% Real'),
  ];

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
          Row(
            children: [
              const Text(
                'SUBIDAS',
                style: TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _options.map((opt) {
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 0,
                      ),
                      selected: selected,
                      selectedColor:
                          QueimaiTheme.primary.withValues(alpha: 0.25),
                      onSelected: (_) => onChanged(opt.$1),
                    );
                  }).toList(),
                ),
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
}

/// Two side-by-side buttons: primary ride button + simulator test button.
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
