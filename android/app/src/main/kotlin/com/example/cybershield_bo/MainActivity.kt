package com.example.cybershield_bo

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.text.TextUtils
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val NOMBRE_CANAL = "cybershield_bo/notifications"
    private var canal: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pedirPermisoNotificaciones()
        AlertNotifier.crearCanal(this)

        val mc = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOMBRE_CANAL)
        canal = mc
        CyberNotificationListener.avisarFlutter = {
            runOnUiThread { canal?.invokeMethod("hayNuevos", null) }
        }

        mc.setMethodCallHandler { call, result ->
            when (call.method) {
                "tienePermisoListener" -> result.success(listenerHabilitado())
                "abrirAjustesListener" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(true)
                }
                "abrirAjustesApp" -> {
                    val i = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                    startActivity(i)
                    result.success(true)
                }
                "obtenerEstado" -> result.success(AlertNotifier.obtenerEstado(this))
                "obtenerAprendizaje" -> result.success(Aprendizaje.exportarJson(this))
                "aprender" -> {
                    Aprendizaje.aprender(
                        this,
                        call.argument<String>("texto") ?: "",
                        call.argument<String>("url") ?: "",
                        call.argument<Boolean>("esEstafa") ?: true
                    )
                    result.success(true)
                }
                "setEscudo" -> {
                    AlertNotifier.setEscudo(this, call.argument<Boolean>("activo") ?: true)
                    result.success(true)
                }
                "probarAlerta" -> {
                    val texto = call.argument<String>("texto")
                        ?: "URGENTE Banco Union: su cuenta fue suspendida. Actualice sus datos y token en http://banco-union-bo-seguridad.xyz en 24 horas"
                    val r = PhishingEngine.analizar(this, texto, "Prueba de alerta")
                    AlertNotifier.lanzar(this, r, "Prueba")
                    AlertNotifier.guardarPendiente(this, r, "Prueba de alerta")
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        CyberNotificationListener.avisarFlutter = null
        canal = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun pedirPermisoNotificaciones() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) {
                ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 101)
            }
        }
    }

    private fun listenerHabilitado(): Boolean {
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
        if (!TextUtils.isEmpty(flat)) {
            for (name in flat.split(":")) {
                val cn = ComponentName.unflattenFromString(name)
                if (cn != null && TextUtils.equals(packageName, cn.packageName)) return true
            }
        }
        return false
    }
}