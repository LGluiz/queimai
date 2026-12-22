import 'dart:async';

import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/config/app_config.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/routes/sample_routes.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/storage/workout_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/core/workouts/sample_workouts.dart';
import 'package:queimai/features/atividades/atividades_screen.dart';
import 'package:queimai/features/atividades/atividades_view_model.dart';
import 'package:queimai/features/conectar/conectar_screen.dart';
import 'package:queimai/features/criar_treino/criar_treino_screen.dart';
import 'package:queimai/features/historico/historico_screen.dart';
import 'package:queimai/features/pedalando/pedalando_screen.dart';
import 'package:queimai/features/perfil/perfil_screen.dart';
import 'package:queimai/features/resumo/resumo_screen.dart';
import 'package:queimai/widgets/route_map_preview.dart';
import 'package:queimai/widgets/status_chip.dart';
import 'package:queimai/widgets/workout_chart_canvas.dart';

/// Zwift-inspired athletic Home Hub:
/// - Wide top navigation bar on tablet/desktop (compact header on mobile)
/// - 2-column Hero on landscape/tablet: Live Ride & Sensors card + Weekly Goal card
/// - Horizontal "Para você" carousel with visual workout charts, route maps,
///   and a `+ Criar treino` shortcut card
/// - Recent ride history with quick jump to summary / share cards
class InicioScreen extends StatefulWidget {
  const InicioScreen({super.key, required this.bleManager, required this.historyStore, required this.perfilStore});

  final BleManager bleManager;
  final TreinoHistoryStore historyStore;
  final PerfilStore perfilStore;

  @override
  State<InicioScreen> createState() => _InicioScreenState();
}

class _InicioScreenState extends State<InicioScreen> {
  late final WorkoutStore _workoutStore;
  late final List<RouteTrack> _featuredRoutes;
  late final List<WorkoutPlan> _presetWorkouts;

  @override
  void initState() {
    super.initState();
    _workoutStore = WorkoutStore();
    _featuredRoutes = SampleRoutes.all();
    _presetWorkouts = SampleWorkouts.all();
    unawaited(_workoutStore.load());
  }

  @override
  void dispose() {
    _workoutStore.dispose();
    super.dispose();
  }

  void _openConectar(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ConectarScreen(bleManager: widget.bleManager)));
  }

  void _openPedalando(BuildContext context, {RouteTrack? route, WorkoutPlan? workout}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PedalandoScreen(bleManager: widget.bleManager, historyStore: widget.historyStore, perfilStore: widget.perfilStore, activeRoute: route, activeWorkout: workout),
      ),
    );
  }

  void _openHistorico(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HistoricoScreen(historyStore: widget.historyStore)));
  }

  Future<void> _openAtividades(BuildContext context, {AtividadesTab initialTab = AtividadesTab.rotas, String? initialRouteId, String? initialWorkoutId}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AtividadesScreen(bleManager: widget.bleManager, historyStore: widget.historyStore, perfilStore: widget.perfilStore, initialTab: initialTab, initialRouteId: initialRouteId, initialWorkoutId: initialWorkoutId),
      ),
    );
    // Refresh custom workouts when returning from Atividades.
    unawaited(_workoutStore.load());
  }

  Future<void> _openCriarTreino(BuildContext context) async {
    final created = await Navigator.of(context).push<WorkoutPlan>(MaterialPageRoute<WorkoutPlan>(builder: (_) => CriarTreinoScreen(perfilStore: widget.perfilStore)));
    if (created == null) return;

    await _workoutStore.saveWorkout(created);
    if (!context.mounted) return;
    await _openAtividades(context, initialTab: AtividadesTab.treinos, initialWorkoutId: created.id);
  }

  void _openPerfil(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PerfilScreen(perfilStore: widget.perfilStore)));
  }

  void _openTreinoResumo(BuildContext context, Treino treino) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResumoScreen(treino: treino, historyStore: widget.historyStore, fromHistory: true),
      ),
    );
  }

  void _cycleWeeklyGoal() {
    const presets = [90, 120, 180, 240, 300, 420];
    final current = widget.perfilStore.perfil.metaSemanalMin;
    final next = presets.firstWhere((m) => m > current, orElse: () => presets.first);
    unawaited(widget.perfilStore.update(widget.perfilStore.perfil.copyWith(metaSemanalMin: next)));
  }

  void _onTapForYouWorkout(BuildContext context, WorkoutPlan workout) {
    if (widget.bleManager.isTrainerConnected) {
      _openPedalando(context, workout: workout);
    } else {
      unawaited(_openAtividades(context, initialTab: AtividadesTab.treinos, initialWorkoutId: workout.id));
    }
  }

  void _onTapForYouRoute(BuildContext context, RouteTrack route) {
    if (widget.bleManager.isTrainerConnected) {
      _openPedalando(context, route: route);
    } else {
      unawaited(_openAtividades(context, initialTab: AtividadesTab.rotas, initialRouteId: route.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([widget.bleManager, widget.historyStore, widget.perfilStore, _workoutStore]),
            builder: (context, _) {
              final lastTrainer = widget.bleManager.lastTrainer;
              final perfil = widget.perfilStore.perfil;
              final featuredWorkouts = <WorkoutPlan>[..._workoutStore.customWorkouts, ..._presetWorkouts];

              return LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 760;

                  return Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: isWide ? 1400 : 760),
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(isWide ? 24 : 16, isWide ? 16 : 14, isWide ? 24 : 16, 32),
                        children: [
                          _HomeTopBar(
                            isWide: isWide,
                            bleManager: widget.bleManager,
                            ftpW: perfil.ftpW,
                            onOpenRotas: () => _openAtividades(context, initialTab: AtividadesTab.rotas),
                            onOpenTreinos: () => _openAtividades(context, initialTab: AtividadesTab.treinos),
                            onOpenCriarTreino: () => _openCriarTreino(context),
                            onOpenHistorico: () => _openHistorico(context),
                            onOpenPerfil: () => _openPerfil(context),
                            onOpenConectar: () => _openConectar(context),
                          ),
                          SizedBox(height: isWide ? 20 : 16),

                          // Hero Section: 2 columns on tablet/desktop, stacked cleanly on mobile
                          if (isWide)
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    flex: 62,
                                    child: _HeroRideCard(
                                      bleManager: widget.bleManager,
                                      onStartRide: () => _openPedalando(context),
                                      onOpenAtividades: () => _openAtividades(context),
                                      onOpenConectar: () => _openConectar(context),
                                      onOpenSimulator: () {
                                        if (!widget.bleManager.isSimulatorActive) {
                                          widget.bleManager.startSimulator();
                                        }
                                        _openPedalando(context);
                                      },
                                      onQuickReconnect: lastTrainer != null && widget.bleManager.trainerStatus == BleConnectionStatus.disconnected ? () => widget.bleManager.reconnectLastTrainer() : null,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    flex: 38,
                                    child: _WeeklyGoalCard(historyStore: widget.historyStore, weeklyGoalMin: perfil.metaSemanalMin, onCycleGoal: _cycleWeeklyGoal, onOpenHistory: () => _openHistorico(context)),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            _HeroRideCard(
                              bleManager: widget.bleManager,
                              onStartRide: () => _openPedalando(context),
                              onOpenAtividades: () => _openAtividades(context),
                              onOpenConectar: () => _openConectar(context),
                              onOpenSimulator: () {
                                if (!widget.bleManager.isSimulatorActive) {
                                  widget.bleManager.startSimulator();
                                }
                                _openPedalando(context);
                              },
                              onQuickReconnect: lastTrainer != null && widget.bleManager.trainerStatus == BleConnectionStatus.disconnected ? () => widget.bleManager.reconnectLastTrainer() : null,
                            ),
                            const SizedBox(height: 14),
                            _WeeklyGoalCard(historyStore: widget.historyStore, weeklyGoalMin: perfil.metaSemanalMin, onCycleGoal: _cycleWeeklyGoal, onOpenHistory: () => _openHistorico(context), compact: true),
                          ],

                          const SizedBox(height: 22),

                          // Zwift-style "PARA VOCÊ" horizontal visual carousel
                          _ForYouCarousel(
                            routes: _featuredRoutes,
                            workouts: featuredWorkouts,
                            ftpW: perfil.ftpW,
                            efficiency: perfil.eficiencia,
                            onCreateWorkout: () => _openCriarTreino(context),
                            onSelectWorkout: (w) => _onTapForYouWorkout(context, w),
                            onSelectRoute: (r) => _onTapForYouRoute(context, r),
                            onSeeAllRotas: () => _openAtividades(context, initialTab: AtividadesTab.rotas),
                            onSeeAllTreinos: () => _openAtividades(context, initialTab: AtividadesTab.treinos),
                          ),

                          const SizedBox(height: 22),

                          // Recent saved history
                          _RecentHistoryCard(historyStore: widget.historyStore, onOpenAll: () => _openHistorico(context), onOpenTreino: (treino) => _openTreinoResumo(context, treino)),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HomeTopBar extends StatelessWidget {
  const _HomeTopBar({
    required this.isWide,
    required this.bleManager,
    required this.ftpW,
    required this.onOpenRotas,
    required this.onOpenTreinos,
    required this.onOpenCriarTreino,
    required this.onOpenHistorico,
    required this.onOpenPerfil,
    required this.onOpenConectar,
  });

  final bool isWide;
  final BleManager bleManager;
  final int ftpW;
  final VoidCallback onOpenRotas;
  final VoidCallback onOpenTreinos;
  final VoidCallback onOpenCriarTreino;
  final VoidCallback onOpenHistorico;
  final VoidCallback onOpenPerfil;
  final VoidCallback onOpenConectar;

  @override
  Widget build(BuildContext context) {
    final connected = bleManager.isTrainerConnected;
    final sensorColor = connected ? (bleManager.isAntActive ? const Color(0xFF38BDF8) : QueimaiTheme.success) : QueimaiTheme.textSecondary;

    if (!isWide) {
      return Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: QueimaiTheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: QueimaiTheme.primary.withValues(alpha: 0.45)),
            ),
            child: const Icon(Icons.local_fire_department_rounded, color: QueimaiTheme.primary, size: 26),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Queimai', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -0.4)),
                Text(
                  'Abriu, conectou, pedalou.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: QueimaiTheme.textSecondary, fontSize: 12.5),
                ),
              ],
            ),
          ),
          IconButton.outlined(tooltip: 'Perfil e FTP', onPressed: onOpenPerfil, icon: const Icon(Icons.person_outline_rounded)),
          const SizedBox(width: 6),
          IconButton.outlined(tooltip: 'Histórico', onPressed: onOpenHistorico, icon: const Icon(Icons.history_rounded)),
        ],
      );
    }

    // Wide Zwift-inspired navigation bar for tablet / desktop
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: QueimaiTheme.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_fire_department_rounded, color: QueimaiTheme.primary, size: 26),
          const SizedBox(width: 8),
          const Text('Queimai', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: -0.4)),
          const SizedBox(width: 14),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _NavPill(label: 'Início', active: true, onTap: () {}),
                  const SizedBox(width: 6),
                  _NavPill(label: 'Rotas', onTap: onOpenRotas),
                  const SizedBox(width: 6),
                  _NavPill(label: 'Treinos', onTap: onOpenTreinos),
                  const SizedBox(width: 6),
                  _NavPill(label: 'Criar treino', onTap: onOpenCriarTreino),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          InkWell(
            onTap: onOpenConectar,
            borderRadius: BorderRadius.circular(10),
            child: StatusChip(label: connected ? (bleManager.isAntActive ? 'ANT+' : 'Rolo') : 'Sensores', color: sensorColor, icon: bleManager.isAntActive ? Icons.settings_input_antenna_rounded : Icons.sensors_rounded),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: onOpenPerfil,
            borderRadius: BorderRadius.circular(10),
            child: StatusChip(label: '$ftpW W', color: QueimaiTheme.primary, icon: Icons.bolt_rounded),
          ),
          const SizedBox(width: 4),
          IconButton(tooltip: 'Perfil e FTP', visualDensity: VisualDensity.compact, onPressed: onOpenPerfil, icon: const Icon(Icons.person_outline_rounded, size: 20)),
          IconButton(tooltip: 'Histórico', visualDensity: VisualDensity.compact, onPressed: onOpenHistorico, icon: const Icon(Icons.history_rounded, size: 20)),
        ],
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill({required this.label, required this.onTap, this.active = false});

  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? QueimaiTheme.primary.withValues(alpha: 0.2) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: active ? Border.all(color: QueimaiTheme.primary.withValues(alpha: 0.6)) : null,
          ),
          child: Text(
            label,
            style: TextStyle(color: active ? QueimaiTheme.textPrimary : QueimaiTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}

/// Primary athletic Hero card combining live sensor readiness + primary ride CTAs.
class _HeroRideCard extends StatelessWidget {
  const _HeroRideCard({required this.bleManager, required this.onStartRide, required this.onOpenAtividades, required this.onOpenConectar, required this.onOpenSimulator, required this.onQuickReconnect});

  final BleManager bleManager;
  final VoidCallback onStartRide;
  final VoidCallback onOpenAtividades;
  final VoidCallback onOpenConectar;
  final VoidCallback onOpenSimulator;
  final VoidCallback? onQuickReconnect;

  @override
  Widget build(BuildContext context) {
    final trainerConnected = bleManager.isTrainerConnected;
    final hrConnected = bleManager.isHeartRateConnected;

    final trainerColor = switch (bleManager.trainerStatus) {
      BleConnectionStatus.connected when bleManager.isAntActive => const Color(0xFF38BDF8),
      BleConnectionStatus.connected => QueimaiTheme.success,
      BleConnectionStatus.connecting || BleConnectionStatus.reconnecting => QueimaiTheme.warning,
      BleConnectionStatus.disconnected => QueimaiTheme.textSecondary,
    };

    final hrColor = switch (bleManager.heartRateStatus) {
      BleConnectionStatus.connected => QueimaiTheme.danger,
      BleConnectionStatus.connecting || BleConnectionStatus.reconnecting => QueimaiTheme.warning,
      BleConnectionStatus.disconnected => QueimaiTheme.textSecondary,
    };

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1D2231), Color(0xFF141720)]),
        border: Border.all(color: QueimaiTheme.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live Sensor Strip
          Row(
            children: [
              Expanded(
                child: _CompactSensorBadge(
                  icon: bleManager.isAntActive ? Icons.settings_input_antenna_rounded : Icons.directions_bike_rounded,
                  color: trainerColor,
                  label: bleManager.isAntActive ? 'Rolo ANT+' : 'Rolo FTMS',
                  value: trainerConnected
                      ? (bleManager.connectedTrainerName ?? 'Conectado')
                      : (bleManager.trainerStatus == BleConnectionStatus.connecting || bleManager.trainerStatus == BleConnectionStatus.reconnecting)
                      ? 'Conectando...'
                      : (bleManager.lastTrainer != null ? 'Último: ${bleManager.lastTrainer!.name}' : 'Não conectado'),
                  trailing: trainerConnected ? '${bleManager.latestBikeData?.instantaneousPowerW ?? 0} W' : null,
                  onTap: onOpenConectar,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CompactSensorBadge(
                  icon: Icons.favorite_rounded,
                  color: hrColor,
                  label: 'Cinta Cardíaca',
                  value: hrConnected ? (bleManager.connectedHeartRateName ?? 'Conectada') : (bleManager.lastHeartRate != null ? 'Última: ${bleManager.lastHeartRate!.name}' : 'Opcional'),
                  trailing: hrConnected && bleManager.latestHeartRateData != null ? '${bleManager.latestHeartRateData!.bpm} bpm' : null,
                  onTap: onOpenConectar,
                ),
              ),
            ],
          ),
          if (onQuickReconnect != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onQuickReconnect,
              style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 40)),
              icon: const Icon(Icons.flash_on_rounded, size: 17),
              label: Text('Reconectar ${bleManager.lastTrainer!.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onStartRide,
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 58),
              textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            icon: const Icon(Icons.directions_bike_rounded, size: 24),
            label: const Text('Pedalar agora'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onOpenAtividades,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
              side: BorderSide(color: QueimaiTheme.primary.withValues(alpha: 0.55)),
              foregroundColor: QueimaiTheme.textPrimary,
              textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            icon: const Icon(Icons.route_rounded, color: QueimaiTheme.primary),
            label: const Text('Atividades (Rotas e Treinos)'),
          ),
          const SizedBox(height: 10),
          if (AppConfig.showSimulatorShortcuts)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onOpenConectar,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 10)),
                    icon: const Icon(Icons.settings_rounded, size: 18),
                    label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Conectar sensores')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onOpenSimulator,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 10)),
                    icon: const Icon(Icons.bolt_rounded, size: 18, color: QueimaiTheme.primarySoft),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(bleManager.isSimulatorActive ? 'Abrir simulador' : 'Modo simulador')),
                  ),
                ),
              ],
            )
          else
            OutlinedButton.icon(
              onPressed: onOpenConectar,
              style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), padding: const EdgeInsets.symmetric(horizontal: 12)),
              icon: const Icon(Icons.settings_rounded, size: 18),
              label: const Text('Conectar sensores'),
            ),
        ],
      ),
    );
  }
}

class _CompactSensorBadge extends StatelessWidget {
  const _CompactSensorBadge({required this.icon, required this.color, required this.label, required this.value, required this.onTap, this.trailing});

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: QueimaiTheme.background.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      trailing ?? value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: trailing != null ? color : QueimaiTheme.textSecondary, fontSize: 11, fontWeight: trailing != null ? FontWeight.w800 : FontWeight.w500, fontFeatures: QueimaiTheme.tabularFigures),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Zwift-inspired Weekly Goal & Stats card (real metrics from TreinoHistoryStore).
class _WeeklyGoalCard extends StatelessWidget {
  const _WeeklyGoalCard({required this.historyStore, required this.weeklyGoalMin, required this.onCycleGoal, required this.onOpenHistory, this.compact = false});

  final TreinoHistoryStore historyStore;
  final int weeklyGoalMin;
  final VoidCallback onCycleGoal;
  final VoidCallback onOpenHistory;
  final bool compact;

  String _formatGoal(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0 && m == 0) return '${h}h';
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _formatElapsed(int seconds) {
    final mins = seconds ~/ 60;
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m == 0 ? '${h}h' : '${h}h ${m}m';
    }
    if (mins > 0) return '${mins}m';
    return '${seconds}s';
  }

  @override
  Widget build(BuildContext context) {
    final weekSec = historyStore.weeklyActiveSeconds;
    final goalSec = (weeklyGoalMin * 60).clamp(60, 100000);
    final progress = (weekSec / goalSec).clamp(0.0, 1.0);
    final pct = (progress * 100).round();

    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'META SEMANAL',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: QueimaiTheme.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.1),
                      ),
                    ),
                    InkWell(
                      onTap: onCycleGoal,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: QueimaiTheme.background,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: QueimaiTheme.border),
                        ),
                        child: Text(
                          'Alvo ${_formatGoal(weeklyGoalMin)}',
                          style: const TextStyle(color: QueimaiTheme.primarySoft, fontSize: 11.5, fontWeight: FontWeight.w800, fontFeatures: QueimaiTheme.tabularFigures),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      _formatElapsed(weekSec),
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, fontFeatures: QueimaiTheme.tabularFigures),
                    ),
                    Text(
                      ' / ${_formatGoal(weeklyGoalMin)}',
                      style: const TextStyle(color: QueimaiTheme.textSecondary, fontSize: 14, fontWeight: FontWeight.w700, fontFeatures: QueimaiTheme.tabularFigures),
                    ),
                    const Spacer(),
                    Text(
                      '$pct%',
                      style: TextStyle(color: progress >= 1.0 ? QueimaiTheme.success : QueimaiTheme.primarySoft, fontSize: 14, fontWeight: FontWeight.w900, fontFeatures: QueimaiTheme.tabularFigures),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: QueimaiTheme.background, color: progress >= 1.0 ? QueimaiTheme.success : QueimaiTheme.primary),
                ),
              ],
            ),
            SizedBox(height: compact ? 12 : 16),
            Row(
              children: [
                Expanded(
                  child: _MiniStatBox(
                    icon: Icons.local_fire_department_rounded,
                    color: QueimaiTheme.primary,
                    label: 'Semana',
                    value: '${historyStore.weeklyKcal.round()} kcal',
                    sub: '${historyStore.weeklyDistanceKm.toStringAsFixed(1)} km · ${historyStore.weeklyRideCount} pedais',
                    onTap: onOpenHistory,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniStatBox(
                    icon: Icons.emoji_events_rounded,
                    color: QueimaiTheme.warning,
                    label: 'Acumulado',
                    value: '${historyStore.totalKcal.round()} kcal',
                    sub: '${historyStore.totalDistanceKm.toStringAsFixed(1)} km · ${historyStore.treinos.length} total',
                    onTap: onOpenHistory,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStatBox extends StatelessWidget {
  const _MiniStatBox({required this.icon, required this.color, required this.label, required this.value, required this.sub, required this.onTap});

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: QueimaiTheme.background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: QueimaiTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      label.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: QueimaiTheme.textSecondary, fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, fontFeatures: QueimaiTheme.tabularFigures),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: QueimaiTheme.textSecondary, fontSize: 10.5, fontFeatures: QueimaiTheme.tabularFigures),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Zwift-inspired horizontal "PARA VOCÊ" visual carousel mixing
/// `+ Criar treino`, visual ERG workouts, and visual Route maps.
class _ForYouCarousel extends StatefulWidget {
  const _ForYouCarousel({
    required this.routes,
    required this.workouts,
    required this.ftpW,
    required this.efficiency,
    required this.onCreateWorkout,
    required this.onSelectWorkout,
    required this.onSelectRoute,
    required this.onSeeAllRotas,
    required this.onSeeAllTreinos,
  });

  final List<RouteTrack> routes;
  final List<WorkoutPlan> workouts;
  final int ftpW;
  final double efficiency;
  final VoidCallback onCreateWorkout;
  final ValueChanged<WorkoutPlan> onSelectWorkout;
  final ValueChanged<RouteTrack> onSelectRoute;
  final VoidCallback onSeeAllRotas;
  final VoidCallback onSeeAllTreinos;

  @override
  State<_ForYouCarousel> createState() => _ForYouCarouselState();
}

class _ForYouCarouselState extends State<_ForYouCarousel> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final target = (_scrollController.offset + delta).clamp(0.0, max);
    _scrollController.animateTo(target, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      _CreateWorkoutCard(onTap: widget.onCreateWorkout),
      for (final w in widget.workouts.take(4))
        _ForYouWorkoutCard(
          workout: w,
          ftpW: widget.ftpW,
          estimatedKcal: w.estimatedKcal(ftpW: widget.ftpW, efficiency: widget.efficiency),
          onTap: () => widget.onSelectWorkout(w),
        ),
      for (final r in widget.routes) _ForYouRouteCard(route: r, onTap: () => widget.onSelectRoute(r)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'PARA VOCÊ · PRONTO PARA PEDALAR',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: QueimaiTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1),
              ),
            ),
            IconButton(
              tooltip: 'Rolar para esquerda',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              onPressed: () => _scrollBy(-240),
              icon: const Icon(Icons.chevron_left_rounded, size: 20, color: QueimaiTheme.textSecondary),
            ),
            IconButton(
              tooltip: 'Rolar para direita',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              onPressed: () => _scrollBy(240),
              icon: const Icon(Icons.chevron_right_rounded, size: 20, color: QueimaiTheme.textSecondary),
            ),
            TextButton(
              onPressed: widget.onSeeAllRotas,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: const Text('Rotas', style: TextStyle(fontSize: 12.5)),
            ),
            TextButton(
              onPressed: widget.onSeeAllTreinos,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: const Text('Treinos', style: TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 164,
          child: ListView.separated(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            itemCount: cards.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, index) => cards[index],
          ),
        ),
      ],
    );
  }
}

class _CreateWorkoutCard extends StatelessWidget {
  const _CreateWorkoutCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 156,
      child: Material(
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFF6A28), Color(0xFFD93F0B)]),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_rounded, color: Colors.white, size: 42),
                SizedBox(height: 8),
                Text(
                  'Criar treino',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900),
                ),
                SizedBox(height: 4),
                Text(
                  'Blocos Z1–Z6 + RPM',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ForYouWorkoutCard extends StatelessWidget {
  const _ForYouWorkoutCard({required this.workout, required this.ftpW, required this.estimatedKcal, required this.onTap});

  final WorkoutPlan workout;
  final int ftpW;
  final double estimatedKcal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 214,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 76,
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                color: QueimaiTheme.background,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: WorkoutChartCanvas(workout: workout, ftpW: ftpW, elapsedSeconds: workout.totalDurationSeconds, showPlayhead: false),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: StatusChip(label: workout.isCustom ? 'MEU' : 'ERG', color: workout.isCustom ? QueimaiTheme.success : QueimaiTheme.primary),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        workout.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, height: 1.2),
                      ),
                      Text(
                        '${Treino.formatDuration(workout.totalDurationSeconds)} · ~${estimatedKcal.round()} kcal',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: QueimaiTheme.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600, fontFeatures: QueimaiTheme.tabularFigures),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForYouRouteCard extends StatelessWidget {
  const _ForYouRouteCard({required this.route, required this.onTap});

  final RouteTrack route;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 214,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 76,
                color: QueimaiTheme.background,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: RouteMapPreview(
                        route: route,
                        padding: 12,
                        showMarkers: false,
                        strokeWidth: 3.0,
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 6,
                      child: StatusChip(label: route.sourceFormat, color: const Color(0xFF38BDF8)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        route.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, height: 1.2),
                      ),
                      Text(
                        '${route.totalDistanceKm.toStringAsFixed(1)} km · ${route.hasElevationData ? '+${route.elevationGainM.round()} m' : 'Plano'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: QueimaiTheme.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600, fontFeatures: QueimaiTheme.tabularFigures),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentHistoryCard extends StatelessWidget {
  const _RecentHistoryCard({required this.historyStore, required this.onOpenAll, required this.onOpenTreino});

  final TreinoHistoryStore historyStore;
  final VoidCallback onOpenAll;
  final ValueChanged<Treino> onOpenTreino;

  @override
  Widget build(BuildContext context) {
    final treinos = historyStore.treinos;
    final recent = treinos.take(3).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'HISTÓRICO RECENTE',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: QueimaiTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1),
                  ),
                ),
                if (treinos.isNotEmpty) TextButton(onPressed: onOpenAll, child: Text('Ver todos (${treinos.length})')),
              ],
            ),
            if (recent.isEmpty) ...[
              const SizedBox(height: 6),
              const Text('Nenhum treino finalizado ainda', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              const Text('Ao finalizar um pedal, ele fica salvo aqui no aparelho com card pronto para compartilhar e arquivo .FIT.', style: TextStyle(color: QueimaiTheme.textSecondary, fontSize: 12.5, height: 1.4)),
            ] else ...[
              const SizedBox(height: 4),
              for (var i = 0; i < recent.length; i++) ...[
                if (i > 0) const Divider(height: 16),
                InkWell(
                  onTap: () => onOpenTreino(recent[i]),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                recent[i].atividadeNome != null ? '${recent[i].atividadeNome!} · ${Treino.formatDateShort(recent[i].fim)}' : Treino.formatDateShort(recent[i].fim),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: QueimaiTheme.textSecondary, fontSize: 12, fontFeatures: QueimaiTheme.tabularFigures),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${Treino.formatDuration(recent[i].duracaoAtivaSeg)} · ${recent[i].potenciaMediaW} W méd · ${recent[i].distanciaKm.toStringAsFixed(2)} km',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, fontFeatures: QueimaiTheme.tabularFigures),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(label: '${recent[i].kcal.round()} kcal', color: QueimaiTheme.primary),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
