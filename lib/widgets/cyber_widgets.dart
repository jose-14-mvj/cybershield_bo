import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../models/analisis_model.dart';
import '../providers/security_provider.dart';
import '../services/phishing_ai_service.dart';

class CyberContainer extends StatelessWidget {
  final Widget child;
  final Color borderColor;
  final EdgeInsetsGeometry padding;

  const CyberContainer({
    super.key,
    required this.child,
    this.borderColor = AppTheme.neonCyan,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppTheme.bgCard.withOpacity(0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor.withOpacity(0.45), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: borderColor.withOpacity(0.12),
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: child,
    );
  }
}

class RiskGaugeWidget extends StatelessWidget {
  final AnalisisModel analisis;
  final bool mostrarFeedback;

  const RiskGaugeWidget({
    super.key,
    required this.analisis,
    this.mostrarFeedback = true,
  });

  Color get _color {
    switch (analisis.nivel) {
      case NivelRiesgo.seguro:
        return AppTheme.neonGreen;
      case NivelRiesgo.sospechoso:
        return AppTheme.neonAmber;
      case NivelRiesgo.peligroso:
        return AppTheme.neonRed;
    }
  }

  String get _etiqueta {
    switch (analisis.nivel) {
      case NivelRiesgo.seguro:
        return 'ENTORNO SEGURO';
      case NivelRiesgo.sospechoso:
        return 'RIESGO SOSPECHOSO';
      case NivelRiesgo.peligroso:
        return 'AMENAZA DE PHISHING';
    }
  }

  IconData get _icono {
    switch (analisis.nivel) {
      case NivelRiesgo.seguro:
        return Icons.verified_user_rounded;
      case NivelRiesgo.sospechoso:
        return Icons.warning_amber_rounded;
      case NivelRiesgo.peligroso:
        return Icons.gpp_bad_rounded;
    }
  }

  Future<void> _feedback(BuildContext context, bool esEstafa) async {
    final provider = context.read<SecurityProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await provider.marcarFeedback(analisis, esEstafa);
    messenger.showSnackBar(SnackBar(
      content: Text(ok
          ? (esEstafa
              ? 'Aprendido: este dominio se marcará como estafa'
              : 'Aprendido: este dominio se marcará como seguro')
          : 'No se pudo registrar el dominio'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final puedeEnsenar =
        mostrarFeedback && PhishingAIService.esHostValido(analisis.urlDetectada);

    return CyberContainer(
      borderColor: _color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 68,
                    height: 68,
                    child: CircularProgressIndicator(
                      value: analisis.puntajeRiesgo / 100,
                      strokeWidth: 7,
                      backgroundColor: Colors.white10,
                      valueColor: AlwaysStoppedAnimation<Color>(_color),
                    ),
                  ),
                  Text(
                    '${analisis.puntajeRiesgo}%',
                    style: TextStyle(
                      color: _color,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(_icono, color: _color, size: 20),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _etiqueta,
                            style: TextStyle(
                              color: _color,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      analisis.categoria,
                      style: TextStyle(
                        color: _color,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Objetivo: ${analisis.urlDetectada}',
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
            ],
          ),
          const Divider(color: Colors.white12, height: 24),
          const Text(
            'POR QUÉ ES RIESGOSO (MOTOR IA BO-2026):',
            style: TextStyle(
              color: AppTheme.neonCyan,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          ...analisis.motivosIA.map(
            (motivo) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Text(
                motivo,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ),
          ),
          if (analisis.recomendaciones.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'QUÉ HACER AHORA:',
              style: TextStyle(
                color: AppTheme.neonPurple,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 6),
            ...analisis.recomendaciones.map(
              (r) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '👉 $r',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12.5,
                    height: 1.3,
                  ),
                ),
              ),
            ),
          ],
          if (puedeEnsenar) ...[
            const Divider(color: Colors.white12, height: 22),
            const Text(
              '¿La IA se equivocó? Enséñale:',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.neonRed,
                      side: const BorderSide(color: AppTheme.neonRed),
                    ),
                    onPressed: () => _feedback(context, true),
                    child: const Text('ES ESTAFA', style: TextStyle(fontSize: 11)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.neonGreen,
                      side: const BorderSide(color: AppTheme.neonGreen),
                    ),
                    onPressed: () => _feedback(context, false),
                    child: const Text('ES SEGURO', style: TextStyle(fontSize: 11)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
