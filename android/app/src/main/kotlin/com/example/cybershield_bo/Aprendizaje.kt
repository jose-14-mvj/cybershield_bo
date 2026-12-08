package com.example.cybershield_bo

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.roundToInt

object Aprendizaje {
    private const val PREFS = "cybershield_native"
    private const val CLAVE = "aprendizaje"
    private val STOP = setOf(
        "que", "los", "las", "por", "con", "una", "del", "sus", "para", "este",
        "esta", "como", "pero", "mas", "muy", "http", "https", "www", "com"
    )

    class Modelo {
        val malos = linkedSetOf<String>()
        val buenos = linkedSetOf<String>()
        val tokens = HashMap<String, IntArray>()
        var nEsc = 0
        var nSeg = 0
    }

    private var cache: Modelo? = null

    @Synchronized
    fun cargar(ctx: Context): Modelo {
        val c = cache
        if (c != null) return c
        val m = Modelo()
        try {
            val sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val s = sp.getString(CLAVE, null)
            if (s != null) {
                val j = JSONObject(s)
                m.nEsc = j.optInt("nEsc", 0)
                m.nSeg = j.optInt("nSeg", 0)
                val ma = j.optJSONArray("malos")
                if (ma != null) {
                    for (i in 0 until ma.length()) m.malos.add(ma.getString(i))
                }
                val bu = j.optJSONArray("buenos")
                if (bu != null) {
                    for (i in 0 until bu.length()) m.buenos.add(bu.getString(i))
                }
                val tk = j.optJSONObject("tokens")
                if (tk != null) {
                    val ks = tk.keys()
                    while (ks.hasNext()) {
                        val k = ks.next()
                        val a = tk.getJSONArray(k)
                        m.tokens[k] = intArrayOf(a.getInt(0), a.getInt(1))
                    }
                }
            }
        } catch (e: Exception) {
        }
        cache = m
        return m
    }

    private fun aJson(m: Modelo): String {
        val j = JSONObject()
        j.put("nEsc", m.nEsc)
        j.put("nSeg", m.nSeg)
        j.put("malos", JSONArray(m.malos.toList()))
        j.put("buenos", JSONArray(m.buenos.toList()))
        val tk = JSONObject()
        for ((k, v) in m.tokens) tk.put(k, JSONArray(listOf(v[0], v[1])))
        j.put("tokens", tk)
        return j.toString()
    }

    @Synchronized
    fun exportarJson(ctx: Context): String = aJson(cargar(ctx))

    fun tokensDe(texto: String): Set<String> {
        val plano = PhishingEngine.aPlano(PhishingEngine.normalizar(texto))
        val out = LinkedHashSet<String>()
        for (t in plano.trim().split(" ")) {
            if (t.length < 3 || t.length > 20) continue
            if (t.all { it.isDigit() }) continue
            if (STOP.contains(t)) continue
            out.add(t)
        }
        return out
    }

    @Synchronized
    fun aprender(ctx: Context, texto: String, url: String, esEstafa: Boolean) {
        val m = cargar(ctx)
        val host = PhishingEngine.hostDe(url)
        if (host.contains(".") && Regex("^[a-z0-9.\\-]+$").matches(host)) {
            if (esEstafa) {
                m.malos.add(host)
                m.buenos.remove(host)
            } else {
                m.buenos.add(host)
                m.malos.remove(host)
            }
        }
        val idx = if (esEstafa) 0 else 1
        for (t in tokensDe(texto)) {
            val a = m.tokens.getOrPut(t) { IntArray(2) }
            a[idx] = a[idx] + 1
        }
        if (esEstafa) m.nEsc++ else m.nSeg++
        if (m.tokens.size > 4000) {
            val iter = m.tokens.entries.iterator()
            while (iter.hasNext()) {
                val e = iter.next()
                if (e.value[0] + e.value[1] <= 1) iter.remove()
            }
        }
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(CLAVE, aJson(m)).apply()
    }

    fun puntos(ctx: Context, texto: String): Pair<Int, String>? {
        val m = cargar(ctx)
        if (m.nEsc < 2 || m.nSeg < 2) return null
        val vals = mutableListOf<Double>()
        for (t in tokensDe(texto)) {
            val c = m.tokens[t] ?: continue
            if (c[0] + c[1] < 2) continue
            val pe = (c[0] + 1.0) / (m.nEsc + 2.0)
            val ps = (c[1] + 1.0) / (m.nSeg + 2.0)
            vals.add(ln(pe / ps))
        }
        if (vals.isEmpty()) return null
        vals.sortByDescending { abs(it) }
        var suma = 0.0
        for (v in vals.take(10)) suma += v
        var pts = (suma * 4).roundToInt()
        if (pts > 25) pts = 25
        if (pts < -25) pts = -25
        if (abs(pts) < 8) return null
        val txt = if (pts > 0) "ðŸ§  Aprendido de tus reportes: se parece a mensajes que marcaste como estafa"
        else "ðŸ§  Aprendido de tus reportes: se parece a mensajes que marcaste como seguros"
        return Pair(pts, txt)
    }

    fun esBloqueado(ctx: Context, host: String): Boolean {
        val h = host.trim().lowercase().removePrefix("www.")
        val sp = ctx.getSharedPreferences("cybershield_aprendizaje", Context.MODE_PRIVATE)
        val set = sp.getStringSet("bloqueados", emptySet()) ?: emptySet()
        return set.any { h == it || h.endsWith(".$it") }
    }

    fun esConfiable(ctx: Context, host: String): Boolean {
        val h = host.trim().lowercase().removePrefix("www.")
        val sp = ctx.getSharedPreferences("cybershield_aprendizaje", Context.MODE_PRIVATE)
        val set = sp.getStringSet("confiables", emptySet()) ?: emptySet()
        return set.any { h == it || h.endsWith(".$it") }
    }
}