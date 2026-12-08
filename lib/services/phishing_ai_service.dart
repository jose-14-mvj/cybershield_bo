import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/analisis_model.dart';

class PhishingAIService {
  List<String> _dominiosConfiables = [];
  Map<String, dynamic> _modeloData = {};
  bool _cargado = false;

  Future<void> inicializarModelo() async {
    if (_cargado) return;
    final txt = await rootBundle.loadString('assets/dominios_confiables.txt');
    _dominiosConfiables = txt
        .split('\n')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();

    final jsonStr = await rootBundle.loadString('assets/modelo_phishing.json');
    _modeloData = json.decode(jsonStr);
    _cargado = true;
  }

  Future<AnalisisModel> analizarEntrada(String texto, String tipo) async {
    await inicializarModelo();

    final entradaLimpia = texto.trim();
    final textoLower = entradaLimpia.toLowerCase();
    int score = 0;
    List<String> motivos = [];

    final regexUrl = RegExp(
      r'((https?:\/\/)|(www\.))[^\s]+|([a-zA-Z0-9-]+\.(com|bo|net|org|xyz|info|site|online|tk|ly|gob\.bo|com\.bo)[^\s]*)',
      caseSensitive: false,
    );
    final match = regexUrl.firstMatch(entradaLimpia);
    String url = match != null ? match.group(0)! : '';

    final Map<String, dynamic> palabrasCriticas =
        _modeloData['palabras_criticas_bolivia'] ?? {};
    palabrasCriticas.forEach((palabra, peso) {
      if (textoLower.contains(palabra)) {
        score += (peso as int);
        motivos.add('Patrón de ingeniería social detectado: "$palabra" (+$peso pts)');
      }
    });

    if (url.isNotEmpty) {
      String urlNorm = url.startsWith('http') ? url : 'http://$url';
      Uri? uri = Uri.tryParse(urlNorm);
      String host = (uri?.host ?? url).toLowerCase();
      if (host.startsWith('www.')) host = host.substring(4);

      bool esOficial = _dominiosConfiables.any(
        (d) => host == d || host.endsWith('.$d'),
      );

      if (esOficial) {
        score = (score - 45).clamp(0, 100);
        motivos.insert(0, 'Dominio verificado en la lista blanca oficial ($host)');
      } else {
        final List marcas = _modeloData['marcas_suplantadas'] ?? [];
        for (var marca in marcas) {
          if (host.contains(marca.toString())) {
            score += 35;
            motivos.add(
              'Suplantación crítica: Usa el nombre "$marca" fuera de su dominio oficial (.com.bo / .gob.bo)',
            );
            break;
          }
        }

        if (url.toLowerCase().startsWith('http://')) {
          score += 18;
          motivos.add('Conexión insegura sin cifrado SSL/TLS (HTTP)');
        }

        if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host)) {
          score += 40;
          motivos.add('El enlace apunta a una dirección IP numérica oculta');
        }

        final List acortadores = _modeloData['acortadores'] ?? [];
        if (acortadores.any((a) => host.contains(a.toString()))) {
          score += 25;
          motivos.add('Uso de acortador URL que oculta el servidor real de destino');
        }

        final List tlds = _modeloData['tlds_riesgosos'] ?? [];
        if (tlds.any((t) => host.endsWith(t.toString()))) {
          score += 22;
          motivos.add('Extensión de dominio de bajo costo asociada frecuentemente a phishing');
        }

        if (host.split('.').length > 3) {
          score += 15;
          motivos.add('Estructura con múltiples subdominios sospechosos');
        }
        if (url.length > 75) {
          score += 12;
          motivos.add('Longitud de URL anormalmente extensa (${url.length} caracteres)');
        }
      }
    } else if (motivos.isEmpty) {
      motivos.add('No se detectaron enlaces maliciosos ni patrones de estafa conocidos');
    }

    score = score.clamp(0, 100);

    final int umbralPeligro = _modeloData['umbral_peligroso'] ?? 65;
    final int umbralSospecha = _modeloData['umbral_sospechoso'] ?? 35;

    NivelRiesgo nivel;
    if (score >= umbralPeligro) {
      nivel = NivelRiesgo.peligroso;
    } else if (score >= umbralSospecha) {
      nivel = NivelRiesgo.sospechoso;
    } else {
      nivel = NivelRiesgo.seguro;
    }

    if (motivos.isEmpty) {
      motivos.add('Estructura limpia sin indicadores de amenaza');
    }

    return AnalisisModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      entradaOriginal: entradaLimpia,
      urlDetectada: url.isEmpty ? 'Texto sin enlace directo' : url,
      puntajeRiesgo: score,
      nivel: nivel,
      motivosIA: motivos,
      fecha: DateTime.now(),
      tipoEntrada: tipo,
    );
  }
}
