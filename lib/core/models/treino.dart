/// Completed indoor cycling workout persisted locally via SharedPreferences.
class Treino {
  const Treino({
    required this.id,
    required this.inicio,
    required this.fim,
    required this.duracaoAtivaSeg,
    required this.duracaoTotalSeg,
    required this.distanciaKm,
    required this.potenciaMediaW,
    required this.potenciaMaxW,
    required this.cadenciaMediaRpm,
    this.fcMediaBpm,
    this.fcMaxBpm,
    required this.kcal,
    required this.kj,
    this.ergAlvoW,
    this.fitFilePath,
    this.atividadeNome,
  });

  final String id;
  final DateTime inicio;
  final DateTime fim;
  final int duracaoAtivaSeg;
  final int duracaoTotalSeg;
  final double distanciaKm;
  final int potenciaMediaW;
  final int potenciaMaxW;
  final int cadenciaMediaRpm;
  final int? fcMediaBpm;
  final int? fcMaxBpm;
  final double kcal;
  final double kj;
  final int? ergAlvoW;
  final String? fitFilePath;
  final String? atividadeNome;

  Treino copyWith({
    String? fitFilePath,
    String? atividadeNome,
  }) {
    return Treino(
      id: id,
      inicio: inicio,
      fim: fim,
      duracaoAtivaSeg: duracaoAtivaSeg,
      duracaoTotalSeg: duracaoTotalSeg,
      distanciaKm: distanciaKm,
      potenciaMediaW: potenciaMediaW,
      potenciaMaxW: potenciaMaxW,
      cadenciaMediaRpm: cadenciaMediaRpm,
      fcMediaBpm: fcMediaBpm,
      fcMaxBpm: fcMaxBpm,
      kcal: kcal,
      kj: kj,
      ergAlvoW: ergAlvoW,
      fitFilePath: fitFilePath ?? this.fitFilePath,
      atividadeNome: atividadeNome ?? this.atividadeNome,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'inicio': inicio.toIso8601String(),
      'fim': fim.toIso8601String(),
      'duracaoAtivaSeg': duracaoAtivaSeg,
      'duracaoTotalSeg': duracaoTotalSeg,
      'distanciaKm': distanciaKm,
      'potenciaMediaW': potenciaMediaW,
      'potenciaMaxW': potenciaMaxW,
      'cadenciaMediaRpm': cadenciaMediaRpm,
      'fcMediaBpm': fcMediaBpm,
      'fcMaxBpm': fcMaxBpm,
      'kcal': kcal,
      'kj': kj,
      'ergAlvoW': ergAlvoW,
      'fitFilePath': fitFilePath,
      'atividadeNome': atividadeNome,
    };
  }

  factory Treino.fromJson(Map<String, dynamic> json) {
    return Treino(
      id: (json['id'] as String?) ?? '',
      inicio: DateTime.tryParse((json['inicio'] as String?) ?? '') ??
          DateTime.now(),
      fim: DateTime.tryParse((json['fim'] as String?) ?? '') ?? DateTime.now(),
      duracaoAtivaSeg: (json['duracaoAtivaSeg'] as num?)?.toInt() ?? 0,
      duracaoTotalSeg: (json['duracaoTotalSeg'] as num?)?.toInt() ?? 0,
      distanciaKm: (json['distanciaKm'] as num?)?.toDouble() ?? 0,
      potenciaMediaW: (json['potenciaMediaW'] as num?)?.toInt() ?? 0,
      potenciaMaxW: (json['potenciaMaxW'] as num?)?.toInt() ?? 0,
      cadenciaMediaRpm: (json['cadenciaMediaRpm'] as num?)?.toInt() ?? 0,
      fcMediaBpm: (json['fcMediaBpm'] as num?)?.toInt(),
      fcMaxBpm: (json['fcMaxBpm'] as num?)?.toInt(),
      kcal: (json['kcal'] as num?)?.toDouble() ?? 0,
      kj: (json['kj'] as num?)?.toDouble() ?? 0,
      ergAlvoW: (json['ergAlvoW'] as num?)?.toInt(),
      fitFilePath: json['fitFilePath'] as String?,
      atividadeNome: json['atividadeNome'] as String?,
    );
  }

  /// Ready-to-post caption summarizing the most relevant workout stats.
  String buildShareText() {
    final buffer = StringBuffer()
      ..writeln('🔥 Queimai — Treino indoor concluído!')
      ..writeln()
      ..writeln('🔥 ${kcal.round()} kcal queimadas (${kj.toStringAsFixed(0)} kJ)')
      ..writeln('⏱️ Tempo ativo: ${formatDuration(duracaoAtivaSeg)}')
      ..writeln('⚡ Potência: $potenciaMediaW W média · $potenciaMaxW W máx')
      ..writeln('📏 Distância: ${distanciaKm.toStringAsFixed(2)} km');

    if (cadenciaMediaRpm > 0) {
      buffer.writeln('🔄 Cadência média: $cadenciaMediaRpm rpm');
    }
    if (fcMediaBpm != null) {
      final maxPart = fcMaxBpm != null ? ' · $fcMaxBpm bpm máx' : '';
      buffer.writeln('❤️ FC: $fcMediaBpm bpm média$maxPart');
    }

    buffer.write('\n#Queimai #CiclismoIndoor');
    return buffer.toString();
  }

  static String formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String formatDateShort(DateTime date) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final hh = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${date.year} · $hh:$min';
  }
}
