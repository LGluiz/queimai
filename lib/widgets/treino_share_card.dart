import 'package:flutter/material.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/theme/queimai_theme.dart';

/// Visual summary card rendered both on ResumoScreen and exported as a PNG
/// image via RepaintBoundary for posting on social media / messaging apps.
class TreinoShareCard extends StatelessWidget {
  const TreinoShareCard({
    super.key,
    required this.treino,
  });

  final Treino treino;

  @override
  Widget build(BuildContext context) {
    final hasHr = treino.fcMediaBpm != null;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFF10131B),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: QueimaiTheme.primary.withValues(alpha: 0.5),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                color: QueimaiTheme.primary,
                size: 26,
              ),
              const SizedBox(width: 8),
              const Text(
                'QUEIMAI',
                style: TextStyle(
                  color: QueimaiTheme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  Treino.formatDateShort(treino.fim),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            decoration: BoxDecoration(
              color: QueimaiTheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: QueimaiTheme.primary.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CALORIAS QUEIMADAS',
                  style: TextStyle(
                    color: QueimaiTheme.primarySoft,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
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
                          '${treino.kcal.round()}',
                          style: const TextStyle(
                            color: QueimaiTheme.textPrimary,
                            fontSize: 56,
                            fontWeight: FontWeight.w900,
                            height: 1.0,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'kcal',
                      style: TextStyle(
                        color: QueimaiTheme.primarySoft,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${treino.kj.toStringAsFixed(0)} kJ',
                      style: const TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _ShareStatTile(
                  label: 'Tempo ativo',
                  value: Treino.formatDuration(treino.duracaoAtivaSeg),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ShareStatTile(
                  label: 'Distância',
                  value: '${treino.distanciaKm.toStringAsFixed(2)} km',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ShareStatTile(
                  label: 'Potência média',
                  value: '${treino.potenciaMediaW} W',
                  subvalue: 'Máx ${treino.potenciaMaxW} W',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ShareStatTile(
                  label: hasHr ? 'Batimento' : 'Cadência média',
                  value: hasHr
                      ? '${treino.fcMediaBpm} bpm'
                      : '${treino.cadenciaMediaRpm} rpm',
                  subvalue: hasHr
                      ? (treino.fcMaxBpm != null
                            ? 'Máx ${treino.fcMaxBpm} bpm'
                            : 'Média')
                      : 'Ritmo médio',
                ),
              ),
            ],
          ),
          if (hasHr && treino.cadenciaMediaRpm > 0) ...[
            const SizedBox(height: 10),
            _ShareStatTile(
              label: 'Cadência média',
              value: '${treino.cadenciaMediaRpm} rpm',
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Abriu, conectou, pedalou.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (treino.ergAlvoW != null) ...[
                const SizedBox(width: 8),
                Text(
                  'ERG ${treino.ergAlvoW} W',
                  style: const TextStyle(
                    color: QueimaiTheme.primarySoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ShareStatTile extends StatelessWidget {
  const _ShareStatTile({
    required this.label,
    required this.value,
    this.subvalue,
  });

  final String label;
  final String value;
  final String? subvalue;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: QueimaiTheme.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                fontFeatures: QueimaiTheme.tabularFigures,
              ),
            ),
          ),
          if (subvalue != null) ...[
            const SizedBox(height: 2),
            Text(
              subvalue!,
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
        ],
      ),
    );
  }
}
