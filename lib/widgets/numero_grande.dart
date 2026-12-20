import 'package:flutter/material.dart';
import 'package:queimai/core/theme/queimai_theme.dart';

/// Displays a live telemetry metric with tabular figures so digits never jitter.
class NumeroGrande extends StatelessWidget {
  const NumeroGrande({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.accentColor,
    this.subtitle,
    this.valueFontSize = 36,
    this.compact = false,
  });

  final String label;
  final String value;
  final String? unit;
  final Color? accentColor;
  final String? subtitle;
  final double valueFontSize;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = accentColor ?? QueimaiTheme.textPrimary;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 18,
        vertical: compact ? 12 : 16,
      ),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentColor != null
              ? accentColor!.withValues(alpha: 0.35)
              : QueimaiTheme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: effectiveColor,
                      fontSize: valueFontSize,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                      fontFeatures: QueimaiTheme.tabularFigures,
                    ),
                  ),
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 6),
                Text(
                  unit!,
                  style: const TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accentColor ?? QueimaiTheme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
