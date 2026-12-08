package com.example.cybershield_bo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat

class CyberNotificationListener : NotificationListenerService() {

    companion object {
        const val CHANNEL_ID = "cybershield_urgent_alerts"
        var onNotificationAnalyzed: ((Map<String, Any>) -> Unit)? = null
        private var lastHash: Int = 0
    }

    override fun onCreate() {
        super.onCreate()
        crearCanalUrgente()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return

        if (pkg == packageName || pkg == "android" || pkg == "com.android.systemui") return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
            ?: extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
            ?: ""

        val contenidoCompleto = "$title: $text".trim()
        if (contenidoCompleto.length < 6) return

        val currentHash = contenidoCompleto.hashCode()
        if (currentHash == lastHash) return
        lastHash = currentHash

        val resultado = evaluarRiesgoNativo(contenidoCompleto, pkg)
        val score = resultado["puntajeRiesgo"] as Int

        if (score >= 35) {
            lanzarNotificacionUrgente(
                score = score,
                appOrigen = pkg,
                resumen = contenidoCompleto
            )
        }

        onNotificationAnalyzed?.invoke(resultado)
    }

    private fun evaluarRiesgoNativo(texto: String, appOrigen: String): Map<String, Any> {
        val lower = texto.lowercase()
        var score = 0
        val motivos = mutableListOf<String>()

        val dominiosOficiales = listOf(
            "bnb.com.bo", "bancomercantil.com.bo", "bcp.com.bo", "bancounion.com.bo",
            "bancofie.com.bo", "bancolosol.com.bo", "bancoganadero.com.bo", "tigo.com.bo",
            "entel.bo", "viva.com.bo", "impuestos.gob.bo", "segip.gob.bo", "att.gob.bo"
        )

        val palabrasCriticas = mapOf(
            "bloqueada" to 22, "suspendida" to 22, "token" to 20, "banca movil" to 20,
            "tigo money" to 18, "yape" to 16, "comprobante qr" to 20, "transferencia qr" to 18,
            "impuestos nacionales" to 18, "multa" to 16, "aduana" to 18, "bono" to 15,
            "premio" to 15, "ganaste" to 16, "actualice sus datos" to 22,
            "verifique su cuenta" to 20, "urgente" to 14, "24 horas" to 14, "haga clic" to 12
        )

        for ((palabra, peso) in palabrasCriticas) {
            if (lower.contains(palabra)) {
                score += peso
                motivos.add("Patrón detectado en notificación: \"$palabra\" (+$peso pts)")
            }
        }

        val urlRegex = Regex("""((https?://)|(www\.))[^\s]+|([a-zA-Z0-9-]+\.(com|bo|net|org|xyz|info|site|online|tk|ly|gob\.bo|com\.bo)[^\s]*)""", RegexOption.IGNORE_CASE)
        val urlMatch = urlRegex.find(texto)?.value ?: ""

        if (urlMatch.isNotEmpty()) {
            val esOficial = dominiosOficiales.any { lower.contains(it) }
            if (esOficial) {
                score = (score - 45).coerceIn(0, 100)
                motivos.add(0, "Dominio oficial verificado en lista blanca Bolivia")
            } else {
                val marcas = listOf("bnb", "mercantil", "bcp", "union", "fie", "sol", "ganadero", "tigo", "entel", "viva", "yape", "impuestos", "segip", "aduana", "att")
                for (m in marcas) {
                    if (urlMatch.lowercase().contains(m)) {
                        score += 35
                        motivos.add("Suplantación de marca \"$m\" en enlace externo")
                        break
                    }
                }
                if (urlMatch.lowercase().startsWith("http://")) {
                    score += 18
                    motivos.add("Enlace sin cifrado HTTPS")
                }
                val tldsRiesgo = listOf(".xyz", ".top", ".info", ".club", ".site", ".online", ".tk", "bit.ly", "tinyurl.com")
                if (tldsRiesgo.any { urlMatch.lowercase().contains(it) }) {
                    score += 24
                    motivos.add("Dominio acortado o de alto riesgo de phishing")
                }
            }
        }

        score = score.coerceIn(0, 100)
        val nivel = when {
            score >= 65 -> "peligroso"
            score >= 35 -> "sospechoso"
            else -> "seguro"
        }

        if (motivos.isEmpty()) {
            motivos.add("Notificación analizada sin indicadores de estafa")
        }

        return mapOf(
            "entradaOriginal" to texto,
            "urlDetectada" to if (urlMatch.isEmpty()) "Notificación ($appOrigen)" else urlMatch,
            "puntajeRiesgo" to score,
            "nivel" to nivel,
            "motivosIA" to motivos,
            "tipoEntrada" to "Notificación ($appOrigen)"
        )
    }

    private fun crearCanalUrgente() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Alertas Urgentes CyberShield BO",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Alertas inmediatas cuando se detecta phishing en notificaciones entrantes"
                enableVibration(true)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    private fun lanzarNotificacionUrgente(score: Int, appOrigen: String, resumen: String) {
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val tituloAlerta = if (score >= 65) {
            "🚨 ¡ALERTA URGENTE DE PHISHING ($score%)!"
        } else {
            "⚠️ NOTIFICACIÓN SOSPECHOSA DETECTADA ($score%)"
        }

        val notif = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle(tituloAlerta)
            .setContentText("Origen: $appOrigen • Toca para ver diagnóstico IA")
            .setStyle(NotificationCompat.BigTextStyle().bigText("Riesgo $score% detectado en $appOrigen:\n$resumen"))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setDefaults(Notification.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()

        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(System.currentTimeMillis().toInt(), notif)
    }
}
