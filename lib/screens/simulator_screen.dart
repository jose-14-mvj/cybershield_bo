import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../widgets/cyber_widgets.dart';

class SimulatorScreen extends StatefulWidget {
  const SimulatorScreen({super.key});

  @override
  State<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends State<SimulatorScreen> {
  int _indice = 0;
  int _aciertos = 0;
  bool _respondido = false;

  final _casos = [
    {
      'mensaje':
          'Impuestos Nacionales BO: Tiene una deuda tributaria pendiente. Evite el embargo ingresando a http://impuestos-gob-bo.info/pagos',
      'esPhishing': true,
      'explicacion':
          '¡Correcto! Los sitios oficiales del Estado boliviano siempre terminan en ".gob.bo" (impuestos.gob.bo), nunca en ".info".'
    },
    {
      'mensaje':
          'Para consultar tus puntos o facturas ingresa directamente a la web oficial https://www.entel.bo desde tu navegador.',
      'esPhishing': false,
      'explicacion':
          '¡Exacto! El dominio "entel.bo" usa HTTPS y corresponde al dominio oficial registrado en Bolivia.'
    },
    {
      'mensaje':
          'Comprobante QR recibido por Bs. 1.200. Para acreditar el saldo en tu billetera confirma tu PIN en: https://yape-bolivia-validar.xyz',
      'esPhishing': true,
      'explicacion':
          '¡Bien detectado! Ninguna billetera móvil solicita tu PIN mediante enlaces externos ".xyz" para recibir dinero.'
    },
  ];

  void _responder(bool usuarioDicePhishing) {
    if (_respondido) return;
    setState(() {
      _respondido = true;
      if (usuarioDicePhishing == _casos[_indice]['esPhishing']) {
        _aciertos++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final caso = _casos[_indice];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CyberContainer(
            borderColor: AppTheme.neonPurple,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'SIMULADOR DE CIBERDEFENSA BO',
                  style: TextStyle(
                    color: AppTheme.neonPurple,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                Text(
                  'Aciertos: $_aciertos / ${_casos.length}',
                  style: const TextStyle(
                    color: AppTheme.neonCyan,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          CyberContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CASO #${_indice + 1} DE ${_casos.length}',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.bgDeep,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    caso['mensaje'].toString(),
                    style: const TextStyle(fontSize: 14, height: 1.4),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.neonRed,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _responder(true),
                        icon: const Icon(Icons.gpp_bad),
                        label: const Text('ES PHISHING'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.neonGreen,
                          foregroundColor: AppTheme.bgDeep,
                        ),
                        onPressed: () => _responder(false),
                        icon: const Icon(Icons.verified_user),
                        label: const Text('ES LEGÍTIMO'),
                      ),
                    ),
                  ],
                ),
                if (_respondido) ...[
                  const SizedBox(height: 16),
                  Text(
                    caso['explicacion'].toString(),
                    style: const TextStyle(
                      color: AppTheme.neonCyan,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        setState(() {
                          _respondido = false;
                          _indice = (_indice + 1) % _casos.length;
                        });
                      },
                      child: const Text('SIGUIENTE CASO →'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
