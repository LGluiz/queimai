import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:queimai/core/models/treino.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists and exposes the local workout history using SharedPreferences.
class TreinoHistoryStore extends ChangeNotifier {
  static const _storageKey = 'queimai_treinos_v1';

  final List<Treino> _treinos = [];
  bool _loaded = false;

  bool get loaded => _loaded;
  List<Treino> get treinos => List.unmodifiable(_treinos);

  double get totalKcal => _treinos.fold(0, (sum, t) => sum + t.kcal);
  double get totalDistanceKm =>
      _treinos.fold(0, (sum, t) => sum + t.distanciaKm);
  int get totalActiveSeconds =>
      _treinos.fold(0, (sum, t) => sum + t.duracaoAtivaSeg);

  Iterable<Treino> get _recentWeekTreinos {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return _treinos.where((t) => t.fim.isAfter(cutoff));
  }

  int get weeklyActiveSeconds =>
      _recentWeekTreinos.fold(0, (sum, t) => sum + t.duracaoAtivaSeg);
  double get weeklyKcal =>
      _recentWeekTreinos.fold(0.0, (sum, t) => sum + t.kcal);
  double get weeklyDistanceKm =>
      _recentWeekTreinos.fold(0.0, (sum, t) => sum + t.distanciaKm);
  int get weeklyRideCount => _recentWeekTreinos.length;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    _treinos.clear();

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              _treinos.add(Treino.fromJson(item));
            } else if (item is Map) {
              _treinos.add(Treino.fromJson(Map<String, dynamic>.from(item)));
            }
          }
        }
      } catch (_) {
        // Ignore corrupted JSON and start clean rather than crashing.
      }
    }

    _treinos.sort((a, b) => b.fim.compareTo(a.fim));
    _loaded = true;
    notifyListeners();
  }

  Future<void> addTreino(Treino treino) async {
    _treinos.insert(0, treino);
    notifyListeners();
    await _persist();
  }

  Future<void> deleteTreino(String id) async {
    final removed = _treinos.where((t) => t.id == id).toList();
    _treinos.removeWhere((t) => t.id == id);
    notifyListeners();
    await _persist();

    for (final item in removed) {
      final path = item.fitFilePath;
      if (path != null && path.isNotEmpty) {
        try {
          final file = File(path);
          if (file.existsSync()) {
            await file.delete();
          }
        } catch (_) {}
      }
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_treinos.map((t) => t.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }
}
