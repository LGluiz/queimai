import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/inicio/inicio_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const QueimaiApp());
}

class QueimaiApp extends StatefulWidget {
  const QueimaiApp({
    super.key,
    this.bleManager,
    this.historyStore,
    this.perfilStore,
    this.initializeBle = true,
  });

  final BleManager? bleManager;
  final TreinoHistoryStore? historyStore;
  final PerfilStore? perfilStore;
  final bool initializeBle;

  @override
  State<QueimaiApp> createState() => _QueimaiAppState();
}

class _QueimaiAppState extends State<QueimaiApp> {
  late final BleManager _bleManager;
  late final bool _ownsBleManager;
  late final TreinoHistoryStore _historyStore;
  late final bool _ownsHistoryStore;
  late final PerfilStore _perfilStore;
  late final bool _ownsPerfilStore;

  @override
  void initState() {
    super.initState();
    _ownsBleManager = widget.bleManager == null;
    _bleManager = widget.bleManager ?? BleManager();
    _ownsHistoryStore = widget.historyStore == null;
    _historyStore = widget.historyStore ?? TreinoHistoryStore();
    _ownsPerfilStore = widget.perfilStore == null;
    _perfilStore = widget.perfilStore ?? PerfilStore();

    unawaited(_historyStore.load());
    unawaited(_perfilStore.load());
    if (widget.initializeBle) {
      unawaited(_bleManager.initialize(autoReconnectLast: true));
    }
  }

  @override
  void dispose() {
    if (_ownsBleManager) {
      _bleManager.dispose();
    }
    if (_ownsHistoryStore) {
      _historyStore.dispose();
    }
    if (_ownsPerfilStore) {
      _perfilStore.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Queimai',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _QueimaiScrollBehavior(),
      themeMode: ThemeMode.dark,
      darkTheme: QueimaiTheme.dark(),
      home: InicioScreen(
        bleManager: _bleManager,
        historyStore: _historyStore,
        perfilStore: _perfilStore,
      ),
    );
  }
}

/// Enables horizontal/vertical drag scrolling with mouse, trackpad, touch, and
/// stylus across Desktop, Web, Tablet, and Mobile.
class _QueimaiScrollBehavior extends MaterialScrollBehavior {
  const _QueimaiScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.unknown,
  };
}
