import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/conectar/conectar_screen.dart';
import 'package:queimai/features/pedalando/pedalando_view_model.dart';
import 'package:queimai/features/resumo/resumo_screen.dart';
import 'package:queimai/widgets/hold_repeat_button.dart';
import 'package:queimai/widgets/hold_to_confirm_button.dart';
import 'package:queimai/widgets/numero_grande.dart';
import 'package:queimai/widgets/status_chip.dart';

/// Main live cycling computer screen (Phase 1: power, zones, cadence, HR,
/// speed, distance, elapsed/active time, and live kcal counter).
class PedalandoScreen extends StatefulWidget {
  const PedalandoScreen({
    super.key,
    required this.bleManager,
    required this.historyStore,
  });

  final BleManager bleManager;
  final TreinoHistoryStore historyStore;

  @override
  State<PedalandoScreen> createState() => _PedalandoScreenState();
}

class _PedalandoScreenState extends State<PedalandoScreen> {
  late final PedalandoViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = PedalandoViewModel(bleManager: widget.bleManager);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _openConectar(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConectarScreen(bleManager: widget.bleManager),
      ),
    );
  }

  Future<void> _finishRide(BuildContext context) async {
    final treino = _viewModel.buildTreino();
    await widget.historyStore.addTreino(treino);
    _viewModel.resetSession();

    if (!context.mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ResumoScreen(
          treino: treino,
          historyStore: widget.historyStore,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Pedalando',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Configurações e sensores',
            onPressed: () => _openConectar(context),
            icon: const Icon(Icons.settings_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          final ble = _viewModel.bleManager;
          final powerZone = _viewModel.currentPowerZone;
          final powerColor = QueimaiTheme.colorForPowerZone(powerZone);
          final hrZone = _viewModel.currentHeartRateZone;
          final hrColor = QueimaiTheme.colorForHeartRateZone(hrZone);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  _ConnectionStatusRow(
                    bleManager: ble,
                    onTapConnect: () => _openConectar(context),
                  ),
                  const SizedBox(height: 14),
                  _PowerHeroCard(
                    powerW: _viewModel.currentPowerW,
                    avgPowerW: _viewModel.avgPowerW,
                    maxPowerW: _viewModel.maxPowerW,
                    ftpPercent: _viewModel.ftpPercent,
                    zoneLabel: powerZone == null
                        ? 'Sem potência'
                        : '${powerZone.code} · ${powerZone.label}',
                    zoneColor: powerColor,
                    autoPaused: _viewModel.isAutoPausedByZeroPower,
                  ),
                  const SizedBox(height: 12),
                  _CalorieHighlightCard(
                    kcal: _viewModel.totalKcal,
                    kj: _viewModel.totalKj,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: NumeroGrande(
                          label: 'Cadência',
                          value: _viewModel.currentCadenceRpm.round().toString(),
                          unit: 'rpm',
                          subtitle: 'Média ${_viewModel.avgCadenceRpm} rpm',
                          valueFontSize: 34,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: NumeroGrande(
                          label: 'Batimento',
                          value: _viewModel.currentHeartRateBpm?.toString() ??
                              '--',
                          unit: 'bpm',
                          accentColor:
                              _viewModel.currentHeartRateBpm != null
                              ? hrColor
                              : null,
                          subtitle: hrZone != null
                              ? '${hrZone.code} · ${hrZone.label}'
                              : 'Cinta opcional',
                          valueFontSize: 34,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: NumeroGrande(
                          label: 'Velocidade',
                          value: _viewModel.currentSpeedKmh.toStringAsFixed(1),
                          unit: 'km/h',
                          valueFontSize: 30,
                          compact: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: NumeroGrande(
                          label: 'Distância',
                          value: _viewModel.distanceKm.toStringAsFixed(2),
                          unit: 'km',
                          valueFontSize: 30,
                          compact: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: NumeroGrande(
                          label: 'Tempo ativo',
                          value: PedalandoViewModel.formatDuration(
                            _viewModel.activeSeconds,
                          ),
                          subtitle:
                              'Total ${PedalandoViewModel.formatDuration(_viewModel.elapsedSeconds)}',
                          valueFontSize: 28,
                          compact: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: NumeroGrande(
                          label: 'Média / Máx',
                          value: '${_viewModel.avgPowerW}',
                          unit: 'W',
                          subtitle: 'Máx ${_viewModel.maxPowerW} W',
                          valueFontSize: 28,
                          compact: true,
                        ),
                      ),
                    ],
                  ),
                  if (ble.ergEnabled) ...[
                    const SizedBox(height: 14),
                    _ErgLiveControlCard(bleManager: ble),
                  ] else if (ble.isSimulatorActive) ...[
                    const SizedBox(height: 14),
                    _SimulatorControlsCard(bleManager: ble),
                  ],
                  const SizedBox(height: 18),
                  _RideActionBar(
                    state: _viewModel.sessionState,
                    onStartOrResume: _viewModel.startOrResume,
                    onPause: _viewModel.pause,
                    onFinish: () => _finishRide(context),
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

class _ConnectionStatusRow extends StatelessWidget {
  const _ConnectionStatusRow({
    required this.bleManager,
    required this.onTapConnect,
  });

  final BleManager bleManager;
  final VoidCallback onTapConnect;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon, protocolTag) = switch (bleManager.trainerStatus) {
      BleConnectionStatus.connected when bleManager.isAntActive => (
        bleManager.connectedTrainerName ?? 'Rolo ANT+ conectado',
        const Color(0xFF38BDF8),
        Icons.settings_input_antenna_rounded,
        'ANT+',
      ),
      BleConnectionStatus.connected when bleManager.isSimulatorActive => (
        bleManager.connectedTrainerName ?? 'Simulador ativo',
        QueimaiTheme.primary,
        Icons.bolt_rounded,
        'SIM',
      ),
      BleConnectionStatus.connected => (
        bleManager.connectedTrainerName ?? 'Rolo conectado',
        QueimaiTheme.success,
        Icons.bluetooth_connected_rounded,
        'BLE',
      ),
      BleConnectionStatus.reconnecting => (
        'Reconectando ao rolo... (dados preservados)',
        QueimaiTheme.warning,
        Icons.sync_rounded,
        null,
      ),
      BleConnectionStatus.connecting => (
        'Conectando ao rolo...',
        QueimaiTheme.warning,
        Icons.bluetooth_searching_rounded,
        null,
      ),
      BleConnectionStatus.disconnected => (
        'Sem rolo conectado — toque para conectar',
        QueimaiTheme.textSecondary,
        Icons.settings_rounded,
        null,
      ),
    };

    return InkWell(
      onTap: onTapConnect,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: QueimaiTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            if (protocolTag != null) ...[
              const SizedBox(width: 8),
              StatusChip(label: protocolTag, color: color),
            ],
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: QueimaiTheme.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _PowerHeroCard extends StatelessWidget {
  const _PowerHeroCard({
    required this.powerW,
    required this.avgPowerW,
    required this.maxPowerW,
    required this.ftpPercent,
    required this.zoneLabel,
    required this.zoneColor,
    required this.autoPaused,
  });

  final int powerW;
  final int avgPowerW;
  final int maxPowerW;
  final int ftpPercent;
  final String zoneLabel;
  final Color zoneColor;
  final bool autoPaused;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: zoneColor.withValues(alpha: 0.55), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'POTÊNCIA',
                style: TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: StatusChip(label: zoneLabel, color: zoneColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '$powerW',
                          style: TextStyle(
                            color: powerW > 0
                                ? zoneColor
                                : QueimaiTheme.textPrimary,
                            fontSize: 72,
                            fontWeight: FontWeight.w900,
                            height: 0.95,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'W',
                      style: TextStyle(
                        color: QueimaiTheme.textSecondary,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$ftpPercent% FTP',
                style: TextStyle(
                  color: zoneColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            autoPaused
                ? 'Pedal parado (auto-pausa)'
                : 'Média $avgPowerW W · Máx $maxPowerW W',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _CalorieHighlightCard extends StatelessWidget {
  const _CalorieHighlightCard({
    required this.kcal,
    required this.kj,
  });

  final double kcal;
  final double kj;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: QueimaiTheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: QueimaiTheme.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            color: QueimaiTheme.primary,
            size: 34,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CALORIAS QUEIMADAS',
                  style: TextStyle(
                    color: QueimaiTheme.primarySoft,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          kcal.toStringAsFixed(1),
                          style: const TextStyle(
                            color: QueimaiTheme.textPrimary,
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            fontFeatures: QueimaiTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'kcal',
                      style: TextStyle(
                        color: QueimaiTheme.primarySoft,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${kj.toStringAsFixed(1)} kJ',
            style: const TextStyle(
              color: QueimaiTheme.textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErgLiveControlCard extends StatelessWidget {
  const _ErgLiveControlCard({required this.bleManager});

  final BleManager bleManager;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: QueimaiTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: QueimaiTheme.primary.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const StatusChip(
                label: 'ERG',
                color: QueimaiTheme.primary,
                icon: Icons.tune_rounded,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alvo ${bleManager.ergTargetPowerW} W',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        fontFeatures: QueimaiTheme.tabularFigures,
                      ),
                    ),
                    if (bleManager.ergStatusMessage != null)
                      Text(
                        bleManager.ergStatusMessage!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: QueimaiTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: HoldRepeatButton(
                  onStep: () => bleManager.adjustErgTargetPower(-10),
                  icon: Icons.remove_rounded,
                  label: '10 W',
                  filled: false,
                  height: 54,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: HoldRepeatButton(
                  onStep: () => bleManager.adjustErgTargetPower(10),
                  icon: Icons.add_rounded,
                  label: '10 W',
                  filled: true,
                  height: 54,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SimulatorControlsCard extends StatelessWidget {
  const _SimulatorControlsCard({required this.bleManager});

  final BleManager bleManager;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(
              Icons.bolt_rounded,
              color: QueimaiTheme.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Simulador: ${bleManager.simulatorBasePowerW} W base',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: QueimaiTheme.tabularFigures,
                ),
              ),
            ),
            IconButton.outlined(
              onPressed: () => bleManager.adjustSimulatorPower(-25),
              icon: const Icon(Icons.remove_rounded),
              tooltip: '-25 W',
            ),
            const SizedBox(width: 6),
            IconButton.outlined(
              onPressed: () => bleManager.adjustSimulatorPower(25),
              icon: const Icon(Icons.add_rounded),
              tooltip: '+25 W',
            ),
          ],
        ),
      ),
    );
  }
}

class _RideActionBar extends StatelessWidget {
  const _RideActionBar({
    required this.state,
    required this.onStartOrResume,
    required this.onPause,
    required this.onFinish,
  });

  final RideSessionState state;
  final VoidCallback onStartOrResume;
  final VoidCallback onPause;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final isRiding = state == RideSessionState.riding;

    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: isRiding ? onPause : onStartOrResume,
            icon: Icon(
              isRiding ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
            label: Text(
              switch (state) {
                RideSessionState.idle => 'Iniciar treino',
                RideSessionState.riding => 'Pausar',
                RideSessionState.paused => 'Retomar',
              },
            ),
          ),
        ),
        if (state != RideSessionState.idle) ...[
          const SizedBox(width: 12),
          Expanded(
            child: HoldToConfirmButton(
              onConfirmed: onFinish,
              label: 'Finalizar',
              holdingLabel: 'Segurando...',
              quickTapHint: 'Segure 2s',
              icon: Icons.flag_rounded,
              holdDuration: const Duration(seconds: 2),
              height: 54,
            ),
          ),
        ],
      ],
    );
  }
}
