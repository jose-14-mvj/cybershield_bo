package com.example.cybershield_bo

import android.app.Notification
import android.content.ComponentName
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class CyberNotificationListener : NotificationListenerService() {

    companion object {
        @Volatile
        var avisarFlutter: (() -> Unit)? = null
        private val recientes = LinkedHashMap<Int, Long>()
        private val NOMBRES = mapOf(
            "com.whatsapp" to "WhatsApp",
            "com.whatsapp.w4b" to "WhatsApp Business",
            "com.google.android.apps.messaging" to "Mensajes",
            "com.samsung.android.messaging" to "Mensajes",
            "com.android.mms" to "Mensajes",
            "org.telegram.messenger" to "Telegram",
            "com.facebook.orca" to "Messenger",
            "com.facebook.katana" to "Facebook",
            "com.instagram.android" to "Instagram",
            "com.google.android.gm" to "Gmail",
            "com.tigo.tigomoney" to "Tigo Money"
        )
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
            } catch (e: Exception) {
            }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        try {
            procesar(sbn)
        } catch (e: Exception) {
        }
    }

    private fun procesar(sbn: StatusBarNotification?) {
        if (sbn == null) return
        if (!AlertNotifier.escudoActivo(this)) return
        val pkg = sbn.packageName ?: return
        if (pkg == packageName || pkg == "android" || pkg == "com.android.systemui") return
        val n = sbn.notification ?: return
        if ((n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        if ((n.flags and Notification.FLAG_ONGOING_EVENT) != 0) return
        val ex = n.extras ?: return

        val partes = LinkedHashSet<String>()
        val claves = listOf(
            Notification.EXTRA_TITLE, Notification.EXTRA_TEXT,
            Notification.EXTRA_BIG_TEXT, Notification.EXTRA_SUB_TEXT
        )
        for (k in claves) {
            val t = ex.getCharSequence(k)?.toString()?.trim() ?: ""
            if (t.isNotEmpty()) partes.add(t)
        }
        val lineas = ex.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
        if (lineas != null) {
            for (l in lineas) {
                val t = l.toString().trim()
                if (t.isNotEmpty()) partes.add(t)
            }
        }
        val contenido = partes.joinToString("\n")
        if (contenido.length < 6) return

        val h = (pkg + contenido).hashCode()
        val ahora = System.currentTimeMillis()
        synchronized(recientes) {
            val t = recientes[h]
            if (t != null && ahora - t < 60000L) return
            recientes[h] = ahora
            if (recientes.size > 40) {
                val iter = recientes.keys.iterator()
                iter.next()
                iter.remove()
            }
        }

        AlertNotifier.sumarInspeccion(this)
        val origen = NOMBRES[pkg] ?: pkg
        val r = PhishingEngine.analizar(this, contenido, "Notificación ($origen)")
        if (r.nivel != "seguro") {
            AlertNotifier.lanzar(this, r, origen)
            AlertNotifier.guardarPendiente(this, r, "Notificación ($origen)")
            avisarFlutter?.invoke()
        }
    }
}