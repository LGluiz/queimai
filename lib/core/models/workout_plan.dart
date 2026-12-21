import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/calc/zonas.dart';

/// A single interval / segment inside a structured cycling workout.
class WorkoutBlock {
  const WorkoutBlock({
    required this.label,
    required this.durationSeconds,
    required this.startFtpFraction,
    double? endFtpFraction,
    this.fixedStartWatts,
    this.fixedEndWatts,
  }) : endFtpFraction = endFtpFraction ?? startFtpFraction;

  final String label;
  final int durationSeconds;

  /// Power target at start of block expressed as fraction of FTP (e.g. `0.95` = 95% FTP).
  final double startFtpFraction;

  /// Power target at end of block expressed as fraction of FTP (differs from
  /// [startFtpFraction] for warmups, cooldowns, and ramps).
  final double endFtpFraction;

  /// Optional absolute watts (for `.erg` files with fixed watt targets).
  final int? fixedStartWatts;
  final int? fixedEndWatts;

  bool get isRamp => (endFtpFraction - startFtpFraction).abs() > 0.01;

  double get avgFtpFraction => (startFtpFraction + endFtpFraction) / 2.0;

  /// Target watts at [progressInBlock] (`0.0` to `1.0`) for the given [ftpW]
  /// and intensity bias multiplier [biasScale].
  int targetWattsAt({
    required double progressInBlock,
    required int ftpW,
    double biasScale = 1.0,
  }) {
    final t = progressInBlock.clamp(0.0, 1.0);
    final double rawW;
    if (fixedStartWatts != null) {
      final endW = fixedEndWatts ?? fixedStartWatts!;
      rawW = fixedStartWatts! + (endW - fixedStartWatts!) * t;
    } else {
      final frac = startFtpFraction + (endFtpFraction - startFtpFraction) * t;
      rawW = frac * ftpW;
    }
    return (rawW * biasScale).round().clamp(40, 1000);
  }

  /// Representative [PowerZone] for coloring this block.
  PowerZone zoneForFtp(int ftpW) {
    final watts = targetWattsAt(progressInBlock: 0.5, ftpW: ftpW);
    return ZonasCalc.powerZone(powerW: watts, ftpW: ftpW) ?? PowerZone.z1;
  }
}

/// Live execution snapshot of a [WorkoutPlan] at a given elapsed second.
class WorkoutProgress {
  const WorkoutProgress({
    required this.blockIndex,
    required this.block,
    required this.nextBlock,
    required this.elapsedSeconds,
    required this.blockElapsedSeconds,
    required this.blockRemainingSeconds,
    required this.totalRemainingSeconds,
    required this.overallProgress,
    required this.targetWatts,
    required this.targetZone,
    required this.finished,
  });

  final int blockIndex;
  final WorkoutBlock block;
  final WorkoutBlock? nextBlock;
  final int elapsedSeconds;
  final int blockElapsedSeconds;
  final int blockRemainingSeconds;
  final int totalRemainingSeconds;
  final double overallProgress;
  final int targetWatts;
  final PowerZone targetZone;
  final bool finished;
}

/// Structured power-based cycling workout executed automatically in ERG mode.
class WorkoutPlan {
  const WorkoutPlan({
    required this.id,
    required this.name,
    required this.description,
    required this.sourceFormat,
    required this.blocks,
  });

  final String id;
  final String name;
  final String description;
  final String sourceFormat;
  final List<WorkoutBlock> blocks;

  int get totalDurationSeconds =>
      blocks.fold(0, (sum, b) => sum + b.durationSeconds);

  double get maxFtpFraction {
    var maxVal = 0.8;
    for (final b in blocks) {
      if (b.startFtpFraction > maxVal) maxVal = b.startFtpFraction;
      if (b.endFtpFraction > maxVal) maxVal = b.endFtpFraction;
    }
    return maxVal;
  }

  /// Estimates total kcal burned completing this workout at [ftpW].
  double estimatedKcal({
    required int ftpW,
    double efficiency = CaloriasCalc.defaultEfficiency,
  }) {
    var total = 0.0;
    for (final b in blocks) {
      final avgW = b.targetWattsAt(progressInBlock: 0.5, ftpW: ftpW);
      total += CaloriasCalc.kcalFromPower(
        powerW: avgW,
        elapsedSeconds: b.durationSeconds.toDouble(),
        efficiency: efficiency,
      );
    }
    return total;
  }

  /// Returns the start second of block [index].
  int startSecondOfBlock(int index) {
    var acc = 0;
    final limit = index.clamp(0, blocks.length);
    for (var i = 0; i < limit; i++) {
      acc += blocks[i].durationSeconds;
    }
    return acc;
  }

  /// Computes the active block, countdowns, and ERG target watts at [elapsedSeconds].
  WorkoutProgress stateAt({
    required int elapsedSeconds,
    required int ftpW,
    double biasScale = 1.0,
  }) {
    final total = totalDurationSeconds;
    if (blocks.isEmpty || total <= 0) {
      const empty = WorkoutBlock(
        label: 'Livre',
        durationSeconds: 0,
        startFtpFraction: 0.65,
      );
      return WorkoutProgress(
        blockIndex: 0,
        block: empty,
        nextBlock: null,
        elapsedSeconds: 0,
        blockElapsedSeconds: 0,
        blockRemainingSeconds: 0,
        totalRemainingSeconds: 0,
        overallProgress: 1.0,
        targetWatts: (ftpW * 0.65 * biasScale).round(),
        targetZone: PowerZone.z2,
        finished: true,
      );
    }

    final clamped = elapsedSeconds.clamp(0, total);
    final finished = elapsedSeconds >= total;

    var cursor = 0;
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      final blockEnd = cursor + b.durationSeconds;
      if (clamped < blockEnd || i == blocks.length - 1) {
        final blockElapsed = (clamped - cursor).clamp(0, b.durationSeconds);
        final blockRemaining = (b.durationSeconds - blockElapsed).clamp(
          0,
          b.durationSeconds,
        );
        final progressInBlock = b.durationSeconds > 0
            ? blockElapsed / b.durationSeconds
            : 1.0;
        final targetW = b.targetWattsAt(
          progressInBlock: progressInBlock,
          ftpW: ftpW,
          biasScale: biasScale,
        );
        final zone =
            ZonasCalc.powerZone(powerW: targetW, ftpW: ftpW) ?? PowerZone.z1;

        return WorkoutProgress(
          blockIndex: i,
          block: b,
          nextBlock: i + 1 < blocks.length ? blocks[i + 1] : null,
          elapsedSeconds: clamped,
          blockElapsedSeconds: blockElapsed,
          blockRemainingSeconds: blockRemaining,
          totalRemainingSeconds: (total - clamped).clamp(0, total),
          overallProgress: (clamped / total).clamp(0.0, 1.0),
          targetWatts: targetW,
          targetZone: zone,
          finished: finished,
        );
      }
      cursor = blockEnd;
    }

    return stateAt(elapsedSeconds: total, ftpW: ftpW, biasScale: biasScale);
  }
}
