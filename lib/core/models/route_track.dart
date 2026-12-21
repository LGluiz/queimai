import 'dart:math' as math;

/// A single sampled point along a cycling route.
class RoutePoint {
  const RoutePoint({
    required this.lat,
    required this.lon,
    required this.elevationM,
    required this.distanceM,
    required this.gradePercent,
  });

  final double lat;
  final double lon;
  final double elevationM;
  final double distanceM;
  final double gradePercent;
}

/// Live interpolated rider position along a [RouteTrack].
class RoutePosition {
  const RoutePosition({
    required this.distanceM,
    required this.progress,
    required this.lat,
    required this.lon,
    required this.elevationM,
    required this.gradePercent,
    required this.headingRadians,
    required this.segmentIndex,
    required this.finished,
    this.lapNumber = 1,
  });

  final double distanceM;

  /// Completion fraction in `[0.0, 1.0]` for the current lap.
  final double progress;

  final double lat;
  final double lon;
  final double elevationM;
  final double gradePercent;

  /// Heading angle in screen-space radians (0 = East, pi/2 = South).
  final double headingRadians;

  /// Index of the point immediately at or before [distanceM].
  final int segmentIndex;

  final bool finished;

  /// Current lap number (1-indexed; increments automatically when looping).
  final int lapNumber;
}

/// Parsed GPS + elevation cycling route ready for indoor grade simulation and
/// 2D virtual route rendering.
class RouteTrack {
  const RouteTrack({
    required this.id,
    required this.name,
    required this.sourceFormat,
    required this.points,
    required this.totalDistanceM,
    required this.elevationGainM,
    required this.minElevationM,
    required this.maxElevationM,
    required this.maxGradePercent,
    required this.hasElevationData,
  });

  final String id;
  final String name;
  final String sourceFormat;
  final List<RoutePoint> points;
  final double totalDistanceM;
  final double elevationGainM;
  final double minElevationM;
  final double maxElevationM;
  final double maxGradePercent;
  final bool hasElevationData;

  double get totalDistanceKm => totalDistanceM / 1000.0;

  /// Computes the interpolated rider position at [distanceM] along the route.
  ///
  /// When [loop] is `true`, crossing [totalDistanceM] wraps cleanly back to
  /// `0 m` and increments [RoutePosition.lapNumber].
  RoutePosition positionAt(double distanceM, {bool loop = false}) {
    if (points.isEmpty) {
      return const RoutePosition(
        distanceM: 0,
        progress: 0,
        lat: 0,
        lon: 0,
        elevationM: 0,
        gradePercent: 0,
        headingRadians: 0,
        segmentIndex: 0,
        finished: true,
        lapNumber: 1,
      );
    }

    if (points.length == 1 || totalDistanceM <= 0) {
      final p = points.first;
      return RoutePosition(
        distanceM: 0,
        progress: 1.0,
        lat: p.lat,
        lon: p.lon,
        elevationM: p.elevationM,
        gradePercent: p.gradePercent,
        headingRadians: 0,
        segmentIndex: 0,
        finished: !loop,
        lapNumber: 1,
      );
    }

    final safeDist = distanceM < 0 ? 0.0 : distanceM;
    final int lapNumber;
    final double clamped;
    final bool finished;

    if (loop) {
      lapNumber = (safeDist ~/ totalDistanceM) + 1;
      clamped = safeDist % totalDistanceM;
      finished = false;
    } else {
      lapNumber = 1;
      clamped = safeDist.clamp(0.0, totalDistanceM);
      finished = safeDist >= totalDistanceM;
    }
    final progress = (clamped / totalDistanceM).clamp(0.0, 1.0);

    // Binary search for segment containing clamped distance.
    var low = 0;
    var high = points.length - 1;
    while (low < high - 1) {
      final mid = (low + high) >> 1;
      if (points[mid].distanceM <= clamped) {
        low = mid;
      } else {
        high = mid;
      }
    }

    final a = points[low];
    final b = points[high];
    final segLen = b.distanceM - a.distanceM;
    final t = segLen > 0 ? ((clamped - a.distanceM) / segLen).clamp(0.0, 1.0) : 0.0;

    final lat = a.lat + (b.lat - a.lat) * t;
    final lon = a.lon + (b.lon - a.lon) * t;
    final ele = a.elevationM + (b.elevationM - a.elevationM) * t;
    final grade = a.gradePercent + (b.gradePercent - a.gradePercent) * t;

    // Project heading in screen coordinates (+x East, +y South).
    final cosLat = math.cos(lat * math.pi / 180.0);
    final dx = (b.lon - a.lon) * cosLat;
    final dy = -(b.lat - a.lat);
    final heading = (dx == 0 && dy == 0) ? 0.0 : math.atan2(dy, dx);

    return RoutePosition(
      distanceM: clamped,
      progress: progress,
      lat: lat,
      lon: lon,
      elevationM: ele,
      gradePercent: grade,
      headingRadians: heading,
      segmentIndex: low,
      finished: finished,
      lapNumber: lapNumber,
    );
  }
}
