import 'package:flutter/material.dart';
import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/workouts/workout_encoder.dart';

/// Block templates available in the Zwift-inspired workout builder palette.
enum PaletteBlockType {
  z1,
  z2,
  z3,
  z4,
  z5,
  z6,
  warmup,
  cooldown,
  intervals,
  freeRide,
}

/// ViewModel for [CriarTreinoScreen] (Zwift-style interactive workout builder).
class CriarTreinoViewModel extends ChangeNotifier {
  CriarTreinoViewModel({
    required this.ftpW,
    this.efficiency = CaloriasCalc.defaultEfficiency,
    WorkoutPlan? initialWorkout,
  }) : _editingId = initialWorkout?.id {
    nameController = TextEditingController(
      text: initialWorkout?.name ?? 'Novo Treino',
    );
    descriptionController = TextEditingController(
      text: initialWorkout?.description ?? '',
    );
    if (initialWorkout != null) {
      _blocks.addAll(initialWorkout.blocks);
      _tags.addAll(initialWorkout.tags);
      if (_blocks.isNotEmpty) {
        _selectedIndex = 0;
      }
    }
    nameController.addListener(notifyListeners);
  }

  final int ftpW;
  final double efficiency;
  final String? _editingId;

  late final TextEditingController nameController;
  late final TextEditingController descriptionController;

  static const List<String> availableTags = [
    'Recuperação',
    'Intervalado',
    'FTP',
    'TT',
  ];

  final List<WorkoutBlock> _blocks = [];
  final Set<String> _tags = {};
  int? _selectedIndex;
  bool _displayWatts = true;
  bool _isExporting = false;
  String? _statusMessage;
  bool _isError = false;

  bool get isEditing => _editingId != null;
  List<WorkoutBlock> get blocks => List.unmodifiable(_blocks);
  Set<String> get tags => Set.unmodifiable(_tags);
  int? get selectedIndex => _selectedIndex;
  WorkoutBlock? get selectedBlock =>
      (_selectedIndex != null &&
          _selectedIndex! >= 0 &&
          _selectedIndex! < _blocks.length)
      ? _blocks[_selectedIndex!]
      : null;

  bool get displayWatts => _displayWatts;
  bool get isExporting => _isExporting;
  String? get statusMessage => _statusMessage;
  bool get isError => _isError;
  bool get canSave => _blocks.isNotEmpty;

  int get totalDurationSeconds =>
      _blocks.fold(0, (sum, b) => sum + b.durationSeconds);

  int get estimatedTss => buildDraftPlan().estimatedTss(ftpW: ftpW);

  double get estimatedKcal => buildDraftPlan().estimatedKcal(
        ftpW: ftpW,
        efficiency: efficiency,
      );

  /// Formats a power fraction as either `196 W` or `98% FTP`.
  String formatPower(double ftpFraction) {
    if (_displayWatts) {
      return '${(ftpFraction * ftpW).round()} W';
    }
    return '${(ftpFraction * 100).round()}% FTP';
  }

  void toggleDisplayWatts() {
    _displayWatts = !_displayWatts;
    notifyListeners();
  }

  void toggleTag(String tag) {
    if (_tags.contains(tag)) {
      _tags.remove(tag);
    } else {
      _tags.add(tag);
    }
    notifyListeners();
  }

  void selectBlock(int? index) {
    if (index == null || index < 0 || index >= _blocks.length) {
      _selectedIndex = null;
    } else {
      _selectedIndex = index;
    }
    notifyListeners();
  }

  /// Adds one or more blocks from the palette (on tap or drag-and-drop).
  void addFromPalette(PaletteBlockType type, {int? insertAt}) {
    final newBlocks = _blocksForTemplate(type);
    final idx = (insertAt ?? _blocks.length).clamp(0, _blocks.length);
    _blocks.insertAll(idx, newBlocks);
    _selectedIndex = idx;
    _statusMessage = null;
    _isError = false;
    notifyListeners();
  }

  void moveBlock(int fromIndex, int toIndex) {
    if (fromIndex < 0 || fromIndex >= _blocks.length) return;
    final target = toIndex.clamp(0, _blocks.length - 1);
    if (fromIndex == target) return;
    final item = _blocks.removeAt(fromIndex);
    _blocks.insert(target, item);
    _selectedIndex = target;
    notifyListeners();
  }

  void moveSelectedLeft() {
    final idx = _selectedIndex;
    if (idx == null || idx <= 0) return;
    moveBlock(idx, idx - 1);
  }

  void moveSelectedRight() {
    final idx = _selectedIndex;
    if (idx == null || idx >= _blocks.length - 1) return;
    moveBlock(idx, idx + 1);
  }

  void duplicateSelectedBlock() {
    final idx = _selectedIndex;
    if (idx == null || idx < 0 || idx >= _blocks.length) return;
    final copy = _blocks[idx].copyWith();
    _blocks.insert(idx + 1, copy);
    _selectedIndex = idx + 1;
    notifyListeners();
  }

  void deleteBlock(int index) {
    if (index < 0 || index >= _blocks.length) return;
    _blocks.removeAt(index);
    if (_blocks.isEmpty) {
      _selectedIndex = null;
    } else if (_selectedIndex != null) {
      _selectedIndex = _selectedIndex!.clamp(0, _blocks.length - 1);
    }
    notifyListeners();
  }

  void deleteSelectedBlock() {
    final idx = _selectedIndex;
    if (idx == null) return;
    deleteBlock(idx);
  }

  void adjustSelectedDuration(int deltaSeconds) {
    final block = selectedBlock;
    if (block == null) return;
    setSelectedDuration(block.durationSeconds + deltaSeconds);
  }

  /// Sets the selected block's exact duration in seconds (minimum 15s, max 120m).
  void setSelectedDuration(int seconds) {
    final block = selectedBlock;
    if (block == null) return;
    final clamped = seconds.clamp(15, 7200);
    if (block.durationSeconds == clamped) return;
    _replaceSelected(block.copyWith(durationSeconds: clamped));
  }

  void setSelectedStartPowerFraction(double fraction) {
    final block = selectedBlock;
    if (block == null) return;
    final clamped = fraction.clamp(0.30, 1.80);
    if (block.isRamp) {
      _replaceSelected(
        block.copyWith(
          startFtpFraction: clamped,
          label: _autoLabelForBlock(
            block.copyWith(startFtpFraction: clamped),
          ),
        ),
      );
    } else {
      final updated = block.copyWith(
        startFtpFraction: clamped,
        endFtpFraction: clamped,
      );
      _replaceSelected(
        updated.copyWith(label: _autoLabelForBlock(updated)),
      );
    }
  }

  void setSelectedEndPowerFraction(double fraction) {
    final block = selectedBlock;
    if (block == null) return;
    final clamped = fraction.clamp(0.30, 1.80);
    final updated = block.copyWith(endFtpFraction: clamped);
    _replaceSelected(updated.copyWith(label: _autoLabelForBlock(updated)));
  }

  void nudgeSelectedStartPower({required int sign}) {
    final block = selectedBlock;
    if (block == null) return;
    final step = _displayWatts ? (5.0 / ftpW.clamp(80, 500)) : 0.05;
    setSelectedStartPowerFraction(block.startFtpFraction + (step * sign));
  }

  void nudgeSelectedEndPower({required int sign}) {
    final block = selectedBlock;
    if (block == null) return;
    final step = _displayWatts ? (5.0 / ftpW.clamp(80, 500)) : 0.05;
    setSelectedEndPowerFraction(block.endFtpFraction + (step * sign));
  }

  /// Converts the selected steady block into a ramp, or flattens a ramp to steady.
  void toggleSelectedRamp() {
    final block = selectedBlock;
    if (block == null || block.isFreeRide) return;
    if (block.isRamp) {
      final avg = block.avgFtpFraction;
      final flat = block.copyWith(startFtpFraction: avg, endFtpFraction: avg);
      _replaceSelected(flat.copyWith(label: _autoLabelForBlock(flat)));
    } else {
      final endFrac = (block.startFtpFraction + 0.15).clamp(0.35, 1.60);
      final ramp = block.copyWith(endFtpFraction: endFrac);
      _replaceSelected(ramp.copyWith(label: _autoLabelForBlock(ramp)));
    }
  }

  void setSelectedCadence(int? rpm) {
    final block = selectedBlock;
    if (block == null) return;
    if (rpm == null) {
      _replaceSelected(block.copyWith(clearCadence: true));
    } else {
      _replaceSelected(block.copyWith(targetCadenceRpm: rpm.clamp(50, 130)));
    }
  }

  void toggleSelectedCadence() {
    final block = selectedBlock;
    if (block == null) return;
    if (block.targetCadenceRpm != null) {
      setSelectedCadence(null);
    } else {
      setSelectedCadence(90);
    }
  }

  void nudgeSelectedCadence(int deltaRpm) {
    final block = selectedBlock;
    if (block == null) return;
    final current = block.targetCadenceRpm ?? 90;
    setSelectedCadence(current + deltaRpm);
  }

  WorkoutPlan buildDraftPlan() {
    final rawName = nameController.text.trim();
    final rawDesc = descriptionController.text.trim();
    return WorkoutPlan(
      id: _editingId ?? 'custom_${DateTime.now().microsecondsSinceEpoch}',
      name: rawName.isNotEmpty ? rawName : 'Meu Treino',
      description: rawDesc.isNotEmpty
          ? rawDesc
          : 'Treino personalizado (${_blocks.length} blocos).',
      sourceFormat: 'ZWO',
      tags: _tags.toList(),
      isCustom: true,
      blocks: List.unmodifiable(_blocks),
    );
  }

  Future<void> exportZwo() async {
    if (_blocks.isEmpty || _isExporting) return;
    _isExporting = true;
    _statusMessage = null;
    _isError = false;
    notifyListeners();

    try {
      final plan = buildDraftPlan();
      final msg = await WorkoutEncoder.exportZwoToDevice(plan);
      if (msg != null) {
        _statusMessage = msg;
        _isError = false;
      }
    } catch (e) {
      _statusMessage = 'Erro ao exportar .ZWO: $e';
      _isError = true;
    } finally {
      _isExporting = false;
      notifyListeners();
    }
  }

  void _replaceSelected(WorkoutBlock updated) {
    final idx = _selectedIndex;
    if (idx == null || idx < 0 || idx >= _blocks.length) return;
    _blocks[idx] = updated;
    notifyListeners();
  }

  List<WorkoutBlock> _blocksForTemplate(PaletteBlockType type) {
    return switch (type) {
      PaletteBlockType.z1 => const [
        WorkoutBlock(
          label: 'Recuperação · Z1',
          durationSeconds: 300,
          startFtpFraction: 0.50,
        ),
      ],
      PaletteBlockType.z2 => const [
        WorkoutBlock(
          label: 'Resistência · Z2',
          durationSeconds: 300,
          startFtpFraction: 0.68,
        ),
      ],
      PaletteBlockType.z3 => const [
        WorkoutBlock(
          label: 'Tempo · Z3',
          durationSeconds: 300,
          startFtpFraction: 0.83,
        ),
      ],
      PaletteBlockType.z4 => const [
        WorkoutBlock(
          label: 'Limiar · Z4',
          durationSeconds: 300,
          startFtpFraction: 0.98,
        ),
      ],
      PaletteBlockType.z5 => const [
        WorkoutBlock(
          label: 'VO2 máx · Z5',
          durationSeconds: 180,
          startFtpFraction: 1.12,
        ),
      ],
      PaletteBlockType.z6 => const [
        WorkoutBlock(
          label: 'Anaeróbica · Z6',
          durationSeconds: 60,
          startFtpFraction: 1.28,
        ),
      ],
      PaletteBlockType.warmup => const [
        WorkoutBlock(
          label: 'Aquecimento',
          durationSeconds: 600,
          startFtpFraction: 0.45,
          endFtpFraction: 0.72,
          targetCadenceRpm: 85,
        ),
      ],
      PaletteBlockType.cooldown => const [
        WorkoutBlock(
          label: 'Desaquecimento',
          durationSeconds: 300,
          startFtpFraction: 0.65,
          endFtpFraction: 0.45,
          targetCadenceRpm: 85,
        ),
      ],
      PaletteBlockType.intervals => const [
        WorkoutBlock(
          label: 'Tiro 1/3 · Z4',
          durationSeconds: 60,
          startFtpFraction: 0.98,
          targetCadenceRpm: 95,
        ),
        WorkoutBlock(
          label: 'Descanso 1/3 · Z2',
          durationSeconds: 60,
          startFtpFraction: 0.62,
          targetCadenceRpm: 80,
        ),
        WorkoutBlock(
          label: 'Tiro 2/3 · Z4',
          durationSeconds: 60,
          startFtpFraction: 0.98,
          targetCadenceRpm: 95,
        ),
        WorkoutBlock(
          label: 'Descanso 2/3 · Z2',
          durationSeconds: 60,
          startFtpFraction: 0.62,
          targetCadenceRpm: 80,
        ),
        WorkoutBlock(
          label: 'Tiro 3/3 · Z4',
          durationSeconds: 60,
          startFtpFraction: 0.98,
          targetCadenceRpm: 95,
        ),
        WorkoutBlock(
          label: 'Descanso 3/3 · Z2',
          durationSeconds: 60,
          startFtpFraction: 0.62,
          targetCadenceRpm: 80,
        ),
      ],
      PaletteBlockType.freeRide => const [
        WorkoutBlock(
          label: 'Pedal livre',
          durationSeconds: 300,
          startFtpFraction: 0.65,
          isFreeRide: true,
        ),
      ],
    };
  }

  String _autoLabelForBlock(WorkoutBlock block) {
    if (block.isFreeRide) return 'Pedal livre';
    if (block.isRamp) {
      if (block.endFtpFraction > block.startFtpFraction) {
        return block.label == 'Aquecimento' ? 'Aquecimento' : 'Rampa ↑';
      }
      return block.label == 'Desaquecimento' ? 'Desaquecimento' : 'Rampa ↓';
    }
    final f = block.startFtpFraction;
    if (f < 0.56) return 'Recuperação · Z1';
    if (f <= 0.75) return 'Resistência · Z2';
    if (f <= 0.90) return 'Tempo · Z3';
    if (f <= 1.05) return 'Limiar · Z4';
    if (f <= 1.20) return 'VO2 máx · Z5';
    return 'Anaeróbica · Z6';
  }

  @override
  void dispose() {
    nameController.removeListener(notifyListeners);
    nameController.dispose();
    descriptionController.dispose();
    super.dispose();
  }
}
