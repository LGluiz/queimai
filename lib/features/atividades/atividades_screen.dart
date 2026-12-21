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
/// 1. **Rotas**: import `.gpx`/`.fit` routes and simulate real elevation slopes.
/// 2. **Treinos**: import `.zwo`/`.mrc`/`.erg`/`.fit` workouts (or pick presets)
///    and ride them with automatic ERG power control.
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
          activeRoute: _viewModel.selectedRoute,
          gradeDifficultyScale: _viewModel.difficultyScale,
          loopRoute: _viewModel.loopRoute,
        ),
      ),
    );
  }

  void _startWorkout(
    BuildContext context, {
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
          activeWorkout: _viewModel.selectedWorkout,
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
        listenable: Listenable.merge([_viewModel, widget.perfilStore]),
        builder: (context, _) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _TabSwitcher(
                    activeTab: _viewModel.activeTab,
                    onSelect: _viewModel.setTab,
                  ),
                  const SizedBox(height: 14),
                  if (_viewModel.statusMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (_viewModel.isError
                                ? QueimaiTheme.danger
                                : QueimaiTheme.success)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: (_viewModel.isError
                                  ? QueimaiTheme.danger
                                  : QueimaiTheme.success)
                              .withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        _viewModel.statusMessage!,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_viewModel.activeTab == AtividadesTab.rotas)
                    ..._buildRotasContent(context)
                  else
                    ..._buildTreinosContent(context),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildRotasContent(BuildContext context) {
    final route = _viewModel.selectedRoute;
    final previewPos = route.positionAt(0);

    return [
      FilledButton.icon(
        onPressed: _viewModel.isImporting ? null : _viewModel.importRouteFile,
        icon: _viewModel.isImporting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.upload_file_rounded),
        label: Text(
          _viewModel.isImporting
              ? 'Lendo arquivo...'
              : 'Importar rota .GPX ou .FIT',
        ),
      ),
      const SizedBox(height: 16),
      _SelectedRoutePreviewCard(route: route, previewPos: previewPos),
      const SizedBox(height: 14),
      _DifficultyCard(
        scale: _viewModel.difficultyScale,
        onChanged: _viewModel.setDifficultyScale,
        loopRoute: _viewModel.loopRoute,
        onLoopChanged: _viewModel.setLoopRoute,
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: () => _startRouteSimulation(context),
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 58),
          textStyle: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        icon: const Icon(Icons.route_rounded, size: 24),
        label: const Text('Simular esta rota'),
      ),
      if (!widget.bleManager.isTrainerConnected) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _startRouteSimulation(context, withSimulator: true),
          icon: const Icon(Icons.bolt_rounded, size: 20),
          label: const Text('Testar rota no Simulador'),
        ),
      ],
      const SizedBox(height: 22),
      const Text(
        'ROTAS DISPONÍVEIS',
        style: TextStyle(
          color: QueimaiTheme.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
      const SizedBox(height: 8),
      ..._viewModel.routes.map((item) {
        final selected = item.id == route.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _RouteOptionTile(
            route: item,
            selected: selected,
            onTap: () => _viewModel.selectRoute(item),
          ),
        );
      }),
    ];
  }

  List<Widget> _buildTreinosContent(BuildContext context) {
    final workout = _viewModel.selectedWorkout;
    final perfil = widget.perfilStore.perfil;
    final estKcal = workout.estimatedKcal(
      ftpW: perfil.ftpW,
      efficiency: perfil.eficiencia,
    );

    return [
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed:
                  _viewModel.isImporting ? null : _viewModel.importWorkoutFile,
              icon: _viewModel.isImporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.upload_file_rounded),
              label: Text(
                _viewModel.isImporting
                    ? 'Lendo treino...'
                    : 'Importar .ZWO / .MRC / .FIT',
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      InkWell(
        onTap: () => _openPerfil(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: QueimaiTheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: QueimaiTheme.border),
          ),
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
                  'FTP configurado: ${perfil.ftpW} W (toque para ajustar)',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: QueimaiTheme.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      _SelectedWorkoutPreviewCard(
        workout: workout,
        ftpW: perfil.ftpW,
        estimatedKcal: estKcal,
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: () => _startWorkout(context),
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 58),
          textStyle: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        icon: const Icon(Icons.fitness_center_rounded, size: 22),
        label: const Text('Iniciar treino (ERG automático)'),
      ),
      if (!widget.bleManager.isTrainerConnected) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _startWorkout(context, withSimulator: true),
          icon: const Icon(Icons.bolt_rounded, size: 20),
          label: const Text('Testar treino no Simulador'),
        ),
      ],
      const SizedBox(height: 22),
      const Text(
        'TREINOS DISPONÍVEIS',
        style: TextStyle(
          color: QueimaiTheme.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
      const SizedBox(height: 8),
      ..._viewModel.workouts.map((item) {
        final selected = item.id == workout.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _WorkoutOptionTile(
            workout: item,
            selected: selected,
            onTap: () => _viewModel.selectWorkout(item),
          ),
        );
      }),
    ];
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
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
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

class _SelectedWorkoutPreviewCard extends StatelessWidget {
  const _SelectedWorkoutPreviewCard({
    required this.workout,
    required this.ftpW,
    required this.estimatedKcal,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    workout.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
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
            const SizedBox(height: 6),
            Text(
              workout.description,
              style: const TextStyle(
                color: QueimaiTheme.textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              height: 120,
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
            const SizedBox(height: 12),
            Row(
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
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkoutOptionTile extends StatelessWidget {
  const _WorkoutOptionTile({
    required this.workout,
    required this.selected,
    required this.onTap,
  });

  final WorkoutPlan workout;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? QueimaiTheme.primary : QueimaiTheme.border,
          width: selected ? 1.8 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected
                    ? QueimaiTheme.primary
                    : QueimaiTheme.textSecondary,
              ),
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
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${Treino.formatDuration(workout.totalDurationSeconds)} · ${workout.blocks.length} blocos · ${workout.sourceFormat}',
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 12,
                        fontFeatures: QueimaiTheme.tabularFigures,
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

class _SelectedRoutePreviewCard extends StatelessWidget {
  const _SelectedRoutePreviewCard({
    required this.route,
    required this.previewPos,
  });

  final RouteTrack route;
  final RoutePosition previewPos;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    route.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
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
              height: 185,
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
            Row(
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
            ),
          ],
        ),
      ),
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
              fontSize: 17,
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

class _DifficultyCard extends StatelessWidget {
  const _DifficultyCard({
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
    (0.5, '50% (Leve)'),
    (0.75, '75%'),
    (1.0, '100% (Real)'),
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'REALISMO DAS SUBIDAS NO ROLO',
              style: TextStyle(
                color: QueimaiTheme.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _options.map((opt) {
                final selected = (scale - opt.$1).abs() < 0.01;
                return ChoiceChip(
                  label: Text(
                    opt.$2,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  selected: selected,
                  selectedColor: QueimaiTheme.primary.withValues(alpha: 0.25),
                  onSelected: (_) => onChanged(opt.$1),
                );
              }).toList(),
            ),
            const Divider(height: 20),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              activeTrackColor: QueimaiTheme.primary,
              title: const Text(
                'Repetir voltas (Loop de circuito)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Ao completar 100%, inicia automaticamente a próxima volta sem parar o pedal.',
                style: TextStyle(
                  fontSize: 12,
                  color: QueimaiTheme.textSecondary,
                ),
              ),
              value: loopRoute,
              onChanged: onLoopChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteOptionTile extends StatelessWidget {
  const _RouteOptionTile({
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? QueimaiTheme.primary : QueimaiTheme.border,
          width: selected ? 1.8 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected
                    ? QueimaiTheme.primary
                    : QueimaiTheme.textSecondary,
              ),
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
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${route.totalDistanceKm.toStringAsFixed(1)} km · +${route.elevationGainM.round()} m · ${route.sourceFormat}',
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 12,
                        fontFeatures: QueimaiTheme.tabularFigures,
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
