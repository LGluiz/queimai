/// A single telemetry sample captured during a ride.
class Amostra {
  const Amostra({
    required this.tSeg,
    required this.potenciaW,
    required this.cadenciaRpm,
    required this.velocidadeKmh,
    this.fcBpm,
  });

  final int tSeg;
  final int potenciaW;
  final double cadenciaRpm;
  final double velocidadeKmh;
  final int? fcBpm;
}
