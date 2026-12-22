import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:queimai/core/models/workout_plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user-created (custom) ERG workouts locally via SharedPreferences.
class WorkoutStore extends ChangeNotifier {
  static const _storageKey = 'queimai_custom_workouts_v1';

  final List<WorkoutPlan> _customWorkouts = [];
  bool _loaded = false;

  bool get loaded => _loaded;
  List<WorkoutPlan> get customWorkouts => List.unmodifiable(_customWorkouts);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    _customWorkouts.clear();

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final plan = WorkoutPlan.fromJson(item);
              if (plan.blocks.isNotEmpty) {
                _customWorkouts.add(plan.copyWith(isCustom: true));
              }
            } else if (item is Map) {
              final plan = WorkoutPlan.fromJson(
                Map<String, dynamic>.from(item),
              );
              if (plan.blocks.isNotEmpty) {
                _customWorkouts.add(plan.copyWith(isCustom: true));
              }
            }
          }
        }
      } catch (_) {
        // Ignore corrupted JSON and start clean.
      }
    }

    _loaded = true;
    notifyListeners();
  }

  /// Creates or updates a custom [WorkoutPlan] and persists it locally.
  Future<void> saveWorkout(WorkoutPlan workout) async {
    final normalized = workout.copyWith(isCustom: true, sourceFormat: 'ZWO');
    final idx = _customWorkouts.indexWhere((w) => w.id == normalized.id);
    if (idx >= 0) {
      _customWorkouts[idx] = normalized;
    } else {
      _customWorkouts.insert(0, normalized);
    }
    notifyListeners();
    await _persist();
  }

  /// Removes a saved custom workout by [id].
  Future<void> deleteWorkout(String id) async {
    _customWorkouts.removeWhere((w) => w.id == id);
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_customWorkouts.map((w) => w.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }
}
