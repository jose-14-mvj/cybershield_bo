import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/security_provider.dart';
import 'scanner_screen.dart';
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
    HistoryScreen(),
    SimulatorScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SecurityProvider>();
    final alerta = provider.alertaTiempoReal;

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
              child: Text(
                'CYBERSHIELD BO',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: (provider.escudoActivo
                        ? AppTheme.neonGreen
                        : AppTheme.textSecondary)
                    .withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: provider.escudoActivo
                      ? AppTheme.neonGreen
                      : AppTheme.textSecondary,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 8,
                    color: provider.escudoActivo
                        ? AppTheme.neonGreen
                        : AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    provider.escudoActivo ? '24/7 ACTIVO' : 'PAUSADO',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: provider.escudoActivo
                          ? AppTheme.neonGreen
                          : AppTheme.textSecondary,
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
          if (!kIsWeb && !provider.permisoNotificaciones)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.neonAmber.withOpacity(0.16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.neonAmber),
              ),
              child: Row(
                children: [
                  const Icon(Icons.notifications_active,
                      color: AppTheme.neonAmber, size: 22),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Activa el acceso a notificaciones para escanear WhatsApp y SMS en 2do plano.',
                      style: TextStyle(fontSize: 11, color: Colors.white),
                    ),
                  ),
                  TextButton(
                    onPressed: provider.solicitarPermisoNotificaciones,
                    child: const Text(
                      'ACTIVAR',
                      style: TextStyle(
                        color: AppTheme.neonAmber,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.bgCardLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (provider.escudoActivo
                        ? AppTheme.neonGreen
                        : Colors.white24)
                    .withOpacity(0.4),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.radar_rounded,
                  size: 18,
                  color: provider.escudoActivo
                      ? AppTheme.neonGreen
                      : AppTheme.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    provider.escudoActivo
                        ? 'Escudo 2do plano activo • Ciclos: ${provider.paquetesInspeccionados}'
                        : 'Protección automática en segundo plano desactivada',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textPrimary,
                    ),
                  ),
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
                children: [
                  const Icon(Icons.gpp_bad_rounded,
                      color: AppTheme.neonRed, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'INTERCEPTADO (${alerta.puntajeRiesgo}% RIESGO)',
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
                            color: Colors.white,
                            fontSize: 12,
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
        currentIndex: _currentIndex,
        backgroundColor: AppTheme.bgCard,
        selectedItemColor: AppTheme.neonCyan,
        unselectedItemColor: AppTheme.textSecondary,
        onTap: (index) => setState(() => _currentIndex = index),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.radar),
            label: 'Escáner IA',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_edu),
            label: 'Bitácora',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.psychology_alt),
            label: 'Simulador BO',
          ),
        ],
      ),
    );
  }
}
