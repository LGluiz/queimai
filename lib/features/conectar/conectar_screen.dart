import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ble_models.dart';
import 'package:queimai/core/config/app_config.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/widgets/hold_repeat_button.dart';
import 'package:queimai/widgets/status_chip.dart';

/// Dedicated screen to scan, pair, and manage FTMS smart trainers (0x1826)
/// and BLE Heart Rate straps (0x180D), plus the built-in ride simulator.
class ConectarScreen extends StatelessWidget {
  const ConectarScreen({
    super.key,
    required this.bleManager,
  });

  final BleManager bleManager;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Conectar Sensores',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListenableBuilder(
        listenable: bleManager,
        builder: (context, _) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (bleManager.lastError != null) ...[
                    _ErrorBanner(
                      message: bleManager.lastError!,
                      onDismiss: bleManager.clearError,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (!bleManager.bleSupported ||
                      !bleManager.isBluetoothOn) ...[
                    _BluetoothWarningBanner(
                      supported: bleManager.bleSupported,
                      adapterState: bleManager.adapterState,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (bleManager.isAntDesktopSupported) ...[
                    const _SectionHeader(title: 'ANT+ USB (Desktop)'),
                    const SizedBox(height: 8),
                    _AntUsbCard(bleManager: bleManager),
                    const SizedBox(height: 24),
                  ],
                  const _SectionHeader(title: 'Sensores conectados'),
                  const SizedBox(height: 8),
                  _ActiveSensorCard(
                    title: 'Rolo Inteligente (FTMS)',
                    icon: Icons.directions_bike_rounded,
                    status: bleManager.trainerStatus,
                    connectedName: bleManager.connectedTrainerName,
                    savedDevice: bleManager.lastTrainer,
                    liveValue: bleManager.isTrainerConnected
                        ? '${bleManager.latestBikeData?.instantaneousPowerW ?? 0} W'
                        : null,
                    onReconnect: bleManager.lastTrainer != null
                        ? () => bleManager.reconnectLastTrainer()
                        : null,
                    onDisconnect: bleManager.isSimulatorActive
                        ? bleManager.stopSimulator
                        : (bleManager.isAntActive
                              ? () => bleManager.disconnectAntUsb()
                              : (bleManager.trainerStatus !=
                                        BleConnectionStatus.disconnected
                                    ? () => bleManager.disconnectTrainer()
                                    : null)),
                  ),
                  const SizedBox(height: 10),
                  _ActiveSensorCard(
                    title: 'Cinta Cardíaca (HRS)',
                    icon: Icons.favorite_rounded,
                    status: bleManager.heartRateStatus,
                    connectedName: bleManager.connectedHeartRateName,
                    savedDevice: bleManager.lastHeartRate,
                    liveValue: bleManager.isHeartRateConnected &&
                            bleManager.latestHeartRateData != null
                        ? '${bleManager.latestHeartRateData!.bpm} bpm'
                        : null,
                    onReconnect: bleManager.lastHeartRate != null
                        ? () => bleManager.reconnectLastHeartRate()
                        : null,
                    onDisconnect: bleManager.isSimulatorActive
                        ? bleManager.stopSimulator
                        : (bleManager.heartRateStatus !=
                                  BleConnectionStatus.disconnected
                              ? () => bleManager.disconnectHeartRate()
                              : null),
                  ),
                  const SizedBox(height: 24),
                  const _SectionHeader(title: 'Controle do rolo (opcional)'),
                  const SizedBox(height: 8),
                  _ErgModeCard(bleManager: bleManager),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(
                        child: _SectionHeader(title: 'Buscar via Bluetooth'),
                      ),
                      if (bleManager.isScanning)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: bleManager.isScanning
                                      ? bleManager.stopScan
                                      : () => bleManager.startScan(),
                                  icon: Icon(
                                    bleManager.isScanning
                                        ? Icons.stop_rounded
                                        : Icons.bluetooth_searching_rounded,
                                  ),
                                  label: Text(
                                    bleManager.isScanning
                                        ? 'Parar busca'
                                        : 'Buscar rolo e cinta',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text(
                              'Mostrar todos os dispositivos BLE',
                              style: TextStyle(fontSize: 13),
                            ),
                            subtitle: const Text(
                              'Útil se seu rolo não anuncia o serviço 0x1826 antes de conectar.',
                              style: TextStyle(
                                fontSize: 12,
                                color: QueimaiTheme.textSecondary,
                              ),
                            ),
                            value: bleManager.scanAllDevices,
                            onChanged: (value) {
                              bleManager.setScanAllDevices(value);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (bleManager.discoveredDevices.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          bleManager.isScanning
                              ? 'Procurando rolos FTMS (0x1826) e cintas cardíacas (0x180D)... Dê uma girada no pedal para acordar o rolo.'
                              : 'Nenhum dispositivo listado ainda. Toque em "Buscar rolo e cinta" com o rolo ligado.',
                          style: const TextStyle(
                            color: QueimaiTheme.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ),
                    )
                  else
                    ...bleManager.discoveredDevices.map(
                      (device) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _DiscoveredDeviceTile(
                          device: device,
                          onConnectTrainer: () => bleManager.connectTrainerById(
                            device.id,
                            name: device.name,
                          ),
                          onConnectHeartRate: () =>
                              bleManager.connectHeartRateById(
                                device.id,
                                name: device.name,
                              ),
                        ),
                      ),
                    ),
                  if (AppConfig.isDevSimulatorAvailable) ...[
                    const SizedBox(height: 24),
                    const _SectionHeader(title: 'Desenvolvimento (Debug)'),
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: QueimaiTheme.primary.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.developer_mode_rounded,
                                color: QueimaiTheme.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Simulador FTMS + Cinta',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Apenas em modo debug (oculto na versão de loja).',
                                    style: TextStyle(
                                      color: QueimaiTheme.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: bleManager.isSimulatorActive
                                  ? bleManager.stopSimulator
                                  : () => bleManager.startSimulator(),
                              child: Text(
                                bleManager.isSimulatorActive
                                    ? 'Parar'
                                    : 'Ativar',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: const TextStyle(
        color: QueimaiTheme.textSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: QueimaiTheme.danger.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: QueimaiTheme.danger.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: QueimaiTheme.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, size: 18),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _BluetoothWarningBanner extends StatelessWidget {
  const _BluetoothWarningBanner({
    required this.supported,
    required this.adapterState,
  });

  final bool supported;
  final BluetoothAdapterState adapterState;

  @override
  Widget build(BuildContext context) {
    final text = !supported
        ? 'Bluetooth LE indisponível neste dispositivo. Conecte via ANT+ USB no desktop ou use um aparelho com Bluetooth.'
        : 'Bluetooth está desligado (${adapterState.name}). Ative o Bluetooth para conectar no seu rolo.';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: QueimaiTheme.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: QueimaiTheme.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.bluetooth_disabled_rounded,
            color: QueimaiTheme.warning,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class _ActiveSensorCard extends StatelessWidget {
  const _ActiveSensorCard({
    required this.title,
    required this.icon,
    required this.status,
    required this.connectedName,
    required this.savedDevice,
    required this.liveValue,
    required this.onReconnect,
    required this.onDisconnect,
  });

  final String title;
  final IconData icon;
  final BleConnectionStatus status;
  final String? connectedName;
  final SavedBleDevice? savedDevice;
  final String? liveValue;
  final VoidCallback? onReconnect;
  final VoidCallback? onDisconnect;

  @override
  Widget build(BuildContext context) {
    final (statusLabel, statusColor) = switch (status) {
      BleConnectionStatus.connected => ('Conectado', QueimaiTheme.success),
      BleConnectionStatus.connecting => ('Conectando...', QueimaiTheme.warning),
      BleConnectionStatus.reconnecting => (
        'Reconectando...',
        QueimaiTheme.warning,
      ),
      BleConnectionStatus.disconnected => (
        'Desconectado',
        QueimaiTheme.textSecondary,
      ),
    };

    final deviceSubtitle = connectedName ??
        (savedDevice != null
            ? 'Último: ${savedDevice!.name}'
            : 'Nenhum sensor pareado');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: statusColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                StatusChip(label: statusLabel, color: statusColor),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    deviceSubtitle,
                    style: const TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (liveValue != null)
                  Text(
                    liveValue!,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      fontFeatures: QueimaiTheme.tabularFigures,
                    ),
                  ),
              ],
            ),
            if (status == BleConnectionStatus.disconnected &&
                onReconnect != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onReconnect,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text('Reconectar ${savedDevice!.name}'),
              ),
            ] else if (onDisconnect != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onDisconnect,
                icon: const Icon(Icons.link_off_rounded, size: 18),
                label: const Text('Desconectar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AntUsbCard extends StatelessWidget {
  const _AntUsbCard({required this.bleManager});

  final BleManager bleManager;

  @override
  Widget build(BuildContext context) {
    final active = bleManager.isAntActive;
    final busy = bleManager.isAntBusy;
    final statusColor = active
        ? const Color(0xFF38BDF8)
        : (busy ? QueimaiTheme.warning : QueimaiTheme.textSecondary);
    final statusLabel = active
        ? 'ANT+ Ativo'
        : (busy ? 'Conectando...' : 'Desconectado');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.settings_input_antenna_rounded, color: statusColor),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dongle ANT+ USB',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Suporta rolo FE-C (com ERG), medidor de potência e cinta cardíaca ANT+.',
                        style: TextStyle(
                          color: QueimaiTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(label: statusLabel, color: statusColor),
              ],
            ),
            if (bleManager.antStatusMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                bleManager.antStatusMessage!,
                style: TextStyle(
                  color: active ? QueimaiTheme.success : QueimaiTheme.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (active &&
                (bleManager.antTrainerDeviceId != null ||
                    bleManager.antHrDeviceId != null)) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (bleManager.antTrainerDeviceId != null)
                    StatusChip(
                      label: 'Rolo #${bleManager.antTrainerDeviceId}',
                      color: QueimaiTheme.primary,
                      icon: Icons.directions_bike_rounded,
                    ),
                  if (bleManager.antHrDeviceId != null)
                    StatusChip(
                      label: 'Cinta #${bleManager.antHrDeviceId}',
                      color: QueimaiTheme.danger,
                      icon: Icons.favorite_rounded,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: active
                  ? OutlinedButton.icon(
                      onPressed: busy ? null : bleManager.disconnectAntUsb,
                      icon: const Icon(Icons.link_off_rounded, size: 18),
                      label: Text(
                        'Desconectar ${bleManager.antStickName ?? 'ANT+'}',
                      ),
                    )
                  : FilledButton.icon(
                      onPressed: busy ? null : bleManager.connectAntUsb,
                      icon: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.usb_rounded, size: 20),
                      label: Text(
                        busy ? 'Conectando dongle...' : 'Conectar Dongle ANT+',
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErgModeCard extends StatelessWidget {
  const _ErgModeCard({required this.bleManager});

  final BleManager bleManager;

  static const _presets = [120, 150, 180, 200, 250];

  @override
  Widget build(BuildContext context) {
    final enabled = bleManager.ergEnabled;
    final targetW = bleManager.ergTargetPowerW;
    final sliderValue = targetW.clamp(50, 400).toDouble();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.tune_rounded,
                  color: enabled
                      ? QueimaiTheme.primary
                      : QueimaiTheme.textSecondary,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Modo ERG (Seguir potência)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'O rolo ajusta a resistência para manter os watts escolhidos (FTMS 0x2AD9).',
                        style: TextStyle(
                          color: QueimaiTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch.adaptive(
                  value: enabled,
                  activeTrackColor: QueimaiTheme.primary,
                  onChanged: bleManager.ergBusy
                      ? null
                      : (value) => bleManager.setErgEnabled(value),
                ),
              ],
            ),
            if (enabled) ...[
              const Divider(height: 22),
              Row(
                children: [
                  const Text(
                    'POTÊNCIA ALVO',
                    style: TextStyle(
                      color: QueimaiTheme.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const Spacer(),
                  if (bleManager.ergBusy)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    StatusChip(
                      label: '$targetW W',
                      color: QueimaiTheme.primary,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: HoldRepeatButton(
                      onStep: () => bleManager.adjustErgTargetPower(-10),
                      label: '-10 W',
                      height: 44,
                      fontSize: 14,
                      horizontalPadding: 6,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: HoldRepeatButton(
                      onStep: () => bleManager.adjustErgTargetPower(-5),
                      label: '-5 W',
                      height: 44,
                      fontSize: 14,
                      horizontalPadding: 6,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: HoldRepeatButton(
                      onStep: () => bleManager.adjustErgTargetPower(5),
                      label: '+5 W',
                      height: 44,
                      fontSize: 14,
                      horizontalPadding: 6,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: HoldRepeatButton(
                      onStep: () => bleManager.adjustErgTargetPower(10),
                      label: '+10 W',
                      filled: true,
                      height: 44,
                      fontSize: 14,
                      horizontalPadding: 6,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Slider(
                value: sliderValue,
                min: 50,
                max: 400,
                divisions: 70,
                activeColor: QueimaiTheme.primary,
                label: '${sliderValue.round()} W',
                onChanged: (value) =>
                    bleManager.setErgTargetPower(value.round()),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((watts) {
                  final selected = targetW == watts;
                  return ChoiceChip(
                    label: Text(
                      '$watts W',
                      style: const TextStyle(
                        fontFeatures: QueimaiTheme.tabularFigures,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    selected: selected,
                    selectedColor: QueimaiTheme.primary.withValues(alpha: 0.25),
                    onSelected: (_) => bleManager.setErgTargetPower(watts),
                  );
                }).toList(),
              ),
              if (bleManager.ergStatusMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  bleManager.ergStatusMessage!,
                  style: TextStyle(
                    color: bleManager.supportsErgControl
                        ? QueimaiTheme.success
                        : QueimaiTheme.warning,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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

class _DiscoveredDeviceTile extends StatelessWidget {
  const _DiscoveredDeviceTile({
    required this.device,
    required this.onConnectTrainer,
    required this.onConnectHeartRate,
  });

  final DiscoveredBleDevice device;
  final VoidCallback onConnectTrainer;
  final VoidCallback onConnectHeartRate;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    device.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                Text(
                  '${device.rssi} dBm',
                  style: const TextStyle(
                    color: QueimaiTheme.textSecondary,
                    fontSize: 12,
                    fontFeatures: QueimaiTheme.tabularFigures,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (device.isFtms)
                  const StatusChip(
                    label: 'FTMS 0x1826',
                    color: QueimaiTheme.primary,
                    icon: Icons.directions_bike_rounded,
                  ),
                if (device.isHeartRate)
                  const StatusChip(
                    label: 'Heart Rate 0x180D',
                    color: QueimaiTheme.danger,
                    icon: Icons.favorite_rounded,
                  ),
                if (!device.isFtms && !device.isHeartRate)
                  const StatusChip(
                    label: 'BLE Genérico',
                    color: QueimaiTheme.textSecondary,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (device.isFtms || !device.isHeartRate)
                  Expanded(
                    child: FilledButton(
                      onPressed: onConnectTrainer,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      child: const Text('Usar como Rolo'),
                    ),
                  ),
                if (device.isFtms && device.isHeartRate)
                  const SizedBox(width: 10),
                if (device.isHeartRate || !device.isFtms) ...[
                  if (!device.isFtms && !device.isHeartRate)
                    const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onConnectHeartRate,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      child: const Text('Usar como Cinta'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
