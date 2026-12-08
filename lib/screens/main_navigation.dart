import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/security_provider.dart';
import 'scanner_screen.dart';
import 'qr_screen.dart';
import 'history_screen.dart';
import 'simulator_screen.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    ScannerScreen(),
    QrScreen(),
    HistoryScreen(),
    SimulatorScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SecurityProvider>();
    final alerta = provider.alertaTiempoReal;
    final sinPermiso = !kIsWeb && !provider.permisoNotificaciones;

    Color colorEstado;
    String textoEstado;
    if (!provider.escudoActivo) {
      colorEstado = AppTheme.textSecondary;
      textoEstado = 'PAUSADO';
    } else if (sinPermiso) {
      colorEstado = AppTheme.neonAmber;
      textoEstado = 'SIN PERMISO';
    } else {
      colorEstado = AppTheme.neonGreen;
      textoEstado = 'PROTEGIDO';
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppTheme.neonCyan.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.neonCyan),
              ),
              child: const Icon(Icons.shield_moon_rounded,
                  color: AppTheme.neonCyan, size: 22),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('CYBERSHIELD BO', overflow: TextOverflow.ellipsis),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: colorEstado.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: colorEstado),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 8, color: colorEstado),
                  const SizedBox(width: 6),
                  Text(
                    textoEstado,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: colorEstado,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (sinPermiso)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.neonAmber.withOpacity(0.16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.neonAmber),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Para avisarte en tiempo real de estafas en WhatsApp, SMS y otras apps, activa el acceso a notificaciones.',
                    style: TextStyle(fontSize: 11, color: Colors.white),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: provider.solicitarPermisoNotificaciones,
                        child: const Text('ACTIVAR',
                            style: TextStyle(
                                color: AppTheme.neonAmber,
                                fontWeight: FontWeight.bold,
                                fontSize: 11)),
                      ),
                      TextButton(
                        onPressed: provider.abrirAjustesApp,
                        child: const Text('¿BLOQUEADO? AJUSTES DE LA APP',
                            style: TextStyle(
                                color: AppTheme.textSecondary, fontSize: 10)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.bgCardLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colorEstado.withOpacity(0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.radar_rounded, size: 18, color: colorEstado),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    provider.escudoActivo
                        ? 'Escudo activo • Notificaciones revisadas: ${provider.notificacionesRevisadas}'
                        : 'Protección automática desactivada',
                    style: const TextStyle(
                        fontSize: 11, color: AppTheme.textPrimary),
                  ),
                ),
                if (!kIsWeb)
                  TextButton(
                    onPressed: provider.probarAlerta,
                    child: const Text('PROBAR',
                        style: TextStyle(
                            color: AppTheme.neonCyan,
                            fontSize: 10,
                            fontWeight: FontWeight.bold)),
                  ),
                SizedBox(
                  height: 24,
                  child: Switch(
                    value: provider.escudoActivo,
                    activeColor: AppTheme.neonGreen,
                    onChanged: provider.alternarEscudo,
                  ),
                ),
              ],
            ),
          ),
          if (alerta != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.neonRed.withOpacity(0.18),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.neonRed, width: 1.5),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.gpp_bad_rounded,
                      color: AppTheme.neonRed, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${alerta.categoria.toUpperCase()} (${alerta.puntajeRiesgo}%)',
                          style: const TextStyle(
                            color: AppTheme.neonRed,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          alerta.urlDetectada,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        ...alerta.motivosIA.take(3).map(
                              (m) => Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  m,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 11),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close,
                        color: Colors.white70, size: 18),
                    onPressed: provider.descartarAlertaTiempoReal,
                  ),
                ],
              ),
            ),
          Expanded(child: _screens[_currentIndex]),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _currentIndex,
        backgroundColor: AppTheme.bgCard,
        selectedItemColor: AppTheme.neonCyan,
        unselectedItemColor: AppTheme.textSecondary,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        onTap: (index) => setState(() => _currentIndex = index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.radar), label: 'Escáner IA'),
          BottomNavigationBarItem(
              icon: Icon(Icons.qr_code_scanner), label: 'Escáner QR'),
          BottomNavigationBarItem(
              icon: Icon(Icons.history_edu), label: 'Bitácora'),
          BottomNavigationBarItem(
              icon: Icon(Icons.psychology_alt), label: 'Simulador'),
        ],
      ),
    );
  }
}