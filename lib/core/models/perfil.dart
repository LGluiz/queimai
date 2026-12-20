import 'package:queimai/core/calc/calorias.dart';
import 'package:queimai/core/calc/zonas.dart';

/// Local cyclist profile used for power/HR zones and calorie efficiency.
class Perfil {
  const Perfil({
    this.pesoKg = 75.0,
    this.idade = 30,
    this.ftpW = 200,
    this.fcMaxCustom,
    this.eficiencia = CaloriasCalc.defaultEfficiency,
  });

  final double pesoKg;
  final int idade;
  final int ftpW;
  final int? fcMaxCustom;
  final double eficiencia;

  int get fcMax => fcMaxCustom ?? ZonasCalc.estimateMaxHr(idade);

  Perfil copyWith({
    double? pesoKg,
    int? idade,
    int? ftpW,
    int? fcMaxCustom,
    double? eficiencia,
  }) {
    return Perfil(
      pesoKg: pesoKg ?? this.pesoKg,
      idade: idade ?? this.idade,
      ftpW: ftpW ?? this.ftpW,
      fcMaxCustom: fcMaxCustom ?? this.fcMaxCustom,
      eficiencia: eficiencia ?? this.eficiencia,
    );
  }
}
