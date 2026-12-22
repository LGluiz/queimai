import 'dart:convert';
import 'dart:typed_data';

import 'package:queimai/core/models/workout_plan.dart';
import 'package:xml/xml.dart';

/// Pure-Dart offline parser for structured cycling workout files:
/// - `.zwo` (Zwift / Intervals.icu / TrainingPeaks / TrainerDay XML)
/// - `.mrc` / `.erg` (Standard percentage-of-FTP / fixed-watt text format)
/// - `.fit` Workout (Garmin / TrainingPeaks binary msg `26` + `27`)
abstract final class WorkoutParser {
  static WorkoutPlan parseBytes({
    required Uint8List bytes,
    required String fileName,
  }) {
    final lower = fileName.toLowerCase();
    final isFitSignature = bytes.length >= 12 &&
        bytes[8] == 0x2E &&
        bytes[9] == 0x46 &&
        bytes[10] == 0x49 &&
        bytes[11] == 0x54;

    if (lower.endsWith('.fit') || isFitSignature) {
      return parseFitWorkout(bytes, fallbackName: _stripExtension(fileName));
    }

    final text = utf8.decode(bytes, allowMalformed: true);
    if (lower.endsWith('.zwo') || text.trimLeft().startsWith('<')) {
      return parseZwo(text, fallbackName: _stripExtension(fileName));
    }
    if (lower.endsWith('.erg')) {
      return parseMrcOrErg(
        text,
        isErgAbsoluteWatts: true,
        fallbackName: _stripExtension(fileName),
      );
    }
    return parseMrcOrErg(
      text,
      isErgAbsoluteWatts: false,
      fallbackName: _stripExtension(fileName),
    );
  }

  /// Parses a `.zwo` XML workout file.
  static WorkoutPlan parseZwo(
    String xmlContent, {
    String fallbackName = 'Treino ZWO',
  }) {
    final doc = XmlDocument.parse(xmlContent);
    final root = doc.rootElement;

    final name = root.findElements('name').firstOrNull?.innerText.trim();
    final desc = root.findElements('description').firstOrNull?.innerText.trim();
    final workoutEl = root.findElements('workout').firstOrNull;
    if (workoutEl == null) {
      throw const FormatException('Arquivo .ZWO sem tag <workout>.');
    }

    final tags = <String>[];
    final tagsEl = root.findElements('tags').firstOrNull;
    if (tagsEl != null) {
      for (final t in tagsEl.findElements('tag')) {
        final tagName = t.getAttribute('name')?.trim();
        if (tagName != null && tagName.isNotEmpty) {
          tags.add(tagName);
        }
      }
    }

    final blocks = <WorkoutBlock>[];
    for (final child in workoutEl.childElements) {
      final tag = child.name.local.toLowerCase();
      final cadence = _parseOptionalIntAttr(child, 'Cadence');

      if (tag == 'warmup') {
        final dur = _parseIntAttr(child, 'Duration', 300);
        final low = _parseDoubleAttr(child, 'PowerLow', 0.45);
        final high = _parseDoubleAttr(child, 'PowerHigh', 0.65);
        blocks.add(
          WorkoutBlock(
            label: 'Aquecimento',
            durationSeconds: dur,
            startFtpFraction: low,
            endFtpFraction: high,
            targetCadenceRpm: cadence,
          ),
        );
      } else if (tag == 'cooldown') {
        final dur = _parseIntAttr(child, 'Duration', 300);
        final low = _parseDoubleAttr(child, 'PowerLow', 0.60);
        final high = _parseDoubleAttr(child, 'PowerHigh', 0.40);
        blocks.add(
          WorkoutBlock(
            label: 'Desaquecimento',
            durationSeconds: dur,
            startFtpFraction: low,
            endFtpFraction: high,
            targetCadenceRpm: cadence,
          ),
        );
      } else if (tag == 'steadystate') {
        final dur = _parseIntAttr(child, 'Duration', 60);
        final power = _parseDoubleAttr(child, 'Power', 0.75);
        blocks.add(
          WorkoutBlock(
            label: _labelForFtpFraction(power),
            durationSeconds: dur,
            startFtpFraction: power,
            targetCadenceRpm: cadence,
          ),
        );
      } else if (tag == 'ramp') {
        final dur = _parseIntAttr(child, 'Duration', 180);
        final low = _parseDoubleAttr(child, 'PowerLow', 0.60);
        final high = _parseDoubleAttr(child, 'PowerHigh', 0.90);
        blocks.add(
          WorkoutBlock(
            label: 'Rampa',
            durationSeconds: dur,
            startFtpFraction: low,
            endFtpFraction: high,
            targetCadenceRpm: cadence,
          ),
        );
      } else if (tag == 'intervalst') {
        final repeat = _parseIntAttr(child, 'Repeat', 1).clamp(1, 100);
        final onDur = _parseIntAttr(child, 'OnDuration', 30);
        final offDur = _parseIntAttr(child, 'OffDuration', 60);
        final onPower = _parseDoubleAttr(child, 'OnPower', 1.0);
        final offPower = _parseDoubleAttr(child, 'OffPower', 0.60);
        final restingCadence = _parseOptionalIntAttr(child, 'CadenceResting');
        for (var i = 1; i <= repeat; i++) {
          if (onDur > 0) {
            blocks.add(
              WorkoutBlock(
                label: 'Tiro $i/$repeat · ${_zoneTag(onPower)}',
                durationSeconds: onDur,
                startFtpFraction: onPower,
                targetCadenceRpm: cadence,
              ),
            );
          }
          if (offDur > 0) {
            blocks.add(
              WorkoutBlock(
                label: 'Descanso $i/$repeat · ${_zoneTag(offPower)}',
                durationSeconds: offDur,
                startFtpFraction: offPower,
                targetCadenceRpm: restingCadence,
              ),
            );
          }
        }
      } else if (tag == 'freeride') {
        final dur = _parseIntAttr(child, 'Duration', 300);
        blocks.add(
          WorkoutBlock(
            label: 'Pedal livre',
            durationSeconds: dur,
            startFtpFraction: 0.65,
            targetCadenceRpm: cadence,
            isFreeRide: true,
          ),
        );
      }
    }

    if (blocks.isEmpty) {
      throw const FormatException('Nenhum bloco encontrado no arquivo .ZWO.');
    }

    return WorkoutPlan(
      id: 'zwo_${DateTime.now().microsecondsSinceEpoch}',
      name: (name != null && name.isNotEmpty) ? name : fallbackName,
      description: (desc != null && desc.isNotEmpty)
          ? desc
          : 'Treino estruturado importado de arquivo .ZWO',
      sourceFormat: 'ZWO',
      tags: tags,
      blocks: blocks,
    );
  }

  /// Parses `.mrc` (percentage of FTP) or `.erg` (absolute watts) text workouts.
  static WorkoutPlan parseMrcOrErg(
    String content, {
    required bool isErgAbsoluteWatts,
    String fallbackName = 'Treino MRC',
  }) {
    final lines = const LineSplitter().convert(content);
    var inCourseData = false;
    var name = fallbackName;
    var description = '';
    var detectedErg = isErgAbsoluteWatts;

    final points = <(double minutes, double value)>[];

    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final upper = line.toUpperCase();

      if (upper.startsWith('[COURSE DATA]')) {
        inCourseData = true;
        continue;
      }
      if (upper.startsWith('[END COURSE DATA]')) {
        inCourseData = false;
        continue;
      }

      if (!inCourseData) {
        if (upper.startsWith('DESCRIPTION')) {
          final idx = line.indexOf('=');
          if (idx >= 0) {
            final val = line.substring(idx + 1).trim();
            if (val.isNotEmpty) description = val;
          }
        } else if (upper.startsWith('FILE NAME')) {
          final idx = line.indexOf('=');
          if (idx >= 0) {
            final val = line.substring(idx + 1).trim();
            if (val.isNotEmpty) name = _stripExtension(val);
          }
        } else if (upper.contains('MINUTES') && upper.contains('WATTS')) {
          detectedErg = true;
        }
        continue;
      }

      final parts = line.split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        final mins = double.tryParse(parts[0]);
        final val = double.tryParse(parts[1]);
        if (mins != null && val != null) {
          points.add((mins, val));
        }
      }
    }

    final blocks = <WorkoutBlock>[];
    for (var i = 0; i + 1 < points.length; i++) {
      final start = points[i];
      final end = points[i + 1];
      final durSec = ((end.$1 - start.$1) * 60.0).round();
      if (durSec <= 0) continue;

      if (detectedErg) {
        final startW = start.$2.round().clamp(40, 1000);
        final endW = end.$2.round().clamp(40, 1000);
        blocks.add(
          WorkoutBlock(
            label: startW == endW ? '$startW W' : '$startW → $endW W',
            durationSeconds: durSec,
            startFtpFraction: startW / 200.0,
            endFtpFraction: endW / 200.0,
            fixedStartWatts: startW,
            fixedEndWatts: endW,
          ),
        );
      } else {
        final startFrac = (start.$2 / 100.0).clamp(0.3, 2.5);
        final endFrac = (end.$2 / 100.0).clamp(0.3, 2.5);
        blocks.add(
          WorkoutBlock(
            label: _labelForFtpFraction((startFrac + endFrac) / 2.0),
            durationSeconds: durSec,
            startFtpFraction: startFrac,
            endFtpFraction: endFrac,
          ),
        );
      }
    }

    if (blocks.isEmpty) {
      throw const FormatException(
        'Não foi possível extrair blocos de potência deste arquivo.',
      );
    }

    return WorkoutPlan(
      id: 'mrc_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      description: description.isNotEmpty
          ? description
          : 'Treino estruturado importado (${detectedErg ? 'ERG' : 'MRC'})',
      sourceFormat: detectedErg ? 'ERG' : 'MRC',
      blocks: blocks,
    );
  }

  /// Parses a Garmin/TrainingPeaks binary `.fit` Workout file
  /// (Global messages `26` workout and `27` workout_step).
  static WorkoutPlan parseFitWorkout(
    Uint8List bytes, {
    String fallbackName = 'Treino FIT',
  }) {
    if (bytes.length < 14) {
      throw const FormatException('Arquivo FIT de treino inválido.');
    }

    final headerSize = bytes[0];
    final view = ByteData.sublistView(bytes);
    final dataSize = view.getUint32(4, Endian.little);
    final hasSignature = bytes[8] == 0x2E &&
        bytes[9] == 0x46 &&
        bytes[10] == 0x49 &&
        bytes[11] == 0x54;

    if (!hasSignature || headerSize + dataSize > bytes.length) {
      throw const FormatException('Cabeçalho .FIT inválido.');
    }

    final defs = <int, _FitDef>{};
    String? workoutName;
    final rawSteps = <_RawFitStep>[];

    var pos = headerSize;
    final end = headerSize + dataSize;

    while (pos < end) {
      final header = bytes[pos++];
      if ((header & 0x80) != 0) {
        final def = defs[(header >> 5) & 0x03];
        if (def == null || pos + def.totalSize > end) break;
        pos += def.totalSize;
      } else if ((header & 0x40) != 0) {
        final localType = header & 0x0F;
        final hasDev = (header & 0x20) != 0;
        if (pos + 5 > end) break;
        pos += 1;
        final endian = bytes[pos++] == 1 ? Endian.big : Endian.little;
        final gmn = view.getUint16(pos, endian);
        pos += 2;
        final nf = bytes[pos++];
        if (pos + nf * 3 > end) break;
        final fields = <(int, int)>[];
        var total = 0;
        for (var i = 0; i < nf; i++) {
          final fn = bytes[pos++];
          final fs = bytes[pos++];
          pos++; // base type
          fields.add((fn, fs));
          total += fs;
        }
        if (hasDev && pos < end) {
          final nd = bytes[pos++];
          for (var i = 0; i < nd && pos + 3 <= end; i++) {
            pos++;
            total += bytes[pos++];
            pos++;
          }
        }
        defs[localType] = _FitDef(gmn, endian, fields, total);
      } else {
        final def = defs[header & 0x0F];
        if (def == null || pos + def.totalSize > end) break;

        if (def.gmn == 26) {
          // workout message: field 8 = wkt_name
          var off = pos;
          for (final (fn, fs) in def.fields) {
            if (fn == 8 && fs > 0) {
              final raw = bytes.sublist(off, off + fs);
              final z = raw.indexOf(0);
              final decoded = utf8
                  .decode(z >= 0 ? raw.sublist(0, z) : raw, allowMalformed: true)
                  .trim();
              if (decoded.isNotEmpty) workoutName = decoded;
            }
            off += fs;
          }
        } else if (def.gmn == 27) {
          // workout_step message
          var off = pos;
          String? stepName;
          int? durationType;
          int? durationValue;
          int? targetType;
          int? targetValue;
          int? customLow;
          int? customHigh;

          for (final (fn, fs) in def.fields) {
            if (fn == 0 && fs > 0) {
              final raw = bytes.sublist(off, off + fs);
              final z = raw.indexOf(0);
              final decoded = utf8
                  .decode(z >= 0 ? raw.sublist(0, z) : raw, allowMalformed: true)
                  .trim();
              if (decoded.isNotEmpty) stepName = decoded;
            } else if (fn == 1 && fs == 1) {
              durationType = bytes[off];
            } else if (fn == 2 && fs == 4) {
              durationValue = view.getUint32(off, def.endian);
            } else if (fn == 3 && fs == 1) {
              targetType = bytes[off];
            } else if (fn == 4 && fs == 4) {
              targetValue = view.getUint32(off, def.endian);
            } else if (fn == 5 && fs == 4) {
              customLow = view.getUint32(off, def.endian);
            } else if (fn == 6 && fs == 4) {
              customHigh = view.getUint32(off, def.endian);
            }
            off += fs;
          }

          rawSteps.add(
            _RawFitStep(
              name: stepName,
              durationType: durationType ?? 0,
              durationValue: durationValue ?? 0,
              targetType: targetType ?? 0,
              targetValue: targetValue ?? 0,
              customLow: customLow,
              customHigh: customHigh,
            ),
          );
        }

        pos += def.totalSize;
      }
    }

    if (rawSteps.isEmpty) {
      throw const FormatException(
        'Este arquivo .FIT não é um treino estruturado (sem blocos workout_step). Para simular uma rota, use a aba Rotas.',
      );
    }

    // Expand FIT repeat steps (durationType == 6: repeat_until_steps_cmplt)
    final blocks = <WorkoutBlock>[];
    for (var i = 0; i < rawSteps.length; i++) {
      final step = rawSteps[i];
      if (step.durationType == 6) {
        final repeatFrom = step.durationValue.clamp(0, i);
        final repeatCount = (step.targetValue - 1).clamp(0, 50);
        final slice = rawSteps.sublist(repeatFrom, i);
        for (var r = 0; r < repeatCount; r++) {
          for (final sub in slice) {
            final block = _fitStepToBlock(sub);
            if (block != null) blocks.add(block);
          }
        }
      } else {
        final block = _fitStepToBlock(step);
        if (block != null) blocks.add(block);
      }
    }

    if (blocks.isEmpty) {
      throw const FormatException(
        'Nenhum bloco com duração de tempo encontrado no treino .FIT.',
      );
    }

    return WorkoutPlan(
      id: 'fitwkt_${DateTime.now().microsecondsSinceEpoch}',
      name: workoutName ?? fallbackName,
      description: 'Treino estruturado importado de arquivo .FIT',
      sourceFormat: 'FIT',
      blocks: blocks,
    );
  }

  static WorkoutBlock? _fitStepToBlock(_RawFitStep step) {
    // durationType 0 = time (milliseconds)
    if (step.durationType != 0 || step.durationValue <= 0) return null;
    final durSec = (step.durationValue / 1000.0).round().clamp(5, 7200);

    // targetType 4 = power; FIT encodes % FTP as 0..1000, or watts as 1000 + W
    double ftpFrac = 0.70;
    int? fixedW;
    if (step.targetType == 4) {
      final low = step.customLow;
      final high = step.customHigh;
      if (low != null && high != null && low < 0xFFFFFFFF && high < 0xFFFFFFFF) {
        final mid = ((low + high) / 2.0).round();
        if (mid > 1000) {
          fixedW = (mid - 1000).clamp(40, 1000);
          ftpFrac = fixedW / 200.0;
        } else if (mid > 0) {
          ftpFrac = (mid / 100.0).clamp(0.35, 2.0);
        }
      } else if (step.targetValue > 0 && step.targetValue <= 6) {
        ftpFrac = switch (step.targetValue) {
          1 => 0.52,
          2 => 0.65,
          3 => 0.83,
          4 => 0.98,
          5 => 1.12,
          _ => 1.25,
        };
      }
    }

    return WorkoutBlock(
      label: step.name ?? _labelForFtpFraction(ftpFrac),
      durationSeconds: durSec,
      startFtpFraction: ftpFrac,
      fixedStartWatts: fixedW,
      fixedEndWatts: fixedW,
    );
  }

  static int _parseIntAttr(XmlElement el, String attr, int fallback) {
    final raw = el.getAttribute(attr);
    if (raw == null) return fallback;
    return double.tryParse(raw)?.round() ?? fallback;
  }

  static int? _parseOptionalIntAttr(XmlElement el, String attr) {
    final raw = el.getAttribute(attr);
    if (raw == null) return null;
    final parsed = double.tryParse(raw)?.round();
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  static double _parseDoubleAttr(XmlElement el, String attr, double fallback) {
    final raw = el.getAttribute(attr);
    if (raw == null) return fallback;
    return double.tryParse(raw) ?? fallback;
  }

  static String _zoneTag(double ftpFraction) {
    if (ftpFraction < 0.56) return 'Z1';
    if (ftpFraction <= 0.75) return 'Z2';
    if (ftpFraction <= 0.90) return 'Z3';
    if (ftpFraction <= 1.05) return 'Z4';
    if (ftpFraction <= 1.20) return 'Z5';
    return 'Z6';
  }

  static String _labelForFtpFraction(double ftpFraction) {
    return switch (_zoneTag(ftpFraction)) {
      'Z1' => 'Recuperação · Z1',
      'Z2' => 'Resistência · Z2',
      'Z3' => 'Tempo · Z3',
      'Z4' => 'Limiar · Z4',
      'Z5' => 'VO2 máx · Z5',
      _ => 'Anaeróbica · Z6',
    };
  }

  static String _stripExtension(String fileName) {
    final slash = fileName.lastIndexOf('/');
    final base = slash >= 0 ? fileName.substring(slash + 1) : fileName;
    final dot = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }
}

class _FitDef {
  const _FitDef(this.gmn, this.endian, this.fields, this.totalSize);

  final int gmn;
  final Endian endian;
  final List<(int, int)> fields;
  final int totalSize;
}

class _RawFitStep {
  const _RawFitStep({
    this.name,
    required this.durationType,
    required this.durationValue,
    required this.targetType,
    required this.targetValue,
    this.customLow,
    this.customHigh,
  });

  final String? name;
  final int durationType;
  final int durationValue;
  final int targetType;
  final int targetValue;
  final int? customLow;
  final int? customHigh;
}
