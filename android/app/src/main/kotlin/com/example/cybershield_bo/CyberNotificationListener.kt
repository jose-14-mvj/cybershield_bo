package com.example.cybershield_bo

import android.app.Notification
import android.content.ComponentName
import android.os.Build
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.util.concurrent.ConcurrentHashMap

class CyberNotificationListener : NotificationListenerService() {

    companion object {
        @Volatile
        var avisarFlutter: (() -> Unit)? = null
        private val recientes = ConcurrentHashMap<String, Long>()
        private val RE_URL = Regex("(?i)\\b(?:https?://|www\\.)[^\\s<>\"']+")
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        AlertNotifier.crearCanal(this)
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try {
                requestRebind(ComponentName(this, CyberNotificationListener::class.java))
            } catch (_: Exception) {}
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        try {
            if (sbn == null || sbn.packageName == packageName) return
            if (!AlertNotifier.escudoActivo(this)) return
            val extras = sbn.notification?.extras ?: return

            val texto = buildString {
                listOf(
                    Notification.EXTRA_TITLE,
                    Notification.EXTRA_TEXT,
                    Notification.EXTRA_BIG_TEXT,
                    Notification.EXTRA_SUB_TEXT
                ).forEach { clave ->
                    extras.getCharSequence(clave)?.let { append(it).append(' ') }
                }
                extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.forEach {
                    append(it).append(' ')
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.forEach { item ->
                        if (item is Bundle) {
                            item.getCharSequence("text")?.let { append(it).append(' ') }
                        }
                    }
                }
            }

            AlertNotifier.sumarInspeccion(this)

            val enlaces = RE_URL.findAll(texto)
                .map { it.value.trimEnd('.', ',', ';', ':', '!', '?', ')') }
                .distinct()
                .toList()
            if (enlaces.isEmpty()) return

            val origen = nombreApp(sbn.packageName)
            val ahora = System.currentTimeMillis()
            if (recientes.size > 200) recientes.clear()

            for (url in enlaces) {
                val ultimo = recientes[url]
                if (ultimo != null && ahora - ultimo < 15_000L) continue
                recientes[url] = ahora

                val r = PhishingEngine.analizarUrl(this, url, texto.trim())
                AlertNotifier.lanzar(this, r, origen)
                AlertNotifier.guardarPendiente(this, r, "Notificación ($origen)")
            }
            avisarFlutter?.invoke()
        } catch (_: Exception) {}
    }

    private fun nombreApp(paquete: String): String = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(paquete, 0)).toString()
    } catch (_: Exception) {
        paquete
    }
}