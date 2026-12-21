import 'package:queimai/core/ble/ble_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the last connected FTMS trainer and Heart Rate strap locally
/// so the app can reconnect in seconds on launch.
class BleDeviceStore {
  static const _trainerIdKey = 'queimai_last_trainer_id';
  static const _trainerNameKey = 'queimai_last_trainer_name';
  static const _hrIdKey = 'queimai_last_hr_id';
  static const _hrNameKey = 'queimai_last_hr_name';
  static const _lastUseAntKey = 'queimai_last_use_ant';

  Future<bool> loadLastUseAnt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_lastUseAntKey) ?? false;
  }

  Future<void> saveLastUseAnt(bool useAnt) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lastUseAntKey, useAnt);
  }

  Future<SavedBleDevice?> loadLastTrainer() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_trainerIdKey);
    if (id == null || id.isEmpty) return null;
    final name = prefs.getString(_trainerNameKey) ?? 'Rolo FTMS';
    return SavedBleDevice(id: id, name: name, kind: BleSensorKind.trainer);
  }

  Future<void> saveLastTrainer({required String id, required String name}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_trainerIdKey, id);
    await prefs.setString(_trainerNameKey, name);
  }

  Future<void> clearLastTrainer() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_trainerIdKey);
    await prefs.remove(_trainerNameKey);
  }

  Future<SavedBleDevice?> loadLastHeartRate() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_hrIdKey);
    if (id == null || id.isEmpty) return null;
    final name = prefs.getString(_hrNameKey) ?? 'Cinta Cardíaca';
    return SavedBleDevice(id: id, name: name, kind: BleSensorKind.heartRate);
  }

  Future<void> saveLastHeartRate({
    required String id,
    required String name,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_hrIdKey, id);
    await prefs.setString(_hrNameKey, name);
  }

  Future<void> clearLastHeartRate() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_hrIdKey);
    await prefs.remove(_hrNameKey);
  }
}
