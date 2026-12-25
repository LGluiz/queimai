import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/calc/zonas.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/pedalando/pedalando_view_model.dart';
import 'package:queimai/widgets/hold_repeat_button.dart';
import 'package:queimai/widgets/hold_to_confirm_button.dart';
import 'package:queimai/widgets/route_elevation_canvas.dart';
import 'package:queimai/widgets/route_map_canvas.dart';
import 'package:queimai/widgets/workout_chart_canvas.dart';

/// Unified Zwift-inspired fullscreen floating HUD for ALL 4 ride modes:
/// 1. Route-Only (floating over fullscreen map)
/// 2. Route + Structured Workout (floating over fullscreen map)
/// 3. Standalone Structured Workout (floating over giant centered workout chart)
/// 4. Free Ride (floating over dark zone-glow telemetry canvas)
class FullscreenZwiftHud extends StatelessWidget {
  const FullscreenZwiftHud({
    super.key,
    required this.viewModel,
    required this.menuOpenNotifier,
    required this.onStartOrResume,
    required this.onPause,
    required this.onFinish,
    required this.onOpenSettings,
    required this.onCycleDifficulty,
  });

  final PedalandoViewModel viewModel;
  final ValueNotifier<bool> menuOpenNotifier;
  final VoidCallback onStartOrResume;
  final VoidCallback onPause;
  final VoidCallback onFinish;
  final VoidCallback onOpenSettings;
  final VoidCallback onCycleDifficulty;

  static Color gradeColorFor(double grade) {
    if (grade >= 4.0) return QueimaiTheme.danger;
    if (grade >= 1.5) return QueimaiTheme.warning;
    if (grade <= -1.5) return const Color(0xFF38BDF8);
    return QueimaiTheme.success;
  }

  @override
  Widget build(BuildContext context) {
    final route = viewModel.activeRoute;
    final hasRoute = route != null;
    final pos = hasRoute ? (viewModel.routePosition ?? route.positionAt(0)) : null;
    final workout = viewModel.activeWorkout;
    final workoutProgress = viewModel.workoutProgress;
    final hasWorkout = workout != null && workoutProgress != null;
    final isLocked = viewModel.sessionState != RideSessionState.idle;
    final canPop = !isLocked && Navigator.of(context).canPop();
    final safePadding = MediaQuery.paddingOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final isWide = width >= 900;
        final isLandscapeRow = width >= 680;
        final isShort = height < 500;

        final topEdge = safePadding.top + (isShort ? 6.0 : 10.0);
        final leftEdge = safePadding.left + 10.0;
        final rightEdge = safePadding.right + 10.0;
        final bottomMenuEdge =
            safePadding.bottom + (hasRoute ? (isShort ? 38.0 : 44.0) : 14.0);

        final leftPanelWidth = isWide ? 210.0 : 172.0;
        final rightPanelWidth = isWide ? 196.0 : 152.0;
        final centerCardMaxWidth =
            isWide ? 450.0 : (isLandscapeRow ? 404.0 : 440.0);

        final centerCard = _ZwiftCenterHudCard(
          viewModel: viewModel,
          position: pos,
          compact: isShort || !isWide,
          onOpenSettings: onOpenSettings,
        );

        final Widget? rightMiniCard = hasRoute
            ? _ZwiftTopRightMiniCard(
                route: route,
                position: pos!,
                loopRoute: viewModel.loopRoute,
                elevationGainM: viewModel.elevationGainM,
                workout: workout,
                workoutProgress: workoutProgress,
                ftpW: viewModel.perfil.ftpW,
                biasScale: viewModel.workoutBiasScale,
                compact: isShort || !isWide,
              )
            : null;

        final Widget leftSidePanel = hasWorkout
            ? _ZwiftWorkoutStagesPanel(
                workout: workout,
                progress: workoutProgress,
                ftpW: viewModel.perfil.ftpW,
                biasScale: viewModel.workoutBiasScale,
                compact: isShort || !isWide,
                onDecreaseBias: () => viewModel.adjustWorkoutBias(-0.05),
                onIncreaseBias: () => viewModel.adjustWorkoutBias(0.05),
                onSkipBlock: viewModel.skipWorkoutBlock,
              )
            : _ZwiftFreeRidePowerCard(
                viewModel: viewModel,
                compact: isShort || !isWide,
              );

        final leftPanelMaxHeight = (height - topEdge - bottomMenuEdge - 66)
            .clamp(120.0, 460.0);

        // Truly center top HUD card on wide non-route layouts (standalone workout / free ride)
        final symmetricHorizontalInset = leftEdge + leftPanelWidth + 10;
        final canTrulyCenterNonRoute =
            !hasRoute && (width - (symmetricHorizontalInset * 2)) >= 400;

        return Stack(
          children: [
            // Fullscreen dark backdrop for standalone workout or free ride
            if (!hasRoute)
              Positioned.fill(
                child: _AmbientCockpitBackdrop(
                  accentColor: QueimaiTheme.colorForPowerZone(
                    hasWorkout
                        ? workoutProgress.targetZone
                        : viewModel.currentPowerZone,
                  ),
                ),
              ),

            // Standalone Workout (Landscape/Desktop): GIANT workout chart filling the screen!
            if (!hasRoute && hasWorkout && isLandscapeRow)
              Positioned(
                top: topEdge + (isShort ? 132.0 : 170.0),
                left: leftEdge + leftPanelWidth + 12,
                right: rightEdge + 4,
                bottom: bottomMenuEdge + 8,
                child: _FullscreenWorkoutChartCanvas(
                  workout: workout,
                  progress: workoutProgress,
                  ftpW: viewModel.perfil.ftpW,
                  biasScale: viewModel.workoutBiasScale,
                  compact: isShort,
                ),
              ),

            // Free Ride (Landscape/Desktop): Clean centered power/ERG hero stage
            if (!hasRoute && !hasWorkout && isLandscapeRow)
              Positioned(
                top: topEdge + (isShort ? 88.0 : 106.0),
                left: leftEdge + leftPanelWidth + 14,
                right: rightEdge + 14,
                bottom: bottomMenuEdge + 10,
                child: Center(
                  child: SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: _FreeRideCenterStage(
                        viewModel: viewModel,
                        compact: isShort,
                        onOpenSettings: onOpenSettings,
                      ),
                    ),
                  ),
                ),
              ),

            if (isLandscapeRow) ...[
              // Left panel: Workout stages (in workout) OR Zwift Power/Zone Card (route/free)
              Positioned(
                top: topEdge,
                left: leftEdge,
                width: leftPanelWidth,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: leftPanelMaxHeight),
                  child: leftSidePanel,
                ),
              ),

              // Top-Center: Main Zwift HUD Card
              Positioned(
                top: topEdge,
                left: canTrulyCenterNonRoute
                    ? symmetricHorizontalInset
                    : leftEdge + leftPanelWidth + 8,
                right: rightMiniCard != null
                    ? rightEdge + rightPanelWidth + 8
                    : (canTrulyCenterNonRoute
                          ? symmetricHorizontalInset
                          : rightEdge),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: centerCardMaxWidth),
                    child: centerCard,
                  ),
                ),
              ),

              // Top-Right: Compact route position + elevation + workout chart mini-card (map modes)
              if (rightMiniCard != null)
                Positioned(
                  top: topEdge,
                  right: rightEdge,
                  width: rightPanelWidth,
                  child: rightMiniCard,
                ),
            ] else ...[
              // Portrait / narrow mobile layout
              if (hasRoute)
                Positioned(
                  top: topEdge,
                  left: leftEdge,
                  right: rightEdge,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: centerCardMaxWidth),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          centerCard,
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 55,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight:
                                        (height * 0.25).clamp(130.0, 220.0),
                                  ),
                                  child: leftSidePanel,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(flex: 45, child: rightMiniCard!),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (hasWorkout)
                // Portrait Standalone Workout: Center HUD + HUGE Workout Chart + Stages list
                Positioned(
                  top: topEdge,
                  left: leftEdge,
                  right: rightEdge,
                  bottom: bottomMenuEdge + 54,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: centerCardMaxWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          centerCard,
                          const SizedBox(height: 8),
                          Expanded(
                            child: _FullscreenWorkoutChartCanvas(
                              workout: workout,
                              progress: workoutProgress,
                              ftpW: viewModel.perfil.ftpW,
                              biasScale: viewModel.workoutBiasScale,
                              compact: false,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: (height * 0.24).clamp(120.0, 200.0),
                            ),
                            child: leftSidePanel,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                // Portrait Free Ride: Top Center Card + Zwift Power Card + ERG/Hero stage
                Positioned(
                  top: topEdge,
                  left: leftEdge,
                  right: rightEdge,
                  bottom: bottomMenuEdge + 54,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: centerCardMaxWidth),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            centerCard,
                            const SizedBox(height: 10),
                            leftSidePanel,
                            const SizedBox(height: 10),
                            _FreeRideCenterStage(
                              viewModel: viewModel,
                              compact: true,
                              showHeroPower: false,
                              onOpenSettings: onOpenSettings,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],

            // Bottom-Left: Floating Back Button (when idle & canPop) + Ride Controls Menu
            Positioned(
              left: leftEdge,
              bottom: bottomMenuEdge,
              child: _FloatingRideMenuDock(
                viewModel: viewModel,
                menuOpenNotifier: menuOpenNotifier,
                showBackButton: canPop,
                maxMenuHeight: (height - bottomMenuEdge - topEdge - 44)
                    .clamp(160.0, 420.0),
                maxMenuWidth: (width - leftEdge - rightEdge).clamp(240.0, 320.0),
                onStartOrResume: onStartOrResume,
                onPause: onPause,
                onFinish: onFinish,
                onOpenSettings: onOpenSettings,
                onCycleDifficulty: onCycleDifficulty,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Subtle dark cockpit backdrop with a soft zone-colored radial glow for
/// standalone workout and free-ride screens.
class _AmbientCockpitBackdrop extends StatelessWidget {
  const _AmbientCockpitBackdrop({required this.accentColor});

  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: QueimaiTheme.background,
        gradient: RadialGradient(
          center: const Alignment(0.0, 0.15),
          radius: 1.05,
          colors: [
            accentColor.withValues(alpha: 0.12),
            QueimaiTheme.background,
          ],
        ),
      ),
    );
  }
}

/// Giant fullscreen workout interval chart card for standalone workout rides.
class _FullscreenWorkoutChartCanvas extends StatelessWidget {
  const _FullscreenWorkoutChartCanvas({
    required this.workout,
    required this.progress,
    required this.ftpW,
    required this.biasScale,
    required this.compact,
  });

  final WorkoutPlan workout;
  final WorkoutProgress progress;
  final int ftpW;
  final double biasScale;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final nextBlock = progress.nextBlock;
    final nextWatts = nextBlock?.targetWattsAt(
      progressInBlock: 0.0,
      ftpW: ftpW,
      biasScale: biasScale,
    );
    final zoneColor = progress.finished
        ? QueimaiTheme.success
        : QueimaiTheme.colorForPowerZone(progress.targetZone);

    return _HudGlassCard(
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 14,
        compact ? 8 : 12,
        compact ? 10 : 14,
        compact ? 8 : 10,
      ),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.bar_chart_rounded, size: 15, color: zoneColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  progress.finished
                      ? 'Treino concluído · Modo livre'
                      : '${progress.block.label} · ${(progress.overallProgress * 100).round()}%',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (nextBlock != null && !progress.finished) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Próximo: ${nextBlock.label} · $nextWatts W',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFeatures: QueimaiTheme.tabularFigures,
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: compact ? 6 : 10),
          Expanded(
            child: WorkoutChartCanvas(
              workout: workout,
              ftpW: ftpW,
              elapsedSeconds: progress.elapsedSeconds,
              biasScale: biasScale,
            ),
          ),
        ],
      ),
    );
  }
}

/// Center stage shown on Free Ride mode (no route, no structured workout):
/// displays big centered power/zone status, sensor connection status pill, and
/// live ERG +/-10W controls whenever ERG is active.
class _FreeRideCenterStage extends StatelessWidget {
  const _FreeRideCenterStage({
    required this.viewModel,
    required this.compact,
    required this.onOpenSettings,
    this.showHeroPower = true,
  });

  final PedalandoViewModel viewModel;
  final bool compact;
  final VoidCallback onOpenSettings;
  final bool showHeroPower;

  @override
  Widget build(BuildContext context) {
    final ble = viewModel.bleManager;
    final zone = viewModel.currentPowerZone;
    final zoneColor = QueimaiTheme.colorForPowerZone(zone);

    final (statusLabel, statusColor, statusIcon) = switch (ble.trainerStatus) {
      BleConnectionStatus.connected when ble.isAntActive => (
        ble.connectedTrainerName ?? 'Rolo ANT+ conectado',
        const Color(0xFF38BDF8),
        Icons.settings_input_antenna_rounded,
      ),
      BleConnectionStatus.connected when ble.isSimulatorActive => (
        ble.connectedTrainerName ?? 'Simulador ativo',
        QueimaiTheme.primary,
        Icons.bolt_rounded,
      ),
      BleConnectionStatus.connected => (
        ble.connectedTrainerName ?? 'Rolo conectado',
        QueimaiTheme.success,
        Icons.bluetooth_connected_rounded,
      ),
      BleConnectionStatus.reconnecting => (
        'Reconectando ao rolo...',
        QueimaiTheme.warning,
        Icons.sync_rounded,
      ),
      BleConnectionStatus.connecting => (
        'Conectando ao rolo...',
        QueimaiTheme.warning,
        Icons.bluetooth_searching_rounded,
      ),
      BleConnectionStatus.disconnected => (
        'Sem rolo conectado — toque para conectar',
        QueimaiTheme.textSecondary,
        Icons.settings_rounded,
      ),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeroPower) ...[
          _HudGlassCard(
            padding: EdgeInsets.symmetric(
              horizontal: 20,
              vertical: compact ? 14 : 22,
            ),
            borderRadius: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  zone == null
                      ? 'PEDALADA LIVRE'
                      : '${zone.code} · ${zone.label.toUpperCase()}',
                  style: TextStyle(
                    color: zoneColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '${viewModel.currentPowerW}',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 58 : 78,
                          fontWeight: FontWeight.w900,
                          height: 0.95,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'W',
                        style: TextStyle(
                          color: zoneColor,
                          fontSize: compact ? 22 : 28,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  viewModel.isAutoPausedByZeroPower
                      ? 'Pedal parado (auto-pausa)'
                      : '${viewModel.ftpPercent}% FTP · Média ${viewModel.avgPowerW} W · Máx ${viewModel.maxPowerW} W',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        // Live ERG quick control card when ERG mode is active in Free Ride
        if (ble.ergEnabled) ...[
          _HudGlassCard(
            padding: const EdgeInsets.all(12),
            borderRadius: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: QueimaiTheme.primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: QueimaiTheme.primary.withValues(alpha: 0.6),
                        ),
                      ),
                      child: const Text(
                        'ERG',
                        style: TextStyle(
                          color: QueimaiTheme.primarySoft,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Alvo ${ble.ergTargetPowerW} W',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: HoldRepeatButton(
                        onStep: () => ble.adjustErgTargetPower(-10),
                        icon: Icons.remove_rounded,
                        label: '10 W',
                        filled: false,
                        height: 44,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: HoldRepeatButton(
                        onStep: () => ble.adjustErgTargetPower(10),
                        icon: Icons.add_rounded,
                        label: '10 W',
                        filled: true,
                        height: 44,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        // Compact sensor connection pill
        InkWell(
          onTap: onOpenSettings,
          borderRadius: BorderRadius.circular(14),
          child: _HudGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            borderRadius: 14,
            child: Row(
              children: [
                Icon(statusIcon, size: 16, color: statusColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: QueimaiTheme.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Dark translucent Zwift-style glass card container.
class _HudGlassCard extends StatelessWidget {
  const _HudGlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.borderRadius = 14,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFF141822).withValues(alpha: 0.84),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.13),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.44),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Top-Center main Zwift HUD card:
/// - Row 1: Speed (larger), KM, Moving Time
/// - Orange progress divider
/// - Row 2: Grade % (when on route) + mode tag on left, Calories pill flush right
/// - Row 3 (Workout modes): Colored zone/target card + animated top load bar &
///          countdown + Huge current wattage + stacked Heart Rate & Cadence
class _ZwiftCenterHudCard extends StatelessWidget {
  const _ZwiftCenterHudCard({
    required this.viewModel,
    required this.position,
    required this.compact,
    required this.onOpenSettings,
  });

  final PedalandoViewModel viewModel;
  final RoutePosition? position;
  final bool compact;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final hasRoute = position != null;
    final hasWorkout = viewModel.hasActiveWorkout;
    final progress = viewModel.workoutProgress;
    final powerZone = viewModel.currentPowerZone;
    final powerColor = QueimaiTheme.colorForPowerZone(powerZone);
    final hrZone = viewModel.currentHeartRateZone;
    final hrColor = viewModel.currentHeartRateBpm != null
        ? QueimaiTheme.colorForHeartRateZone(hrZone)
        : QueimaiTheme.textSecondary;
    final grade = viewModel.rawRouteGradePercent;
    final gradeColor = FullscreenZwiftHud.gradeColorFor(grade);
    final isFreeMode = viewModel.controlMode == RideControlMode.free;
    final showWorkoutHero = hasWorkout && progress != null;

    final Color stageColor;
    final String stageTopLabel;
    final String stageMainValue;
    final String stageBottomLabel;
    final double stageProgress;
    final String stageKey;
    final String stageCountdownText;

    if (showWorkoutHero) {
      if (progress.finished) {
        stageColor = QueimaiTheme.success;
        stageTopLabel = 'TREINO CONCLUÍDO';
        stageMainValue = 'LIVRE';
        stageBottomLabel = 'modo livre';
        stageProgress = 1.0;
        stageKey = 'workout_finished';
        stageCountdownText = '00:00';
      } else {
        stageColor = QueimaiTheme.colorForPowerZone(progress.targetZone);
        stageTopLabel =
            '${progress.targetZone.code} · ${progress.targetZone.label}';
        stageMainValue = '${progress.targetWatts}W';
        stageBottomLabel =
            'por ${_formatBlockDurationShort(progress.block.durationSeconds)}';
        final dur = progress.block.durationSeconds;
        stageProgress = dur > 0
            ? (progress.blockElapsedSeconds / dur).clamp(0.0, 1.0)
            : 0.0;
        stageKey = 'block_${progress.blockIndex}';
        stageCountdownText = PedalandoViewModel.formatDuration(
          progress.blockRemainingSeconds,
        );
      }
    } else {
      stageColor = powerColor;
      stageTopLabel = '';
      stageMainValue = '';
      stageBottomLabel = '';
      stageProgress = 0.0;
      stageKey = 'none';
      stageCountdownText = '';
    }

    final topBarProgress = showWorkoutHero
        ? progress.overallProgress.clamp(0.0, 1.0)
        : (hasRoute
              ? position!.progress.clamp(0.0, 1.0)
              : (viewModel.ftpPercent / 100.0).clamp(0.0, 1.0));

    final modeBadgeLabel = switch (viewModel.controlMode) {
      RideControlMode.ergWorkout =>
        hasRoute ? 'TREINO ERG' : 'TREINO ERG · ${viewModel.ftpPercent}% FTP',
      RideControlMode.ergManual => 'ERG ${viewModel.manualErgTargetW}W',
      RideControlMode.routeSimulation =>
        'SIM ${(viewModel.gradeDifficultyScale * 100).round()}%',
      RideControlMode.free =>
        hasWorkout ? 'MODO LIVRE' : 'PEDALANDO · ${viewModel.ftpPercent}% FTP',
    };

    return _HudGlassCard(
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 12,
        compact ? 7 : 9,
        compact ? 10 : 12,
        compact ? 8 : 10,
      ),
      borderRadius: 15,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Row 1: Speed (larger), KM, Moving Time
          Row(
            children: [
              Expanded(
                flex: 36,
                child: _ZwiftTopMetric(
                  value: viewModel.currentSpeedKmh.toStringAsFixed(1),
                  unit: 'KM/H',
                  icon: Icons.speed_rounded,
                  valueFontSize: compact ? 23 : 27,
                  highlight: true,
                ),
              ),
              Expanded(
                flex: 32,
                child: _ZwiftTopMetric(
                  value: viewModel.distanceKm.toStringAsFixed(1),
                  unit: 'KM',
                  icon: Icons.route_rounded,
                  valueFontSize: compact ? 19 : 22,
                ),
              ),
              Expanded(
                flex: 32,
                child: _ZwiftTopMetric(
                  value: PedalandoViewModel.formatDuration(
                    viewModel.activeSeconds,
                  ),
                  unit: 'ET',
                  icon: Icons.timer_outlined,
                  valueFontSize: compact ? 19 : 22,
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 4 : 5),
          // Orange progress bar divider (Zwift signature line)
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: topBarProgress,
              minHeight: 3,
              backgroundColor: Colors.white.withValues(alpha: 0.14),
              color: QueimaiTheme.primary,
            ),
          ),
          SizedBox(height: compact ? 5 : 6),
          // Row 2: Grade (if route) + Mode on left, Calories pill flush right
          Row(
            children: [
              if (hasRoute) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: gradeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: gradeColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        grade >= 0.5
                            ? Icons.trending_up_rounded
                            : (grade <= -0.5
                                  ? Icons.trending_down_rounded
                                  : Icons.trending_flat_rounded),
                        size: 13,
                        color: gradeColor,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${grade >= 0 ? '+' : ''}${grade.toStringAsFixed(1)}%',
                        style: TextStyle(
                          color: gradeColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  modeBadgeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isFreeMode && hasWorkout
                        ? QueimaiTheme.success
                        : QueimaiTheme.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Calories pill aligned flush right
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: QueimaiTheme.primary,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: QueimaiTheme.primary.withValues(alpha: 0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${viewModel.totalKcal.round()} kcal',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Row 3 (Workout modes): Colored Zone/Target Box + Top Animated Stage Load Bar + Huge Watts + HR/Cadence
          if (showWorkoutHero) ...[
            SizedBox(height: compact ? 6 : 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: compact ? 92 : 112,
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 6 : 8,
                      vertical: compact ? 6 : 8,
                    ),
                    decoration: BoxDecoration(
                      color: stageColor,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(11),
                        bottomLeft: Radius.circular(11),
                        bottomRight: Radius.circular(11),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          stageTopLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 1),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            stageMainValue,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: compact ? 22 : 26,
                              fontWeight: FontWeight.w900,
                              height: 1.05,
                              fontFeatures: QueimaiTheme.tabularFigures,
                              shadows: const [
                                Shadow(
                                  color: Colors.black26,
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          stageBottomLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Seamless top animated loading bar (resets on every stage change!)
                        ClipRRect(
                          borderRadius: const BorderRadius.only(
                            topRight: Radius.circular(6),
                            bottomRight: Radius.circular(6),
                          ),
                          child: Container(
                            height: compact ? 8 : 10,
                            color: Colors.black.withValues(alpha: 0.45),
                            alignment: Alignment.centerLeft,
                            child: TweenAnimationBuilder<double>(
                              key: ValueKey(stageKey),
                              tween: Tween<double>(
                                begin: 0.0,
                                end: stageProgress,
                              ),
                              duration: const Duration(milliseconds: 650),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, _) {
                                return FractionallySizedBox(
                                  widthFactor: value.clamp(0.0, 1.0),
                                  heightFactor: 1.0,
                                  child: Container(color: stageColor),
                                );
                              },
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 2, right: 2),
                          child: Row(
                            children: [
                              if (!progress.finished &&
                                  progress.targetCadenceRpm != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(
                                    'Alvo ${progress.targetCadenceRpm} rpm',
                                    style: const TextStyle(
                                      color: QueimaiTheme.primarySoft,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: QueimaiTheme.tabularFigures,
                                    ),
                                  ),
                                ),
                              const Spacer(),
                              Text(
                                stageCountdownText,
                                style: const TextStyle(
                                  color: QueimaiTheme.textPrimary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                  fontFeatures: QueimaiTheme.tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 10, right: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Text(
                                          '${viewModel.currentPowerW}',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: compact ? 38 : 48,
                                            fontWeight: FontWeight.w900,
                                            height: 0.95,
                                            fontFeatures:
                                                QueimaiTheme.tabularFigures,
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.bolt_rounded,
                                              size: compact ? 15 : 18,
                                              color: powerColor,
                                            ),
                                            Text(
                                              'W',
                                              style: TextStyle(
                                                color: Colors.white70,
                                                fontSize: compact ? 13 : 15,
                                                fontWeight: FontWeight.w900,
                                                height: 0.9,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                SizedBox(width: compact ? 8 : 12),
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          viewModel.currentHeartRateBpm
                                                  ?.toString() ??
                                              '--',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: compact ? 16 : 19,
                                            fontWeight: FontWeight.w900,
                                            height: 1.05,
                                            fontFeatures:
                                                QueimaiTheme.tabularFigures,
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        Icon(
                                          Icons.favorite_rounded,
                                          size: compact ? 13 : 15,
                                          color: hrColor,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${viewModel.currentCadenceRpm.round()}',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: compact ? 16 : 19,
                                            fontWeight: FontWeight.w900,
                                            height: 1.05,
                                            fontFeatures:
                                                QueimaiTheme.tabularFigures,
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        Icon(
                                          Icons.autorenew_rounded,
                                          size: compact ? 13 : 15,
                                          color: QueimaiTheme.textSecondary,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ZwiftTopMetric extends StatelessWidget {
  const _ZwiftTopMetric({
    required this.value,
    required this.unit,
    required this.icon,
    required this.valueFontSize,
    this.highlight = false,
  });

  final String value;
  final String unit;
  final IconData icon;
  final double valueFontSize;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            value,
            style: TextStyle(
              color: Colors.white,
              fontSize: valueFontSize,
              fontWeight: FontWeight.w900,
              height: 1.0,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
          const SizedBox(width: 3),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: highlight ? 11 : 10,
                color: highlight
                    ? QueimaiTheme.primarySoft
                    : QueimaiTheme.textSecondary,
              ),
              Text(
                unit,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  height: 0.95,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact Zwift free-ride power/zone card displayed on the left when riding
/// WITHOUT a structured workout:
/// - Hero row: zone-colored lightning icon + huge current Power (W)
/// - 6-segment Power Zone bar highlighting the active zone
/// - 2×2 grid: RPM (cadence), BPM (heart rate), AVG (average watts), TSS
/// - Bottom uppercase status line (Zone / % FTP or manual ERG target)
class _ZwiftFreeRidePowerCard extends StatelessWidget {
  const _ZwiftFreeRidePowerCard({
    required this.viewModel,
    required this.compact,
  });

  final PedalandoViewModel viewModel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final activeZone = viewModel.currentPowerZone;
    final zoneColor = QueimaiTheme.colorForPowerZone(activeZone);
    final hrZone = viewModel.currentHeartRateZone;
    final hrColor = viewModel.currentHeartRateBpm != null
        ? QueimaiTheme.colorForHeartRateZone(hrZone)
        : Colors.white70;
    final isManualErg = viewModel.controlMode == RideControlMode.ergManual;

    final footerLabel = isManualErg
        ? 'ERG ${viewModel.manualErgTargetW}W'
        : (activeZone != null
              ? '${activeZone.code} · ${viewModel.ftpPercent}% FTP'
              : '${viewModel.ftpPercent}% FTP');

    return _HudGlassCard(
      padding: EdgeInsets.fromLTRB(
        compact ? 8 : 11,
        compact ? 7 : 9,
        compact ? 8 : 11,
        compact ? 7 : 9,
      ),
      borderRadius: 15,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.bolt_rounded,
                size: compact ? 28 : 34,
                color: zoneColor,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '${viewModel.currentPowerW}',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 34 : 42,
                          fontWeight: FontWeight.w900,
                          height: 0.95,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'W',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 14 : 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 5 : 7),
          // 6-segment Power Zone bar (active zone stands out with white border)
          SizedBox(
            height: compact ? 9 : 11,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (final zone in PowerZone.values)
                  Expanded(
                    flex: switch (zone) {
                      PowerZone.z1 => 14,
                      PowerZone.z2 => 20,
                      PowerZone.z3 => 20,
                      PowerZone.z4 => 22,
                      PowerZone.z5 => 12,
                      PowerZone.z6 => 12,
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: activeZone == zone
                          ? (compact ? 9 : 11)
                          : (compact ? 6 : 7),
                      decoration: BoxDecoration(
                        color: activeZone == zone
                            ? QueimaiTheme.colorForPowerZone(zone)
                            : QueimaiTheme.colorForPowerZone(
                                zone,
                              ).withValues(alpha: 0.65),
                        border: activeZone == zone
                            ? const Border.symmetric(
                                horizontal: BorderSide(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: compact ? 6 : 8),
          Row(
            children: [
              Expanded(
                child: _FreeRideGridStat(
                  icon: Icons.autorenew_rounded,
                  iconColor: Colors.white,
                  value: '${viewModel.currentCadenceRpm.round()}',
                  label: 'RPM',
                  compact: compact,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _FreeRideGridStat(
                  icon: Icons.favorite_rounded,
                  iconColor: hrColor,
                  value: viewModel.currentHeartRateBpm?.toString() ?? '--',
                  label: 'BPM',
                  compact: compact,
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 5 : 7),
          Row(
            children: [
              Expanded(
                child: _FreeRideGridStat(
                  icon: Icons.bolt_rounded,
                  iconColor: Colors.white,
                  value: '${viewModel.avgPowerW}',
                  label: 'AVG',
                  compact: compact,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _FreeRideGridStat(
                  icon: Icons.local_fire_department_rounded,
                  iconColor: QueimaiTheme.primarySoft,
                  value: '${viewModel.liveTss}',
                  label: 'TSS',
                  compact: compact,
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 5 : 7),
          Text(
            footerLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 11.5 : 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _FreeRideGridStat extends StatelessWidget {
  const _FreeRideGridStat({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.compact,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 16 : 19, color: iconColor),
          const SizedBox(width: 5),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 16 : 19,
                  fontWeight: FontWeight.w900,
                  height: 0.98,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: compact ? 8.5 : 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Left Zwift-style workout stages panel ("Zone Benchmarking" layout):
/// displays workout title, orange overall progress bar, time remaining,
/// scrollable zone-colored stage list, intensity bias (`- 100% +`), stage
/// counter, and skip stage action.
class _ZwiftWorkoutStagesPanel extends StatelessWidget {
  const _ZwiftWorkoutStagesPanel({
    required this.workout,
    required this.progress,
    required this.ftpW,
    required this.biasScale,
    required this.compact,
    required this.onDecreaseBias,
    required this.onIncreaseBias,
    required this.onSkipBlock,
  });

  final WorkoutPlan workout;
  final WorkoutProgress progress;
  final int ftpW;
  final double biasScale;
  final bool compact;
  final VoidCallback onDecreaseBias;
  final VoidCallback onIncreaseBias;
  final VoidCallback onSkipBlock;

  @override
  Widget build(BuildContext context) {
    final biasPct = (biasScale * 100).round();

    return _HudGlassCard(
      padding: EdgeInsets.zero,
      borderRadius: 14,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 8 : 10,
                compact ? 7 : 9,
                compact ? 8 : 10,
                compact ? 5 : 6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    workout.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 12 : 13.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress.overallProgress.clamp(0.0, 1.0),
                      minHeight: compact ? 7 : 9,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                      color: progress.finished
                          ? QueimaiTheme.success
                          : QueimaiTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      progress.finished
                          ? 'Concluído · Modo livre'
                          : 'Termina em ${PedalandoViewModel.formatDuration(progress.totalRemainingSeconds)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: progress.finished
                            ? QueimaiTheme.success
                            : Colors.white.withValues(alpha: 0.9),
                        fontSize: compact ? 10 : 11,
                        fontWeight: FontWeight.w800,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: workout.blocks.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: Colors.black.withValues(alpha: 0.35),
                ),
                itemBuilder: (context, index) {
                  final block = workout.blocks[index];
                  final isCompleted =
                      progress.finished || index < progress.blockIndex;
                  final isCurrent =
                      !progress.finished && index == progress.blockIndex;
                  final zone = block.zoneForFtp(ftpW);
                  final zoneColor = block.isFreeRide
                      ? const Color(0xFF64748B)
                      : QueimaiTheme.colorForPowerZone(zone);
                  final durText = _formatBlockDurationShort(
                    block.durationSeconds,
                  );
                  final targetW = block.targetWattsAt(
                    progressInBlock: 0.5,
                    ftpW: ftpW,
                    biasScale: biasScale,
                  );
                  final stageText = block.isFreeRide
                      ? '$durText livre'
                      : (block.isRamp
                            ? '$durText ${block.label.toLowerCase()}'
                            : '$durText @ ${targetW}W');

                  final bgColor = isCurrent
                      ? zoneColor.withValues(alpha: 0.92)
                      : (isCompleted
                            ? Colors.white.withValues(alpha: 0.06)
                            : zoneColor.withValues(alpha: 0.52));

                  return Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 8 : 10,
                      vertical: compact ? 4 : 5.5,
                    ),
                    decoration: BoxDecoration(
                      color: bgColor,
                      border: isCurrent
                          ? const Border(
                              left: BorderSide(color: Colors.white, width: 3),
                            )
                          : null,
                    ),
                    child: Row(
                      children: [
                        if (isCurrent) ...[
                          const Icon(
                            Icons.play_arrow_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 2),
                        ] else if (isCompleted) ...[
                          const Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: Colors.white54,
                          ),
                          const SizedBox(width: 3),
                        ],
                        Expanded(
                          child: Text(
                            stageText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: isCompleted ? Colors.white54 : Colors.white,
                              fontSize: compact ? 10.5 : 11.5,
                              fontWeight: isCurrent
                                  ? FontWeight.w900
                                  : FontWeight.w700,
                              fontFeatures: QueimaiTheme.tabularFigures,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 5 : 8,
                vertical: compact ? 4 : 5,
              ),
              color: Colors.black.withValues(alpha: 0.35),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MiniStageIconBtn(
                      icon: Icons.remove_rounded,
                      tooltip: '-5%',
                      onTap: onDecreaseBias,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        '$biasPct%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          fontFeatures: QueimaiTheme.tabularFigures,
                        ),
                      ),
                    ),
                    _MiniStageIconBtn(
                      icon: Icons.add_rounded,
                      tooltip: '+5%',
                      onTap: onIncreaseBias,
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.star_rounded,
                      size: 13,
                      color: progress.finished
                          ? QueimaiTheme.success
                          : const Color(0xFFFACC15),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${progress.finished ? workout.blocks.length : progress.blockIndex + 1}/${workout.blocks.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                    if (!progress.finished) ...[
                      const SizedBox(width: 4),
                      _MiniStageIconBtn(
                        icon: Icons.skip_next_rounded,
                        tooltip: 'Pular bloco',
                        onTap: onSkipBlock,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStageIconBtn extends StatelessWidget {
  const _MiniStageIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Icon(icon, size: 14, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Top-Right compact route position, elevation gain + profile, and workout
/// mini-card.
class _ZwiftTopRightMiniCard extends StatelessWidget {
  const _ZwiftTopRightMiniCard({
    required this.route,
    required this.position,
    required this.loopRoute,
    required this.elevationGainM,
    required this.workout,
    required this.workoutProgress,
    required this.ftpW,
    required this.biasScale,
    required this.compact,
  });

  final RouteTrack route;
  final RoutePosition position;
  final bool loopRoute;
  final double elevationGainM;
  final WorkoutPlan? workout;
  final WorkoutProgress? workoutProgress;
  final int ftpW;
  final double biasScale;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final completedPct = (position.progress * 100.0).clamp(0.0, 100.0);
    final remainingKm = ((route.totalDistanceM - position.distanceM) / 1000.0)
        .clamp(0.0, 9999.0);
    final hasWorkout = workout != null && workoutProgress != null;

    return _HudGlassCard(
      padding: EdgeInsets.all(compact ? 6 : 8),
      borderRadius: 14,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.route_rounded,
                size: 12,
                color: QueimaiTheme.primarySoft,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  route.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${completedPct.toStringAsFixed(0)}%',
                style: const TextStyle(
                  color: QueimaiTheme.primarySoft,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            height: compact ? 44 : 64,
            decoration: BoxDecoration(
              color: QueimaiTheme.surface.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: RouteMapCanvas(
                route: route,
                position: position,
                padding: 10,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                loopRoute ? 'Volta ${position.lapNumber}' : 'Rota',
                style: const TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  position.finished
                      ? 'Concluída'
                      : '-${remainingKm.toStringAsFixed(1)} km',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ),
            ],
          ),
          // Elevation gain + elevation profile mini-map right below route mini-map
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Divider(
              height: 1,
              color: Colors.white.withValues(alpha: 0.12),
            ),
          ),
          Row(
            children: [
              const Icon(
                Icons.terrain_rounded,
                size: 12,
                color: QueimaiTheme.primarySoft,
              ),
              const SizedBox(width: 4),
              const Expanded(
                child: Text(
                  'Altimetria',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${elevationGainM.round()} m',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Container(
            height: compact ? 26 : 36,
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
            decoration: BoxDecoration(
              color: QueimaiTheme.surface.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: RouteElevationCanvas(route: route, position: position),
          ),
          if (hasWorkout) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Divider(
                height: 1,
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            Row(
              children: [
                const Icon(
                  Icons.bar_chart_rounded,
                  size: 12,
                  color: QueimaiTheme.primarySoft,
                ),
                const SizedBox(width: 4),
                const Expanded(
                  child: Text(
                    'Treino',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${(workoutProgress!.overallProgress * 100).round()}%',
                  style: TextStyle(
                    color: workoutProgress!.finished
                        ? QueimaiTheme.success
                        : QueimaiTheme.primarySoft,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: compact ? 26 : 38,
              child: WorkoutChartCanvas(
                workout: workout!,
                ftpW: ftpW,
                elapsedSeconds: workoutProgress!.elapsedSeconds,
                biasScale: biasScale,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Floating action button on the bottom-left (with optional floating Back button
/// when idle) that expands an inline menu with Start/Pause/Resume, Finish,
/// Resistance control mode (Altimetria/ERG/Treino ERG), Simulator controls, and
/// Settings — without modals or `setState`.
class _FloatingRideMenuDock extends StatelessWidget {
  const _FloatingRideMenuDock({
    required this.viewModel,
    required this.menuOpenNotifier,
    required this.showBackButton,
    required this.maxMenuHeight,
    required this.maxMenuWidth,
    required this.onStartOrResume,
    required this.onPause,
    required this.onFinish,
    required this.onOpenSettings,
    required this.onCycleDifficulty,
  });

  final PedalandoViewModel viewModel;
  final ValueNotifier<bool> menuOpenNotifier;
  final bool showBackButton;
  final double maxMenuHeight;
  final double maxMenuWidth;
  final VoidCallback onStartOrResume;
  final VoidCallback onPause;
  final VoidCallback onFinish;
  final VoidCallback onOpenSettings;
  final VoidCallback onCycleDifficulty;

  @override
  Widget build(BuildContext context) {
    final state = viewModel.sessionState;
    final isRiding = state == RideSessionState.riding;
    final isPaused = state == RideSessionState.paused;
    final hasRoute = viewModel.hasActiveRoute;
    final hasWorkout = viewModel.hasActiveWorkout;
    final isManualErg = viewModel.controlMode == RideControlMode.ergManual;
    final isWorkoutControl =
        viewModel.controlMode == RideControlMode.ergWorkout;
    final isFreeControl = viewModel.controlMode == RideControlMode.free;
    final ble = viewModel.bleManager;
    final scalePct = (viewModel.gradeDifficultyScale * 100).round();

    final fabColor = isRiding
        ? QueimaiTheme.primary
        : (isPaused ? QueimaiTheme.warning : QueimaiTheme.success);

    return ValueListenableBuilder<bool>(
      valueListenable: menuOpenNotifier,
      builder: (context, isOpen, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isOpen) ...[
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: maxMenuWidth,
                  maxHeight: maxMenuHeight,
                ),
                child: _HudGlassCard(
                  padding: const EdgeInsets.all(10),
                  borderRadius: 16,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Start / Pause / Resume
                        FilledButton.icon(
                          onPressed: () {
                            if (isRiding) {
                              onPause();
                            } else {
                              onStartOrResume();
                            }
                          },
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          icon: Icon(
                            isRiding
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(
                            switch (state) {
                              RideSessionState.idle => 'Iniciar treino',
                              RideSessionState.riding => 'Pausar',
                              RideSessionState.paused => 'Retomar',
                            },
                          ),
                        ),
                        if (state != RideSessionState.idle) ...[
                          const SizedBox(height: 8),
                          HoldToConfirmButton(
                            onConfirmed: onFinish,
                            label: 'Finalizar',
                            holdingLabel: 'Segurando...',
                            quickTapHint: 'Segure 2s',
                            icon: Icons.flag_rounded,
                            holdDuration: const Duration(seconds: 2),
                            height: 42,
                          ),
                        ],
                        const SizedBox(height: 8),
                        Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                        const SizedBox(height: 8),
                        // Trainer control mode switcher
                        if (hasRoute && hasWorkout) ...[
                          Row(
                            children: [
                              Expanded(
                                child: _MenuModeChip(
                                  label: 'Treino ERG',
                                  selected: isWorkoutControl,
                                  onTap: () => viewModel.setRideControlMode(
                                    RideControlMode.ergWorkout,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: _MenuModeChip(
                                  label: 'Altimetria',
                                  selected: !isWorkoutControl && !isFreeControl,
                                  onTap: () => viewModel.setRideControlMode(
                                    RideControlMode.routeSimulation,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (!isWorkoutControl && !isFreeControl) ...[
                            const SizedBox(height: 6),
                            OutlinedButton(
                              onPressed: onCycleDifficulty,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 34),
                              ),
                              child: Text('Subidas $scalePct%'),
                            ),
                          ],
                        ] else if (hasRoute) ...[
                          Row(
                            children: [
                              Expanded(
                                child: _MenuModeChip(
                                  label: 'Altimetria',
                                  selected: !isManualErg,
                                  onTap: () => viewModel.setRideControlMode(
                                    RideControlMode.routeSimulation,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: _MenuModeChip(
                                  label: 'ERG',
                                  selected: isManualErg,
                                  onTap: () => viewModel.setRideControlMode(
                                    RideControlMode.ergManual,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (isManualErg)
                            Row(
                              children: [
                                SizedBox(
                                  width: 54,
                                  child: HoldRepeatButton(
                                    onStep: () =>
                                        viewModel.adjustManualErgPower(-10),
                                    label: '-10',
                                    height: 34,
                                    fontSize: 12,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    '${viewModel.manualErgTargetW} W',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: QueimaiTheme.primarySoft,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      fontFeatures: QueimaiTheme.tabularFigures,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 54,
                                  child: HoldRepeatButton(
                                    onStep: () =>
                                        viewModel.adjustManualErgPower(10),
                                    label: '+10',
                                    filled: true,
                                    height: 34,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            )
                          else
                            OutlinedButton(
                              onPressed: onCycleDifficulty,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 34),
                              ),
                              child: Text('Subidas $scalePct%'),
                            ),
                        ] else if (!hasWorkout) ...[
                          // Free ride: optional manual ERG toggle
                          Row(
                            children: [
                              Expanded(
                                child: _MenuModeChip(
                                  label: 'Livre',
                                  selected: !isManualErg,
                                  onTap: () => viewModel.setRideControlMode(
                                    RideControlMode.free,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: _MenuModeChip(
                                  label: 'ERG',
                                  selected: isManualErg,
                                  onTap: () => viewModel.setRideControlMode(
                                    RideControlMode.ergManual,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (isManualErg) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                SizedBox(
                                  width: 54,
                                  child: HoldRepeatButton(
                                    onStep: () =>
                                        viewModel.adjustManualErgPower(-10),
                                    label: '-10',
                                    height: 34,
                                    fontSize: 12,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    '${viewModel.manualErgTargetW} W',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: QueimaiTheme.primarySoft,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      fontFeatures: QueimaiTheme.tabularFigures,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 54,
                                  child: HoldRepeatButton(
                                    onStep: () =>
                                        viewModel.adjustManualErgPower(10),
                                    label: '+10',
                                    filled: true,
                                    height: 34,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ] else ...[
                          // Standalone workout: quick Skip / Bias inside menu too
                          OutlinedButton.icon(
                            onPressed:
                                (viewModel.workoutProgress?.finished ?? true)
                                    ? null
                                    : viewModel.skipWorkoutBlock,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 36),
                            ),
                            icon: const Icon(Icons.skip_next_rounded, size: 17),
                            label: const Text('Pular bloco'),
                          ),
                        ],
                        if (ble.isSimulatorActive &&
                            !isManualErg &&
                            !hasWorkout) ...[
                          const SizedBox(height: 8),
                          _MenuSimulatorRow(bleManager: ble),
                        ],
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () {
                            menuOpenNotifier.value = false;
                            onOpenSettings();
                          },
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                          ),
                          icon: const Icon(Icons.settings_rounded, size: 16),
                          label: const Text('Configurações e sensores'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            // Bottom-left floating pill row: optional BackButton + Ride Controls pill
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showBackButton) ...[
                  Material(
                    color: const Color(0xFF141822).withValues(alpha: 0.86),
                    shape: const CircleBorder(),
                    elevation: 5,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: const BackButton(color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Tooltip(
                  message: 'Controles do treino',
                  child: Material(
                    color: isOpen ? QueimaiTheme.surfaceElevated : fabColor,
                    borderRadius: BorderRadius.circular(999),
                    elevation: 6,
                    child: InkWell(
                      onTap: () => menuOpenNotifier.value = !isOpen,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isOpen
                                  ? Icons.close_rounded
                                  : (isRiding
                                        ? Icons.pause_circle_outline_rounded
                                        : Icons.play_arrow_rounded),
                              size: 19,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isOpen
                                  ? 'Fechar'
                                  : switch (state) {
                                      RideSessionState.idle => 'Iniciar',
                                      RideSessionState.riding => 'Controles',
                                      RideSessionState.paused => 'Pausado',
                                    },
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _MenuModeChip extends StatelessWidget {
  const _MenuModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? QueimaiTheme.primary.withValues(alpha: 0.24)
          : QueimaiTheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? QueimaiTheme.primary : QueimaiTheme.border,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? Colors.white : QueimaiTheme.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuSimulatorRow extends StatelessWidget {
  const _MenuSimulatorRow({required this.bleManager});

  final BleManager bleManager;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.bolt_rounded, size: 15, color: QueimaiTheme.primary),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            'Sim ${bleManager.simulatorBasePowerW} W',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          onPressed: () => bleManager.adjustSimulatorPower(-25),
          icon: const Icon(Icons.remove_rounded, size: 15),
          tooltip: '-25 W',
        ),
        const SizedBox(width: 4),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          onPressed: () => bleManager.adjustSimulatorPower(25),
          icon: const Icon(Icons.add_rounded, size: 15),
          tooltip: '+25 W',
        ),
      ],
    );
  }
}

String _formatBlockDurationShort(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return s == 0 ? '${m}min' : '${m}m${s}s';
}
