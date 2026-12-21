import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:queimai/core/models/route_track.dart';
import 'package:xml/xml.dart';

/// Pure-Dart offline parser for cycling routes in `.gpx` (XML) and `.fit`
/// (Garmin FIT binary) formats.
///
/// Computes Haversine distances, smooths GPS elevation noise, calculates
/// realistic grade (%) per point, and downsamples huge tracks for smooth
/// 60/120 FPS rendering.
abstract final class RouteParser {
  static const double _earthRadiusM = 6371000.0;
  static const double _semicircleToDegrees = 180.0 / 2147483648.0; // 2^31
  static const int _maxRenderedPoints = 450;

  /// Auto-detects format by filename extension or file signature and parses.
  static RouteTrack parseBytes({
    required Uint8List bytes,
    required String fileName,
  }) {
    final lower = fileName.toLowerCase();
    final isFitSignature = bytes.length >= 12 &&
        bytes[8] == 0x2E && // '.'
        bytes[9] == 0x46 && // 'F'
        bytes[10] == 0x49 && // 'I'
        bytes[11] == 0x54; // 'T'

    if (lower.endsWith('.fit') || isFitSignature) {
      return parseFit(bytes, fallbackName: _stripExtension(fileName));
    }
    return parseGpx(
      utf8.decode(bytes, allowMalformed: true),
      fallbackName: _stripExtension(fileName),
    );
  }

  /// Parses a GPX 1.0/1.1 XML string into a smoothed [RouteTrack].
  static RouteTrack parseGpx(
    String xmlContent, {
    String fallbackName = 'Rota GPX',
  }) {
    final document = XmlDocument.parse(xmlContent);
    final nameElement = document.findAllElements('trk').firstOrNull
            ?.findElements('name')
            .firstOrNull ??
        document.findAllElements('metadata').firstOrNull
            ?.findElements('name')
            .firstOrNull;
    final routeName = (nameElement?.innerText.trim().isNotEmpty ?? false)
        ? nameElement!.innerText.trim()
        : fallbackName;

    final rawPoints = <_RawPoint>[];
    var anyElevation = false;

    Iterable<XmlElement> pointElements = document.findAllElements('trkpt');
    if (pointElements.isEmpty) {
      pointElements = document.findAllElements('rtept');
    }

    for (final pt in pointElements) {
      final lat = double.tryParse(pt.getAttribute('lat') ?? '');
      final lon = double.tryParse(pt.getAttribute('lon') ?? '');
      if (lat == null || lon == null) continue;

      final eleText = pt.findElements('ele').firstOrNull?.innerText.trim();
      final ele = eleText != null ? double.tryParse(eleText) : null;
      if (ele != null) anyElevation = true;

      rawPoints.add(_RawPoint(lat: lat, lon: lon, elevationM: ele));
    }

    if (rawPoints.length < 2) {
      throw const FormatException(
        'O arquivo GPX não contém pontos de rota suficientes.',
      );
    }

    return _buildTrack(
      name: routeName,
      sourceFormat: 'GPX',
      rawPoints: rawPoints,
      hasElevationData: anyElevation,
    );
  }

  /// Parses a binary Garmin `.fit` file (Record message global number `20`).
  static RouteTrack parseFit(
    Uint8List bytes, {
    String fallbackName = 'Rota FIT',
  }) {
    if (bytes.length < 14) {
      throw const FormatException('Arquivo FIT inválido ou muito curto.');
    }

    final headerSize = bytes[0];
    final dataSize = ByteData.sublistView(bytes).getUint32(4, Endian.little);
    final hasSignature = bytes[8] == 0x2E &&
        bytes[9] == 0x46 &&
        bytes[10] == 0x49 &&
        bytes[11] == 0x54;

    if (!hasSignature || headerSize < 12 || headerSize + dataSize > bytes.length) {
      throw const FormatException('Cabeçalho .FIT inválido.');
    }

    final view = ByteData.sublistView(bytes);
    final defs = <int, _FitMessageDef>{};
    final rawPoints = <_RawPoint>[];
    var anyElevation = false;
    String? courseName;

    var pos = headerSize;
    final end = headerSize + dataSize;

    while (pos < end) {
      final header = bytes[pos++];

      if ((header & 0x80) != 0) {
        // Compressed timestamp data message
        final localType = (header >> 5) & 0x03;
        final def = defs[localType];
        if (def == null || pos + def.totalSize > end) break;
        final parsed = _parseFitRecordIfApplicable(
          bytes,
          view,
          pos,
          def,
          onCourseName: (name) => courseName ??= name,
        );
        if (parsed != null) {
          if (parsed.elevationM != null) anyElevation = true;
          rawPoints.add(parsed);
        }
        pos += def.totalSize;
      } else if ((header & 0x40) != 0) {
        // Definition message
        final localType = header & 0x0F;
        final hasDevData = (header & 0x20) != 0;
        if (pos + 5 > end) break;
        pos += 1; // reserved
        final arch = bytes[pos++];
        final endian = arch == 1 ? Endian.big : Endian.little;
        final globalNum = view.getUint16(pos, endian);
        pos += 2;
        final numFields = bytes[pos++];
        if (pos + numFields * 3 > end) break;

        final fields = <_FitFieldDef>[];
        var totalSize = 0;
        for (var i = 0; i < numFields; i++) {
          final fNum = bytes[pos++];
          final fSize = bytes[pos++];
          final baseType = bytes[pos++];
          fields.add(_FitFieldDef(fNum, fSize, baseType));
          totalSize += fSize;
        }

        if (hasDevData && pos < end) {
          final numDevFields = bytes[pos++];
          for (var i = 0; i < numDevFields && pos + 3 <= end; i++) {
            pos += 1; // dev field num
            final devSize = bytes[pos++];
            pos += 1; // dev data index
            totalSize += devSize;
          }
        }

        defs[localType] = _FitMessageDef(
          globalMessageNumber: globalNum,
          endian: endian,
          fields: fields,
          totalSize: totalSize,
        );
      } else {
        // Normal data message
        final localType = header & 0x0F;
        final def = defs[localType];
        if (def == null || pos + def.totalSize > end) break;
        final parsed = _parseFitRecordIfApplicable(
          bytes,
          view,
          pos,
          def,
          onCourseName: (name) => courseName ??= name,
        );
        if (parsed != null) {
          if (parsed.elevationM != null) anyElevation = true;
          rawPoints.add(parsed);
        }
        pos += def.totalSize;
      }
    }

    if (rawPoints.length < 2) {
      throw const FormatException(
        'O arquivo FIT não contém pontos GPS suficientes para simular a rota.',
      );
    }

    return _buildTrack(
      name: (courseName != null && courseName!.isNotEmpty)
          ? courseName!
          : fallbackName,
      sourceFormat: 'FIT',
      rawPoints: rawPoints,
      hasElevationData: anyElevation,
    );
  }

  static _RawPoint? _parseFitRecordIfApplicable(
    Uint8List bytes,
    ByteData view,
    int startOffset,
    _FitMessageDef def, {
    required void Function(String name) onCourseName,
  }) {
    // Global message 31 = course (field 5 = name)
    if (def.globalMessageNumber == 31) {
      var off = startOffset;
      for (final f in def.fields) {
        if (f.number == 5 && f.size > 0) {
          final rawStr = bytes.sublist(off, off + f.size);
          final zeroIdx = rawStr.indexOf(0);
          final clean = zeroIdx >= 0 ? rawStr.sublist(0, zeroIdx) : rawStr;
          final decoded = utf8.decode(clean, allowMalformed: true).trim();
          if (decoded.isNotEmpty) onCourseName(decoded);
        }
        off += f.size;
      }
      return null;
    }

    // Global message 20 = record
    if (def.globalMessageNumber != 20) return null;

    var off = startOffset;
    double? lat;
    double? lon;
    double? altitudeM;
    double? distanceM;

    for (final f in def.fields) {
      if (f.number == 0 && f.size == 4) {
        final raw = view.getInt32(off, def.endian);
        if (raw != 0x7FFFFFFF) {
          lat = raw * _semicircleToDegrees;
        }
      } else if (f.number == 1 && f.size == 4) {
        final raw = view.getInt32(off, def.endian);
        if (raw != 0x7FFFFFFF) {
          lon = raw * _semicircleToDegrees;
        }
      } else if (f.number == 2 && f.size == 2) {
        final raw = view.getUint16(off, def.endian);
        if (raw != 0xFFFF) {
          altitudeM ??= (raw / 5.0) - 500.0;
        }
      } else if (f.number == 78 && f.size == 4) {
        final raw = view.getUint32(off, def.endian);
        if (raw != 0xFFFFFFFF) {
          altitudeM = (raw / 5.0) - 500.0;
        }
      } else if (f.number == 5 && f.size == 4) {
        final raw = view.getUint32(off, def.endian);
        if (raw != 0xFFFFFFFF) {
          distanceM = raw / 100.0;
        }
      }
      off += f.size;
    }

    if (lat == null || lon == null) return null;
    return _RawPoint(
      lat: lat,
      lon: lon,
      elevationM: altitudeM,
      explicitDistanceM: distanceM,
    );
  }

  static RouteTrack _buildTrack({
    required String name,
    required String sourceFormat,
    required List<_RawPoint> rawPoints,
    required bool hasElevationData,
  }) {
    // 1. Compute cumulative distances & fill missing elevations safely.
    final distances = List<double>.filled(rawPoints.length, 0);
    final elevations = List<double>.filled(rawPoints.length, 0);

    var lastEle = rawPoints
            .firstWhere(
              (p) => p.elevationM != null,
              orElse: () => rawPoints.first,
            )
            .elevationM ??
        0.0;

    var cumulativeDist = 0.0;
    for (var i = 0; i < rawPoints.length; i++) {
      final curr = rawPoints[i];
      if (i > 0) {
        final prev = rawPoints[i - 1];
        final haversineStep = _haversineMeters(
          prev.lat,
          prev.lon,
          curr.lat,
          curr.lon,
        );
        cumulativeDist += haversineStep;
      }
      distances[i] = cumulativeDist;

      if (curr.elevationM != null) {
        lastEle = curr.elevationM!;
      }
      elevations[i] = hasElevationData ? lastEle : 0.0;
    }

    // 2. Downsample evenly along distance if huge (e.g. 5000+ pts -> ~400 pts)
    //    so map painting & grade smoothing stay super fast and smooth.
    final sampledIndices = <int>[0];
    final totalDistanceM = distances.last;
    if (rawPoints.length <= _maxRenderedPoints || totalDistanceM <= 0) {
      for (var i = 1; i < rawPoints.length; i++) {
        sampledIndices.add(i);
      }
    } else {
      final minStepM = totalDistanceM / _maxRenderedPoints;
      var lastSampledDist = 0.0;
      for (var i = 1; i < rawPoints.length - 1; i++) {
        if (distances[i] - lastSampledDist >= minStepM) {
          sampledIndices.add(i);
          lastSampledDist = distances[i];
        }
      }
      sampledIndices.add(rawPoints.length - 1);
    }

    // 3. Smooth elevation with a 3-point moving average to remove GPS jitter.
    final rawEleSampled = sampledIndices.map((i) => elevations[i]).toList();
    final smoothEle = List<double>.filled(sampledIndices.length, 0);
    for (var i = 0; i < sampledIndices.length; i++) {
      final prev = rawEleSampled[math.max(0, i - 1)];
      final curr = rawEleSampled[i];
      final next = rawEleSampled[math.min(sampledIndices.length - 1, i + 1)];
      smoothEle[i] = (prev + curr * 2 + next) / 4.0;
    }

    // 4. Compute smoothed grade (%) over a ~100 m look-back/look-ahead window.
    final points = <RoutePoint>[];
    var elevationGainM = 0.0;
    var minEle = double.infinity;
    var maxEle = double.negativeInfinity;
    var maxGrade = 0.0;

    for (var i = 0; i < sampledIndices.length; i++) {
      final origIdx = sampledIndices[i];
      final distM = distances[origIdx];
      final eleM = smoothEle[i];

      if (eleM < minEle) minEle = eleM;
      if (eleM > maxEle) maxEle = eleM;

      if (i > 0 && hasElevationData) {
        final deltaEle = eleM - smoothEle[i - 1];
        if (deltaEle > 0) elevationGainM += deltaEle;
      }

      var grade = 0.0;
      if (hasElevationData && sampledIndices.length > 1) {
        // Look ahead up to ~120 m for natural grade transitions.
        var j = i;
        while (j < sampledIndices.length - 1 &&
            distances[sampledIndices[j]] - distM < 120.0) {
          j++;
        }
        var k = i;
        while (k > 0 && distM - distances[sampledIndices[k]] < 40.0) {
          k--;
        }
        final spanM = distances[sampledIndices[j]] - distances[sampledIndices[k]];
        if (spanM >= 15.0) {
          grade = ((smoothEle[j] - smoothEle[k]) / spanM) * 100.0;
          grade = grade.clamp(-10.0, 18.0);
        }
      }

      if (grade > maxGrade) maxGrade = grade;

      points.add(
        RoutePoint(
          lat: rawPoints[origIdx].lat,
          lon: rawPoints[origIdx].lon,
          elevationM: eleM,
          distanceM: distM,
          gradePercent: grade,
        ),
      );
    }

    return RouteTrack(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      sourceFormat: sourceFormat,
      points: points,
      totalDistanceM: totalDistanceM,
      elevationGainM: elevationGainM,
      minElevationM: minEle.isFinite ? minEle : 0,
      maxElevationM: maxEle.isFinite ? maxEle : 0,
      maxGradePercent: maxGrade,
      hasElevationData: hasElevationData,
    );
  }

  static double _haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final p1 = lat1 * math.pi / 180.0;
    final p2 = lat2 * math.pi / 180.0;
    final dp = (lat2 - lat1) * math.pi / 180.0;
    final dl = (lon2 - lon1) * math.pi / 180.0;
    final a = math.sin(dp / 2) * math.sin(dp / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
    return 2.0 * _earthRadiusM * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
  }

  static String _stripExtension(String fileName) {
    final slash = fileName.lastIndexOf('/');
    final base = slash >= 0 ? fileName.substring(slash + 1) : fileName;
    final dot = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }
}

class _RawPoint {
  const _RawPoint({
    required this.lat,
    required this.lon,
    this.elevationM,
    this.explicitDistanceM,
  });

  final double lat;
  final double lon;
  final double? elevationM;
  final double? explicitDistanceM;
}

class _FitFieldDef {
  const _FitFieldDef(this.number, this.size, this.baseType);

  final int number;
  final int size;
  final int baseType;
}

class _FitMessageDef {
  const _FitMessageDef({
    required this.globalMessageNumber,
    required this.endian,
    required this.fields,
    required this.totalSize,
  });

  final int globalMessageNumber;
  final Endian endian;
  final List<_FitFieldDef> fields;
  final int totalSize;
}
