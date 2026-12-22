import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/models/perfil.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the local cyclist profile (FTP, weight, age, max HR, efficiency)
/// in SharedPreferences so zones and ERG workouts match the rider.
class PerfilStore extends ChangeNotifier {
  static const _storageKey = 'queimai_perfil_v1';

  Perfil _perfil = const Perfil();
  bool _loaded = false;

  Perfil get perfil => _perfil;
  bool get loaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw);
        if (map is Map) {
          _perfil = Perfil(
            pesoKg: (map['pesoKg'] as num?)?.toDouble() ?? 75.0,
            idade: (map['idade'] as num?)?.toInt() ?? 30,
            ftpW: (map['ftpW'] as num?)?.toInt() ?? 200,
            fcMaxCustom: (map['fcMaxCustom'] as num?)?.toInt(),
            eficiencia: (map['eficiencia'] as num?)?.toDouble() ??
                CaloriasCalc.defaultEfficiency,
            metaSemanalMin: (map['metaSemanalMin'] as num?)?.toInt() ?? 180,
          );
        }
      } catch (_) {}
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> update(Perfil next) async {
    _perfil = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode({
        'pesoKg': next.pesoKg,
        'idade': next.idade,
        'ftpW': next.ftpW,
        'fcMaxCustom': next.fcMaxCustom,
        'eficiencia': next.eficiencia,
        'metaSemanalMin': next.metaSemanalMin,
      }),
    );
  }
}
