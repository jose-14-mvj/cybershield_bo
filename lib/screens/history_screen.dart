import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../models/analisis_model.dart';
import '../providers/security_provider.dart';
import '../widgets/cyber_widgets.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  Color _colorNivel(NivelRiesgo n) {
    switch (n) {
      case NivelRiesgo.seguro:
        return AppTheme.neonGreen;
      case NivelRiesgo.sospechoso:
        return AppTheme.neonAmber;
      case NivelRiesgo.peligroso:
        return AppTheme.neonRed;
    }
  }

  void _detalle(BuildContext context, AnalisisModel item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgDeep,
      builder: (ctx) => Consumer<SecurityProvider>(
        builder: (c, p, _) {
          final actual =
              p.historial.firstWhere((e) => e.id == item.id, orElse: () => item);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: RiskGaugeWidget(analisis: actual),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SecurityProvider>();
    final lista = provider.historial;

    if (lista.isEmpty) {
      return const Center(
        child: Text(
          'Aún no existen análisis registrados en la bitácora.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'REGISTROS (${lista.length}) • IA APRENDIÓ DE ${provider.ejemplosAprendidos} REPORTES',
                  style: const TextStyle(
                    color: AppTheme.neonCyan,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: provider.limpiarTodo,
                icon: const Icon(Icons.delete_sweep,
                    color: AppTheme.neonRed, size: 18),
                label: const Text(
                  'Limpiar',
                  style: TextStyle(color: AppTheme.neonRed, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Toca un registro para ver los motivos y enseñarle a la IA.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: lista.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final item = lista[index];
              final color = _colorNivel(item.nivel);
              return InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _detalle(context, item),
                child: CyberContainer(
                  borderColor: color,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: color.withOpacity(0.18),
                        child: Text(
                          '${item.puntajeRiesgo}%',
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.urlDetectada,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${item.tipoEntrada} • ${item.motivosIA.isNotEmpty ? item.motivosIA.first : item.categoria}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close,
                            color: AppTheme.textSecondary, size: 18),
                        onPressed: () => provider.eliminarRegistro(item.id),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}