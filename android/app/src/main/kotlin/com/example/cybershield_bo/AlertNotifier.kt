package com.example.cybershield_bo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

object AlertNotifier {
    const val CANAL = "cybershield_alertas_v2"
    private const val PREFS = "cybershield_native"

    fun crearCanal(ctx: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val canal = NotificationChannel(CANAL, "Alertas urgentes de phishing", NotificationManager.IMPORTANCE_HIGH)
            canal.description = "Avisos inmediatos con los motivos del riesgo"
            canal.enableVibration(true)
            canal.vibrationPattern = longArrayOf(0, 300, 150, 300, 150, 600)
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
        val code = (nid % 1000000000) * 2 + (if (esEstafa) 0 else 1)
        return PendingIntent.getBroadcast(ctx, code, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun lanzar(ctx: Context, r: ResultadoAnalisis, origen: String) {
        crearCanal(ctx)
        val intent = Intent(ctx, MainActivity::class.java)
        intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        val pi = PendingIntent.getActivity(ctx, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val titulo = if (r.nivel == "peligroso") "🚨 PHISHING PROBABLE (${r.puntaje}%) en $origen"
        else "⚠️ Mensaje sospechoso (${r.puntaje}%) en $origen"
        val top = r.motivos.filter { !it.startsWith("✅") }.take(4)
        val corto = if (top.isNotEmpty()) top[0] else r.categoria
        val nid = (System.currentTimeMillis() % 2000000000L).toInt()
        val accionEstafa = accion(ctx, r, nid, true)
        val accionSeguro = accion(ctx, r, nid, false)
        val sb = StringBuilder()
        sb.append(r.categoria).append("\n")
        for (m in top) sb.append(m).append("\n")
        if (r.recomendaciones.isNotEmpty()) sb.append("👉 ").append(r.recomendaciones[0])
        val notif = NotificationCompat.Builder(ctx, CANAL)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle(titulo)
            .setContentText(corto)
            .setStyle(NotificationCompat.BigTextStyle().bigText(sb.toString().trim()))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .addAction(0, "🚫 Es estafa", accionEstafa)
            .addAction(0, "✅ No lo es", accionSeguro)
            .setContentIntent(pi)
            .build()
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(nid, notif)
    }

    @Synchronized
    fun guardarPendiente(ctx: Context, r: ResultadoAnalisis, tipo: String) {
        val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val arr = try { JSONArray(sp.getString("pendientes", "[]")) } catch (e: Exception) { JSONArray() }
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