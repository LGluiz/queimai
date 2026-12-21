import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:queimai/core/models/amostra.dart';
import 'package:queimai/core/models/treino.dart';

/// Pure-Dart Garmin `.FIT` Activity binary encoder (FIT Protocol v1.0).
///
/// Produces standard `.fit` files accepted by Strava, Garmin Connect,
/// Intervals.icu, TrainingPeaks, and GoldenCheetah, containing:
/// - `file_id` (msg 0)
/// - `event` timer start/stop (msg 21)
/// - `record` 1 Hz samples (msg 20: timestamp, GPS, altitude, HR, cadence,
///   distance, speed, power)
/// - `lap` (msg 19)
/// - `session` (msg 18)
/// - `activity` (msg 34)
/// plus official FIT CRC-16 checksums in both header and file trailer.
abstract final class FitEncoder {
  /// FIT epoch: 1989-12-31 00:00:00 UTC (631065600 seconds after Unix epoch).
  static const int _fitEpochUnixSeconds = 631065600;
  static const double _degreesToSemicircles = 2147483648.0 / 180.0;

  // FIT base type identifiers
  static const int _typeEnum = 0x00;
  static const int _typeUint8 = 0x02;
  static const int _typeUint16 = 0x84;
  static const int _typeSint32 = 0x85;
  static const int _typeUint32 = 0x86;
  static const int _typeUint32z = 0x8C;

  // Official Dynastream FIT CRC-16 nibble lookup table
  static const List<int> _crcTable = [
    0x0000,
    0xCC01,
    0xD801,
    0x1400,
    0xF001,
    0x3C00,
    0x2800,
    0xE401,
    0xA001,
    0x6C00,
    0x7800,
    0xB401,
    0x5000,
    0x9C01,
    0x8801,
    0x4400,
  ];

  /// Computes official Garmin FIT CRC-16 over [bytes] from [start] to [end].
  static int computeCrc(List<int> bytes, {int start = 0, int? end}) {
    var crc = 0;
    final limit = end ?? bytes.length;
    for (var i = start; i < limit; i++) {
      final byte = bytes[i] & 0xFF;
      var tmp = _crcTable[crc & 0xF];
      crc = (crc >> 4) & 0x0FFF;
      crc = crc ^ tmp ^ _crcTable[byte & 0xF];

      tmp = _crcTable[crc & 0xF];
      crc = (crc >> 4) & 0x0FFF;
      crc = crc ^ tmp ^ _crcTable[(byte >> 4) & 0xF];
    }
    return crc & 0xFFFF;
  }

  /// Encodes a completed [treino] and its 1 Hz [amostras] into a valid `.fit`
  /// binary payload.
  static Uint8List encodeActivity({
    required Treino treino,
    required List<Amostra> amostras,
  }) {
    final body = BytesBuilder(copy: false);

    final startTs = _toFitTimestamp(treino.inicio);
    final endTs = _toFitTimestamp(treino.fim);
    final hasGps = amostras.any((a) => a.lat != null && a.lon != null);

    // 1. file_id (GMN 0, local 0)
    _writeDefinition(body, localNum: 0, globalNum: 0, fields: const [
      (0, 1, _typeEnum), // type = 4 (activity)
      (1, 2, _typeUint16), // manufacturer = 255 (development)
      (2, 2, _typeUint16), // product = 1
      (3, 4, _typeUint32z), // serial_number = 1
      (4, 4, _typeUint32), // time_created
    ]);
    _writeDataHeader(body, 0);
    _writeUint8(body, 4); // activity
    _writeUint16(body, 255); // development
    _writeUint16(body, 1);
    _writeUint32(body, 1);
    _writeUint32(body, startTs);

    // 2. event (GMN 21, local 1) — Timer Start
    _writeDefinition(body, localNum: 1, globalNum: 21, fields: const [
      (253, 4, _typeUint32), // timestamp
      (0, 1, _typeEnum), // event = 0 (timer)
      (1, 1, _typeEnum), // event_type = 0 (start) / 4 (stop_all)
    ]);
    _writeDataHeader(body, 1);
    _writeUint32(body, startTs);
    _writeUint8(body, 0); // timer
    _writeUint8(body, 0); // start

    // 3. record (GMN 20, local 2) — 1 Hz telemetry
    _writeDefinition(body, localNum: 2, globalNum: 20, fields: const [
      (253, 4, _typeUint32), // timestamp
      (0, 4, _typeSint32), // position_lat (semicircles)
      (1, 4, _typeSint32), // position_long (semicircles)
      (2, 2, _typeUint16), // altitude ((m + 500) * 5)
      (3, 1, _typeUint8), // heart_rate (bpm)
      (4, 1, _typeUint8), // cadence (rpm)
      (5, 4, _typeUint32), // distance (cm)
      (6, 2, _typeUint16), // speed (mm/s)
      (7, 2, _typeUint16), // power (W)
    ]);

    final effectiveSamples = amostras.isNotEmpty
        ? amostras
        : [
            Amostra(
              timestamp: treino.inicio,
              tSeg: 0,
              potenciaW: treino.potenciaMediaW,
              cadenciaRpm: treino.cadenciaMediaRpm.toDouble(),
              velocidadeKmh: 0,
              distanciaM: 0,
              fcBpm: treino.fcMediaBpm,
            ),
            Amostra(
              timestamp: treino.fim,
              tSeg: treino.duracaoTotalSeg,
              potenciaW: treino.potenciaMediaW,
              cadenciaRpm: treino.cadenciaMediaRpm.toDouble(),
              velocidadeKmh: 0,
              distanciaM: treino.distanciaKm * 1000.0,
              fcBpm: treino.fcMediaBpm,
            ),
          ];

    for (final s in effectiveSamples) {
      _writeDataHeader(body, 2);
      _writeUint32(body, _toFitTimestamp(s.timestamp));
      _writeSint32(
        body,
        s.lat != null
            ? (s.lat! * _degreesToSemicircles).round()
            : 0x7FFFFFFF,
      );
      _writeSint32(
        body,
        s.lon != null
            ? (s.lon! * _degreesToSemicircles).round()
            : 0x7FFFFFFF,
      );
      _writeUint16(
        body,
        s.altitudeM != null
            ? ((s.altitudeM! + 500.0) * 5.0).round().clamp(0, 0xFFFE)
            : 0xFFFF,
      );
      _writeUint8(
        body,
        (s.fcBpm != null && s.fcBpm! > 0) ? s.fcBpm!.clamp(1, 254) : 0xFF,
      );
      _writeUint8(
        body,
        s.cadenciaRpm > 0 ? s.cadenciaRpm.round().clamp(0, 254) : 0,
      );
      _writeUint32(body, (s.distanciaM * 100.0).round().clamp(0, 0xFFFFFFFE));
      _writeUint16(
        body,
        ((s.velocidadeKmh / 3.6) * 1000.0).round().clamp(0, 0xFFFE),
      );
      _writeUint16(body, s.potenciaW.clamp(0, 0xFFFE));
    }

    // Event — Timer Stop All
    _writeDataHeader(body, 1);
    _writeUint32(body, endTs);
    _writeUint8(body, 0); // timer
    _writeUint8(body, 4); // stop_all

    final elapsedMs = (treino.duracaoTotalSeg * 1000).clamp(0, 0xFFFFFFFE);
    final timerMs = (treino.duracaoAtivaSeg > 0
            ? treino.duracaoAtivaSeg * 1000
            : elapsedMs)
        .clamp(0, 0xFFFFFFFE);
    final distanceCm = (treino.distanciaKm * 100000.0).round().clamp(
      0,
      0xFFFFFFFE,
    );
    final calories = treino.kcal.round().clamp(0, 0xFFFE);
    final avgPower = treino.potenciaMediaW.clamp(0, 0xFFFE);
    final maxPower = treino.potenciaMaxW.clamp(0, 0xFFFE);
    final avgCadence = treino.cadenciaMediaRpm.clamp(0, 254);
    final avgHr = treino.fcMediaBpm?.clamp(1, 254) ?? 0xFF;
    final maxHr = treino.fcMaxBpm?.clamp(1, 254) ?? 0xFF;

    // 4. lap (GMN 19, local 3)
    _writeDefinition(body, localNum: 3, globalNum: 19, fields: const [
      (253, 4, _typeUint32), // timestamp
      (2, 4, _typeUint32), // start_time
      (7, 4, _typeUint32), // total_elapsed_time (ms)
      (8, 4, _typeUint32), // total_timer_time (ms)
      (9, 4, _typeUint32), // total_distance (cm)
      (11, 2, _typeUint16), // total_calories (kcal)
      (15, 1, _typeUint8), // avg_heart_rate
      (16, 1, _typeUint8), // max_heart_rate
      (17, 1, _typeUint8), // avg_cadence
      (19, 2, _typeUint16), // avg_power
      (20, 2, _typeUint16), // max_power
      (25, 1, _typeEnum), // sport = 2 (cycling)
    ]);
    _writeDataHeader(body, 3);
    _writeUint32(body, endTs);
    _writeUint32(body, startTs);
    _writeUint32(body, elapsedMs);
    _writeUint32(body, timerMs);
    _writeUint32(body, distanceCm);
    _writeUint16(body, calories);
    _writeUint8(body, avgHr);
    _writeUint8(body, maxHr);
    _writeUint8(body, avgCadence);
    _writeUint16(body, avgPower);
    _writeUint16(body, maxPower);
    _writeUint8(body, 2); // cycling

    // 5. session (GMN 18, local 4)
    _writeDefinition(body, localNum: 4, globalNum: 18, fields: const [
      (253, 4, _typeUint32), // timestamp
      (2, 4, _typeUint32), // start_time
      (5, 1, _typeEnum), // sport = 2 (cycling)
      (6, 1, _typeEnum), // sub_sport = 58 (virtual_activity) or 6 (indoor_cycling)
      (7, 4, _typeUint32), // total_elapsed_time (ms)
      (8, 4, _typeUint32), // total_timer_time (ms)
      (9, 4, _typeUint32), // total_distance (cm)
      (11, 2, _typeUint16), // total_calories (kcal)
      (16, 1, _typeUint8), // avg_heart_rate
      (17, 1, _typeUint8), // max_heart_rate
      (18, 1, _typeUint8), // avg_cadence
      (20, 2, _typeUint16), // avg_power
      (21, 2, _typeUint16), // max_power
      (25, 2, _typeUint16), // first_lap_index = 0
      (26, 2, _typeUint16), // num_laps = 1
    ]);
    _writeDataHeader(body, 4);
    _writeUint32(body, endTs);
    _writeUint32(body, startTs);
    _writeUint8(body, 2); // cycling
    _writeUint8(body, hasGps ? 58 : 6); // virtual_activity or indoor_cycling
    _writeUint32(body, elapsedMs);
    _writeUint32(body, timerMs);
    _writeUint32(body, distanceCm);
    _writeUint16(body, calories);
    _writeUint8(body, avgHr);
    _writeUint8(body, maxHr);
    _writeUint8(body, avgCadence);
    _writeUint16(body, avgPower);
    _writeUint16(body, maxPower);
    _writeUint16(body, 0);
    _writeUint16(body, 1);

    // 6. activity (GMN 34, local 5)
    _writeDefinition(body, localNum: 5, globalNum: 34, fields: const [
      (253, 4, _typeUint32), // timestamp
      (0, 4, _typeUint32), // total_timer_time (ms)
      (1, 2, _typeUint16), // num_sessions = 1
      (2, 1, _typeEnum), // type = 0 (manual)
      (3, 1, _typeEnum), // event = 26 (activity)
      (4, 1, _typeEnum), // event_type = 1 (stop)
    ]);
    _writeDataHeader(body, 5);
    _writeUint32(body, endTs);
    _writeUint32(body, timerMs);
    _writeUint16(body, 1);
    _writeUint8(body, 0);
    _writeUint8(body, 26);
    _writeUint8(body, 1);

    final dataBytes = body.toBytes();

    // Build 14-byte FIT header + data + 2-byte trailing CRC-16
    final header = Uint8List(14);
    final hdrView = ByteData.sublistView(header);
    header[0] = 14; // header size
    header[1] = 0x10; // protocol version 1.0
    hdrView.setUint16(2, 2132, Endian.little); // profile version 21.32
    hdrView.setUint32(4, dataBytes.length, Endian.little);
    header[8] = 0x2E; // '.'
    header[9] = 0x46; // 'F'
    header[10] = 0x49; // 'I'
    header[11] = 0x54; // 'T'
    final headerCrc = computeCrc(header, start: 0, end: 12);
    hdrView.setUint16(12, headerCrc, Endian.little);

    final fullFile = Uint8List(14 + dataBytes.length + 2);
    fullFile.setAll(0, header);
    fullFile.setAll(14, dataBytes);

    final fileCrc = computeCrc(fullFile, start: 0, end: 14 + dataBytes.length);
    ByteData.sublistView(fullFile).setUint16(
      14 + dataBytes.length,
      fileCrc,
      Endian.little,
    );

    return fullFile;
  }

  /// Saves the encoded `.fit` activity locally on the device and returns the
  /// absolute file path.
  static Future<String> saveActivityToDevice({
    required Treino treino,
    required List<Amostra> amostras,
    Directory? directoryOverride,
  }) async {
    final fitBytes = encodeActivity(treino: treino, amostras: amostras);
    final isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');
    final baseDir = directoryOverride ??
        (isFlutterTest
            ? Directory.systemTemp
            : await getApplicationDocumentsDirectory());
    final fitsDir = Directory('${baseDir.path}/queimai_fits');
    if (!fitsDir.existsSync()) {
      fitsDir.createSync(recursive: true);
    }

    final d = treino.fim;
    final stamp =
        '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}_'
        '${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}${d.second.toString().padLeft(2, '0')}';
    final filePath = '${fitsDir.path}/queimai_$stamp.fit';
    File(filePath).writeAsBytesSync(fitBytes, flush: true);
    return filePath;
  }

  static int _toFitTimestamp(DateTime dt) {
    final unixSec = dt.toUtc().millisecondsSinceEpoch ~/ 1000;
    return (unixSec - _fitEpochUnixSeconds).clamp(0, 0xFFFFFFFE);
  }

  static void _writeDefinition(
    BytesBuilder out, {
    required int localNum,
    required int globalNum,
    required List<(int fieldNum, int size, int baseType)> fields,
  }) {
    out.addByte(0x40 | (localNum & 0x0F)); // Definition record header
    out.addByte(0x00); // reserved
    out.addByte(0x00); // architecture: little-endian
    _writeUint16(out, globalNum);
    out.addByte(fields.length);
    for (final (fNum, fSize, bType) in fields) {
      out.addByte(fNum);
      out.addByte(fSize);
      out.addByte(bType);
    }
  }

  static void _writeDataHeader(BytesBuilder out, int localNum) {
    out.addByte(localNum & 0x0F);
  }

  static void _writeUint8(BytesBuilder out, int value) {
    out.addByte(value & 0xFF);
  }

  static void _writeUint16(BytesBuilder out, int value) {
    final b = Uint8List(2);
    ByteData.sublistView(b).setUint16(0, value & 0xFFFF, Endian.little);
    out.add(b);
  }

  static void _writeUint32(BytesBuilder out, int value) {
    final b = Uint8List(4);
    ByteData.sublistView(b).setUint32(0, value & 0xFFFFFFFF, Endian.little);
    out.add(b);
  }

  static void _writeSint32(BytesBuilder out, int value) {
    final b = Uint8List(4);
    ByteData.sublistView(b).setInt32(0, value, Endian.little);
    out.add(b);
  }
}
