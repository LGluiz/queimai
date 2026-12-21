import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/atividades/atividades_view_model.dart';
import 'package:queimai/features/pedalando/pedalando_screen.dart';
import 'package:queimai/widgets/route_elevation_canvas.dart';
import 'package:queimai/widgets/route_map_canvas.dart';
import 'package:queimai/widgets/status_chip.dart';

/// Dedicated screen to import `.gpx`/`.fit` cycling routes, preview the virtual
/// map + elevation profile, choose slope realism, and launch route simulation.
class AtividadesScreen extends StatefulWidget {
  const AtividadesScreen({
    super.key,
    required this.bleManager,
    required this.historyStore,
  });

  final BleManager bleManager;
  final TreinoHistoryStore historyStore;

  @override
  State<AtividadesScreen> createState() => _AtividadesScreenState();
}

class _AtividadesScreenState extends State<AtividadesScreen> {
  late final AtividadesViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = AtividadesViewModel();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _startRouteSimulation(BuildContext context, {bool withSimulator = false}) {
    if (withSimulator && !widget.bleManager.isTrainerConnected) {
      widget.bleManager.startSimulator();
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PedalandoScreen(
          bleManager: widget.bleManager,
          historyStore: widget.historyStore,
          activeRoute: _viewModel.selectedRoute,
          gradeDifficultyScale: _viewModel.difficultyScale,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Atividades e Rotas',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          final route = _viewModel.selectedRoute;
          final previewPos = route.positionAt(0);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                children: [
                  FilledButton.icon(
                    onPressed: _viewModel.isImporting
                        ? null
                        : _viewModel.importRouteFile,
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
                  if (_viewModel.statusMessage != null) ...[
                    const SizedBox(height: 12),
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
                  ],
                  const SizedBox(height: 16),
                  _SelectedRoutePreviewCard(
                    route: route,
                    previewPos: previewPos,
                  ),
                  const SizedBox(height: 14),
                  _DifficultyCard(
                    scale: _viewModel.difficultyScale,
                    onChanged: _viewModel.setDifficultyScale,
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
                      onPressed: () => _startRouteSimulation(
                        context,
                        withSimulator: true,
                      ),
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
                ],
              ),
            ),
          );
        },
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
  });

  final double scale;
  final ValueChanged<double> onChanged;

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
