import 'dart:math' as math;

import 'package:queimai/core/models/route_track.dart';

/// Built-in cycling circuits ready to ride out-of-the-box in loop mode.
abstract final class SampleRoutes {
  static List<RouteTrack> all() => [
        serraDemo(),
        voltaForumChamps(),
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

  /// Real 2.56 km urban boulevard circuit ("Champs") around the Fórum in
  /// São Sebastião do Paraíso (MG), with both roundabouts preserved and
  /// GPS/DEM elevation noise smoothed via circular Gaussian filtering
  /// (sigma = 110 m, grade gently rolling between -1.7% and +1.6%).
  static RouteTrack voltaForumChamps() {
    const waypoints = <(double, double, double)>[
      (-20.902676, -46.987044, 956.48),
      (-20.902447, -46.986966, 956.66),
      (-20.902219, -46.986888, 956.79),
      (-20.901990, -46.986810, 956.86),
      (-20.901834, -46.986768, 956.88),
      (-20.901685, -46.986710, 956.89),
      (-20.901470, -46.986604, 956.86),
      (-20.901216, -46.986453, 956.79),
      (-20.900977, -46.986317, 956.67),
      (-20.900737, -46.986182, 956.51),
      (-20.900498, -46.986047, 956.32),
      (-20.900258, -46.985911, 956.08),
      (-20.900018, -46.985775, 955.80),
      (-20.899779, -46.985640, 955.47),
      (-20.899501, -46.985485, 955.05),
      (-20.899223, -46.985331, 954.59),
      (-20.898945, -46.985176, 954.10),
      (-20.898667, -46.985022, 953.62),
      (-20.898389, -46.984868, 953.16),
      (-20.898111, -46.984713, 952.75),
      (-20.897906, -46.984639, 952.50),
      (-20.897700, -46.984564, 952.29),
      (-20.897433, -46.984478, 952.06),
      (-20.897167, -46.984392, 951.91),
      (-20.896887, -46.984333, 951.81),
      (-20.896606, -46.984273, 951.77),
      (-20.896405, -46.984220, 951.77),
      (-20.896204, -46.984166, 951.80),
      (-20.896000, -46.984103, 951.85),
      (-20.895983, -46.984058, 951.86),
      (-20.895952, -46.984023, 951.87),
      (-20.895912, -46.984002, 951.88),
      (-20.895867, -46.983998, 951.90),
      (-20.895824, -46.984012, 951.91),
      (-20.895788, -46.984042, 951.93),
      (-20.895765, -46.984083, 951.94),
      (-20.895758, -46.984131, 951.96),
      (-20.895767, -46.984178, 951.97),
      (-20.895791, -46.984218, 951.99),
      (-20.895840, -46.984251, 952.01),
      (-20.895897, -46.984258, 952.03),
      (-20.895934, -46.984245, 952.04),
      (-20.895966, -46.984221, 952.06),
      (-20.896260, -46.984305, 952.18),
      (-20.896554, -46.984388, 952.30),
      (-20.896847, -46.984472, 952.43),
      (-20.897141, -46.984556, 952.58),
      (-20.897413, -46.984634, 952.73),
      (-20.897685, -46.984711, 952.92),
      (-20.897957, -46.984789, 953.15),
      (-20.898059, -46.984828, 953.25),
      (-20.898231, -46.984919, 953.44),
      (-20.898493, -46.985067, 953.76),
      (-20.898755, -46.985216, 954.12),
      (-20.899017, -46.985365, 954.49),
      (-20.899280, -46.985513, 954.86),
      (-20.899542, -46.985661, 955.22),
      (-20.899804, -46.985810, 955.54),
      (-20.900036, -46.985941, 955.79),
      (-20.900268, -46.986072, 956.00),
      (-20.900500, -46.986203, 956.17),
      (-20.900733, -46.986334, 956.30),
      (-20.900965, -46.986465, 956.39),
      (-20.901197, -46.986596, 956.45),
      (-20.901418, -46.986712, 956.46),
      (-20.901638, -46.986828, 956.43),
      (-20.901796, -46.986892, 956.39),
      (-20.902007, -46.986951, 956.31),
      (-20.902298, -46.987052, 956.12),
      (-20.902588, -46.987152, 955.83),
      (-20.902879, -46.987253, 955.46),
      (-20.903161, -46.987358, 955.00),
      (-20.903443, -46.987462, 954.48),
      (-20.903725, -46.987566, 953.91),
      (-20.904007, -46.987671, 953.34),
      (-20.904227, -46.987725, 952.91),
      (-20.904447, -46.987779, 952.50),
      (-20.904682, -46.987811, 952.10),
      (-20.904951, -46.987830, 951.70),
      (-20.905168, -46.987821, 951.42),
      (-20.905385, -46.987811, 951.18),
      (-20.905602, -46.987802, 951.01),
      (-20.905904, -46.987738, 950.86),
      (-20.906205, -46.987674, 950.83),
      (-20.906252, -46.987708, 950.84),
      (-20.906270, -46.987713, 950.85),
      (-20.906311, -46.987712, 950.86),
      (-20.906350, -46.987695, 950.87),
      (-20.906379, -46.987665, 950.88),
      (-20.906397, -46.987625, 950.90),
      (-20.906400, -46.987581, 950.92),
      (-20.906384, -46.987534, 950.95),
      (-20.906346, -46.987491, 950.98),
      (-20.906305, -46.987476, 951.01),
      (-20.906255, -46.987481, 951.04),
      (-20.906211, -46.987508, 951.08),
      (-20.906181, -46.987560, 951.13),
      (-20.905879, -46.987611, 951.43),
      (-20.905578, -46.987662, 951.81),
      (-20.905406, -46.987686, 952.06),
      (-20.905234, -46.987711, 952.33),
      (-20.904923, -46.987724, 952.84),
      (-20.904654, -46.987700, 953.31),
      (-20.904411, -46.987652, 953.75),
      (-20.904205, -46.987591, 954.14),
      (-20.903924, -46.987489, 954.67),
      (-20.903643, -46.987386, 955.18),
      (-20.903362, -46.987284, 955.64),
      (-20.903133, -46.987204, 955.97),
      (-20.902905, -46.987124, 956.25),
    ];

    final n = waypoints.length;
    final segDist = List<double>.filled(n, 0.0);
    for (var i = 0; i < n; i++) {
      final a = waypoints[i];
      final b = waypoints[(i + 1) % n];
      segDist[i] = _haversineM(a.$1, a.$2, b.$1, b.$2);
    }

    final grades = List<double>.filled(n, 0.0);
    for (var i = 0; i < n; i++) {
      final prev = (i - 1 + n) % n;
      final next = (i + 1) % n;
      final span = segDist[prev] + segDist[i];
      final deltaEle = waypoints[next].$3 - waypoints[prev].$3;
      grades[i] = span > 0.1 ? (deltaEle / span) * 100.0 : 0.0;
    }

    final points = <RoutePoint>[];
    var distM = 0.0;
    var gainM = 0.0;
    var minEle = double.infinity;
    var maxEle = double.negativeInfinity;
    var maxGrade = 0.0;

    for (var i = 0; i <= n; i++) {
      final idx = i % n;
      final wp = waypoints[idx];
      final grade = grades[idx];

      if (i > 0) {
        final prevEle = waypoints[(i - 1) % n].$3;
        final dEle = wp.$3 - prevEle;
        if (dEle > 0) gainM += dEle;
        distM += segDist[i - 1];
      }
      if (wp.$3 < minEle) minEle = wp.$3;
      if (wp.$3 > maxEle) maxEle = wp.$3;
      if (grade > maxGrade) maxGrade = grade;

      points.add(
        RoutePoint(
          lat: wp.$1,
          lon: wp.$2,
          elevationM: wp.$3,
          distanceM: distM,
          gradePercent: grade,
        ),
      );
    }

    return RouteTrack(
      id: 'volta_forum_ssp',
      name: 'Volta do Fórum · São Sebastião do Paraíso',
      sourceFormat: 'CIRCUITO',
      points: points,
      totalDistanceM: distM,
      elevationGainM: gainM,
      minElevationM: minEle,
      maxElevationM: maxEle,
      maxGradePercent: maxGrade,
      hasElevationData: true,
    );
  }

  static double _haversineM(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusM = 6371000.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLon = (lon2 - lon1) * math.pi / 180.0;
    final rLat1 = lat1 * math.pi / 180.0;
    final rLat2 = lat2 * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rLat1) *
            math.cos(rLat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2.0 * earthRadiusM * math.atan2(math.sqrt(a), math.sqrt(1.0 - a));
  }
}
