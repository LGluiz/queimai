import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/calc/zonas.dart';
import 'package:queimai/core/models/perfil.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/workouts/sample_workouts.dart';
import 'package:queimai/core/workouts/workout_parser.dart';
import 'package:queimai/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('WorkoutParser (.zwo, .mrc, .erg) & SampleWorkouts', () {
    test('parses .zwo with Warmup, SteadyState, IntervalsT (8x), and Cooldown',
        () {
      const zwo = '''
<workout_file>
  <name>Tiros Z4</name>
  <description>Treino intervalado de teste</description>
  <workout>
    <Warmup Duration="600" PowerLow="0.48" PowerHigh="0.55"/>
    <SteadyState Duration="300" Power="0.83"/>
    <IntervalsT Repeat="8" OnDuration="30" OffDuration="90" OnPower="0.98" OffPower="0.65"/>
    <Cooldown Duration="300" PowerLow="0.55" PowerHigh="0.45"/>
  </workout>
</workout_file>
''';

      final plan = WorkoutParser.parseZwo(zwo);

      expect(plan.name, 'Tiros Z4');
      expect(plan.sourceFormat, 'ZWO');
      // 1 warmup + 1 steady + (8 * 2 intervals) + 1 cooldown = 19 blocks
      expect(plan.blocks, hasLength(19));
      expect(plan.totalDurationSeconds, 600 + 300 + 8 * 120 + 300);

      // Inside first 30s Z4 interval (t = 905 s) at FTP 200 W -> 196 W (Z4)
      final state = plan.stateAt(elapsedSeconds: 905, ftpW: 200);
      expect(state.blockIndex, 2);
      expect(state.targetWatts, 196);
      expect(state.targetZone, PowerZone.z4);
      expect(state.blockRemainingSeconds, 25);
    });

    test('parses .mrc (% FTP) and .erg (absolute watts)', () {
      const mrc = '''
[COURSE HEADER]
DESCRIPTION = Teste MRC
MINUTES PERCENT
[END COURSE HEADER]
[COURSE DATA]
0.0 50
5.0 50
5.0 95
10.0 95
[END COURSE DATA]
''';
      final mrcPlan = WorkoutParser.parseMrcOrErg(
        mrc,
        isErgAbsoluteWatts: false,
      );
      expect(mrcPlan.blocks, hasLength(2));
      expect(mrcPlan.totalDurationSeconds, 600);
      expect(
        mrcPlan.stateAt(elapsedSeconds: 400, ftpW: 200).targetWatts,
        190,
      );

      const erg = '''
[COURSE HEADER]
MINUTES WATTS
[END COURSE HEADER]
[COURSE DATA]
0.0 140
3.0 140
3.0 230
6.0 230
[END COURSE DATA]
''';
      final ergPlan = WorkoutParser.parseMrcOrErg(
        erg,
        isErgAbsoluteWatts: true,
      );
      expect(ergPlan.sourceFormat, 'ERG');
      expect(
        ergPlan.stateAt(elapsedSeconds: 200, ftpW: 150).targetWatts,
        230,
      );
    });

    test('SampleWorkouts.tirosZ4OitoVezes matches 41 min structure', () {
      final plan = SampleWorkouts.tirosZ4OitoVezes();
      expect(plan.blocks, hasLength(20));
      expect(plan.totalDurationSeconds, 41 * 60);
    });
  });

  group('PerfilStore (SharedPreferences)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists and reloads FTP, weight, age, and max HR', () async {
      final store = PerfilStore();
      addTearDown(store.dispose);
      await store.load();
      expect(store.perfil.ftpW, 200);

      await store.update(
        const Perfil(pesoKg: 72, idade: 34, ftpW: 235, fcMaxCustom: 188),
      );

      final reloaded = PerfilStore();
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.perfil.ftpW, 235);
      expect(reloaded.perfil.pesoKg, 72);
      expect(reloaded.perfil.fcMax, 188);
    });
  });

  testWidgets(
      'Atividades -> Treinos (ERG) runs structured workout with automatic ERG, bias, skip block, and PageView without overflow',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375 * 3, 812 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bleManager = BleManager(enableDesktopAnt: false);
    final historyStore = TreinoHistoryStore();
    final perfilStore = PerfilStore();
    addTearDown(bleManager.dispose);
    addTearDown(historyStore.dispose);
    addTearDown(perfilStore.dispose);

    await tester.pumpWidget(
      QueimaiApp(
        bleManager: bleManager,
        historyStore: historyStore,
        perfilStore: perfilStore,
        initializeBle: false,
      ),
    );
    await tester.pumpAndSettle();

    // Open Atividades -> switch to Treinos (ERG) tab
    await tester.tap(find.text('Atividades (Rotas e Treinos)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Treinos (ERG)'));
    await tester.pumpAndSettle();

    expect(find.text('Tiros Z4 (8× 30s / 1m30s)'), findsOneWidget);

    // Expand workout accordion and start ERG workout
    await tester.tap(find.text('Tiros Z4 (8× 30s / 1m30s)'));
    await tester.pumpAndSettle();

    expect(find.text('Simulador'), findsNothing);
    final startWorkoutBtn = find.text('Iniciar treino');
    await tester.ensureVisible(startWorkoutBtn);
    await tester.pumpAndSettle();
    await tester.tap(startWorkoutBtn);
    await tester.pumpAndSettle();

    // Fullscreen Zwift-style standalone workout view with giant chart & floating controls
    expect(find.text('Tiros Z4 (8× 30s / 1m30s)'), findsOneWidget);
    expect(find.text('KM/H'), findsOneWidget);
    expect(find.text('1/20'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    // Adjust intensity bias +5% and skip block -> ERG updates automatically
    await tester.tap(find.byTooltip('+5%'));
    await tester.pump();
    expect(find.text('105%'), findsOneWidget);

    await tester.tap(find.byTooltip('Pular bloco'));
    await tester.pump();
    expect(find.text('2/20'), findsOneWidget);
    expect(bleManager.ergEnabled, isTrue);

    // Open floating controls menu
    await tester.tap(find.byTooltip('Controles do treino'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar treino'), findsOneWidget);

    bleManager.stopSimulator();
  });
}
