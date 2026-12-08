import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_theme.dart';
import '../models/analisis_model.dart';
import '../providers/security_provider.dart';
import '../widgets/cyber_widgets.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();
  String _modoSeleccionado = 'URL';

  final _ejemplosBolivia = [
    {
      'titulo': 'Estafa Banco Unión (SMS)',
      'tipo': 'SMS/WhatsApp',
      'texto':
          'URGENTE Banco Union: Su cuenta bancaria ha sido suspendida por seguridad. Actualice sus datos y token en http://banco-union-bo-seguridad.xyz en 24 horas.'
    },
    {
      'titulo': 'Falso Bono Entel / Tigo',
      'tipo': 'SMS/WhatsApp',
      'texto':
          'Felicidades! Ganaste un bono de 500 Bs por aniversario Tigo Money. Reclama tu premio aqui: http://bit.ly/tigo-premio-bo'
    },
    {
      'titulo': 'Portal Oficial BNB (Seguro)',
      'tipo': 'URL',
      'texto': 'https://www.bnb.com.bo'
    },
  ];

  Future<void> _abrirBloqueaLaEstafaATT() async {
    final uri = Uri.parse('https://bloquealaestafa.att.gob.bo/');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el portal de la ATT')),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SecurityProvider>();
    final ultimo = provider.ultimoAnalisis;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'ANÁLISIS TOTALES',
                  value: '${provider.totalEscaneos}',
                  color: AppTheme.neonCyan,
                  icon: Icons.radar,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricTile(
                  label: 'AMENAZAS DETECTADAS',
                  value: '${provider.amenazasBloqueadas}',
                  color: AppTheme.neonRed,
                  icon: Icons.shield_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          CyberContainer(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'ESCÁNER NEURONAL ANTI-PHISHING',
                        style: TextStyle(
                          color: AppTheme.neonCyan,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          letterSpacing: 1,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.neonPurple.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.neonPurple),
                        ),
                        child: const Text(
                          'IA BO-2026',
                          style: TextStyle(
                            color: AppTheme.neonPurple,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: ['URL', 'SMS/WhatsApp', 'QR Decodificado']
                        .map(
                          (modo) => ChoiceChip(
                            label: Text(modo),
                            selected: _modoSeleccionado == modo,
                            selectedColor: AppTheme.neonCyan.withOpacity(0.25),
                            labelStyle: TextStyle(
                              color: _modoSeleccionado == modo
                                  ? AppTheme.neonCyan
                                  : AppTheme.textSecondary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            side: BorderSide(
                              color: _modoSeleccionado == modo
                                  ? AppTheme.neonCyan
                                  : Colors.white12,
                            ),
                            onSelected: (_) {
                              setState(() => _modoSeleccionado = modo);
                            },
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _controller,
                    maxLines: 3,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: const InputDecoration(
                      hintText:
                          'Pega aquí un enlace sospechoso, mensaje de WhatsApp/SMS o contenido de QR...',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().length < 4) {
                        return 'Ingresa una URL o mensaje válido (mínimo 4 caracteres)';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.neonCyan,
                        foregroundColor: AppTheme.bgDeep,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: provider.escaneando
                          ? null
                          : () {
                              if (_formKey.currentState!.validate()) {
                                provider.ejecutarAnalisis(
                                  _controller.text,
                                  _modoSeleccionado,
                                );
                              }
                            },
                      icon: provider.escaneando
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: AppTheme.bgDeep,
                              ),
                            )
                          : const Icon(Icons.security),
                      label: Text(
                        provider.escaneando
                            ? 'ANALIZANDO PATRONES...'
                            : 'EJECUTAR ANÁLISIS IA',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'PRUEBAS RÁPIDAS (CASOS REALES BOLIVIA):',
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _ejemplosBolivia.map((ej) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    backgroundColor: AppTheme.bgCardLight,
                    side: BorderSide(color: AppTheme.neonCyan.withOpacity(0.3)),
                    label: Text(
                      ej['titulo']!,
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    ),
                    onPressed: () {
                      setState(() {
                        _modoSeleccionado = ej['tipo']!;
                        _controller.text = ej['texto']!;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 18),
          if (ultimo != null) ...[
            RiskGaugeWidget(analisis: ultimo),
            if (ultimo.nivel == NivelRiesgo.peligroso) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.neonRed,
                    side: const BorderSide(color: AppTheme.neonRed),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _abrirBloqueaLaEstafaATT,
                  icon: const Icon(Icons.campaign_rounded),
                  label: const Text(
                    'REPORTAR EN "BLOQUEA LA ESTAFA" (ATT BOLIVIA)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return CyberContainer(
      borderColor: color,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: color,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
