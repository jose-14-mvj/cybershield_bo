import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_theme.dart';
import '../models/analisis_model.dart';
import '../providers/security_provider.dart';
import '../services/phishing_ai_service.dart';
import '../widgets/cyber_widgets.dart';

class QrScreen extends StatefulWidget {
  const QrScreen({super.key});

  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  MobileScannerController? _controller;
  bool _procesando = false;
  bool _linterna = false;
  AnalisisModel? _resultado;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [BarcodeFormat.qrCode],
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture cap) async {
    if (_procesando || _resultado != null) return;
    String? raw;
    for (final b in cap.barcodes) {
      final v = b.rawValue;
      if (v != null && v.isNotEmpty) {
        raw = v;
        break;
      }
    }
    if (raw == null) return;
    _procesando = true;
    final provider = context.read<SecurityProvider>();
    try {
      await _controller?.stop();
    } catch (_) {}
    final res = await provider.ejecutarAnalisisQr(raw);
    if (!mounted) return;
    setState(() => _resultado = res);
    _procesando = false;
  }

  Future<void> _reiniciar() async {
    setState(() {
      _resultado = null;
      _linterna = false;
    });
    try {
      await _controller?.start();
    } catch (_) {}
  }

  Uri? _uriDe(AnalisisModel a) {
    if (!PhishingAIService.esHostValido(a.urlDetectada)) return null;
    final u = a.urlDetectada;
    return Uri.tryParse(u.startsWith('http') ? u : 'https://$u');
  }

  Future<void> _abrir(Uri uri, {required bool confirmar}) async {
    if (confirmar) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: const Text('Enlace sospechoso'),
          content: const Text(
              'La IA detectó señales de riesgo. Abrirlo es bajo tu responsabilidad y no debes ingresar datos ni descargar nada.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCELAR'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ABRIR IGUAL',
                  style: TextStyle(color: AppTheme.neonAmber)),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _reportar() async {
    await launchUrl(Uri.parse('https://bloquealaestafa.att.gob.bo/'),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: CyberContainer(
          child: Text(
            'El escáner de cámara funciona en la app Android (APK). En la web, usa la pestaña "Escáner IA" con el modo "QR Decodificado" y pega el contenido del QR.',
            style: TextStyle(color: AppTheme.textPrimary, fontSize: 14),
          ),
        ),
      );
    }

    final res = _resultado;
    if (res != null) return _vistaResultado(res);

    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            'Apunta la cámara al código QR. La IA lo analiza antes de que abras nada.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(controller: _controller, onDetect: _onDetect),
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 240,
                        height: 240,
                        decoration: BoxDecoration(
                          border: Border.all(color: AppTheme.neonCyan, width: 2.5),
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: CircleAvatar(
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        icon: Icon(
                          _linterna ? Icons.flash_on : Icons.flash_off,
                          color: AppTheme.neonCyan,
                        ),
                        onPressed: () async {
                          try {
                            await _controller?.toggleTorch();
                            setState(() => _linterna = !_linterna);
                          } catch (_) {}
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _vistaResultado(AnalisisModel res) {
    final uri = _uriDe(res);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RiskGaugeWidget(analisis: res),
          const SizedBox(height: 12),
          if (uri != null && res.nivel == NivelRiesgo.seguro)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.neonGreen,
                foregroundColor: AppTheme.bgDeep,
              ),
              onPressed: () => _abrir(uri, confirmar: false),
              icon: const Icon(Icons.open_in_new),
              label: const Text('ABRIR ENLACE'),
            ),
          if (uri != null && res.nivel == NivelRiesgo.sospechoso)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.neonAmber,
                side: const BorderSide(color: AppTheme.neonAmber),
              ),
              onPressed: () => _abrir(uri, confirmar: true),
              icon: const Icon(Icons.warning_amber_rounded),
              label: const Text('ABRIR BAJO MI RIESGO'),
            ),
          if (res.nivel == NivelRiesgo.peligroso)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.neonRed,
                side: const BorderSide(color: AppTheme.neonRed),
              ),
              onPressed: _reportar,
              icon: const Icon(Icons.campaign_rounded),
              label: const Text('REPORTAR EN "BLOQUEA LA ESTAFA" (ATT)'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: res.entradaOriginal)),
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('COPIAR CONTENIDO DEL QR'),
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.neonCyan,
              foregroundColor: AppTheme.bgDeep,
            ),
            onPressed: _reiniciar,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('ESCANEAR OTRO QR'),
          ),
        ],
      ),
    );
  }
}