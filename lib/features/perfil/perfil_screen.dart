import 'package:flutter/material.dart';
import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/calc/zonas.dart';
import 'package:queimai/core/models/perfil.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/widgets/hold_repeat_button.dart';
import 'package:queimai/widgets/status_chip.dart';

/// Dedicated screen to configure local cyclist metrics (FTP, weight, age,
/// max HR, and calorie efficiency).
class PerfilScreen extends StatelessWidget {
  const PerfilScreen({
    super.key,
    required this.perfilStore,
  });

  final PerfilStore perfilStore;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Perfil e Zonas',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListenableBuilder(
        listenable: perfilStore,
        builder: (context, _) {
          final p = perfilStore.perfil;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                children: [
                  _NumericStepperCard(
                    title: 'FTP (Potência no limiar)',
                    subtitle: 'Define suas zonas Z1–Z6 e a potência dos treinos estruturados.',
                    valueLabel: '${p.ftpW} W',
                    accent: QueimaiTheme.primary,
                    onDecrement: () => perfilStore.update(
                      p.copyWith(ftpW: (p.ftpW - 5).clamp(60, 500)),
                    ),
                    onIncrement: () => perfilStore.update(
                      p.copyWith(ftpW: (p.ftpW + 5).clamp(60, 500)),
                    ),
                    stepLabel: '5 W',
                  ),
                  const SizedBox(height: 12),
                  _NumericStepperCard(
                    title: 'Peso',
                    subtitle: 'Referência para W/kg e futuras simulações.',
                    valueLabel: '${p.pesoKg.toStringAsFixed(0)} kg',
                    onDecrement: () => perfilStore.update(
                      p.copyWith(pesoKg: (p.pesoKg - 1).clamp(35, 180)),
                    ),
                    onIncrement: () => perfilStore.update(
                      p.copyWith(pesoKg: (p.pesoKg + 1).clamp(35, 180)),
                    ),
                    stepLabel: '1 kg',
                  ),
                  const SizedBox(height: 12),
                  _NumericStepperCard(
                    title: 'Idade',
                    subtitle:
                        'FC máxima estimada: ${ZonasCalc.estimateMaxHr(p.idade)} bpm (220 − idade).',
                    valueLabel: '${p.idade} anos',
                    onDecrement: () => perfilStore.update(
                      p.copyWith(idade: (p.idade - 1).clamp(12, 95)),
                    ),
                    onIncrement: () => perfilStore.update(
                      p.copyWith(idade: (p.idade + 1).clamp(12, 95)),
                    ),
                    stepLabel: '1 ano',
                  ),
                  const SizedBox(height: 12),
                  _NumericStepperCard(
                    title: 'FC máxima',
                    subtitle: 'Usada para calcular as zonas cardíacas Z1–Z5.',
                    valueLabel: '${p.fcMax} bpm',
                    accent: QueimaiTheme.danger,
                    onDecrement: () => perfilStore.update(
                      p.copyWith(fcMaxCustom: (p.fcMax - 1).clamp(120, 220)),
                    ),
                    onIncrement: () => perfilStore.update(
                      p.copyWith(fcMaxCustom: (p.fcMax + 1).clamp(120, 220)),
                    ),
                    stepLabel: '1 bpm',
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Eficiência metabólica',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              StatusChip(
                                label: '${(p.eficiencia * 100).round()}%',
                                color: QueimaiTheme.primary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Padrão 25% (1 kJ ≈ 1 kcal). Valores menores aumentam o gasto estimado.',
                            style: TextStyle(
                              color: QueimaiTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          Slider(
                            value: p.eficiencia.clamp(
                              CaloriasCalc.minEfficiency,
                              CaloriasCalc.maxEfficiency,
                            ),
                            min: CaloriasCalc.minEfficiency,
                            max: CaloriasCalc.maxEfficiency,
                            divisions: 5,
                            activeColor: QueimaiTheme.primary,
                            onChanged: (val) => perfilStore.update(
                              p.copyWith(eficiencia: val),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _ZonesPreviewCard(perfil: p),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NumericStepperCard extends StatelessWidget {
  const _NumericStepperCard({
    required this.title,
    required this.subtitle,
    required this.valueLabel,
    required this.onDecrement,
    required this.onIncrement,
    required this.stepLabel,
    this.accent,
  });

  final String title;
  final String subtitle;
  final String valueLabel;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final String stepLabel;
  final Color? accent;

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: QueimaiTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  valueLabel,
                  style: TextStyle(
                    color: accent ?? QueimaiTheme.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: HoldRepeatButton(
                    onStep: onDecrement,
                    icon: Icons.remove_rounded,
                    label: stepLabel,
                    height: 44,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HoldRepeatButton(
                    onStep: onIncrement,
                    icon: Icons.add_rounded,
                    label: stepLabel,
                    filled: true,
                    height: 44,
                    fontSize: 14,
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

class _ZonesPreviewCard extends StatelessWidget {
  const _ZonesPreviewCard({required this.perfil});

  final Perfil perfil;

  @override
  Widget build(BuildContext context) {
    final ftp = perfil.ftpW;
    final rows = [
      (PowerZone.z1, '< ${(ftp * 0.56).round()} W'),
      (PowerZone.z2, '${(ftp * 0.56).round()}–${(ftp * 0.75).round()} W'),
      (PowerZone.z3, '${(ftp * 0.76).round()}–${(ftp * 0.90).round()} W'),
      (PowerZone.z4, '${(ftp * 0.91).round()}–${(ftp * 1.05).round()} W'),
      (PowerZone.z5, '${(ftp * 1.06).round()}–${(ftp * 1.20).round()} W'),
      (PowerZone.z6, '> ${(ftp * 1.20).round()} W'),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SUAS ZONAS DE POTÊNCIA (FTP $ftp W)',
              style: const TextStyle(
                color: QueimaiTheme.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 10),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    StatusChip(
                      label: row.$1.code,
                      color: QueimaiTheme.colorForPowerZone(row.$1),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        row.$1.label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      row.$2,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
