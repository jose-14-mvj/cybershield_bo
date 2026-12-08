package com.example.cybershield_bo

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

object AlertNotifier {
    const val CANAL = "cybershield_alertas_v4"
    private const val PREFS = "cybershield_native"

    fun crearCanal(ctx: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val canal = NotificationChannel(CANAL, "Escudo en Tiempo Real CyberShield", NotificationManager.IMPORTANCE_HIGH)
            canal.description = "Analiza cada enlace entrante en tiempo real"
            canal.enableVibration(true)
            canal.vibrationPattern = longArrayOf(0, 250, 120, 250)
            canal.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            nm.createNotificationChannel(canal)
        }
    }

    private fun accion(ctx: Context, r: ResultadoAnalisis, nid: Int, esEstafa: Boolean): PendingIntent {
        val i = Intent(ctx, FeedbackReceiver::class.java)
        i.action = if (esEstafa) "cybershield.FB_ESTAFA" else "cybershield.FB_SEGURO"
        i.putExtra("esEstafa", esEstafa)
        i.putExtra("texto", r.entradaOriginal.take(1500))
        i.putExtra("url", r.urlDetectada)
        i.putExtra("nid", nid)
        val code = (kotlin.math.abs(nid) % 1000000000) * 2 + (if (esEstafa) 0 else 1)
        return PendingIntent.getBroadcast(ctx, code, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun lanzar(ctx: Context, r: ResultadoAnalisis, origen: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS)
            != PackageManager.PERMISSION_GRANTED
        ) return

        crearCanal(ctx)
        val intent = Intent(ctx, MainActivity::class.java)
        intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        val pi = PendingIntent.getActivity(ctx, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        val titulo = when (r.nivel) {
            "peligroso" -> "🚨 MUY MALO / PHISHING (${r.puntaje}%) • $origen"
            "sospechoso" -> "⚠️ ENLACE INSEGURO (${r.puntaje}%) • $origen"
            else -> "✅ ENLACE SEGURO (${r.puntaje}%) • $origen"
        }

        val nid = r.urlDetectada.hashCode()
        val accionEstafa = accion(ctx, r, nid, true)
        val accionSeguro = accion(ctx, r, nid, false)

        val motivo = if (r.motivos.isNotEmpty()) r.motivos[0] else r.categoria
        val sb = StringBuilder()
        sb.append("Link en ").append(origen).append(": ").append(r.urlDetectada).append("\n")
        sb.append("Riesgo ML: ").append(r.puntaje).append("% • ").append(motivo)

        val notif = NotificationCompat.Builder(ctx, CANAL)
            .setSmallIcon(
                if (r.nivel == "seguro") android.R.drawable.ic_dialog_info
                else android.R.drawable.ic_dialog_alert
            )
            .setContentTitle(titulo)
            .setContentText("${r.urlDetectada} — $motivo")
            .setStyle(NotificationCompat.BigTextStyle().bigText(sb.toString()))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .addAction(0, "🚫 Es estafa", accionEstafa)
            .addAction(0, "✅ Es seguro", accionSeguro)
            .setContentIntent(pi)
            .build()

        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(nid, notif)
    }

    @Synchronized
    fun guardarPendiente(ctx: Context, r: ResultadoAnalisis, tipo: String) {
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val arr = try { JSONArray(sp.getString("pendientes", "[]")) } catch (_: Exception) { JSONArray() }
        val o = JSONObject()
        o.put("id", UUID.randomUUID().toString())
        o.put("entradaOriginal", r.entradaOriginal)
        o.put("urlDetectada", r.urlDetectada)
        o.put("puntajeRiesgo", r.puntaje)
        o.put("nivel", r.nivel)
        o.put("categoria", r.categoria)
        o.put("motivosIA", JSONArray(r.motivos))
        o.put("recomendaciones", JSONArray(r.recomendaciones))
        o.put("tipoEntrada", tipo)
        o.put("fechaMs", System.currentTimeMillis())
        arr.put(o)
        val rec = JSONArray()
        val ini = maxOf(0, arr.length() - 50)
        for (i in ini until arr.length()) rec.put(arr.get(i))
        sp.edit().putString("pendientes", rec.toString()).apply()
    }

    @Synchronized
    fun obtenerEstado(ctx: Context): Map<String, Any> {
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val pend = sp.getString("pendientes", "[]") ?: "[]"
        val insp = sp.getInt("inspeccionadas", 0)
        sp.edit().putString("pendientes", "[]").apply()
        return mapOf("pendientes" to pend, "inspeccionadas" to insp)
    }

    @Synchronized
    fun sumarInspeccion(ctx: Context) {
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        sp.edit().putInt("inspeccionadas", sp.getInt("inspeccionadas", 0) + 1).apply()
    }

    fun escudoActivo(ctx: Context): Boolean =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("escudo_activo", true)

    fun setEscudo(ctx: Context, activo: Boolean) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean("escudo_activo", activo).apply()
    }
}