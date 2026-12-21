import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/theme/queimai_theme.dart';

/// Compact elevation profile chart that fills from gray to color as the rider
/// advances along the route.
class RouteElevationCanvas extends StatelessWidget {
  const RouteElevationCanvas({
    super.key,
    required this.route,
    required this.position,
  });

  final RouteTrack route;
  final RoutePosition position;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RouteElevationPainter(route: route, position: position),
      size: Size.infinite,
    );
  }
}

class _RouteElevationPainter extends CustomPainter {
  _RouteElevationPainter({
    required this.route,
    required this.position,
  });

  final RouteTrack route;
  final RoutePosition position;

  @override
  void paint(Canvas canvas, Size size) {
    final points = route.points;
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;

    final totalDist = math.max(route.totalDistanceM, 1.0);
    final eleSpan = math.max(route.maxElevationM - route.minElevationM, 10.0);
    const topPad = 10.0;
    const bottomPad = 4.0;
    final usableH = math.max(size.height - topPad - bottomPad, 8.0);

    double xFor(double distM) => (distM / totalDist).clamp(0.0, 1.0) * size.width;
    double yFor(double eleM) {
      final norm = ((eleM - route.minElevationM) / eleSpan).clamp(0.0, 1.0);
      return topPad + usableH * (1.0 - norm);
    }

    final linePath = Path()
      ..moveTo(xFor(points.first.distanceM), yFor(points.first.elevationM));
    for (var i = 1; i < points.length; i++) {
      linePath.lineTo(xFor(points[i].distanceM), yFor(points[i].elevationM));
    }

    final areaPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    // Unridden gray elevation silhouette
    canvas.drawPath(
      areaPath,
      Paint()..color = const Color(0xFF252B3B),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = const Color(0xFF4A5568)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Completed colored portion clipped to rider X position
    final riderX = xFor(position.distanceM);
    if (riderX > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, riderX, size.height));
      canvas.drawPath(
        areaPath,
        Paint()..color = QueimaiTheme.primary.withValues(alpha: 0.28),
      );
      canvas.drawPath(
        linePath,
        Paint()
          ..color = QueimaiTheme.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      canvas.restore();
    }

    // Rider vertical cursor + dot
    final riderY = yFor(position.elevationM);
    canvas.drawLine(
      Offset(riderX, 0),
      Offset(riderX, size.height),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(
      Offset(riderX, riderY),
      5.0,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(riderX, riderY),
      3.2,
      Paint()..color = QueimaiTheme.primary,
    );
  }

  @override
  bool shouldRepaint(covariant _RouteElevationPainter oldDelegate) {
    return oldDelegate.route != route ||
        oldDelegate.position.distanceM != position.distanceM;
  }
}
