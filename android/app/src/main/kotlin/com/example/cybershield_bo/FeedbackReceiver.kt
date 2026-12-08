package com.example.cybershield_bo

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.widget.Toast

class FeedbackReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val esEstafa = intent.getBooleanExtra("esEstafa", true)
        val texto = intent.getStringExtra("texto") ?: ""
        val url = intent.getStringExtra("url") ?: ""
        val nid = intent.getIntExtra("nid", -1)
        Aprendizaje.aprender(ctx, texto, url, esEstafa)
        if (nid != -1) {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(nid)
        }
        Toast.makeText(
            ctx,
            if (esEstafa) "Aprendido: marcado como estafa" else "Aprendido: marcado como seguro",
            Toast.LENGTH_SHORT
        ).show()
        CyberNotificationListener.avisarFlutter?.invoke()
    }
}