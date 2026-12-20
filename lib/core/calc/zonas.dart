/// Power training zones based on Functional Threshold Power (FTP).
enum PowerZone {
  z1(1, 'Z1', 'Recuperação'),
  z2(2, 'Z2', 'Resistência'),
  z3(3, 'Z3', 'Tempo'),
  z4(4, 'Z4', 'Limiar'),
  z5(5, 'Z5', 'VO2 máx'),
  z6(6, 'Z6', 'Anaeróbica');

  const PowerZone(this.number, this.code, this.label);

  final int number;
  final String code;
  final String label;
}

/// Heart rate training zones based on maximum heart rate (FC máxima).
enum HeartRateZone {
  z1(1, 'Z1', 'Leve'),
  z2(2, 'Z2', 'Aeróbica'),
  z3(3, 'Z3', 'Ritmo'),
  z4(4, 'Z4', 'Limiar'),
  z5(5, 'Z5', 'Máxima');

  const HeartRateZone(this.number, this.code, this.label);

  final int number;
  final String code;
  final String label;
}

/// Calculates cycling power zones and heart rate zones.
abstract final class ZonasCalc {
  /// Returns the [PowerZone] for [powerW] relative to [ftpW], or `null` when
  /// [powerW] <= 0 or [ftpW] <= 0.
  static PowerZone? powerZone({required int powerW, required int ftpW}) {
    if (powerW <= 0 || ftpW <= 0) {
      return null;
    }
    final pct = (powerW / ftpW) * 100.0;
    if (pct < 56.0) return PowerZone.z1;
    if (pct <= 75.0) return PowerZone.z2;
    if (pct <= 90.0) return PowerZone.z3;
    if (pct <= 105.0) return PowerZone.z4;
    if (pct <= 120.0) return PowerZone.z5;
    return PowerZone.z6;
  }

  /// Returns the [HeartRateZone] for [bpm] relative to [maxHr], or `null` when
  /// [bpm] <= 0 or [maxHr] <= 0.
  static HeartRateZone? heartRateZone({required int bpm, required int maxHr}) {
    if (bpm <= 0 || maxHr <= 0) {
      return null;
    }
    final pct = (bpm / maxHr) * 100.0;
    if (pct < 60.0) return HeartRateZone.z1;
    if (pct < 70.0) return HeartRateZone.z2;
    if (pct < 80.0) return HeartRateZone.z3;
    if (pct < 90.0) return HeartRateZone.z4;
    return HeartRateZone.z5;
  }

  /// Estimates max heart rate using `220 - idade`.
  static int estimateMaxHr(int idade) {
    return (220 - idade).clamp(120, 220);
  }
}
