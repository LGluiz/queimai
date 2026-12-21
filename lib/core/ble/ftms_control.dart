import 'dart:typed_data';

/// Result codes returned by FTMS Fitness Machine Control Point (0x2AD9)
/// response indications (`0x80 <opCode> <resultCode>`).
enum FtmsControlResult {
  success(0x01, 'OK'),
  opCodeNotSupported(0x02, 'Comando não suportado pelo rolo'),
  invalidParameter(0x03, 'Parâmetro inválido'),
  operationFailed(0x04, 'Operação falhou no rolo'),
  controlNotPermitted(0x05, 'Controle não permitido pelo rolo'),
  unknown(0xFF, 'Resposta desconhecida');

  const FtmsControlResult(this.code, this.message);

  final int code;
  final String message;

  static FtmsControlResult fromCode(int code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return FtmsControlResult.unknown;
  }
}

/// Parsed FTMS Control Point response (`0x80`).
class FtmsControlResponse {
  const FtmsControlResponse({
    required this.requestOpCode,
    required this.result,
  });

  final int requestOpCode;
  final FtmsControlResult result;

  bool get isSuccess => result == FtmsControlResult.success;
}

/// Pure-Dart encoder/decoder for Bluetooth SIG FTMS Control Point (0x2AD9).
///
/// Supported opcodes for ERG mode:
/// - `0x00`: Request Control (must be sent first)
/// - `0x01`: Reset (releases ERG / target mode)
/// - `0x05`: Set Target Power (`sint16` LE in watts)
/// - `0x07`: Start or Resume
/// - `0x08`: Stop or Pause
abstract final class FtmsControl {
  static const int opRequestControl = 0x00;
  static const int opReset = 0x01;
  static const int opSetTargetResistance = 0x04;
  static const int opSetTargetPower = 0x05;
  static const int opStartOrResume = 0x07;
  static const int opStopOrPause = 0x08;
  static const int opSetIndoorBikeSimulation = 0x11;
  static const int opResponseCode = 0x80;

  static const int minTargetPowerW = 40;
  static const int maxTargetPowerW = 1000;

  /// `0x00` — Request control of the fitness machine.
  static Uint8List requestControl() => Uint8List.fromList([opRequestControl]);

  /// `0x01` — Reset target settings / release ERG mode.
  static Uint8List reset() => Uint8List.fromList([opReset]);

  /// `0x07` — Start or resume workout control on the trainer.
  static Uint8List startOrResume() => Uint8List.fromList([opStartOrResume]);

  /// `0x05` — Set Target Power (ERG mode) in Watts (`sint16` little-endian).
  static Uint8List setTargetPower(int targetWatts) {
    final clamped = targetWatts.clamp(minTargetPowerW, maxTargetPowerW);
    final buffer = Uint8List(3);
    final data = ByteData.sublistView(buffer);
    data.setUint8(0, opSetTargetPower);
    data.setInt16(1, clamped, Endian.little);
    return buffer;
  }

  /// `0x11` — Set Indoor Bike Simulation Parameters (grade %, wind, Crr, Cw).
  ///
  /// Grade resolution is 0.01% (`sint16` LE), e.g. `+3.5%` -> `350`.
  static Uint8List setSimulationParameters({
    required double gradePercent,
    double windSpeedMs = 0.0,
    double crr = 0.004,
    double cw = 0.51,
  }) {
    final buffer = Uint8List(7);
    final data = ByteData.sublistView(buffer);
    final windRaw = (windSpeedMs * 1000.0).round().clamp(-32768, 32767);
    final gradeRaw =
        (gradePercent.clamp(-20.0, 25.0) * 100.0).round().clamp(-32768, 32767);
    final crrRaw = (crr * 10000.0).round().clamp(0, 255);
    final cwRaw = (cw * 100.0).round().clamp(0, 255);

    data.setUint8(0, opSetIndoorBikeSimulation);
    data.setInt16(1, windRaw, Endian.little);
    data.setInt16(3, gradeRaw, Endian.little);
    data.setUint8(5, crrRaw);
    data.setUint8(6, cwRaw);
    return buffer;
  }

  /// Parses an indication payload from `0x2AD9`.
  ///
  /// Returns `null` if the packet is not a valid `0x80` response.
  static FtmsControlResponse? parseResponse(List<int> rawBytes) {
    if (rawBytes.length < 3 || rawBytes[0] != opResponseCode) {
      return null;
    }
    return FtmsControlResponse(
      requestOpCode: rawBytes[1],
      result: FtmsControlResult.fromCode(rawBytes[2]),
    );
  }
}
