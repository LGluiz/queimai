import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:queimai/core/theme/queimai_theme.dart';

/// Tactile button that triggers [onStep] on a single tap and continuously
/// repeats [onStep] at a fast cadence while held down.
class HoldRepeatButton extends StatefulWidget {
  const HoldRepeatButton({
    super.key,
    required this.onStep,
    required this.label,
    this.icon,
    this.filled = false,
    this.height = 52,
    this.fontSize = 16,
    this.horizontalPadding = 12,
    this.initialDelay = const Duration(milliseconds: 240),
    this.repeatInterval = const Duration(milliseconds: 100),
  });

  final VoidCallback onStep;
  final String label;
  final IconData? icon;
  final bool filled;
  final double height;
  final double fontSize;
  final double horizontalPadding;
  final Duration initialDelay;
  final Duration repeatInterval;

  @override
  State<HoldRepeatButton> createState() => _HoldRepeatButtonState();
}

class _HoldRepeatButtonState extends State<HoldRepeatButton> {
  Timer? _initialTimer;
  Timer? _repeatTimer;
  bool _didRepeat = false;

  void _startHold() {
    _cancelTimers();
    _didRepeat = false;
    _initialTimer = Timer(widget.initialDelay, () {
      if (!mounted) return;
      _didRepeat = true;
      _fireStep(haptic: true);
      _repeatTimer = Timer.periodic(widget.repeatInterval, (_) {
        if (!mounted) {
          _cancelTimers();
          return;
        }
        _fireStep(haptic: true);
      });
    });
  }

  void _endHold() {
    _cancelTimers();
  }

  void _cancelHold() {
    _cancelTimers();
    _didRepeat = false;
  }

  void _handleTap() {
    if (_didRepeat) {
      _didRepeat = false;
      return;
    }
    _fireStep(haptic: false);
  }

  void _fireStep({required bool haptic}) {
    if (haptic) {
      HapticFeedback.selectionClick();
    }
    widget.onStep();
  }

  void _cancelTimers() {
    _initialTimer?.cancel();
    _initialTimer = null;
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor =
        widget.filled ? QueimaiTheme.primary : Colors.transparent;
    final foregroundColor =
        widget.filled ? Colors.white : QueimaiTheme.textPrimary;
    final borderRadius = BorderRadius.circular(widget.filled ? 16 : 14);

    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: widget.filled
            ? BorderSide.none
            : const BorderSide(color: QueimaiTheme.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _handleTap,
        onTapDown: (_) => _startHold(),
        onTapUp: (_) => _endHold(),
        onTapCancel: _cancelHold,
        child: SizedBox(
          height: widget.height,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, size: 22, color: foregroundColor),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: foregroundColor,
                        fontSize: widget.fontSize,
                        fontWeight: FontWeight.w800,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
