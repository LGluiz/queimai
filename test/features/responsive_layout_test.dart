import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/routes/sample_routes.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/core/workouts/sample_workouts.dart';
import 'package:queimai/features/atividades/atividades_screen.dart';
import 'package:queimai/features/inicio/inicio_screen.dart';
import 'package:queimai/features/pedalando/pedalando_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'AtividadesScreen portrait shows all routes immediately and expands inline accordion with settings and dual buttons',
    (tester) async {
      tester.view.physicalSize = const Size(375 * 2, 812 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ble = BleManager();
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

      // All built-in routes must be visible immediately on load
      expect(find.text('Circuito Serra (6 km)'), findsOneWidget);
      expect(find.text('Pista Oval Speed (2 km)'), findsOneWidget);
      expect(find.text('Grande Volta da Serra (25 km)'), findsOneWidget);

      // Tap first route -> accordion opens inline with settings & side-by-side buttons
      await tester.tap(find.text('Circuito Serra (6 km)'));
      await tester.pumpAndSettle();

      expect(find.text('50% Leve'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('100% Real'), findsOneWidget);
      expect(find.text('Circuito (repetir voltas)'), findsOneWidget);
      expect(find.text('Simular rota'), findsOneWidget);
      expect(find.text('Simulador'), findsNothing);

      // Switch to Treinos (ERG) tab -> all workouts visible immediately
      await tester.tap(find.text('Treinos (ERG)'));
      await tester.pumpAndSettle();

      expect(find.text('Tiros Z4 (8× 30s / 1m30s)'), findsOneWidget);
      expect(find.text('Sweet Spot 2× 10 min'), findsOneWidget);
      expect(find.text('Giro Rápido 20 min'), findsOneWidget);

      await tester.tap(find.text('Sweet Spot 2× 10 min'));
      await tester.pumpAndSettle();

      expect(find.text('Iniciar treino'), findsOneWidget);
      expect(find.text('Simulador'), findsNothing);
    },
  );

  testWidgets(
    'AtividadesScreen tablet landscape uses wide master-detail split view without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1180 * 2, 820 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ble = BleManager();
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

      // Master list on left AND preview on right simultaneously (clean store UI, no simulator shortcut)
      expect(find.text('Circuito Serra (6 km)'), findsNWidgets(2));
      expect(find.text('Pista Oval Speed (2 km)'), findsOneWidget);
      expect(find.text('Simular rota'), findsOneWidget);
      expect(find.text('Testar no simulador'), findsNothing);

      // Tapping another route updates the side preview panel
      await tester.tap(find.text('Pista Oval Speed (2 km)'));
      await tester.pumpAndSettle();
      expect(find.text('Pista Oval Speed (2 km)'), findsNWidgets(2));

      // Switch to Treinos (ERG)
      await tester.tap(find.text('Treinos (ERG)'));
      await tester.pumpAndSettle();
      expect(find.text('Iniciar treino (ERG)'), findsOneWidget);
      expect(find.text('Testar no simulador'), findsNothing);
    },
  );

  testWidgets(
    'PedalandoScreen route and workout layouts render cleanly on portrait phone, landscape phone, and landscape tablet',
    (tester) async {
      final sizes = <Size>[
        const Size(375 * 2, 812 * 2), // Phone portrait
        const Size(812 * 2, 375 * 2), // Phone landscape
        const Size(1180 * 2, 820 * 2), // Tablet landscape
      ];

      for (final size in sizes) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 2.0;

        final ble = BleManager();
        final history = TreinoHistoryStore();
        final perfil = PerfilStore();

        // 1. Route simulation mode
        await tester.pumpWidget(
          MaterialApp(
            theme: QueimaiTheme.dark(),
            home: PedalandoScreen(
              key: ValueKey('route_$size'),
              bleManager: ble,
              historyStore: history,
              perfilStore: perfil,
              activeRoute: SampleRoutes.serraDemo(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Circuito Serra (6 km)'), findsOneWidget);
        expect(find.text('Iniciar treino'), findsOneWidget);

        // Landscape/tablet shows side-by-side cockpit (no Mapa/Dados tab switcher needed)
        final isLandscape = size.width > size.height;
        if (isLandscape) {
          expect(find.text('CALORIAS QUEIMADAS'), findsOneWidget);
          expect(find.text('Mapa da rota'), findsNothing);
        } else {
          expect(find.text('Mapa da rota'), findsOneWidget);
          expect(find.text('CADÊNCIA'), findsOneWidget);
        }

        // 2. ERG Workout mode
        await tester.pumpWidget(
          MaterialApp(
            theme: QueimaiTheme.dark(),
            home: PedalandoScreen(
              key: ValueKey('workout_$size'),
              bleManager: ble,
              historyStore: history,
              perfilStore: perfil,
              activeWorkout: SampleWorkouts.tirosZ4OitoVezes(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Tiros Z4 (8× 30s / 1m30s)'), findsOneWidget);
        expect(find.text('Pular bloco'), findsOneWidget);

        // 3. Free ride mode
        await tester.pumpWidget(
          MaterialApp(
            theme: QueimaiTheme.dark(),
            home: PedalandoScreen(
              key: ValueKey('free_$size'),
              bleManager: ble,
              historyStore: history,
              perfilStore: perfil,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Pedalando'), findsOneWidget);
        expect(find.text('POTÊNCIA'), findsOneWidget);
        expect(find.text('CALORIAS QUEIMADAS'), findsOneWidget);

        ble.dispose();
        history.dispose();
        perfil.dispose();
      }

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    },
  );

  testWidgets(
    'InicioScreen Zwift-inspired hub renders cleanly on phone portrait, phone landscape, and tablet landscape',
    (tester) async {
      final sizes = <Size>[
        const Size(375 * 2, 812 * 2),
        const Size(812 * 2, 375 * 2),
        const Size(1180 * 2, 820 * 2),
      ];

      for (final size in sizes) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 2.0;

        final ble = BleManager(enableDesktopAnt: false);
        final history = TreinoHistoryStore();
        final perfil = PerfilStore();

        await tester.pumpWidget(
          MaterialApp(
            theme: QueimaiTheme.dark(),
            home: InicioScreen(
              key: ValueKey('home_$size'),
              bleManager: ble,
              historyStore: history,
              perfilStore: perfil,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Queimai'), findsOneWidget);
        expect(find.text('Pedalar agora'), findsOneWidget);
        expect(find.text('META SEMANAL'), findsOneWidget);
        final forYouFinder = find.text('PARA VOCÊ · PRONTO PARA PEDALAR');
        await tester.scrollUntilVisible(
          forYouFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(forYouFinder, findsOneWidget);
        expect(find.text('Criar treino'), findsWidgets);

        ble.dispose();
        history.dispose();
        perfil.dispose();
      }

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    },
  );
}
