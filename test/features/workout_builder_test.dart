import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:queimai/core/storage/perfil_store.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/core/storage/workout_store.dart';
import 'package:queimai/core/theme/queimai_theme.dart';
import 'package:queimai/core/workouts/workout_encoder.dart';
import 'package:queimai/core/workouts/workout_parser.dart';
import 'package:queimai/features/atividades/atividades_screen.dart';
import 'package:queimai/features/atividades/atividades_view_model.dart';
import 'package:queimai/features/criar_treino/criar_treino_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('WorkoutEncoder (.zwo) & WorkoutStore with cadence targets', () {
    test('round-trips ZWO XML preserving warmup, steady, cadence cues, and tags', () {
      const plan = WorkoutPlan(
        id: 'custom_1',
        name: 'Subida Cadência Alta',
        description: 'Aquecimento + Z4 @ 95 rpm + desaquecimento',
        sourceFormat: 'ZWO',
        tags: ['FTP', 'Intervalado'],
        isCustom: true,
        blocks: [
          WorkoutBlock(
            label: 'Aquecimento',
            durationSeconds: 600,
            startFtpFraction: 0.45,
            endFtpFraction: 0.70,
            targetCadenceRpm: 85,
          ),
          WorkoutBlock(
            label: 'Limiar · Z4',
            durationSeconds: 300,
            startFtpFraction: 0.98,
            targetCadenceRpm: 95,
          ),
          WorkoutBlock(
            label: 'Desaquecimento',
            durationSeconds: 300,
            startFtpFraction: 0.60,
            endFtpFraction: 0.40,
            targetCadenceRpm: 80,
          ),
        ],
      );

      final xml = WorkoutEncoder.toZwo(plan);
      expect(xml, contains('Cadence="85"'));
      expect(xml, contains('Cadence="95"'));
      expect(xml, contains('Cadence="80"'));
      expect(xml, contains('<Warmup '));
      expect(xml, contains('<SteadyState '));
      expect(xml, contains('<Cooldown '));
      expect(xml, contains('<tag name="FTP"/>'));

      final reparsed = WorkoutParser.parseZwo(xml);
      expect(reparsed.name, 'Subida Cadência Alta');
      expect(reparsed.blocks, hasLength(3));
      expect(reparsed.blocks[0].targetCadenceRpm, 85);
      expect(reparsed.blocks[1].targetCadenceRpm, 95);
      expect(reparsed.blocks[2].targetCadenceRpm, 80);
      expect(reparsed.tags, containsAll(['FTP', 'Intervalado']));
    });

    test('WorkoutStore persists and reloads custom workouts via SharedPreferences', () async {
      final store = WorkoutStore();
      addTearDown(store.dispose);
      await store.load();
      expect(store.customWorkouts, isEmpty);

      const custom = WorkoutPlan(
        id: 'my_wkt_1',
        name: 'Meu Z3 Cadência 90',
        description: 'Teste persistência',
        sourceFormat: 'ZWO',
        isCustom: true,
        blocks: [
          WorkoutBlock(
            label: 'Tempo · Z3',
            durationSeconds: 600,
            startFtpFraction: 0.84,
            targetCadenceRpm: 90,
          ),
        ],
      );
      await store.saveWorkout(custom);
      expect(store.customWorkouts, hasLength(1));

      final reloaded = WorkoutStore();
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.customWorkouts, hasLength(1));
      expect(reloaded.customWorkouts.first.name, 'Meu Z3 Cadência 90');
      expect(reloaded.customWorkouts.first.blocks.first.targetCadenceRpm, 90);

      await reloaded.deleteWorkout('my_wkt_1');
      expect(reloaded.customWorkouts, isEmpty);
    });
  });

  testWidgets(
    'Atividades -> Criar treino builds Z1-Z6 + cadence workout, saves permanently, and shows live cadence target in PedalandoScreen',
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
            initialTab: AtividadesTab.treinos,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Criar Treino screen
      await tester.tap(find.text('Criar treino'));
      await tester.pumpAndSettle();

      expect(find.text('Criar Treino'), findsOneWidget);
      expect(find.text('Toque ou arraste blocos Z1–Z6 aqui para montar seu treino'), findsOneWidget);

      // Edit workout name
      await tester.enterText(find.byType(TextField).first, 'Força Z4 Cadência');
      await tester.pumpAndSettle();

      // Tap Z2 and Z4 blocks from palette
      await tester.tap(find.text('Z2').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Z4').last);
      await tester.pumpAndSettle();

      // Tap directly on the timer badge (05:00) -> opens native Cupertino duration dialog
      final timerBadge = find.text('05:00').last;
      await tester.ensureVisible(timerBadge);
      await tester.pumpAndSettle();
      await tester.tap(timerBadge);
      await tester.pumpAndSettle();

      expect(find.text('Mínimo: 00:15 (15 segundos)'), findsOneWidget);
      await tester.tap(find.text('00:15'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();

      expect(find.text('00:15'), findsWidgets);

      // Set cadence target on selected Z4 block
      final defineRpmBtn = find.text('Definir RPM');
      await tester.ensureVisible(defineRpmBtn);
      await tester.pumpAndSettle();
      await tester.tap(defineRpmBtn);
      await tester.pumpAndSettle();

      expect(find.text('90 rpm'), findsWidgets);

      // Toggle WATTS <-> % FTP display
      await tester.tap(find.text('WATTS'));
      await tester.pumpAndSettle();
      expect(find.text('% FTP'), findsOneWidget);

      // Save workout -> returns to AtividadesScreen with new workout saved & expanded
      await tester.tap(find.text('Salvar').first);
      await tester.pumpAndSettle();

      expect(find.text('Força Z4 Cadência'), findsOneWidget);
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Exportar .ZWO'), findsOneWidget);

      // Start new custom workout -> verify cadence target chip displays on block 2
      final startBtn = find.text('Iniciar treino');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      expect(find.text('Força Z4 Cadência'), findsOneWidget);
      // Skip block 1 (Z2) -> block 2 (Z4) has 90 rpm target!
      await tester.tap(find.byTooltip('Pular bloco'));
      await tester.pumpAndSettle();

      expect(find.textContaining('90 rpm'), findsOneWidget);
      ble.stopSimulator();
    },
  );

  testWidgets(
    'CriarTreinoScreen renders cleanly in tablet landscape (Zwift right-rail layout) without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1180 * 2, 820 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final perfil = PerfilStore();
      addTearDown(perfil.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: QueimaiTheme.dark(),
          home: CriarTreinoScreen(perfilStore: perfil),
        ),
      );
      await tester.pumpAndSettle();

      // Add Warmup & Intervals from right vertical rail
      await tester.tap(find.text('Aquec.'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Interv.'));
      await tester.pumpAndSettle();

      expect(find.text('Salvar treino'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline_rounded), findsWidgets);
    },
  );
}
