/// A single 1 Hz telemetry sample captured during a ride for `.FIT` export.
class Amostra {
  const Amostra({
    required this.timestamp,
    required this.tSeg,
    required this.potenciaW,
    required this.cadenciaRpm,
    required this.velocidadeKmh,
    required this.distanciaM,
    this.fcBpm,
    this.lat,
    this.lon,
    this.altitudeM,
  });

  final DateTime timestamp;
  final int tSeg;
  final int potenciaW;
  final double cadenciaRpm;
  final double velocidadeKmh;
  final double distanciaM;
  final int? fcBpm;
  final double? lat;
  final double? lon;
  final double? altitudeM;
}
