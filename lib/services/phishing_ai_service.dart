import 'dart:convert';
import 'dart:math' show log;
import 'package:flutter/services.dart';
import '../models/analisis_model.dart';

String _icono(int pts) => pts >= 25 ? '🔴' : (pts >= 15 ? '🟠' : '🟡');

class _Senal {
  final String id;
  final String categoria;
  final String explicacion;
  final int peso;
  final List<String> patrones;
  _Senal(this.id, this.categoria, this.explicacion, this.peso, this.patrones);
}

class _Marca {
  final String nombre;
  final List<String> fuertes;
  final List<String> exactos;
  final List<String> dominios;
  _Marca(this.nombre, this.fuertes, this.exactos, this.dominios);
}

class _Partes {
  final String esquema;
  final String host;
  final bool tieneArroba;
  final String puerto;
  final String ruta;
  _Partes(this.esquema, this.host, this.tieneArroba, this.puerto, this.ruta);
}

class _Motivo {
  final int pts;
  final String texto;
  _Motivo(this.pts, this.texto);
}

class _ResUrl {
  final String url;
  int score = 0;
  bool oficial = false;
  String? marca;
  final List<_Motivo> motivos = [];
  _ResUrl(this.url);
  void add(int pts, String texto) {
    score += pts;
    motivos.add(_Motivo(pts, '${_icono(pts)} $texto'));
  }
}

class PhishingAIService {
  /// Dominios que el usuario enseñó a la IA con los botones "Es estafa / Es seguro".
  static Set<String> dominiosMalos = {};
  static Set<String> dominiosBuenos = {};

  // Modelo aprendido en el dispositivo (lo escribe el lado nativo, aquí solo se lee).
  static Map<String, List<int>> tokensAprendidos = {};
  static int nEscAprendido = 0;
  static int nSegAprendido = 0;
  static int get ejemplosAprendidos => nEscAprendido + nSegAprendido;
  static const Set<String> _stop = {
    'que', 'los', 'las', 'por', 'con', 'una', 'del', 'sus', 'para', 'este',
    'esta', 'como', 'pero', 'mas', 'muy', 'http', 'https', 'www', 'com'
  };

  static void cargarAprendizaje(String jsonStr) {
    try {
      final j = json.decode(jsonStr) as Map<String, dynamic>;
      nEscAprendido = (j['nEsc'] as num?)?.toInt() ?? 0;
      nSegAprendido = (j['nSeg'] as num?)?.toInt() ?? 0;
      dominiosMalos = List<String>.from(j['malos'] ?? const []).toSet();
      dominiosBuenos = List<String>.from(j['buenos'] ?? const []).toSet();
      final t = <String, List<int>>{};
      final tk = (j['tokens'] as Map?) ?? {};
      tk.forEach((k, v) {
        final l = v as List;
        t[k.toString()] = [(l[0] as num).toInt(), (l[1] as num).toInt()];
      });
      tokensAprendidos = t;
    } catch (_) {}
  }

  bool _cargado = false;
  int _umbralSospechoso = 30;
  int _umbralPeligroso = 60;
  final List<_Senal> _senales = [];
  final List<_Marca> _marcas = [];
  List<String> _acortadores = [];
  List<String> _tlds = [];
  List<String> _palabrasDominio = [];
  List<String> _extPeligrosas = [];
  List<String> _oficiales = [];

  static final RegExp _urlRegex = RegExp(
    r'(?:https?://|www\.)[^\s<>\x22\x27]+|\b[a-z0-9][a-z0-9\-]*(?:\.[a-z0-9\-]+)*\.(?:com\.bo|gob\.bo|com|bo|net|org|xyz|info|site|online|tk|ly|top|club|click|pw|cc|link|app|me|co|io|ru|cn|shop|live|vip|icu|buzz)\b(?:[:/][^\s<>\x22\x27]*)?',
    caseSensitive: false,
  );

  List<String> _lista(dynamic v) => v == null ? [] : List<String>.from(v);

  Future<void> inicializarModelo() async {
    if (_cargado) return;
    final txt = (await rootBundle.loadString('assets/dominios_confiables.txt'))
        .replaceAll('\uFEFF', '');
    final conf = txt
        .split('\n')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();

    final jsonStr = (await rootBundle.loadString('assets/modelo_phishing.json'))
        .replaceAll('\uFEFF', '');
    final data = json.decode(jsonStr) as Map<String, dynamic>;

    _umbralSospechoso = (data['umbral_sospechoso'] as num?)?.toInt() ?? 30;
    _umbralPeligroso = (data['umbral_peligroso'] as num?)?.toInt() ?? 60;
    for (final o in (data['senales_texto'] as List)) {
      final m = o as Map<String, dynamic>;
      _senales.add(_Senal(m['id'], m['categoria'], m['explicacion'],
          (m['peso'] as num).toInt(), _lista(m['patrones'])));
    }
    for (final o in (data['marcas'] as List)) {
      final m = o as Map<String, dynamic>;
      _marcas.add(_Marca(m['nombre'], _lista(m['fuertes']), _lista(m['exactos']),
          _lista(m['dominios'])));
    }
    _acortadores = _lista(data['acortadores']);
    _tlds = _lista(data['tlds_riesgosos']);
    _palabrasDominio = _lista(data['palabras_en_dominio']);
    _extPeligrosas = _lista(data['extensiones_peligrosas']);
    _oficiales = {...conf, ..._marcas.expand((m) => m.dominios)}.toList();
    _cargado = true;
  }

  // ---------- utilidades de texto ----------
  static const Map<String, String> _acentos = {
    'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n',
    'à': 'a', 'è': 'e', 'ì': 'i', 'ò': 'o', 'ù': 'u',
  };

  String _normalizar(String s) {
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      final c = String.fromCharCode(r);
      b.write(_acentos[c] ?? c);
    }
    return b.toString();
  }

  String _aPlano(String norm) =>
      ' ${norm.replaceAll(RegExp(r'[^a-z0-9]+'), ' ')} ';

  String? _buscar(String plano, List<String> patrones) {
    for (final p in patrones) {
      final wild = p.endsWith('*');
      final base = wild ? p.substring(0, p.length - 1) : p;
      final needle = wild ? ' $base' : ' $base ';
      if (plano.contains(needle)) return base;
    }
    return null;
  }

  String _leet(String s) {
    const mapa = {'0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't'};
    final b = StringBuffer();
    for (final c in s.split('')) {
      b.write(mapa[c] ?? c);
    }
    return b.toString();
  }

  int _lev(String a, String b) {
    final dp = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      var prev = dp[0];
      dp[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final tmp = dp[j];
        final costo = a[i - 1] == b[j - 1] ? 0 : 1;
        var m = dp[j] + 1;
        if (dp[j - 1] + 1 < m) m = dp[j - 1] + 1;
        if (prev + costo < m) m = prev + costo;
        dp[j] = m;
        prev = tmp;
      }
    }
    return dp[b.length];
  }

  Set<String> _tokensDe(String texto) {
    final plano = _aPlano(_normalizar(texto));
    final out = <String>{};
    for (final t in plano.trim().split(' ')) {
      if (t.length < 3 || t.length > 20) continue;
      if (RegExp(r'^\d+$').hasMatch(t)) continue;
      if (_stop.contains(t)) continue;
      out.add(t);
    }
    return out;
  }

  _Motivo? _motivoAprendido(String texto) {
    if (nEscAprendido < 2 || nSegAprendido < 2) return null;
    final vals = <double>[];
    for (final t in _tokensDe(texto)) {
      final c = tokensAprendidos[t];
      if (c == null || c[0] + c[1] < 2) continue;
      final pe = (c[0] + 1.0) / (nEscAprendido + 2.0);
      final ps = (c[1] + 1.0) / (nSegAprendido + 2.0);
      vals.add(log(pe / ps));
    }
    if (vals.isEmpty) return null;
    vals.sort((a, b) => b.abs().compareTo(a.abs()));
    var suma = 0.0;
    for (final v in vals.take(10)) {
      suma += v;
    }
    var pts = (suma * 4).round();
    if (pts > 25) pts = 25;
    if (pts < -25) pts = -25;
    if (pts.abs() < 8) return null;
    return _Motivo(
      pts,
      pts > 0
          ? '🧠 Aprendido de tus reportes: se parece a mensajes que marcaste como estafa'
          : '🧠 Aprendido de tus reportes: se parece a mensajes que marcaste como seguros',
    );
  }

  int _cl(int v) => v < 0 ? 0 : (v > 100 ? 100 : v);

  NivelRiesgo _nivel(int score) {
    if (score >= _umbralPeligroso) return NivelRiesgo.peligroso;
    if (score >= _umbralSospechoso) return NivelRiesgo.sospechoso;
    return NivelRiesgo.seguro;
  }

  // ---------- URLs ----------
  List<String> _extraerUrls(String texto) {
    final res = <String>[];
    for (final m in _urlRegex.allMatches(texto)) {
      if (m.start > 0 && texto[m.start - 1] == '@') continue;
      var u = m.group(0)!;
      u = u.replaceAll(RegExp(r'[.,;:)!?\]\x22\x27]+$'), '');
      if (u.length >= 4 && !res.contains(u)) res.add(u);
    }
    return res;
  }

  static _Partes _partir(String url) {
    var u = url.trim();
    var esquema = '';
    final i = u.indexOf('://');
    if (i > 0) {
      esquema = u.substring(0, i).toLowerCase();
      u = u.substring(i + 3);
    }
    var fin = u.indexOf(RegExp(r'[/?#]'));
    if (fin < 0) fin = u.length;
    var aut = u.substring(0, fin);
    final ruta = u.substring(fin).toLowerCase();
    final at = aut.lastIndexOf('@');
    final tieneArroba = at >= 0;
    if (tieneArroba) aut = aut.substring(at + 1);
    var puerto = '';
    final dp = aut.lastIndexOf(':');
    if (dp >= 0) {
      puerto = aut.substring(dp + 1);
      aut = aut.substring(0, dp);
    }
    var host = aut.toLowerCase();
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    if (host.startsWith('www.')) host = host.substring(4);
    return _Partes(esquema, host, tieneArroba, puerto, ruta);
  }

  static String hostDe(String url) => _partir(url).host;

  static bool esHostValido(String url) {
    final h = hostDe(url);
    return h.contains('.') && RegExp(r'^[a-z0-9.\-]+$').hasMatch(h);
  }

  bool _coincide(String host, String d) => host == d || host.endsWith('.$d');

  _Marca? _detectarMarca(String host) {
    final leet = _leet(host.replaceAll(RegExp(r'[^a-z0-9]'), ''));
    final tokens = host.split(RegExp(r'[.\-]'));
    for (final m in _marcas) {
      if (m.fuertes.any((t) => leet.contains(t)) ||
          m.exactos.any((t) => tokens.contains(t))) {
        return m;
      }
    }
    return null;
  }

  _Marca? _detectarTypo(String host) {
    for (final label in host.split('.')) {
      final l = _leet(label.replaceAll('-', ''));
      if (l.length < 5) continue;
      for (final m in _marcas) {
        for (final t in m.fuertes) {
          if (t.length < 7) continue;
          final d = _lev(l, t);
          final maxD = t.length >= 8 ? 2 : 1;
          if (d >= 1 && d <= maxD) return m;
        }
      }
    }
    return null;
  }

  _ResUrl _analizarUrl(String url) {
    final r = _ResUrl(url);
    final p = _partir(url);
    final host = p.host;
    if (host.isEmpty) return r;

    if (dominiosMalos.any((d) => _coincide(host, d))) {
      r.add(60, 'Marcaste "$host" como estafa anteriormente');
    }
    if (dominiosBuenos.any((d) => _coincide(host, d)) ||
        _oficiales.any((d) => _coincide(host, d))) {
      r.oficial = r.score == 0;
      if (r.oficial) {
        r.motivos.add(_Motivo(1000, '✅ Dominio oficial/confiable verificado: $host'));
        if (p.esquema == 'http') r.add(10, 'El enlace usa HTTP sin cifrar');
        return r;
      }
    }

    r.add(8, 'Dominio no verificado: no está en la lista oficial, confírmalo antes de ingresar datos');

    final marca = _detectarMarca(host);
    if (marca != null) {
      r.marca = marca.nombre;
      final of = marca.dominios.isNotEmpty ? marca.dominios.first : 'su web oficial';
      r.add(35, 'Suplanta a ${marca.nombre}: usa su nombre en "$host", que NO es su dominio oficial ($of)');
    } else {
      final t = _detectarTypo(host);
      if (t != null) {
        r.marca = t.nombre;
        r.add(35, 'Nombre casi idéntico a ${t.nombre} (typosquatting): "$host"');
      } else {
        final rp = _leet(p.ruta.replaceAll(RegExp(r'[^a-z0-9]'), ''));
        for (final m in _marcas) {
          if (m.fuertes.any((t) => t.length >= 4 && rp.contains(t))) {
            r.marca = m.nombre;
            r.add(15, 'La ruta del enlace menciona "${m.nombre}" para parecer legítimo');
            break;
          }
        }
      }
    }

    for (final d in _oficiales) {
      if (d.length >= 8 && p.ruta.contains(d)) {
        r.add(30, 'Esconde un dominio oficial ($d) dentro del enlace para engañarte');
        break;
      }
    }
    if (p.tieneArroba) r.add(30, 'El enlace usa "@" para disfrazar el destino real ($host)');
    final esIp = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);
    if (esIp) r.add(40, 'Apunta a una dirección IP numérica en vez de un dominio');
    if (host.contains('xn--')) {
      r.add(35, 'Dominio con caracteres disfrazados (punycode) para imitar otro sitio');
    }
    if (_acortadores.any((a) => _coincide(host, a))) {
      r.add(25, 'Acortador de enlaces: oculta el sitio real de destino');
    }
    final tld = _tlds.firstWhere((t) => host.endsWith(t), orElse: () => '');
    if (tld.isNotEmpty) {
      r.add(22, 'Extensión de dominio barata y muy usada en phishing ($tld)');
    }
    if (p.esquema == 'http') {
      r.add(18, 'Conexión HTTP sin cifrado: pueden ver o alterar lo que escribas');
    }
    if (p.puerto.isNotEmpty && p.puerto != '80' && p.puerto != '443') {
      r.add(15, 'Usa un puerto no estándar (:${p.puerto})');
    }
    final rutaLimpia = p.ruta.split('?').first.split('#').first;
    final ext = _extPeligrosas.firstWhere((e) => rutaLimpia.endsWith(e), orElse: () => '');
    if (ext.isNotEmpty) {
      r.add(40, 'Descarga directa de un archivo $ext: las estafas bancarias reparten APK falsos');
    }
    final niveles = host.split('.').length;
    if (niveles > 4) {
      r.add(12, 'Demasiados subdominios ($niveles niveles): truco para aparentar ser oficial');
    }
    final guiones = '-'.allMatches(host).length;
    if (guiones >= 2) r.add(10, 'Dominio con $guiones guiones, típico de sitios falsos');
    final digitos = RegExp(r'\d').allMatches(host).length;
    if (digitos >= 3 && !esIp) r.add(8, 'Mezcla números en el dominio, común en sitios clonados');
    final pal = _palabrasDominio.firstWhere((w) => host.contains(w), orElse: () => '');
    if (pal.isNotEmpty) r.add(10, 'Palabra de engaño en el dominio: "$pal"');
    if (url.length > 75) r.add(10, 'URL anormalmente larga (${url.length} caracteres)');
    return r;
  }

  List<String> _recomendar(NivelRiesgo n, {String? marca}) {
    switch (n) {
      case NivelRiesgo.peligroso:
        return [
          'No abras el enlace ni respondas el mensaje.',
          'Nunca compartas claves, PIN, tokens ni códigos de verificación.',
          'Bloquea al remitente y elimina el mensaje.',
          if (marca != null)
            'Si ya ingresaste datos, llama de inmediato a $marca desde su número oficial y cambia tus claves.',
          'Repórtalo en bloquealaestafa.att.gob.bo (ATT Bolivia).',
        ];
      case NivelRiesgo.sospechoso:
        return [
          'No abras el enlace desde el mensaje: escribe tú mismo la dirección oficial.',
          'Confirma con la entidad por su canal oficial antes de actuar.',
          'Ante la duda, no compartas datos personales ni códigos.',
        ];
      case NivelRiesgo.seguro:
        return [
          'No se detectaron señales de estafa, pero nunca compartas tu token, PIN ni códigos.',
        ];
    }
  }

  // ---------- análisis de texto / URL ----------
  Future<AnalisisModel> analizarEntrada(String texto, String tipo) async {
    await inicializarModelo();
    final limpio = texto.trim();
    if (tipo.toUpperCase().contains('QR')) {
      return analizarQr(limpio, tipo);
    }
    return _analizarTexto(limpio, tipo);
  }

  AnalisisModel _analizarTexto(String limpio, String tipo,
      {int base = 0, List<_Motivo> previos = const []}) {
    final plano = _aPlano(_normalizar(limpio));
    var score = base;
    final motivos = <_Motivo>[...previos];
    final activas = <_Senal>[];

    for (final s in _senales) {
      final hit = _buscar(plano, s.patrones);
      if (hit != null) {
        activas.add(s);
        score += s.peso;
        motivos.add(_Motivo(s.peso,
            '${_icono(s.peso)} ${s.categoria}: ${s.explicacion} ("$hit")'));
      }
    }

    final urls = _extraerUrls(limpio);
    _ResUrl? peor;
    var hayOficial = false;
    for (final u in urls) {
      final r = _analizarUrl(u);
      if (r.oficial) hayOficial = true;
      if (peor == null || r.score > peor.score) peor = r;
    }
    final urlRiesgosa = peor != null && !peor.oficial;
    if (peor != null) {
      score += peor.score;
      motivos.addAll(peor.motivos);
      if (urls.length > 1) {
        score += 5;
        motivos.add(_Motivo(5, '🟡 El mensaje trae ${urls.length} enlaces; se muestra el más peligroso'));
      }
    }

    bool tiene(String id) => activas.any((s) => s.id == id);
    if (urlRiesgosa && tiene('credenciales')) {
      score += 15;
      motivos.add(_Motivo(15, '🟠 Te pide datos confidenciales y te manda a un sitio NO oficial: combinación típica de phishing'));
    }
    if (urlRiesgosa && (tiene('urgencia') || tiene('bloqueo'))) {
      score += 10;
      motivos.add(_Motivo(10, '🟡 Mezcla presión de tiempo con un enlace desconocido'));
    }
    if (peor != null && peor.marca != null && urlRiesgosa && activas.isNotEmpty) {
      score += 10;
      motivos.add(_Motivo(10, '🟡 Dice ser ${peor.marca} pero el enlace va a otro dominio'));
    }
    if (urls.isEmpty && activas.length >= 3) {
      score += 10;
      motivos.add(_Motivo(10, '🟡 Varias tácticas de engaño juntas en un solo mensaje'));
    }
    final ap = _motivoAprendido(limpio);
    if (ap != null) {
      score += ap.pts;
      motivos.add(ap);
    }
    if (hayOficial && !urlRiesgosa && score > 0) score = score - 35;
    score = _cl(score);

    final nivel = _nivel(score);
    String categoria;
    if (peor != null && peor.marca != null && urlRiesgosa) {
      categoria = 'Suplantación de ${peor.marca}';
    } else if (activas.isNotEmpty) {
      activas.sort((a, b) => b.peso.compareTo(a.peso));
      categoria = activas.first.categoria;
    } else if (urlRiesgosa && score >= _umbralSospechoso) {
      categoria = 'Enlace malicioso';
    } else if (score >= _umbralSospechoso) {
      categoria = 'Contenido sospechoso';
    } else {
      categoria = 'Sin amenaza detectada';
    }

    motivos.sort((a, b) => b.pts.compareTo(a.pts));
    final textos = motivos.map((m) => m.texto).toList();
    if (textos.isEmpty) {
      textos.add('✅ No se detectaron enlaces maliciosos ni patrones de estafa conocidos');
    }

    return AnalisisModel(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      entradaOriginal: limpio,
      urlDetectada: peor != null ? peor.url : 'Texto sin enlace directo',
      puntajeRiesgo: score,
      nivel: nivel,
      motivosIA: textos,
      fecha: DateTime.now(),
      tipoEntrada: tipo,
      categoria: categoria,
      recomendaciones: _recomendar(nivel, marca: urlRiesgosa ? peor.marca : null),
    );
  }

  // ---------- análisis de QR ----------
  AnalisisModel _simple(String tipo, String raw, String categoria, int score,
      List<_Motivo> motivos, String mostrada, List<String> extraRec) {
    final s = _cl(score);
    final nivel = _nivel(s);
    motivos.sort((a, b) => b.pts.compareTo(a.pts));
    return AnalisisModel(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      entradaOriginal: raw,
      urlDetectada: mostrada,
      puntajeRiesgo: s,
      nivel: nivel,
      motivosIA: motivos.map((m) => m.texto).toList(),
      fecha: DateTime.now(),
      tipoEntrada: tipo,
      categoria: categoria,
      recomendaciones: [...extraRec, ..._recomendar(nivel)],
    );
  }

  Map<String, String> _tlv(String s) {
    final m = <String, String>{};
    var i = 0;
    while (i + 4 <= s.length) {
      final id = s.substring(i, i + 2);
      final len = int.tryParse(s.substring(i + 2, i + 4));
      if (len == null || i + 4 + len > s.length) break;
      m[id] = s.substring(i + 4, i + 4 + len);
      i += 4 + len;
    }
    return m;
  }

  Future<AnalisisModel> analizarQr(String raw, [String tipo = 'QR']) async {
    await inicializarModelo();
    final r = raw.trim();
    final l = r.toLowerCase();

    if (l.startsWith('wifi:')) {
      final ssid = RegExp(r'S:([^;]*)', caseSensitive: false).firstMatch(r)?.group(1) ?? 'desconocida';
      final t = (RegExp(r'T:([^;]*)', caseSensitive: false).firstMatch(r)?.group(1) ?? '').toLowerCase();
      final abierta = t.isEmpty || t == 'nopass';
      return _simple(tipo, r, 'QR de red Wi-Fi', abierta ? 30 : 15, [
        _Motivo(15, '🟡 Este QR te conecta a la red Wi-Fi "$ssid": las redes desconocidas pueden espiar tu tráfico'),
        if (abierta) _Motivo(25, '🟠 La red es abierta (sin contraseña), cualquiera puede interceptar tus datos'),
      ], 'Red Wi-Fi: $ssid', ['Conéctate solo a redes de lugares que conozcas y confíes.']);
    }
    if (l.startsWith('smsto:') || l.startsWith('sms:')) {
      final num = RegExp(r'^smsto?:([^:?;]*)', caseSensitive: false).firstMatch(r)?.group(1) ?? '';
      return _simple(tipo, r, 'QR que envía un SMS', 45, [
        _Motivo(45, '🔴 Este QR prepara un SMS hacia ${num.isEmpty ? 'un número desconocido' : num}: puede suscribirte a servicios de cobro o confirmar una estafa'),
      ], 'SMS a $num', ['No envíes el mensaje si no reconoces el número.']);
    }
    if (l.startsWith('tel:')) {
      final num = r.substring(4);
      return _simple(tipo, r, 'QR que marca un número', 35, [
        _Motivo(35, '🟠 Este QR marcaría el número $num: las estafas telefónicas usan este truco'),
      ], 'Llamada a $num', ['No llames si no sabes a quién pertenece el número.']);
    }
    if (l.startsWith('mailto:')) {
      return _simple(tipo, r, 'QR de correo', 20, [
        _Motivo(20, '🟡 Este QR abre un correo ya redactado: revisa destinatario y contenido antes de enviar'),
      ], r, const []);
    }
    if (l.startsWith('begin:vcard')) {
      return _simple(tipo, r, 'QR de contacto', 15, [
        _Motivo(15, '🟡 Este QR agrega un contacto a tu agenda: confirma que lo conoces'),
      ], 'Tarjeta de contacto', const []);
    }
    if (r.startsWith('000201')) {
      final m = _tlv(r);
      final comercio = m['59'];
      final monto = m['54'];
      final moneda = m['53'] == '068' ? 'Bs' : (m['53'] == '840' ? 'USD' : '');
      return _simple(tipo, r, 'QR de pago', monto == null ? 25 : 20, [
        _Motivo(20, '🟠 QR de cobro: pagarás ${monto ?? 'un monto que tú ingresas'} $moneda a "${comercio ?? 'comercio sin nombre'}"'),
        _Motivo(10, '🟡 Verifica que el comercio y el monto coincidan con lo que ves antes de confirmar en tu app'),
      ], 'Pago a ${comercio ?? 'comercio sin nombre'}', ['Paga solo escaneando desde la app oficial de tu banco.']);
    }
    if (RegExp(r'^[A-Za-z0-9+/=]{40,}$').hasMatch(r)) {
      return _simple(tipo, r, 'QR codificado', 25, [
        _Motivo(25, '🟠 Contenido codificado: no se puede verificar a dónde envía tu dinero o tus datos'),
        _Motivo(10, '🟡 Úsalo solo si lo generó tu banco o un comercio que tienes enfrente'),
      ], 'Contenido codificado', const []);
    }

    final hayUrl = _extraerUrls(r).isNotEmpty;
    return _analizarTexto(
      r,
      tipo,
      base: hayUrl ? 5 : 0,
      previos: hayUrl
          ? [_Motivo(5, '🟡 Los QR pueden esconder enlaces falsos (quishing): verifica el dominio antes de abrir')]
          : const [],
    );
  }
}