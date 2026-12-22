import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:queimai/core/models/workout_plan.dart';

/// Encodes [WorkoutPlan] into standard Zwift `.zwo` XML (including optional
/// per-block `Cadence` targets) and exports to device storage.
abstract final class WorkoutEncoder {
  /// Serializes [plan] to a Zwift-compatible `.zwo` XML string.
  static String toZwo(WorkoutPlan plan, {String author = 'Queimai'}) {
    final buf = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<workout_file>')
      ..writeln('  <author>${_xmlEscape(author)}</author>')
      ..writeln('  <name>${_xmlEscape(plan.name)}</name>')
      ..writeln('  <description>${_xmlEscape(plan.description)}</description>')
      ..writeln('  <sportType>bike</sportType>');

    if (plan.tags.isEmpty) {
      buf.writeln('  <tags/>');
    } else {
      buf.writeln('  <tags>');
      for (final tag in plan.tags) {
        buf.writeln('    <tag name="${_xmlEscape(tag)}"/>');
      }
      buf.writeln('  </tags>');
    }

    buf.writeln('  <workout>');
    for (var i = 0; i < plan.blocks.length; i++) {
      final b = plan.blocks[i];
      final cadAttr = b.targetCadenceRpm != null
          ? ' Cadence="${b.targetCadenceRpm}"'
          : '';
      if (b.isFreeRide) {
        buf.writeln(
          '    <FreeRide Duration="${b.durationSeconds}" FlatRoad="1"$cadAttr/>',
        );
      } else if (b.isRamp) {
        final low = b.startFtpFraction.toStringAsFixed(2);
        final high = b.endFtpFraction.toStringAsFixed(2);
        final isWarmup = i == 0 && b.endFtpFraction > b.startFtpFraction;
        final isCooldown = i == plan.blocks.length - 1 &&
            b.endFtpFraction < b.startFtpFraction;
        final tag = isWarmup
            ? 'Warmup'
            : (isCooldown ? 'Cooldown' : 'Ramp');
        buf.writeln(
          '    <$tag Duration="${b.durationSeconds}" PowerLow="$low" PowerHigh="$high"$cadAttr/>',
        );
      } else {
        final power = b.startFtpFraction.toStringAsFixed(2);
        buf.writeln(
          '    <SteadyState Duration="${b.durationSeconds}" Power="$power"$cadAttr/>',
        );
      }
    }
    buf
      ..writeln('  </workout>')
      ..writeln('</workout_file>');
    return buf.toString();
  }

  /// Exports [plan] as a `.zwo` file (Desktop -> Downloads; Mobile -> Save picker).
  static Future<String?> exportZwoToDevice(WorkoutPlan plan) async {
    final xml = toZwo(plan);
    final bytes = Uint8List.fromList(utf8.encode(xml));
    final slug = plan.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName = '${slug.isEmpty ? 'meu_treino' : slug}.zwo';

    final isDesktop =
        !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

    if (isDesktop) {
      final downloadsDir = await getDownloadsDirectory();
      if (downloadsDir != null) {
        try {
          if (!downloadsDir.existsSync()) {
            downloadsDir.createSync(recursive: true);
          }
          final targetPath =
              '${downloadsDir.path}${Platform.pathSeparator}$fileName';
          File(targetPath).writeAsBytesSync(bytes, flush: true);
          return 'Salvo em Downloads: $fileName';
        } catch (_) {
          // Fall through to native Save dialog.
        }
      }
    }

    final chosenUri = await FilePicker.saveFile(
      dialogTitle: 'Exportar treino .ZWO',
      fileName: fileName,
      bytes: bytes,
    );

    if (chosenUri == null) return null;
    return 'Treino exportado: $fileName';
  }

  static String _xmlEscape(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
