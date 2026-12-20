import 'dart:async';

import 'package:flutter/material.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/features/inicio/inicio_screen.dart';
import 'package:queimai/core/storage/treino_history_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const QueimaiApp());
}

class QueimaiApp extends StatefulWidget {
  const QueimaiApp({super.key, this.bleManager, this.historyStore, this.initializeBle = true});

  final BleManager? bleManager;
  final TreinoHistoryStore? historyStore;
  final bool initializeBle;

  @override
  State<QueimaiApp> createState() => _QueimaiAppState();
}

class _QueimaiAppState extends State<QueimaiApp> {
  late final BleManager _bleManager;
  late final bool _ownsBleManager;
  late final TreinoHistoryStore _historyStore;
  late final bool _ownsHistoryStore;

  @override
  void initState() {
    super.initState();
    _ownsBleManager = widget.bleManager == null;
    _bleManager = widget.bleManager ?? BleManager();
    _ownsHistoryStore = widget.historyStore == null;
    _historyStore = widget.historyStore ?? TreinoHistoryStore();

    unawaited(_historyStore.load());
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Queimai',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: QueimaiTheme.dark(),
      home: InicioScreen(bleManager: _bleManager, historyStore: _historyStore),
    );
  }
}
