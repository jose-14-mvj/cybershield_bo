import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/analisis_model.dart';
import '../services/phishing_ai_service.dart';

class SecurityProvider extends ChangeNotifier {
  static const MethodChannel _notifChannel =
      MethodChannel('cybershield_bo/notifications');

  final PhishingAIService _aiService = PhishingAIService();
  List<AnalisisModel> _historial = [];
  AnalisisModel? _ultimoAnalisis;
  AnalisisModel? _alertaTiempoReal;
  bool _escaneando = false;
  bool _escudoActivo = true;
  bool _permisoNotificaciones = false;
  String _ultimoPortapapeles = '';
  int _paquetesInspeccionados = 0;
  Timer? _daemonTimer;

  List<AnalisisModel> get historial => _historial;
  AnalisisModel? get ultimoAnalisis => _ultimoAnalisis;
  AnalisisModel? get alertaTiempoReal => _alertaTiempoReal;
  bool get escaneando => _escaneando;
  bool get escudoActivo => _escudoActivo;
  bool get permisoNotificaciones => _permisoNotificaciones;
  int get paquetesInspeccionados => _paquetesInspeccionados;

  int get totalEscaneos => _historial.length;
  int get amenazasBloqueadas =>
      _historial.where((e) => e.nivel != NivelRiesgo.seguro).length;

  SecurityProvider() {
    cargarHistorial();
    configurarCanalNativo();
    iniciarEscudoSegundoPlano();
  }

  Future<void> configurarCanalNativo() async {
    if (kIsWeb) return;
    _notifChannel.setMethodCallHandler((call) async {
      if (call.method == 'onNotificacionInterceptada') {
        final map = Map<String, dynamic>.from(call.arguments);
        final nivelStr = map['nivel']?.toString() ?? 'sospechoso';
        final nivel = NivelRiesgo.values.firstWhere(
          (e) => e.name == nivelStr,
          orElse: () => NivelRiesgo.sospechoso,
        );

        final modelo = AnalisisModel(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          entradaOriginal: map['entradaOriginal']?.toString() ?? '',
          urlDetectada: map['urlDetectada']?.toString() ?? '',
          puntajeRiesgo: (map['puntajeRiesgo'] as num?)?.toInt() ?? 0,
          nivel: nivel,
          motivosIA: List<String>.from(map['motivosIA'] ?? []),
          fecha: DateTime.now(),
          tipoEntrada: map['tipoEntrada']?.toString() ?? 'Notificación Push',
        );

        _ultimoAnalisis = modelo;
        _historial.insert(0, modelo);
        if (modelo.nivel != NivelRiesgo.seguro) {
          _alertaTiempoReal = modelo;
        }
        await _guardarHistorial();
        notifyListeners();
      }
    });

    await verificarPermisoNotificaciones();
  }

  Future<void> verificarPermisoNotificaciones() async {
    if (kIsWeb) return;
    try {
      final granted =
          await _notifChannel.invokeMethod<bool>('tienePermisoListener');
      _permisoNotificaciones = granted ?? false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> solicitarPermisoNotificaciones() async {
    if (kIsWeb) return;
    try {
      await _notifChannel.invokeMethod('abrirAjustesListener');
    } catch (_) {}
  }

  void iniciarEscudoSegundoPlano() {
    _daemonTimer?.cancel();
    _daemonTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!_escudoActivo || _escaneando) return;
      _paquetesInspeccionados++;
      if (_paquetesInspeccionados % 3 == 0) {
        verificarPermisoNotificaciones();
      }
      notifyListeners();

      try {
        final clipData = await Clipboard.getData(Clipboard.kTextPlain);
        final texto = clipData?.text?.trim() ?? '';

        if (texto.length >= 6 && texto != _ultimoPortapapeles) {
          _ultimoPortapapeles = texto;

          final esCandidato = RegExp(
            r'(http|www\.|\.bo|\.xyz|\.info|bit\.ly|banco|tigo|entel|yape|token|impuestos|bono|qr)',
            caseSensitive: false,
          ).hasMatch(texto);

          if (esCandidato) {
            final resultado =
                await _aiService.analizarEntrada(texto, 'Interceptado 2do Plano');
            _ultimoAnalisis = resultado;
            _historial.insert(0, resultado);
            await _guardarHistorial();

            if (resultado.nivel != NivelRiesgo.seguro) {
              _alertaTiempoReal = resultado;
            }
            notifyListeners();
          }
        }
      } catch (_) {}
    });
  }

  void alternarEscudo(bool activo) {
    _escudoActivo = activo;
    if (activo) {
      iniciarEscudoSegundoPlano();
    } else {
      _daemonTimer?.cancel();
    }
    notifyListeners();
  }

  void descartarAlertaTiempoReal() {
    _alertaTiempoReal = null;
    notifyListeners();
  }

  Future<void> cargarHistorial() async {
    final prefs = await SharedPreferences.getInstance();
    final listaJson = prefs.getStringList('historial_cybershield') ?? [];
    _historial = listaJson.map((e) => AnalisisModel.fromJson(e)).toList();
    if (_historial.isNotEmpty) {
      _ultimoAnalisis = _historial.first;
    }
    notifyListeners();
  }

  Future<void> _guardarHistorial() async {
    final prefs = await SharedPreferences.getInstance();
    final listaJson = _historial.map((e) => e.toJson()).toList();
    await prefs.setStringList('historial_cybershield', listaJson);
  }

  Future<void> ejecutarAnalisis(String texto, String tipo) async {
    _escaneando = true;
    notifyListeners();

    await Future.delayed(const Duration(milliseconds: 700));

    final resultado = await _aiService.analizarEntrada(texto, tipo);
    _ultimoAnalisis = resultado;
    _historial.insert(0, resultado);
    await _guardarHistorial();

    _escaneando = false;
    notifyListeners();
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
    _daemonTimer?.cancel();
    super.dispose();
  }
}
