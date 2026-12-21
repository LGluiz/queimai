import 'dart:math' as math;

import 'package:queimai/core/models/route_track.dart';

/// Built-in demo cycling routes so users can try route simulation immediately
/// without having to hunt for a `.gpx` or `.fit` file first.
abstract final class SampleRoutes {
  /// A scenic 6 km rolling circuit with clear 3% -> 5.5% climbs and fast
  /// descents, ready to test on any smart trainer or Simulator right away.
  static RouteTrack serraDemo() {
    const pointCount = 120;
    const totalDistM = 6000.0;
    final points = <RoutePoint>[];

    // Smooth figure-inspired scenic mountain loop centered near MG highlands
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

      // Scenic winding loop shape
      final lat = centerLat +
          math.sin(angle) * radiusLat +
          math.sin(angle * 2) * (radiusLat * 0.25);
      final lon = centerLon +
          math.cos(angle) * radiusLon +
          math.cos(angle * 3) * (radiusLon * 0.18);

      // Clear climb profile: flat -> 3% -> 5.5% -> descent -> 4% -> finish
      final double grade;
      if (frac < 0.12) {
        grade = 0.5;
      } else if (frac < 0.30) {
        grade = 3.0;
      } else if (frac < 0.48) {
        grade = 5.5;
      } else if (frac < 0.65) {
        grade = -3.5;
      } else if (frac < 0.84) {
        grade = 4.0;
      } else {
        grade = -2.0;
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
      name: 'Circuito Serra (Exemplo 6 km)',
      sourceFormat: 'DEMO',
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
