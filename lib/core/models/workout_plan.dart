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
    this.targetCadenceRpm,
    this.isFreeRide = false,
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

  /// Optional target cadence cue in RPM (e.g. `85`, `95`, `105` — Zwift `Cadence`).
  final int? targetCadenceRpm;

  /// True for FreeRide blocks where rider pedals freely without strict power lock.
  final bool isFreeRide;

  bool get isRamp => (endFtpFraction - startFtpFraction).abs() > 0.01;

  double get avgFtpFraction => (startFtpFraction + endFtpFraction) / 2.0;

  WorkoutBlock copyWith({
    String? label,
    int? durationSeconds,
    double? startFtpFraction,
    double? endFtpFraction,
    int? fixedStartWatts,
    int? fixedEndWatts,
    int? targetCadenceRpm,
    bool clearCadence = false,
    bool? isFreeRide,
  }) {
    return WorkoutBlock(
      label: label ?? this.label,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      startFtpFraction: startFtpFraction ?? this.startFtpFraction,
      endFtpFraction: endFtpFraction ?? this.endFtpFraction,
      fixedStartWatts: fixedStartWatts ?? this.fixedStartWatts,
      fixedEndWatts: fixedEndWatts ?? this.fixedEndWatts,
      targetCadenceRpm:
          clearCadence ? null : (targetCadenceRpm ?? this.targetCadenceRpm),
      isFreeRide: isFreeRide ?? this.isFreeRide,
    );
  }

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

  Map<String, dynamic> toJson() => {
        'label': label,
        'durationSeconds': durationSeconds,
        'startFtpFraction': startFtpFraction,
        'endFtpFraction': endFtpFraction,
        if (fixedStartWatts != null) 'fixedStartWatts': fixedStartWatts,
        if (fixedEndWatts != null) 'fixedEndWatts': fixedEndWatts,
        if (targetCadenceRpm != null) 'targetCadenceRpm': targetCadenceRpm,
        if (isFreeRide) 'isFreeRide': true,
      };

  factory WorkoutBlock.fromJson(Map<String, dynamic> json) {
    return WorkoutBlock(
      label: (json['label'] as String?) ?? 'Bloco',
      durationSeconds: (json['durationSeconds'] as num?)?.round() ?? 60,
      startFtpFraction: (json['startFtpFraction'] as num?)?.toDouble() ?? 0.65,
      endFtpFraction: (json['endFtpFraction'] as num?)?.toDouble(),
      fixedStartWatts: (json['fixedStartWatts'] as num?)?.round(),
      fixedEndWatts: (json['fixedEndWatts'] as num?)?.round(),
      targetCadenceRpm: (json['targetCadenceRpm'] as num?)?.round(),
      isFreeRide: (json['isFreeRide'] as bool?) ?? false,
    );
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

  int? get targetCadenceRpm => block.targetCadenceRpm;
}

/// Structured power-based cycling workout executed automatically in ERG mode.
class WorkoutPlan {
  const WorkoutPlan({
    required this.id,
    required this.name,
    required this.description,
    required this.sourceFormat,
    required this.blocks,
    this.tags = const [],
    this.isCustom = false,
  });

  final String id;
  final String name;
  final String description;
  final String sourceFormat;
  final List<WorkoutBlock> blocks;
  final List<String> tags;
  final bool isCustom;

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

  /// Estimates Training Stress Score (TSS / Stress Points) for this workout.
  int estimatedTss({required int ftpW}) {
    if (ftpW <= 0 || blocks.isEmpty) return 0;
    var tss = 0.0;
    for (final b in blocks) {
      final avgW = b.targetWattsAt(progressInBlock: 0.5, ftpW: ftpW);
      final intensityFactor = avgW / ftpW;
      tss += (b.durationSeconds / 3600.0) * intensityFactor * intensityFactor * 100.0;
    }
    return tss.round();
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

  WorkoutPlan copyWith({
    String? id,
    String? name,
    String? description,
    String? sourceFormat,
    List<WorkoutBlock>? blocks,
    List<String>? tags,
    bool? isCustom,
  }) {
    return WorkoutPlan(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      sourceFormat: sourceFormat ?? this.sourceFormat,
      blocks: blocks ?? this.blocks,
      tags: tags ?? this.tags,
      isCustom: isCustom ?? this.isCustom,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'sourceFormat': sourceFormat,
        'tags': tags,
        'isCustom': isCustom,
        'blocks': blocks.map((b) => b.toJson()).toList(),
      };

  factory WorkoutPlan.fromJson(Map<String, dynamic> json) {
    final rawBlocks = json['blocks'];
    final parsedBlocks = <WorkoutBlock>[];
    if (rawBlocks is List) {
      for (final item in rawBlocks) {
        if (item is Map<String, dynamic>) {
          parsedBlocks.add(WorkoutBlock.fromJson(item));
        } else if (item is Map) {
          parsedBlocks.add(
            WorkoutBlock.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final rawTags = json['tags'];
    final parsedTags = <String>[];
    if (rawTags is List) {
      for (final t in rawTags) {
        if (t is String && t.trim().isNotEmpty) parsedTags.add(t.trim());
      }
    }
    return WorkoutPlan(
      id: (json['id'] as String?) ??
          'custom_${DateTime.now().microsecondsSinceEpoch}',
      name: (json['name'] as String?) ?? 'Meu Treino',
      description: (json['description'] as String?) ?? '',
      sourceFormat: (json['sourceFormat'] as String?) ?? 'ZWO',
      tags: parsedTags,
      isCustom: (json['isCustom'] as bool?) ?? true,
      blocks: parsedBlocks,
    );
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
