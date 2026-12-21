import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/theme/queimai_theme.dart';

/// Renders a 2D virtual GPS route map that starts muted gray and fills with
/// vibrant color as the rider progresses, with a directional live marker.
class RouteMapCanvas extends StatelessWidget {
  const RouteMapCanvas({
    super.key,
    required this.route,
    required this.position,
    this.padding = 24,
    this.showMarkers = true,
    this.showGrid = true,
  });

  final RouteTrack route;
  final RoutePosition position;
  final double padding;
  final bool showMarkers;
  final bool showGrid;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RouteMapPainter(
        route: route,
        position: position,
        padding: padding,
        showMarkers: showMarkers,
        showGrid: showGrid,
      ),
      size: Size.infinite,
    );
  }
}

class _RouteMapPainter extends CustomPainter {
  _RouteMapPainter({
    required this.route,
    required this.position,
    required this.padding,
    required this.showMarkers,
    required this.showGrid,
  });

  final RouteTrack route;
  final RoutePosition position;
  final double padding;
  final bool showMarkers;
  final bool showGrid;

  @override
  void paint(Canvas canvas, Size size) {
    final points = route.points;
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;

    // 0. Subtle tactical map grid so the circuit reads cleanly on larger canvases.
    if (showGrid && size.width > 90 && size.height > 70) {
      final gridPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.04)
        ..strokeWidth = 1.0;
      const spacing = 36.0;
      for (var x = spacing; x < size.width; x += spacing) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      }
      for (var y = spacing; y < size.height; y += spacing) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
      }
    }

    // 1. Project GPS (lat, lon) to aspect-corrected 2D coordinates.
    var avgLat = 0.0;
    for (final p in points) {
      avgLat += p.lat;
    }
    avgLat /= points.length;
    final cosLat = math.cos(avgLat * math.pi / 180.0).clamp(0.1, 1.0);

    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;

    final rawX = List<double>.filled(points.length, 0);
    final rawY = List<double>.filled(points.length, 0);

    for (var i = 0; i < points.length; i++) {
      final x = points[i].lon * cosLat;
      final y = -points[i].lat; // North up
      rawX[i] = x;
      rawY[i] = y;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }

    final spanX = math.max(maxX - minX, 1e-6);
    final spanY = math.max(maxY - minY, 1e-6);
    final usableW = math.max(size.width - padding * 2, 10.0);
    final usableH = math.max(size.height - padding * 2, 10.0);
    final scale = math.min(usableW / spanX, usableH / spanY);

    final offsetX = (size.width - spanX * scale) / 2.0 - minX * scale;
    final offsetY = (size.height - spanY * scale) / 2.0 - minY * scale;

    Offset toOffset(double lat, double lon) {
      return Offset(lon * cosLat * scale + offsetX, -lat * scale + offsetY);
    }

    // 2. Build full gray route path.
    final fullPath = Path()
      ..moveTo(rawX[0] * scale + offsetX, rawY[0] * scale + offsetY);
    for (var i = 1; i < points.length; i++) {
      fullPath.lineTo(rawX[i] * scale + offsetX, rawY[i] * scale + offsetY);
    }

    // Subtle outer shadow track
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(fullPath, shadowPaint);

    // Base unridden gray route line
    final grayPaint = Paint()
      ..color = const Color(0xFF3A4256)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(fullPath, grayPaint);

    // 3. Build completed colored portion up to rider's live position.
    final currentPos = toOffset(position.lat, position.lon);
    if (position.progress > 0) {
      final riddenPath = Path()
        ..moveTo(rawX[0] * scale + offsetX, rawY[0] * scale + offsetY);
      final lastIdx = position.segmentIndex.clamp(0, points.length - 1);
      for (var i = 1; i <= lastIdx; i++) {
        riddenPath.lineTo(rawX[i] * scale + offsetX, rawY[i] * scale + offsetY);
      }
      riddenPath.lineTo(currentPos.dx, currentPos.dy);

      // Soft warm glow behind ridden path
      final glowPaint = Paint()
        ..color = QueimaiTheme.primary.withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawPath(riddenPath, glowPaint);

      final coloredPaint = Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFF5A1F), Color(0xFFFF9A3C)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(riddenPath, coloredPaint);
    }

    if (!showMarkers) return;

    // 4. Start & finish dots
    final startOffset = Offset(
      rawX.first * scale + offsetX,
      rawY.first * scale + offsetY,
    );
    final endOffset = Offset(
      rawX.last * scale + offsetX,
      rawY.last * scale + offsetY,
    );

    canvas.drawCircle(
      startOffset,
      5.5,
      Paint()..color = QueimaiTheme.success,
    );
    canvas.drawCircle(
      endOffset,
      6.0,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      endOffset,
      3.5,
      Paint()..color = QueimaiTheme.background,
    );

    // 5. Live rider marker: glowing halo + crisp directional puck
    canvas.drawCircle(
      currentPos,
      16.0,
      Paint()..color = QueimaiTheme.primary.withValues(alpha: 0.25),
    );
    canvas.drawCircle(
      currentPos,
      10.0,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      currentPos,
      7.5,
      Paint()..color = QueimaiTheme.primary,
    );

    // Small directional triangle pointing along heading
    canvas.save();
    canvas.translate(currentPos.dx, currentPos.dy);
    canvas.rotate(position.headingRadians);
    final arrow = Path()
      ..moveTo(5.0, 0)
      ..lineTo(-2.8, -3.5)
      ..lineTo(-1.2, 0)
      ..lineTo(-2.8, 3.5)
      ..close();
    canvas.drawPath(arrow, Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RouteMapPainter oldDelegate) {
    return oldDelegate.route != route ||
        oldDelegate.position.distanceM != position.distanceM ||
        oldDelegate.showMarkers != showMarkers ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.padding != padding;
  }
}
