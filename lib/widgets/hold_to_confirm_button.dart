import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:queimai/core/theme/queimai_theme.dart';

/// Button that requires pressing and holding for [holdDuration] to trigger
/// [onConfirmed], preventing accidental taps mid-ride.
///
/// Renders a smooth left-to-right progress fill driven by [AnimationController]
/// without calling `setState`.
class HoldToConfirmButton extends StatefulWidget {
  const HoldToConfirmButton({
    super.key,
    required this.onConfirmed,
    required this.label,
    this.holdingLabel = 'Segure...',
    this.quickTapHint = 'Segure 2s',
    this.icon = Icons.flag_rounded,
    this.holdDuration = const Duration(seconds: 2),
    this.height = 54,
    this.accentColor = QueimaiTheme.primary,
  });

  final VoidCallback onConfirmed;
  final String label;
  final String holdingLabel;
  final String quickTapHint;
  final IconData icon;
  final Duration holdDuration;
  final double height;
  final Color accentColor;

  @override
  State<HoldToConfirmButton> createState() => _HoldToConfirmButtonState();
}

class _HoldToConfirmButtonState extends State<HoldToConfirmButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final ValueNotifier<bool> _showHint = ValueNotifier<bool>(false);
  Timer? _hintTimer;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
      reverseDuration: const Duration(milliseconds: 180),
    )..addStatusListener(_onAnimationStatus);
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_confirmed) {
      _confirmed = true;
      HapticFeedback.heavyImpact();
      widget.onConfirmed();
    }
  }

  void _handleTapDown(TapDownDetails _) {
    _confirmed = false;
    _hintTimer?.cancel();
    _showHint.value = false;
    HapticFeedback.lightImpact();
    _controller.forward(from: 0);
  }

  void _handleRelease({required bool showQuickHint}) {
    if (_confirmed) return;
    final progress = _controller.value;
    _controller.reverse();

    if (showQuickHint && progress < 0.35) {
      _showHint.value = true;
      _hintTimer?.cancel();
      _hintTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) {
          _showHint.value = false;
        }
      });
    }
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _controller.removeStatusListener(_onAnimationStatus);
    _controller.dispose();
    _showHint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _handleTapDown,
      onTapUp: (_) => _handleRelease(showQuickHint: true),
      onTapCancel: () => _handleRelease(showQuickHint: false),
      child: ListenableBuilder(
        listenable: Listenable.merge([_controller, _showHint]),
        builder: (context, _) {
          final progress = _controller.value;
          final isHolding = _controller.status == AnimationStatus.forward ||
              _controller.status == AnimationStatus.completed;
          final showingHint = !isHolding && _showHint.value;

          final text = isHolding
              ? widget.holdingLabel
              : (showingHint ? widget.quickTapHint : widget.label);
          final foregroundColor = progress > 0.45
              ? Colors.white
              : QueimaiTheme.primarySoft;

          return ClipRRect(
            borderRadius: radius,
            child: Container(
              height: widget.height,
              decoration: BoxDecoration(
                color: QueimaiTheme.surface,
                borderRadius: radius,
                border: Border.all(
                  color: widget.accentColor.withValues(
                    alpha: isHolding ? 0.95 : 0.65,
                  ),
                  width: isHolding ? 1.8 : 1.2,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress.clamp(0.0, 1.0),
                      heightFactor: 1.0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.accentColor,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.icon,
                              size: 20,
                              color: foregroundColor,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              text,
                              style: TextStyle(
                                color: foregroundColor,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
