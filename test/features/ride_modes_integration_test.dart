import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/models/perfil.dart';
import 'package:queimai/core/models/route_track.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/routes/sample_routes.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/core/workouts/sample_workouts.dart';
import 'package:queimai/features/atividades/atividades_screen.dart';
import 'package:queimai/features/pedalando/pedalando_screen.dart';
import 'package:queimai/features/pedalando/pedalando_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

RouteTrack _constantGradeRoute({
  required String id,
  required String name,
  required double gradePercent,
}) {
  const totalDistM = 10000.0;
  const steps = 100;
  final points = <RoutePoint>[];
  var ele = 1000.0;
  for (var i = 0; i <= steps; i++) {
    final distM = (i / steps) * totalDistM;
    if (i > 0) {
      ele += (totalDistM / steps) * (gradePercent / 100.0);
    }
    points.add(
      RoutePoint(
        lat: -20.9 - (i * 0.0008),
        lon: -46.9,
        elevationM: ele,
        distanceM: distM,
        gradePercent: gradePercent,
      ),
    );
  }
  return RouteTrack(
    id: id,
    name: name,
    sourceFormat: 'TEST',
    points: points,
    totalDistanceM: totalDistM,
    elevationGainM: gradePercent > 0 ? totalDistM * gradePercent / 100.0 : 0.0,
    minElevationM: ele < 1000.0 ? ele : 1000.0,
    maxElevationM: ele > 1000.0 ? ele : 1000.0,
    maxGradePercent: gradePercent > 0 ? gradePercent : 0.0,
    hasElevationData: true,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Route + ERG conflict-free state machine & realistic slope physics', () {
    test('enabling ERG on an active route never gets overwritten by elevation ticks', () async {
      final ble = BleManager(enableDesktopAnt: false);
      ble.startSimulator(basePowerW: 200);
      addTearDown(ble.dispose);

      final vm = PedalandoViewModel(
        bleManager: ble,
        perfil: const Perfil(pesoKg: 75, ftpW: 220),
        activeRoute: SampleRoutes.serraDemo(),
        enableWakelock: false,
      );
      addTearDown(vm.dispose);

      vm.startOrResume();
      expect(vm.controlMode, RideControlMode.routeSimulation);
      expect(ble.controlMode, TrainerControlMode.simulation);

      // Switch to manual ERG mid-ride (e.g. from map control bar)
      vm.setManualErgTargetPower(250);
      vm.setRideControlMode(RideControlMode.ergManual);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(vm.controlMode, RideControlMode.ergManual);
      expect(ble.controlMode, TrainerControlMode.erg);
      expect(ble.ergEnabled, isTrue);
      expect(ble.ergTargetPowerW, 250);

      // Let 2+ ticks run -> route must NEVER kill ERG or send SIM grade!
      await Future<void>.delayed(const Duration(milliseconds: 2200));
      expect(vm.controlMode, RideControlMode.ergManual);
      expect(ble.controlMode, TrainerControlMode.erg);
      expect(ble.ergEnabled, isTrue);
      expect(ble.gradeSimActive, isFalse);

      // Switch back to Altimetria (SIM) -> cleanly disengages ERG
      vm.setRideControlMode(RideControlMode.routeSimulation);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(vm.controlMode, RideControlMode.routeSimulation);
      expect(ble.controlMode, TrainerControlMode.simulation);
      expect(ble.ergEnabled, isFalse);

      // Simulate user enabling ERG externally via ConectarScreen -> VM adopts it cleanly
      await ble.setErgEnabled(true);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(vm.controlMode, RideControlMode.ergManual);
      expect(ble.ergEnabled, isTrue);

      ble.stopSimulator();
    });

    test('in ERG mode at 250 W, climbing (+6%) is slow and descending (-5%) is fast', () async {
      final bleClimb = BleManager(enableDesktopAnt: false);
      bleClimb.startSimulator(basePowerW: 250);
      final climbVm = PedalandoViewModel(
        bleManager: bleClimb,
        perfil: const Perfil(pesoKg: 75),
        activeRoute: _constantGradeRoute(
          id: 'climb6',
          name: 'Subida +6%',
          gradePercent: 6.0,
        ),
        initialControlMode: RideControlMode.ergManual,
        initialManualErgWatts: 250,
        enableWakelock: false,
      );
      addTearDown(() {
        climbVm.dispose();
        bleClimb.dispose();
      });

      final bleDescent = BleManager(enableDesktopAnt: false);
      bleDescent.startSimulator(basePowerW: 250);
      final descentVm = PedalandoViewModel(
        bleManager: bleDescent,
        perfil: const Perfil(pesoKg: 75),
        activeRoute: _constantGradeRoute(
          id: 'descent5',
          name: 'Descida -5%',
          gradePercent: -5.0,
        ),
        initialControlMode: RideControlMode.ergManual,
        initialManualErgWatts: 250,
        enableWakelock: false,
      );
      addTearDown(() {
        descentVm.dispose();
        bleDescent.dispose();
      });

      climbVm.startOrResume();
      descentVm.startOrResume();

      // Wait ~4 seconds of physics acceleration
      await Future<void>.delayed(const Duration(milliseconds: 4200));

      // Both are riding at ~250 W in ERG mode, yet descent accelerates MUCH faster than +6% climb!
      expect(climbVm.bleManager.ergEnabled, isTrue);
      expect(descentVm.bleManager.ergEnabled, isTrue);
      expect(climbVm.currentSpeedKmh, greaterThan(8.0));
      expect(climbVm.currentSpeedKmh, lessThan(18.0));
      expect(descentVm.currentSpeedKmh, greaterThan(climbVm.currentSpeedKmh + 6.0));
      expect(descentVm.distanceKm, greaterThan(climbVm.distanceKm));

      bleClimb.stopSimulator();
      bleDescent.stopSimulator();
    });

    test('finishing a structured workout automatically switches to free mode and releases ERG', () async {
      final ble = BleManager(enableDesktopAnt: false);
      ble.startSimulator(basePowerW: 200);
      addTearDown(ble.dispose);

      const shortWorkout = WorkoutPlan(
        id: 'short_test',
        name: 'Treino Curto',
        description: 'Teste de finalização',
        sourceFormat: 'TEST',
        blocks: [
          WorkoutBlock(
            label: 'Bloco 1',
            durationSeconds: 2,
            startFtpFraction: 0.9,
          ),
        ],
      );

      final vm = PedalandoViewModel(
        bleManager: ble,
        perfil: const Perfil(pesoKg: 75, ftpW: 200),
        activeRoute: SampleRoutes.serraDemo(),
        activeWorkout: shortWorkout,
        enableWakelock: false,
      );
      addTearDown(vm.dispose);

      vm.startOrResume();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(vm.controlMode, RideControlMode.ergWorkout);
      expect(ble.ergEnabled, isTrue);

      // Wait for the 2-second workout to finish naturally while pedaling
      await Future<void>.delayed(const Duration(milliseconds: 2400));

      expect(vm.workoutProgress?.finished, isTrue);
      expect(vm.controlMode, RideControlMode.free);
      expect(ble.ergEnabled, isFalse);
      expect(ble.controlMode, TrainerControlMode.none);
      expect(vm.sessionState, RideSessionState.riding);

      // Re-selecting ergWorkout after completion must not re-lock ERG
      vm.setRideControlMode(RideControlMode.ergWorkout);
      expect(vm.controlMode, RideControlMode.free);
      expect(ble.ergEnabled, isFalse);

      ble.stopSimulator();
    });
  });

  testWidgets(
    'AtividadesScreen allows pairing Route + ERG Workout and PedalandoScreen renders combined cockpit cleanly in portrait & tablet landscape',
    (tester) async {
      tester.view.physicalSize = const Size(375 * 2, 812 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ble = BleManager(enableDesktopAnt: false);
      final history = TreinoHistoryStore();
      final perfil = PerfilStore();
      addTearDown(ble.dispose);
      addTearDown(history.dispose);
      addTearDown(perfil.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: QueimaiTheme.dark(),
          home: AtividadesScreen(
            bleManager: ble,
            historyStore: history,
            perfilStore: perfil,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Serra route accordion -> switch trainer control to Treino ERG -> launch in Simulator
      await tester.tap(find.text('Circuito Serra (6 km)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Treino ERG'));
      await tester.pumpAndSettle();
      expect(find.text('Rota + Treino'), findsOneWidget);

      final startBtn = find.text('Rota + Treino');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      // On-demand workout picker dialog appears with visual previews!
      expect(find.text('Escolher treino ERG'), findsOneWidget);
      await tester.tap(find.text('Tiros Z4 (8× 30s / 1m30s)'));
      await tester.pumpAndSettle();

      // Portrait combined mode shows 3-tab switcher: Mapa | Treino | Dados + mini ERG strip
      expect(find.text('Mapa'), findsOneWidget);
      expect(find.text('Treino'), findsOneWidget);
      expect(find.text('Dados'), findsOneWidget);
      expect(find.text('Bloco 1/20'), findsOneWidget);

      ble.stopSimulator();

      // Also verify combined cockpit on landscape phone & tablet landscape with zero overflow
      for (final size in const [
        Size(812 * 2, 375 * 2),
        Size(1180 * 2, 820 * 2),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            theme: QueimaiTheme.dark(),
            home: PedalandoScreen(
              key: ValueKey('combined_$size'),
              bleManager: ble,
              historyStore: history,
              perfilStore: perfil,
              activeRoute: SampleRoutes.serraDemo(),
              activeWorkout: SampleWorkouts.tirosZ4OitoVezes(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Treino ERG'), findsOneWidget);
        expect(find.text('Altimetria'), findsOneWidget);
        expect(find.text('Pular bloco'), findsOneWidget);
        expect(find.text('CALORIAS QUEIMADAS'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'Launching Route with ERG Fixo and navigating back never throws widget-tree-locked FlutterError',
    (tester) async {
      tester.view.physicalSize = const Size(375 * 2, 812 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ble = BleManager(enableDesktopAnt: false);
      final history = TreinoHistoryStore();
      final perfil = PerfilStore();
      addTearDown(ble.dispose);
      addTearDown(history.dispose);
      addTearDown(perfil.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: QueimaiTheme.dark(),
          home: AtividadesScreen(
            bleManager: ble,
            historyStore: history,
            perfilStore: perfil,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Circuito Serra (6 km)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ERG Fixo'));
      await tester.pumpAndSettle();

      final ergRideBtn = find.text('Pedalar (180 W)');
      await tester.ensureVisible(ergRideBtn);
      await tester.pumpAndSettle();
      await tester.tap(ergRideBtn);
      await tester.pumpAndSettle();

      expect(ble.ergEnabled, isTrue);
      expect(ble.ergTargetPowerW, 180);

      // Navigate back -> PedalandoScreen.dispose() releases ERG cleanly without tree-locked exception
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(ble.ergEnabled, isFalse);
    },
  );

  testWidgets(
    'Fullscreen expanded map displays Zwift-style HUD (left stages, center telemetry + load bar, top-right mini-card, left floating menu) without overflow',
    (tester) async {
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ble = BleManager(enableDesktopAnt: false);
      final history = TreinoHistoryStore();
      final perfil = PerfilStore();
      addTearDown(ble.dispose);
      addTearDown(history.dispose);
      addTearDown(perfil.dispose);

      // 1. Route-only mode in portrait & landscape
      for (final size in const [
        Size(390 * 2, 844 * 2),
        Size(844 * 2, 390 * 2),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            theme: QueimaiTheme.dark(),
            home: PedalandoScreen(
              key: ValueKey('route_fs_$size'),
              bleManager: ble,
              historyStore: history,
              perfilStore: perfil,
              activeRoute: SampleRoutes.serraDemo(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Expandir mapa'));
        await tester.pumpAndSettle();

        expect(find.byTooltip('Recolher mapa'), findsOneWidget);
        expect(find.text('KM/H'), findsOneWidget);
        expect(find.text('KM'), findsOneWidget);
        expect(find.text('ET'), findsOneWidget);
        expect(find.text('0 kcal'), findsOneWidget);
        expect(find.text('Volta 1'), findsOneWidget);
        expect(find.text('0 m'), findsOneWidget);
        // Free-ride Zwift power card on the left (RPM, BPM, AVG, TSS)
        expect(find.text('RPM'), findsOneWidget);
        expect(find.text('BPM'), findsOneWidget);
        expect(find.text('AVG'), findsOneWidget);
        expect(find.text('TSS'), findsOneWidget);

        // Open bottom-left floating controls menu
        await tester.tap(find.byTooltip('Controles do treino'));
        await tester.pumpAndSettle();
        expect(find.text('Iniciar treino'), findsOneWidget);
        expect(find.text('Altimetria'), findsWidgets);
        expect(find.text('Sensores e ajustes'), findsOneWidget);

        await tester.tap(find.byTooltip('Recolher mapa'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Expandir mapa'), findsOneWidget);
      }

      // 2. Combined Route + Workout mode in portrait, short landscape & tablet/desktop
      for (final size in const [
        Size(390 * 2, 844 * 2),
        Size(844 * 2, 390 * 2),
        Size(1180 * 2, 820 * 2),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            theme: QueimaiTheme.dark(),
            home: PedalandoScreen(
              key: ValueKey('combined_fs_$size'),
              bleManager: ble,
              historyStore: history,
              perfilStore: perfil,
              activeRoute: SampleRoutes.serraDemo(),
              activeWorkout: SampleWorkouts.tirosZ4OitoVezes(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Expandir mapa'));
        await tester.pumpAndSettle();

        expect(find.byTooltip('Recolher mapa'), findsOneWidget);
        expect(find.text('KM/H'), findsOneWidget);
        expect(find.text('0 kcal'), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
        expect(find.text('1/20'), findsOneWidget);
        expect(find.byTooltip('Pular bloco'), findsOneWidget);
        expect(find.text('Treino'), findsOneWidget);

        // Open bottom-left floating controls menu
        await tester.tap(find.byTooltip('Controles do treino'));
        await tester.pumpAndSettle();
        expect(find.text('Iniciar treino'), findsOneWidget);
        expect(find.text('Treino ERG'), findsOneWidget);
        expect(find.text('Altimetria'), findsWidgets);

        await tester.tap(find.byTooltip('Recolher mapa'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Expandir mapa'), findsOneWidget);
      }
    },
  );
}
