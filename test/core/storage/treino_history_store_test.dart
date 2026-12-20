import 'package:flutter_test/flutter_test.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:queimai/core/storage/treino_history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Treino & TreinoHistoryStore (SharedPreferences)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists workouts locally and reloads them across instances',
        () async {
      final store = TreinoHistoryStore();
      addTearDown(store.dispose);
      await store.load();
      expect(store.treinos, isEmpty);

      final treino = Treino(
        id: 't1',
        inicio: DateTime(2026, 12, 20, 18, 0),
        fim: DateTime(2026, 12, 20, 18, 30),
        duracaoAtivaSeg: 1800,
        duracaoTotalSeg: 1820,
        distanciaKm: 16.45,
        potenciaMediaW: 185,
        potenciaMaxW: 310,
        cadenciaMediaRpm: 88,
        fcMediaBpm: 146,
        fcMaxBpm: 168,
        kcal: 333.0,
        kj: 333.0,
        ergAlvoW: 185,
      );

      await store.addTreino(treino);
      expect(store.treinos, hasLength(1));
      expect(store.totalKcal, closeTo(333.0, 0.01));

      // Reload from SharedPreferences into a fresh store instance.
      final reloaded = TreinoHistoryStore();
      addTearDown(reloaded.dispose);
      await reloaded.load();

      expect(reloaded.treinos, hasLength(1));
      final saved = reloaded.treinos.first;
      expect(saved.id, 't1');
      expect(saved.potenciaMediaW, 185);
      expect(saved.potenciaMaxW, 310);
      expect(saved.cadenciaMediaRpm, 88);
      expect(saved.fcMediaBpm, 146);
      expect(saved.fcMaxBpm, 168);
      expect(saved.ergAlvoW, 185);
      expect(saved.distanciaKm, closeTo(16.45, 0.001));

      final shareText = saved.buildShareText();
      expect(shareText, contains('333 kcal'));
      expect(shareText, contains('185 W média'));
      expect(shareText, contains('16.45 km'));

      await reloaded.deleteTreino('t1');
      expect(reloaded.treinos, isEmpty);
    });
  });
}
