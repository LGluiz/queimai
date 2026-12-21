import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/fit/fit_encoder.dart';
import 'package:queimai/core/models/amostra.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/routes/route_parser.dart';

void main() {
  group('FitEncoder (Garmin .FIT Activity)', () {
    test('encodes valid .FIT binary with valid header/file CRC-16 and round-trips through RouteParser',
        () {
      final start = DateTime.utc(2026, 12, 20, 22, 0, 0);
      final amostras = List<Amostra>.generate(30, (i) {
        return Amostra(
          timestamp: start.add(Duration(seconds: i)),
          tSeg: i,
          potenciaW: 190 + (i % 15),
          cadenciaRpm: 88,
          velocidadeKmh: 32.0,
          distanciaM: i * 9.0,
          fcBpm: 145 + (i ~/ 5),
          lat: -20.9200 - (i * 0.0001),
          lon: -46.9700 + (i * 0.00005),
          altitudeM: 900.0 + (i * 0.4),
        );
      });

      final treino = Treino(
        id: 'fit_test_1',
        inicio: start,
        fim: start.add(const Duration(seconds: 30)),
        duracaoAtivaSeg: 30,
        duracaoTotalSeg: 30,
        distanciaKm: 0.27,
        potenciaMediaW: 197,
        potenciaMaxW: 204,
        cadenciaMediaRpm: 88,
        fcMediaBpm: 148,
        fcMaxBpm: 151,
        kcal: 5.9,
        kj: 5.9,
      );

      final bytes = FitEncoder.encodeActivity(
        treino: treino,
        amostras: amostras,
      );

      // Verify 14-byte header and '.FIT' signature
      expect(bytes.length, greaterThan(100));
      expect(bytes[0], 14);
      expect(String.fromCharCodes(bytes.sublist(8, 12)), '.FIT');

      // Verify header CRC-16
      final view = ByteData.sublistView(bytes);
      final storedHeaderCrc = view.getUint16(12, Endian.little);
      final computedHeaderCrc = FitEncoder.computeCrc(bytes, start: 0, end: 12);
      expect(storedHeaderCrc, computedHeaderCrc);

      // Verify trailing file CRC-16
      final dataEnd = bytes.length - 2;
      final storedFileCrc = view.getUint16(dataEnd, Endian.little);
      final computedFileCrc =
          FitEncoder.computeCrc(bytes, start: 0, end: dataEnd);
      expect(storedFileCrc, computedFileCrc);

      // Round-trip directly through our FIT parser!
      final parsedTrack = RouteParser.parseFit(bytes);
      expect(parsedTrack.sourceFormat, 'FIT');
      expect(parsedTrack.hasElevationData, isTrue);
      expect(parsedTrack.points.length, 30);
      expect(parsedTrack.elevationGainM, greaterThan(5.0));
      expect(parsedTrack.totalDistanceM, greaterThan(200));
    });

    test('saves .fit activity file to disk cleanly', () async {
      final tempDir = await Directory.systemTemp.createTemp('queimai_fit_test');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final now = DateTime.utc(2026, 12, 20, 22, 30, 0);
      final treino = Treino(
        id: 'fit_disk_1',
        inicio: now,
        fim: now.add(const Duration(minutes: 10)),
        duracaoAtivaSeg: 600,
        duracaoTotalSeg: 600,
        distanciaKm: 5.2,
        potenciaMediaW: 180,
        potenciaMaxW: 250,
        cadenciaMediaRpm: 86,
        kcal: 108,
        kj: 108,
      );

      final path = await FitEncoder.saveActivityToDevice(
        treino: treino,
        amostras: const [],
        directoryOverride: tempDir,
      );

      final file = File(path);
      expect(file.existsSync(), isTrue);
      expect(path.endsWith('.fit'), isTrue);
      expect(file.lengthSync(), greaterThan(100));
    });
  });
}
