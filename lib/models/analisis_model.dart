import 'dart:convert';

enum NivelRiesgo { seguro, sospechoso, peligroso }

class AnalisisModel {
  final String id;
  final String entradaOriginal;
  final String urlDetectada;
  final int puntajeRiesgo;
  final NivelRiesgo nivel;
  final List<String> motivosIA;
  final DateTime fecha;
  final String tipoEntrada;

  AnalisisModel({
    required this.id,
    required this.entradaOriginal,
    required this.urlDetectada,
    required this.puntajeRiesgo,
    required this.nivel,
    required this.motivosIA,
    required this.fecha,
    required this.tipoEntrada,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'entradaOriginal': entradaOriginal,
      'urlDetectada': urlDetectada,
      'puntajeRiesgo': puntajeRiesgo,
      'nivel': nivel.name,
      'motivosIA': motivosIA,
      'fecha': fecha.toIso8601String(),
      'tipoEntrada': tipoEntrada,
    };
  }

  factory AnalisisModel.fromMap(Map<String, dynamic> map) {
    return AnalisisModel(
      id: map['id'],
      entradaOriginal: map['entradaOriginal'],
      urlDetectada: map['urlDetectada'] ?? '',
      puntajeRiesgo: map['puntajeRiesgo'],
      nivel: NivelRiesgo.values.firstWhere(
        (e) => e.name == map['nivel'],
        orElse: () => NivelRiesgo.sospechoso,
      ),
      motivosIA: List<String>.from(map['motivosIA']),
      fecha: DateTime.parse(map['fecha']),
      tipoEntrada: map['tipoEntrada'] ?? 'URL',
    );
  }

  String toJson() => json.encode(toMap());
  factory AnalisisModel.fromJson(String source) =>
      AnalisisModel.fromMap(json.decode(source));
}
