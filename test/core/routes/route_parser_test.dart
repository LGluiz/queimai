import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/ant/ant_protocol.dart';
import 'package:queimai/core/ble/ble_manager.dart';
import 'package:queimai/core/ble/ftms_control.dart';
import 'package:queimai/core/routes/route_parser.dart';
import 'package:queimai/core/routes/sample_routes.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:queimai/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('RouteParser (.gpx & .fit)', () {
    test('parses GPX XML, computes distance, smoothed grade, and positionAt', () {
      const sampleGpx = '''
<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1">
  <trk>
    <name>Subida Teste</name>
    <trkseg>
      <trkpt lat="-20.9000" lon="-46.9000"><ele>900.0</ele></trkpt>
      <trkpt lat="-20.9010" lon="-46.9000"><ele>904.0</ele></trkpt>
      <trkpt lat="-20.9020" lon="-46.9000"><ele>909.5</ele></trkpt>
      <trkpt lat="-20.9030" lon="-46.9000"><ele>916.0</ele></trkpt>
    </trkseg>
  </trk>
</gpx>
''';

      final track = RouteParser.parseGpx(sampleGpx);

      expect(track.name, 'Subida Teste');
      expect(track.sourceFormat, 'GPX');
      expect(track.hasElevationData, isTrue);
      expect(track.totalDistanceM, greaterThan(300));
      expect(track.elevationGainM, greaterThan(10));
      expect(track.maxGradePercent, greaterThan(3.0));

      final mid = track.positionAt(track.totalDistanceM / 2);
      expect(mid.progress, closeTo(0.5, 0.01));
      expect(mid.finished, isFalse);

      final end = track.positionAt(track.totalDistanceM + 50);
      expect(end.progress, 1.0);
      expect(end.finished, isTrue);
      expect(end.lapNumber, 1);

      // Loop mode wraps back to lap 2 seamlessly
      final lap2 = track.positionAt(track.totalDistanceM + 50, loop: true);
      expect(lap2.lapNumber, 2);
      expect(lap2.finished, isFalse);
      expect(lap2.distanceM, closeTo(50.0, 0.01));
    });

    test(
        'SampleRoutes includes Serra 6 km, Volta do Fórum SSP, Pista Oval 2 km, and Serra Longa 25 km',
        () {
      final routes = SampleRoutes.all();
      expect(routes, hasLength(4));
      expect(routes[0].totalDistanceKm, closeTo(6.0, 0.1));

      final forum = routes[1];
      expect(forum.id, 'volta_forum_ssp');
      expect(forum.name, contains('Volta do Fórum'));
      expect(forum.name, contains('São Sebastião do Paraíso'));
      expect(forum.totalDistanceKm, closeTo(2.56, 0.05));
      expect(forum.hasElevationData, isTrue);
      expect(forum.elevationGainM, closeTo(10.8, 1.5));
      // Verify abrupt GPX spikes (-7.5%..+7.7%) were smoothly filtered out
      expect(forum.maxGradePercent, lessThan(2.0));
      for (final p in forum.points) {
        expect(p.gradePercent.abs(), lessThan(2.0));
      }
      // Verify seamless loop closure for circuit laps
      expect(forum.points.first.lat, forum.points.last.lat);
      expect(forum.points.first.lon, forum.points.last.lon);
      expect(forum.points.first.elevationM, forum.points.last.elevationM);

      expect(routes[2].name, contains('Oval'));
      expect(routes[2].totalDistanceKm, closeTo(2.0, 0.1));
      expect(routes[2].maxGradePercent, 0);
      expect(routes[3].totalDistanceKm, closeTo(25.0, 0.1));
      expect(routes[3].elevationGainM, greaterThan(300));
    });

    test('parses sample Copasa_Placa_Copasa.gpx and .fit when present', () {
      final gpxFile = File('Copasa_Placa_Copasa.gpx');
      if (gpxFile.existsSync()) {
        final track = RouteParser.parseBytes(
          bytes: gpxFile.readAsBytesSync(),
          fileName: 'Copasa_Placa_Copasa.gpx',
        );
        expect(track.name, 'Copasa - Placa - Copasa');
        expect(track.totalDistanceKm, closeTo(38.6, 0.5));
        expect(track.hasElevationData, isTrue);
        expect(track.elevationGainM, greaterThan(500));
        expect(track.points.length, lessThanOrEqualTo(460));
      }

      final fitFile = File('Copasa_Placa_Copasa.fit');
      if (fitFile.existsSync()) {
        final track = RouteParser.parseBytes(
          bytes: fitFile.readAsBytesSync(),
          fileName: 'Copasa_Placa_Copasa.fit',
        );
        expect(track.sourceFormat, 'FIT');
        expect(track.totalDistanceKm, greaterThan(35));
        expect(track.hasElevationData, isFalse);
      }
    });
  });

  group('Slope simulation encoders (BLE FTMS 0x11 & ANT+ FE-C 0x33)', () {
    test('encodes FTMS simulation grade +3.5% and -2.0%', () {
      // +3.50% -> 350 = 0x015E (LE: 0x5E, 0x01)
      final up = FtmsControl.setSimulationParameters(gradePercent: 3.5);
      expect(up[0], 0x11);
      expect(up[3], 0x5E);
      expect(up[4], 0x01);

      // -2.00% -> -200 = 0xFF38 (LE: 0x38, 0xFF)
      final down = FtmsControl.setSimulationParameters(gradePercent: -2.0);
      expect(down[0], 0x11);
      expect(down[3], 0x38);
      expect(down[4], 0xFF);
    });

    test('encodes ANT+ FE-C Page 0x33 Track Resistance +5.0%', () {
      // (+5.0 + 200.0) * 100 = 20500 = 0x5014 (LE: 0x14, 0x50)
      final frame = AntProtocol.buildFecTrackResistance(gradePercent: 5.0);
      final parsed = AntFrameParser().feed(frame).first;
      expect(parsed.msgId, AntProtocol.msgAcknowledgedData);
      expect(parsed.data[1], 0x33);
      expect(parsed.data[6], 0x14);
      expect(parsed.data[7], 0x50);
    });
  });

  testWidgets(
      'Atividades -> Simular rota opens Route Map PageView and swipes to Dados without overflow',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375 * 3, 812 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bleManager = BleManager(enableDesktopAnt: false);
    final historyStore = TreinoHistoryStore();
    addTearDown(bleManager.dispose);
    addTearDown(historyStore.dispose);

    await tester.pumpWidget(
      QueimaiApp(
        bleManager: bleManager,
        historyStore: historyStore,
        initializeBle: false,
      ),
    );
    await tester.pumpAndSettle();

    // Open Atividades screen
    await tester.tap(find.text('Atividades (Rotas e Treinos)'));
    await tester.pumpAndSettle();

    expect(find.text('Atividades'), findsOneWidget);
    expect(find.text('Importar .GPX / .FIT'), findsOneWidget);

    // Expand demo route accordion and launch route
    await tester.tap(find.text('Circuito Serra (6 km)'));
    await tester.pumpAndSettle();

    expect(find.text('Simulador'), findsNothing);
    final simRouteBtn = find.text('Simular rota');
    await tester.ensureVisible(simRouteBtn);
    await tester.pumpAndSettle();
    await tester.tap(simRouteBtn);
    await tester.pumpAndSettle();

    // Route opens directly in fullscreen map + Zwift HUD (starts in full-circuit view)
    expect(find.text('KM/H'), findsOneWidget);
    expect(find.text('RPM'), findsOneWidget);
    expect(find.text('TSS'), findsOneWidget);
    expect(find.text('Altimetria'), findsOneWidget);
    expect(find.text('Mapa escuro'), findsOneWidget);
    expect(find.text('Seguir'), findsOneWidget);

    // Toggle camera mode: Fit Route -> Follow Rider (Seguir -> Circuito) and back
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Circuito'), findsOneWidget);

    await tester.tap(find.text('Circuito'));
    await tester.pumpAndSettle();
    expect(find.text('Seguir'), findsOneWidget);

    // Cycle map style: Mapa escuro -> Ruas OSM -> Traçado -> Mapa escuro
    await tester.tap(find.text('Mapa escuro'));
    await tester.pumpAndSettle();
    expect(find.text('Ruas OSM'), findsOneWidget);

    await tester.tap(find.text('Ruas OSM'));
    await tester.pumpAndSettle();
    expect(find.text('Traçado'), findsOneWidget);

    await tester.tap(find.text('Traçado'));
    await tester.pumpAndSettle();
    expect(find.text('Mapa escuro'), findsOneWidget);

    // Floating controls menu opens Start / Altimetria / Settings cleanly
    await tester.tap(find.byTooltip('Controles do treino'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar treino'), findsOneWidget);

    bleManager.stopSimulator();
  });
}
