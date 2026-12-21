import 'dart:math' as math;

import 'package:queimai/core/models/route_track.dart';

/// Built-in cycling circuits ready to ride out-of-the-box in loop mode.
abstract final class SampleRoutes {
  static List<RouteTrack> all() => [
        serraDemo(),
        pistaOvalSpeed(),
        grandeVoltaSerra(),
      ];

  /// 6 km scenic mountain circuit with rolling 3% -> 5.5% climbs and descents.
  static RouteTrack serraDemo() {
    const pointCount = 120;
    const totalDistM = 6000.0;
    final points = <RoutePoint>[];

    const centerLat = -20.923;
    const centerLon = -46.979;
    const radiusLat = 0.0085;
    const radiusLon = 0.0115;

    var ele = 900.0;
    var gain = 0.0;
    var minEle = ele;
    var maxEle = ele;
    var maxGrade = 0.0;

    for (var i = 0; i <= pointCount; i++) {
      final frac = i / pointCount;
      final angle = frac * 2 * math.pi;
      final distM = frac * totalDistM;

      final lat = centerLat +
          math.sin(angle) * radiusLat +
          math.sin(angle * 2) * (radiusLat * 0.25);
      final lon = centerLon +
          math.cos(angle) * radiusLon +
          math.cos(angle * 3) * (radiusLon * 0.18);

      final double grade;
      if (frac < 0.12) {
        grade = 0.5;
      } else if (frac < 0.30) {
        grade = 3.0;
      } else if (frac < 0.48) {
        grade = 5.5;
      } else if (frac < 0.68) {
        grade = -4.2;
      } else if (frac < 0.85) {
        grade = 3.5;
      } else {
        grade = -2.2;
      }

      if (i > 0) {
        final stepDist = totalDistM / pointCount;
        final deltaEle = stepDist * (grade / 100.0);
        ele += deltaEle;
        if (deltaEle > 0) gain += deltaEle;
      }
      if (ele < minEle) minEle = ele;
      if (ele > maxEle) maxEle = ele;
      if (grade > maxGrade) maxGrade = grade;

      points.add(
        RoutePoint(
          lat: lat,
          lon: lon,
          elevationM: ele,
          distanceM: distM,
          gradePercent: grade,
        ),
      );
    }

    return RouteTrack(
      id: 'demo_serra_6k',
      name: 'Circuito Serra (6 km)',
      sourceFormat: 'CIRCUITO',
      points: points,
      totalDistanceM: totalDistM,
      elevationGainM: gain,
      minElevationM: minEle,
      maxElevationM: maxEle,
      maxGradePercent: maxGrade,
      hasElevationData: true,
    );
  }

  /// Fast 2 km flat stadium/velodrome oval speed track (two long straights +
  /// two semicircular turns, 0% grade for pure cadence & speed intervals).
  static RouteTrack pistaOvalSpeed() {
    const pointCount = 120;
    const totalDistM = 2000.0;
    final points = <RoutePoint>[];

    const centerLat = -20.920;
    const centerLon = -46.970;
    const straightHalf = 0.0052;
    const turnRadiusLat = 0.0020;
    const turnRadiusLon = 0.0022;

    for (var i = 0; i <= pointCount; i++) {
      final frac = i / pointCount;
      final distM = frac * totalDistM;

      final double lat;
      final double lon;

      if (frac < 0.30) {
        // Bottom straight (West -> East)
        final t = frac / 0.30;
        lat = centerLat - turnRadiusLat;
        lon = centerLon - straightHalf + (2 * straightHalf * t);
      } else if (frac < 0.50) {
        // East semicircle turn (-pi/2 -> +pi/2)
        final t = (frac - 0.30) / 0.20;
        final a = -math.pi / 2 + math.pi * t;
        lat = centerLat + math.sin(a) * turnRadiusLat;
        lon = centerLon + straightHalf + math.cos(a) * turnRadiusLon;
      } else if (frac < 0.80) {
        // Top straight (East -> West)
        final t = (frac - 0.50) / 0.30;
        lat = centerLat + turnRadiusLat;
        lon = centerLon + straightHalf - (2 * straightHalf * t);
      } else {
        // West semicircle turn (+pi/2 -> +3pi/2)
        final t = (frac - 0.80) / 0.20;
        final a = math.pi / 2 + math.pi * t;
        lat = centerLat + math.sin(a) * turnRadiusLat;
        lon = centerLon - straightHalf + math.cos(a) * turnRadiusLon;
      }

      points.add(
        RoutePoint(
          lat: lat,
          lon: lon,
          elevationM: 850.0,
          distanceM: distM,
          gradePercent: 0.0,
        ),
      );
    }

    return RouteTrack(
      id: 'demo_oval_2k',
      name: 'Pista Oval Speed (2 km)',
      sourceFormat: 'PISTA',
      points: points,
      totalDistanceM: totalDistM,
      elevationGainM: 0,
      minElevationM: 850,
      maxElevationM: 850,
      maxGradePercent: 0,
      hasElevationData: true,
    );
  }

  /// Long 25 km endurance mountain circuit with 3 sustained climbs (up to 6.5%)
  /// and fast sweeping descents.
  static RouteTrack grandeVoltaSerra() {
    const pointCount = 250;
    const totalDistM = 25000.0;
    final points = <RoutePoint>[];

    const centerLat = -20.950;
    const centerLon = -46.960;
    const radiusLat = 0.032;
    const radiusLon = 0.044;

    var ele = 820.0;
    var gain = 0.0;
    var minEle = ele;
    var maxEle = ele;
    var maxGrade = 0.0;

    for (var i = 0; i <= pointCount; i++) {
      final frac = i / pointCount;
      final angle = frac * 2 * math.pi;
      final distM = frac * totalDistM;

      // Wide winding mountain valley circuit closing cleanly at start
      final lat = centerLat +
          math.sin(angle) * radiusLat +
          math.sin(angle * 2) * (radiusLat * 0.28) +
          math.cos(angle * 3) * (radiusLat * 0.12);
      final lon = centerLon +
          math.cos(angle) * radiusLon +
          math.sin(angle * 3) * (radiusLon * 0.16);

      final double grade;
      if (frac < 0.10) {
        grade = 1.0; // Warmup false flat
      } else if (frac < 0.22) {
        grade = 3.5; // Climb 1 base
      } else if (frac < 0.34) {
        grade = 6.5; // Climb 1 summit
      } else if (frac < 0.48) {
        grade = -4.5; // Long fast descent
      } else if (frac < 0.62) {
        grade = 4.2; // Climb 2 sustained
      } else if (frac < 0.72) {
        grade = -3.0; // Valley drop
      } else if (frac < 0.84) {
        grade = 5.0; // Final punchy climb
      } else {
        grade = -3.8; // Return to start
      }

      if (i > 0) {
        final stepDist = totalDistM / pointCount;
        final deltaEle = stepDist * (grade / 100.0);
        ele += deltaEle;
        if (deltaEle > 0) gain += deltaEle;
      }
      if (ele < minEle) minEle = ele;
      if (ele > maxEle) maxEle = ele;
      if (grade > maxGrade) maxGrade = grade;

      points.add(
        RoutePoint(
          lat: lat,
          lon: lon,
          elevationM: ele,
          distanceM: distM,
          gradePercent: grade,
        ),
      );
    }

    return RouteTrack(
      id: 'demo_serra_longa_25k',
      name: 'Grande Volta da Serra (25 km)',
      sourceFormat: 'CIRCUITO',
      points: points,
      totalDistanceM: totalDistM,
      elevationGainM: gain,
      minElevationM: minEle,
      maxElevationM: maxEle,
      maxGradePercent: maxGrade,
      hasElevationData: true,
    );
  }
}
