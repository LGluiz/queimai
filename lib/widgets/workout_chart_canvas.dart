import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/theme/queimai_theme.dart';

/// Paints a structured cycling workout's power blocks colored by FTP zone,
/// filling brightly up to [elapsedSeconds] with a live vertical playhead.
class WorkoutChartCanvas extends StatelessWidget {
  const WorkoutChartCanvas({
    super.key,
    required this.workout,
    required this.ftpW,
    this.elapsedSeconds = 0,
    this.biasScale = 1.0,
    this.showPlayhead = true,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final int elapsedSeconds;
  final double biasScale;
  final bool showPlayhead;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _WorkoutChartPainter(
        workout: workout,
        ftpW: ftpW,
        elapsedSeconds: elapsedSeconds,
        biasScale: biasScale,
        showPlayhead: showPlayhead,
      ),
      size: Size.infinite,
    );
  }
}

class _WorkoutChartPainter extends CustomPainter {
  _WorkoutChartPainter({
    required this.workout,
    required this.ftpW,
    required this.elapsedSeconds,
    required this.biasScale,
    required this.showPlayhead,
  });

  final WorkoutPlan workout;
  final int ftpW;
  final int elapsedSeconds;
  final double biasScale;
  final bool showPlayhead;

  @override
  void paint(Canvas canvas, Size size) {
    final totalSec = workout.totalDurationSeconds;
    if (workout.blocks.isEmpty || totalSec <= 0 || size.width <= 0 || size.height <= 0) {
      return;
    }

    final maxScaleFtp = math.max(workout.maxFtpFraction * biasScale * 1.12, 1.15);
    const topPad = 12.0;
    const bottomPad = 4.0;
    final usableH = math.max(size.height - topPad - bottomPad, 12.0);

    double yForFraction(double frac) {
      final norm = ((frac * biasScale) / maxScaleFtp).clamp(0.05, 1.0);
      return topPad + usableH * (1.0 - norm);
    }

    // Subtle 100% FTP reference line
    final ftpY = yForFraction(1.0);
    canvas.drawLine(
      Offset(0, ftpY),
      Offset(size.width, ftpY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..strokeWidth = 1.0,
    );

    void drawBlocks({required double alpha, required bool strokeTop}) {
      var cursorSec = 0;
      for (final block in workout.blocks) {
        final x0 = (cursorSec / totalSec) * size.width;
        final x1 = ((cursorSec + block.durationSeconds) / totalSec) * size.width;
        cursorSec += block.durationSeconds;

        final y0 = yForFraction(block.startFtpFraction);
        final y1 = yForFraction(block.endFtpFraction);
        final color = QueimaiTheme.colorForPowerZone(block.zoneForFtp(ftpW));

        final gap = (x1 - x0) > 4.0 ? 1.0 : 0.0;
        final right = math.max(x0 + 1.0, x1 - gap);

        final path = Path()
          ..moveTo(x0, size.height)
          ..lineTo(x0, y0)
          ..lineTo(right, y1)
          ..lineTo(right, size.height)
          ..close();

        canvas.drawPath(
          path,
          Paint()..color = color.withValues(alpha: alpha),
        );

        if (strokeTop) {
          canvas.drawLine(
            Offset(x0, y0),
            Offset(right, y1),
            Paint()
              ..color = color
              ..strokeWidth = 2.0,
          );
        }
      }
    }

    // Base upcoming blocks (dimmed)
    drawBlocks(alpha: 0.36, strokeTop: false);

    // Completed portion clipped to live playhead X
    final progress = (elapsedSeconds / totalSec).clamp(0.0, 1.0);
    final playheadX = progress * size.width;
    if (playheadX > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, playheadX, size.height));
      drawBlocks(alpha: 0.92, strokeTop: true);
      canvas.restore();
    }

    if (showPlayhead) {
      canvas.drawLine(
        Offset(playheadX, 0),
        Offset(playheadX, size.height),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2.0,
      );
      canvas.drawCircle(
        Offset(playheadX, topPad / 2),
        4.0,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WorkoutChartPainter oldDelegate) {
    return oldDelegate.workout != workout ||
        oldDelegate.elapsedSeconds != elapsedSeconds ||
        oldDelegate.ftpW != ftpW ||
        oldDelegate.biasScale != biasScale;
  }
}
