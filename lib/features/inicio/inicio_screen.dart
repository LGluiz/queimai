import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/atividades/atividades_screen.dart';
import 'package:queimai/features/conectar/conectar_screen.dart';
import 'package:queimai/features/historico/historico_screen.dart';
import 'package:queimai/features/pedalando/pedalando_screen.dart';
import 'package:queimai/features/perfil/perfil_screen.dart';
import 'package:queimai/features/resumo/resumo_screen.dart';
import 'package:queimai/widgets/status_chip.dart';

/// Fast-start home screen: see sensor status, reconnect last trainer in 1 tap,
/// jump straight into Pedaling, and inspect recent saved workouts.
class InicioScreen extends StatelessWidget {
  const InicioScreen({
    super.key,
    required this.bleManager,
    required this.historyStore,
    required this.perfilStore,
  });

  final BleManager bleManager;
  final TreinoHistoryStore historyStore;
  final PerfilStore perfilStore;

  void _openConectar(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConectarScreen(bleManager: bleManager),
      ),
    );
  }

  void _openPedalando(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PedalandoScreen(
          bleManager: bleManager,
          historyStore: historyStore,
          perfilStore: perfilStore,
        ),
      ),
    );
  }

  void _openHistorico(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HistoricoScreen(historyStore: historyStore),
      ),
    );
  }

  void _openAtividades(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AtividadesScreen(
          bleManager: bleManager,
          historyStore: historyStore,
          perfilStore: perfilStore,
        ),
      ),
    );
  }

  void _openPerfil(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PerfilScreen(perfilStore: perfilStore),
      ),
    );
  }

  void _openTreinoResumo(BuildContext context, Treino treino) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResumoScreen(
          treino: treino,
          historyStore: historyStore,
          fromHistory: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([bleManager, historyStore]),
          builder: (context, _) {
            final lastTrainer = bleManager.lastTrainer;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.local_fire_department_rounded,
                          color: QueimaiTheme.primary,
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Queimai',
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              Text(
                                'Abriu, conectou, pedalou.',
                                style: TextStyle(
                                  color: QueimaiTheme.textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton.outlined(
                          tooltip: 'Perfil e FTP',
                          onPressed: () => _openPerfil(context),
                          icon: const Icon(Icons.person_outline_rounded),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          tooltip: 'Histórico',
                          onPressed: () => _openHistorico(context),
                          icon: const Icon(Icons.history_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    _SensorsSummaryCard(
                      bleManager: bleManager,
                      onManageSensors: () => _openConectar(context),
                      onQuickReconnect: lastTrainer != null &&
                              bleManager.trainerStatus ==
                                  BleConnectionStatus.disconnected
                          ? () => bleManager.reconnectLastTrainer()
                          : null,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () => _openPedalando(context),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 64),
                        textStyle: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      icon: const Icon(Icons.directions_bike_rounded, size: 26),
                      label: const Text('Pedalar agora'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => _openAtividades(context),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 54),
                        side: BorderSide(
                          color: QueimaiTheme.primary.withValues(alpha: 0.55),
                        ),
                        foregroundColor: QueimaiTheme.textPrimary,
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: const Icon(
                        Icons.route_rounded,
                        color: QueimaiTheme.primary,
                      ),
                      label: const Text('Atividades (Rotas e Treinos)'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _openConectar(context),
                            icon: const Icon(Icons.settings_rounded, size: 20),
                            label: const Text('Conectar sensores'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              if (!bleManager.isSimulatorActive) {
                                bleManager.startSimulator();
                              }
                              _openPedalando(context);
                            },
                            icon: const Icon(Icons.bolt_rounded, size: 20),
                            label: Text(
                              bleManager.isSimulatorActive
                                  ? 'Abrir simulador'
                                  : 'Modo simulador',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _RecentHistoryCard(
                      historyStore: historyStore,
                      onOpenAll: () => _openHistorico(context),
                      onOpenTreino: (treino) =>
                          _openTreinoResumo(context, treino),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RecentHistoryCard extends StatelessWidget {
  const _RecentHistoryCard({
    required this.historyStore,
    required this.onOpenAll,
    required this.onOpenTreino,
  });

  final TreinoHistoryStore historyStore;
  final VoidCallback onOpenAll;
  final ValueChanged<Treino> onOpenTreino;

  @override
  Widget build(BuildContext context) {
    final treinos = historyStore.treinos;
    final recent = treinos.take(3).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'HISTÓRICO',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                if (treinos.isNotEmpty)
                  TextButton(
                    onPressed: onOpenAll,
                    child: Text('Ver todos (${treinos.length})'),
                  ),
              ],
            ),
            if (recent.isEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Nenhum treino finalizado ainda',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Ao finalizar um pedal, ele fica salvo aqui no aparelho com card pronto para compartilhar.',
                style: TextStyle(
                  color: QueimaiTheme.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ] else ...[
              const SizedBox(height: 4),
              for (var i = 0; i < recent.length; i++) ...[
                if (i > 0) const Divider(height: 18),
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
                                Treino.formatDateShort(recent[i].fim),
                                style: const TextStyle(
                                  color: QueimaiTheme.textSecondary,
                                  fontSize: 12,
                                  fontFeatures: QueimaiTheme.tabularFigures,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${Treino.formatDuration(recent[i].duracaoAtivaSeg)} · ${recent[i].potenciaMediaW} W méd · ${recent[i].distanciaKm.toStringAsFixed(2)} km',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: QueimaiTheme.tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(
                          label: '${recent[i].kcal.round()} kcal',
                          color: QueimaiTheme.primary,
                        ),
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

class _SensorsSummaryCard extends StatelessWidget {
  const _SensorsSummaryCard({
    required this.bleManager,
    required this.onManageSensors,
    required this.onQuickReconnect,
  });

  final BleManager bleManager;
  final VoidCallback onManageSensors;
  final VoidCallback? onQuickReconnect;

  @override
  Widget build(BuildContext context) {
    final trainerConnected = bleManager.isTrainerConnected;
    final hrConnected = bleManager.isHeartRateConnected;

    final trainerColor = switch (bleManager.trainerStatus) {
      BleConnectionStatus.connected when bleManager.isAntActive =>
        const Color(0xFF38BDF8),
      BleConnectionStatus.connected => QueimaiTheme.success,
      BleConnectionStatus.connecting ||
      BleConnectionStatus.reconnecting => QueimaiTheme.warning,
      BleConnectionStatus.disconnected => QueimaiTheme.textSecondary,
    };

    final trainerIcon = bleManager.isAntActive
        ? Icons.settings_input_antenna_rounded
        : Icons.directions_bike_rounded;
    final trainerLabel = bleManager.isAntActive ? 'Rolo ANT+' : 'Rolo FTMS';

    final hrColor = switch (bleManager.heartRateStatus) {
      BleConnectionStatus.connected => QueimaiTheme.danger,
      BleConnectionStatus.connecting ||
      BleConnectionStatus.reconnecting => QueimaiTheme.warning,
      BleConnectionStatus.disconnected => QueimaiTheme.textSecondary,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'SENSORES',
                  style: TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                if (bleManager.isAntActive) ...[
                  const SizedBox(width: 8),
                  const StatusChip(
                    label: 'ANT+',
                    color: Color(0xFF38BDF8),
                    icon: Icons.settings_input_antenna_rounded,
                  ),
                ],
                const Spacer(),
                TextButton(
                  onPressed: onManageSensors,
                  child: const Text('Gerenciar'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _SensorLine(
              icon: trainerIcon,
              color: trainerColor,
              label: trainerLabel,
              value: trainerConnected
                  ? (bleManager.connectedTrainerName ?? 'Conectado')
                  : (bleManager.trainerStatus ==
                            BleConnectionStatus.connecting ||
                        bleManager.trainerStatus ==
                            BleConnectionStatus.reconnecting)
                  ? 'Conectando...'
                  : (bleManager.lastTrainer != null
                        ? 'Último: ${bleManager.lastTrainer!.name}'
                        : 'Não conectado'),
              trailing: trainerConnected
                  ? '${bleManager.latestBikeData?.instantaneousPowerW ?? 0} W'
                  : null,
            ),
            const Divider(height: 22),
            _SensorLine(
              icon: Icons.favorite_rounded,
              color: hrColor,
              label: 'Cinta Cardíaca',
              value: hrConnected
                  ? (bleManager.connectedHeartRateName ?? 'Conectada')
                  : (bleManager.lastHeartRate != null
                        ? 'Última: ${bleManager.lastHeartRate!.name}'
                        : 'Opcional'),
              trailing: hrConnected && bleManager.latestHeartRateData != null
                  ? '${bleManager.latestHeartRateData!.bpm} bpm'
                  : null,
            ),
            if (onQuickReconnect != null) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onQuickReconnect,
                  icon: const Icon(Icons.flash_on_rounded, size: 18),
                  label: Text(
                    'Reconectar ${bleManager.lastTrainer!.name}',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SensorLine extends StatelessWidget {
  const _SensorLine({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.trailing,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                value,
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
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              fontFeatures: QueimaiTheme.tabularFigures,
            ),
          ),
      ],
    );
  }
}
