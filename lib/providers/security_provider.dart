import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/analisis_model.dart';
import '../services/phishing_ai_service.dart';

class SecurityProvider extends ChangeNotifier with WidgetsBindingObserver {
  static const MethodChannel _canal =
      MethodChannel('cybershield_bo/notifications');

  final PhishingAIService _ai = PhishingAIService();
  List<AnalisisModel> _historial = [];
  AnalisisModel? _ultimoAnalisis;
  AnalisisModel? _alertaTiempoReal;
  bool _escaneando = false;
  bool _escudoActivo = true;
  bool _permisoNotificaciones = false;
  String _ultimoPortapapeles = '';
  int _notificacionesRevisadas = 0;

  List<AnalisisModel> get historial => _historial;
  AnalisisModel? get ultimoAnalisis => _ultimoAnalisis;
  AnalisisModel? get alertaTiempoReal => _alertaTiempoReal;
  bool get escaneando => _escaneando;
  bool get escudoActivo => _escudoActivo;
  bool get permisoNotificaciones => _permisoNotificaciones;
  int get notificacionesRevisadas => _notificacionesRevisadas;
  int get totalEscaneos => _historial.length;
  int get ejemplosAprendidos => PhishingAIService.ejemplosAprendidos;
  int get amenazasBloqueadas =>
      _historial.where((e) => e.nivel != NivelRiesgo.seguro).length;

  SecurityProvider() {
    WidgetsBinding.instance.addObserver(this);
    _iniciar();
  }

  Future<void> _iniciar() async {
    await cargarHistorial();
    await _cargarAprendizaje();
    if (!kIsWeb) {
      _canal.setMethodCallHandler((call) async {
        if (call.method == 'hayNuevos') await sincronizarNativo();
        return null;
      });
      final prefs = await SharedPreferences.getInstance();
      _escudoActivo = prefs.getBool('escudo_activo') ?? true;
      try {
        await _canal.invokeMethod('setEscudo', {'activo': _escudoActivo});
      } catch (_) {}
      await verificarPermisoNotificaciones();
      await sincronizarNativo();
      await _revisarPortapapeles();
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !kIsWeb) {
      verificarPermisoNotificaciones();
      sincronizarNativo();
      _revisarPortapapeles();
    }
  }

  // ---------- puente con el servicio nativo ----------
  Future<void> verificarPermisoNotificaciones() async {
    if (kIsWeb) return;
    try {
      final ok = await _canal.invokeMethod<bool>('tienePermisoListener');
      _permisoNotificaciones = ok ?? false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> solicitarPermisoNotificaciones() async {
    if (kIsWeb) return;
    try {
      await _canal.invokeMethod('abrirAjustesListener');
    } catch (_) {}
  }

  Future<void> abrirAjustesApp() async {
    if (kIsWeb) return;
    try {
      await _canal.invokeMethod('abrirAjustesApp');
    } catch (_) {}
  }

  Future<void> probarAlerta() async {
    if (kIsWeb) return;
    try {
      await _canal.invokeMethod('probarAlerta', {});
      await sincronizarNativo();
    } catch (_) {}
  }

  Future<void> sincronizarNativo() async {
    if (kIsWeb) return;
    try {
      await _cargarAprendizajeNativo();
      final res = await _canal.invokeMethod<Map>('obtenerEstado');
      if (res == null) return;
      _notificacionesRevisadas =
          (res['inspeccionadas'] as num?)?.toInt() ?? _notificacionesRevisadas;
      final lista = json.decode(res['pendientes']?.toString() ?? '[]') as List;
      var cambio = false;
      for (final it in lista) {
        final a = AnalisisModel.fromNative(Map<String, dynamic>.from(it as Map));
        if (_historial.any((h) => h.id == a.id)) continue;
        _historial.insert(0, a);
        _ultimoAnalisis = a;
        if (a.nivel != NivelRiesgo.seguro) _alertaTiempoReal = a;
        cambio = true;
      }
      if (cambio) await _guardarHistorial();
      notifyListeners();
    } catch (_) {}
  }

  // ---------- portapapeles (solo al abrir la app) ----------
  Future<void> _revisarPortapapeles() async {
    if (!_escudoActivo || kIsWeb) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final t = data?.text?.trim() ?? '';
      if (t.length < 6 || t == _ultimoPortapapeles) return;
      _ultimoPortapapeles = t;
      final candidato = RegExp(
        r'(http|www\.|\.bo|\.xyz|\.info|bit\.ly|banco|tigo|entel|yape|token|impuestos|bono|qr)',
        caseSensitive: false,
      ).hasMatch(t);
      if (!candidato) return;
      final r = await _ai.analizarEntrada(t, 'Portapapeles');
      if (r.nivel == NivelRiesgo.seguro) return;
      _ultimoAnalisis = r;
      _historial.insert(0, r);
      _alertaTiempoReal = r;
      await _guardarHistorial();
      HapticFeedback.heavyImpact();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> alternarEscudo(bool activo) async {
    _escudoActivo = activo;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('escudo_activo', activo);
    if (!kIsWeb) {
      try {
        await _canal.invokeMethod('setEscudo', {'activo': activo});
      } catch (_) {}
    }
  }

  void descartarAlertaTiempoReal() {
    _alertaTiempoReal = null;
    notifyListeners();
  }

  // ---------- aprendizaje por feedback ----------
  Set<String> _leerSet(String? s) =>
      (s ?? '').split(',').where((e) => e.isNotEmpty).toSet();

  Future<void> _cargarAprendizaje() async {
    final p = await SharedPreferences.getInstance();
    PhishingAIService.dominiosMalos = _leerSet(p.getString('dominios_malos'));
    PhishingAIService.dominiosBuenos = _leerSet(p.getString('dominios_buenos'));
  }

  Future<bool> marcarFeedback(AnalisisModel a, bool esEstafa) async {
    if (!kIsWeb) {
      try {
        await _canal.invokeMethod('aprender', {
          'texto': a.entradaOriginal,
          'url': a.urlDetectada,
          'esEstafa': esEstafa,
        });
        await _cargarAprendizajeNativo();
        return await _reanalizar(a);
      } catch (_) {
        return false;
      }
    }
    final host = PhishingAIService.hostDe(a.urlDetectada);
    if (host.isEmpty) return false;
    final malos = {...PhishingAIService.dominiosMalos};
    final buenos = {...PhishingAIService.dominiosBuenos};
    if (esEstafa) {
      malos.add(host);
      buenos.remove(host);
    } else {
      buenos.add(host);
      malos.remove(host);
    }
    PhishingAIService.dominiosMalos = malos;
    PhishingAIService.dominiosBuenos = buenos;
    final p = await SharedPreferences.getInstance();
    await p.setString('dominios_malos', malos.join(','));
    await p.setString('dominios_buenos', buenos.join(','));

    final n = await _ai.analizarEntrada(a.entradaOriginal, a.tipoEntrada);
    final actualizado = AnalisisModel(
      id: a.id,
      entradaOriginal: n.entradaOriginal,
      urlDetectada: n.urlDetectada,
      puntajeRiesgo: n.puntajeRiesgo,
      nivel: n.nivel,
      motivosIA: n.motivosIA,
      fecha: a.fecha,
      tipoEntrada: a.tipoEntrada,
      categoria: n.categoria,
      recomendaciones: n.recomendaciones,
    );
    final i = _historial.indexWhere((e) => e.id == a.id);
    if (i >= 0) _historial[i] = actualizado;
    if (_ultimoAnalisis?.id == a.id) _ultimoAnalisis = actualizado;
    await _guardarHistorial();
    notifyListeners();
    return true;
  }

  // ---------- historial ----------
  Future<void> _cargarAprendizajeNativo() async {
    if (kIsWeb) return;
    try {
      final s = await _canal.invokeMethod<String>('obtenerAprendizaje');
      if (s != null) PhishingAIService.cargarAprendizaje(s);
    } catch (_) {}
  }

  Future<bool> _reanalizar(AnalisisModel a) async {
    final n = await _ai.analizarEntrada(a.entradaOriginal, a.tipoEntrada);
    final actualizado = AnalisisModel(
      id: a.id,
      entradaOriginal: n.entradaOriginal,
      urlDetectada: n.urlDetectada,
      puntajeRiesgo: n.puntajeRiesgo,
      nivel: n.nivel,
      motivosIA: n.motivosIA,
      fecha: a.fecha,
      tipoEntrada: a.tipoEntrada,
      categoria: n.categoria,
      recomendaciones: n.recomendaciones,
    );
    final i = _historial.indexWhere((e) => e.id == a.id);
    if (i >= 0) _historial[i] = actualizado;
    if (_ultimoAnalisis?.id == a.id) _ultimoAnalisis = actualizado;
    await _guardarHistorial();
    notifyListeners();
    return true;
  }

  Future<void> cargarHistorial() async {
    final prefs = await SharedPreferences.getInstance();
    final lista = prefs.getStringList('historial_cybershield') ?? [];
    final out = <AnalisisModel>[];
    for (final e in lista) {
      try {
        out.add(AnalisisModel.fromJson(e));
      } catch (_) {}
    }
    _historial = out;
    if (_historial.isNotEmpty) _ultimoAnalisis = _historial.first;
    notifyListeners();
  }

  Future<void> _guardarHistorial() async {
    final prefs = await SharedPreferences.getInstance();
    final recorte = _historial.take(200).map((e) => e.toJson()).toList();
    await prefs.setStringList('historial_cybershield', recorte);
  }

  Future<void> ejecutarAnalisis(String texto, String tipo) async {
    _escaneando = true;
    notifyListeners();
    await Future.delayed(const Duration(milliseconds: 150));
    final r = await _ai.analizarEntrada(texto, tipo);
    _ultimoAnalisis = r;
    _historial.insert(0, r);
    await _guardarHistorial();
    if (r.nivel == NivelRiesgo.peligroso) HapticFeedback.heavyImpact();
    _escaneando = false;
    notifyListeners();
  }

  Future<AnalisisModel> ejecutarAnalisisQr(String raw) async {
    final r = await _ai.analizarEntrada(raw, 'QR');
    _ultimoAnalisis = r;
    _historial.insert(0, r);
    await _guardarHistorial();
    if (r.nivel == NivelRiesgo.peligroso) {
      HapticFeedback.heavyImpact();
    } else if (r.nivel == NivelRiesgo.sospechoso) {
      HapticFeedback.mediumImpact();
    }
    notifyListeners();
    return r;
  }

  Future<void> eliminarRegistro(String id) async {
    _historial.removeWhere((e) => e.id == id);
    if (_ultimoAnalisis?.id == id) {
      _ultimoAnalisis = _historial.isNotEmpty ? _historial.first : null;
    }
    await _guardarHistorial();
    notifyListeners();
  }

  Future<void> limpiarTodo() async {
    _historial.clear();
    _ultimoAnalisis = null;
    _alertaTiempoReal = null;
    await _guardarHistorial();
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}