import 'package:queimai/core/models/workout_plan.dart';

/// Built-in structured ERG workouts ready to ride out-of-the-box.
abstract final class SampleWorkouts {
  static List<WorkoutPlan> all() => [
        tirosZ4OitoVezes(),
        sweetSpot2x10(),
        giroRapido20Min(),
      ];

  /// Exact classic interval workout:
  /// 10m Z1 warmup -> 5m Z3 -> 8x (30s Z4 + 1m30s Z2) -> 5m Z3 -> 5m Z1 cooldown.
  static WorkoutPlan tirosZ4OitoVezes() {
    final blocks = <WorkoutBlock>[
      const WorkoutBlock(
        label: 'Aquecimento · Z1',
        durationSeconds: 10 * 60,
        startFtpFraction: 0.48,
        endFtpFraction: 0.55,
      ),
      const WorkoutBlock(
        label: 'Tempo · Z3',
        durationSeconds: 5 * 60,
        startFtpFraction: 0.83,
      ),
    ];

    for (var i = 1; i <= 8; i++) {
      blocks.add(
        WorkoutBlock(
          label: 'Tiro $i/8 · Z4',
          durationSeconds: 30,
          startFtpFraction: 0.98,
        ),
      );
      blocks.add(
        WorkoutBlock(
          label: 'Descanso $i/8 · Z2',
          durationSeconds: 90,
          startFtpFraction: 0.65,
        ),
      );
    }

    blocks.addAll(const [
      WorkoutBlock(
        label: 'Bloco final · Z3',
        durationSeconds: 5 * 60,
        startFtpFraction: 0.83,
      ),
      WorkoutBlock(
        label: 'Desaquecimento · Z1',
        durationSeconds: 5 * 60,
        startFtpFraction: 0.55,
        endFtpFraction: 0.45,
      ),
    ]);

    return WorkoutPlan(
      id: 'preset_tiros_z4_8x',
      name: 'Tiros Z4 (8× 30s / 1m30s)',
      description:
          '10m Z1 → 5m Z3 → 8× (30s Z4 + 1m30s Z2) → 5m Z3 → 5m desaquecimento.',
      sourceFormat: 'TREINO',
      blocks: blocks,
    );
  }

  static WorkoutPlan sweetSpot2x10() {
    return const WorkoutPlan(
      id: 'preset_sweet_spot',
      name: 'Sweet Spot 2× 10 min',
      description:
          '8m aquecimento → 2× 10m em 88% FTP (5m Z2 entre blocos) → 5m desaquecimento.',
      sourceFormat: 'TREINO',
      blocks: [
        WorkoutBlock(
          label: 'Aquecimento · Z1',
          durationSeconds: 8 * 60,
          startFtpFraction: 0.48,
          endFtpFraction: 0.62,
        ),
        WorkoutBlock(
          label: 'Sweet Spot 1/2 · Z3',
          durationSeconds: 10 * 60,
          startFtpFraction: 0.88,
        ),
        WorkoutBlock(
          label: 'Recuperação · Z2',
          durationSeconds: 5 * 60,
          startFtpFraction: 0.62,
        ),
        WorkoutBlock(
          label: 'Sweet Spot 2/2 · Z3',
          durationSeconds: 10 * 60,
          startFtpFraction: 0.88,
        ),
        WorkoutBlock(
          label: 'Desaquecimento · Z1',
          durationSeconds: 5 * 60,
          startFtpFraction: 0.55,
          endFtpFraction: 0.45,
        ),
      ],
    );
  }

  static WorkoutPlan giroRapido20Min() {
    return const WorkoutPlan(
      id: 'preset_giro_20',
      name: 'Giro Rápido 20 min',
      description: 'Aquecimento curto + ritmo constante Z2/Z3 para queimar rápido.',
      sourceFormat: 'TREINO',
      blocks: [
        WorkoutBlock(
          label: 'Aquecimento · Z1',
          durationSeconds: 4 * 60,
          startFtpFraction: 0.50,
          endFtpFraction: 0.65,
        ),
        WorkoutBlock(
          label: 'Resistência · Z2',
          durationSeconds: 6 * 60,
          startFtpFraction: 0.72,
        ),
        WorkoutBlock(
          label: 'Tempo · Z3',
          durationSeconds: 6 * 60,
          startFtpFraction: 0.84,
        ),
        WorkoutBlock(
          label: 'Desaquecimento · Z1',
          durationSeconds: 4 * 60,
          startFtpFraction: 0.58,
          endFtpFraction: 0.45,
        ),
      ],
    );
  }
}
