import 'package:flutter/material.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/resumo/resumo_screen.dart';
import 'package:queimai/widgets/status_chip.dart';

/// Dedicated screen displaying all locally saved workouts (SharedPreferences).
class HistoricoScreen extends StatelessWidget {
  const HistoricoScreen({
    super.key,
    required this.historyStore,
  });

  final TreinoHistoryStore historyStore;

  void _openDetail(BuildContext context, Treino treino) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResumoScreen(
          treino: treino,
          historyStore: historyStore,
          fromHistory: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Histórico de treinos',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListenableBuilder(
        listenable: historyStore,
        builder: (context, _) {
          final treinos = historyStore.treinos;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _TotalsCard(historyStore: historyStore),
                  const SizedBox(height: 18),
                  if (treinos.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 40,
                              color: QueimaiTheme.textSecondary.withValues(
                                alpha: 0.7,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Nenhum treino salvo ainda',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Quando você finalizar um pedal, ele aparece aqui pronto para consultar e compartilhar.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: QueimaiTheme.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...treinos.map(
                      (treino) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _TreinoListCard(
                          treino: treino,
                          onTap: () => _openDetail(context, treino),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.historyStore});

  final TreinoHistoryStore historyStore;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'TOTAIS ACUMULADOS',
              style: TextStyle(
                color: QueimaiTheme.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _TotalMetric(
                    label: 'Treinos',
                    value: '${historyStore.treinos.length}',
                  ),
                ),
                Expanded(
                  child: _TotalMetric(
                    label: 'Queimado',
                    value: '${historyStore.totalKcal.round()} kcal',
                    accent: QueimaiTheme.primary,
                  ),
                ),
                Expanded(
                  child: _TotalMetric(
                    label: 'Distância',
                    value:
                        '${historyStore.totalDistanceKm.toStringAsFixed(1)} km',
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

class _TotalMetric extends StatelessWidget {
  const _TotalMetric({
    required this.label,
    required this.value,
    this.accent,
  });

  final String label;
  final String value;
  final Color? accent;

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
            style: TextStyle(
              color: accent ?? QueimaiTheme.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: QueimaiTheme.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _TreinoListCard extends StatelessWidget {
  const _TreinoListCard({
    required this.treino,
    required this.onTap,
  });

  final Treino treino;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Treino.formatDateShort(treino.fim),
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ),
                  StatusChip(
                    label: '${treino.kcal.round()} kcal',
                    color: QueimaiTheme.primary,
                    icon: Icons.local_fire_department_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${Treino.formatDuration(treino.duracaoAtivaSeg)} · ${treino.potenciaMediaW} W méd · ${treino.distanciaKm.toStringAsFixed(2)} km',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: QueimaiTheme.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
