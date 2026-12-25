import 'package:queimai/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:queimai/core/storage/treino_history_store.dart';

void main() {
  testWidgets('Queimai end-to-end: simulator, ERG hold-repeat, finish -> Resumo share card, and local history without overflow', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375 * 3, 812 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bleManager = BleManager();
    final historyStore = TreinoHistoryStore();
    addTearDown(bleManager.dispose);
    addTearDown(historyStore.dispose);

    await tester.pumpWidget(QueimaiApp(bleManager: bleManager, historyStore: historyStore, initializeBle: false));
    await tester.pumpAndSettle();

    expect(find.text('Queimai'), findsOneWidget);
    expect(find.text('Pedalar agora'), findsOneWidget);
    expect(find.text('Conectar sensores'), findsOneWidget);
    expect(find.text('Modo simulador'), findsNothing);

    // Enable debug-only simulator tucked inside ConectarScreen, then ride
    await tester.tap(find.text('Conectar sensores'));
    await tester.pumpAndSettle();

    final activateSim = find.text('Ativar');
    await tester.scrollUntilVisible(activateSim, 200);
    await tester.pumpAndSettle();
    await tester.tap(activateSim);
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pedalar agora'));
    await tester.pumpAndSettle();

    expect(find.text('KM/H'), findsOneWidget);
    expect(find.text('RPM'), findsOneWidget);
    expect(find.text('TSS'), findsOneWidget);

    // Open Settings / Conectar screen from floating controls menu
    await tester.tap(find.byTooltip('Controles do treino'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurações e sensores'));
    await tester.pumpAndSettle();

    expect(find.text('Dongle ANT+ USB'), findsOneWidget);

    // Scroll to optional ERG mode card and enable it
    final ergFinder = find.text('Modo ERG (Seguir potência)');
    await tester.scrollUntilVisible(ergFinder, 200);
    await tester.pumpAndSettle();
    expect(ergFinder, findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(find.text('POTÊNCIA ALVO'), findsOneWidget);
    expect(find.text('150 W'), findsWidgets);

    // Return to Pedalando and verify live ERG control bar renders cleanly
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Alvo 150 W'), findsOneWidget);

    // Single tap on +10 W increments once
    final plusButton = find.byIcon(Icons.add_rounded);
    await tester.ensureVisible(plusButton);
    await tester.pumpAndSettle();
    await tester.tap(plusButton);
    await tester.pump();
    expect(bleManager.ergTargetPowerW, 160);

    // Press and hold +10 W repeats rapidly
    final gesture = await tester.startGesture(tester.getCenter(plusButton));
    await tester.pump(const Duration(milliseconds: 560));
    await gesture.up();
    await tester.pump();
    expect(bleManager.ergTargetPowerW, greaterThanOrEqualTo(190));

    // System back navigation must be blocked while ride is active
    final navigatorState = tester.state<NavigatorState>(find.byType(Navigator));
    await navigatorState.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Alvo ${bleManager.ergTargetPowerW} W'), findsOneWidget);

    // Open floating menu -> quick tap on Finalizar must NOT finish the ride
    await tester.tap(find.byTooltip('Controles do treino'));
    await tester.pumpAndSettle();

    final finishButton = find.text('Finalizar');
    await tester.ensureVisible(finishButton);
    await tester.pumpAndSettle();
    await tester.tap(finishButton);
    await tester.pump();
    expect(find.text('Segure 2s'), findsOneWidget);
    expect(historyStore.treinos, isEmpty);

    // Holding Finalizar for 2 seconds finishes, saves, and opens ResumoScreen
    final holdFinish = await tester.startGesture(
      tester.getCenter(find.text('Segure 2s')),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 2100));
    await holdFinish.up();
    await tester.pumpAndSettle();

    expect(find.text('Treino finalizado!'), findsOneWidget);
    expect(find.text('Compartilhar para postar'), findsOneWidget);
    expect(find.text('Salvar .FIT em Downloads'), findsOneWidget);
    expect(historyStore.treinos, hasLength(1));
    expect(historyStore.treinos.first.fitFilePath, isNotNull);

    // Return to InicioScreen and verify history card updated
    final homeButton = find.text('Início');
    await tester.scrollUntilVisible(homeButton, 200);
    await tester.pumpAndSettle();
    await tester.tap(homeButton);
    await tester.pumpAndSettle();

    final verTodosFinder = find.text('Ver todos (1)');
    await tester.scrollUntilVisible(
      verTodosFinder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(verTodosFinder, findsOneWidget);

    // Open full history screen via Ver todos
    await tester.tap(verTodosFinder);
    await tester.pumpAndSettle();

    expect(find.text('Histórico de treinos'), findsOneWidget);
    expect(find.text('TOTAIS ACUMULADOS'), findsOneWidget);

    // Tap the saved workout -> tap delete -> cancel keeps it, confirm deletes it
    await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Excluir do histórico'));
    await tester.pumpAndSettle();
    expect(find.text('Excluir treino?'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(historyStore.treinos, hasLength(1));

    await tester.tap(find.byTooltip('Excluir do histórico'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    expect(historyStore.treinos, isEmpty);

    bleManager.stopSimulator();
  });
}
