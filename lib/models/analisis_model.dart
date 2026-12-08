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
  final String categoria;
  final List<String> recomendaciones;

  AnalisisModel({
    required this.id,
    required this.entradaOriginal,
    required this.urlDetectada,
    required this.puntajeRiesgo,
    required this.nivel,
    required this.motivosIA,
    required this.fecha,
    required this.tipoEntrada,
    this.categoria = 'Sin clasificar',
    this.recomendaciones = const [],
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
      'categoria': categoria,
      'recomendaciones': recomendaciones,
    };
  }

  static NivelRiesgo _nivelDe(dynamic v) => NivelRiesgo.values.firstWhere(
        (e) => e.name == v,
        orElse: () => NivelRiesgo.sospechoso,
      );

  factory AnalisisModel.fromMap(Map<String, dynamic> map) {
    return AnalisisModel(
      id: map['id'].toString(),
      entradaOriginal: map['entradaOriginal']?.toString() ?? '',
      urlDetectada: map['urlDetectada']?.toString() ?? '',
      puntajeRiesgo: (map['puntajeRiesgo'] as num?)?.toInt() ?? 0,
      nivel: _nivelDe(map['nivel']),
      motivosIA: List<String>.from(map['motivosIA'] ?? const []),
      fecha: DateTime.tryParse(map['fecha']?.toString() ?? '') ?? DateTime.now(),
      tipoEntrada: map['tipoEntrada']?.toString() ?? 'URL',
      categoria: map['categoria']?.toString() ?? 'Sin clasificar',
      recomendaciones: List<String>.from(map['recomendaciones'] ?? const []),
    );
  }

  /// Registro que llega desde el servicio nativo de notificaciones (Kotlin).
  factory AnalisisModel.fromNative(Map<String, dynamic> map) {
    final ms = (map['fechaMs'] as num?)?.toInt();
    return AnalisisModel(
      id: map['id'].toString(),
      entradaOriginal: map['entradaOriginal']?.toString() ?? '',
      urlDetectada: map['urlDetectada']?.toString() ?? '',
      puntajeRiesgo: (map['puntajeRiesgo'] as num?)?.toInt() ?? 0,
      nivel: _nivelDe(map['nivel']),
      motivosIA: List<String>.from(map['motivosIA'] ?? const []),
      fecha: ms != null ? DateTime.fromMillisecondsSinceEpoch(ms) : DateTime.now(),
      tipoEntrada: map['tipoEntrada']?.toString() ?? 'Notificación',
      categoria: map['categoria']?.toString() ?? 'Sin clasificar',
      recomendaciones: List<String>.from(map['recomendaciones'] ?? const []),
    );
  }

  String toJson() => json.encode(toMap());
  factory AnalisisModel.fromJson(String source) =>
      AnalisisModel.fromMap(json.decode(source));
}