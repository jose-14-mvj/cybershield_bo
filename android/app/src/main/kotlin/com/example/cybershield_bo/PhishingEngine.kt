package com.example.cybershield_bo

import android.content.Context
import org.json.JSONObject
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

data class ResultadoAnalisis(
    val entradaOriginal: String,
    val urlDetectada: String,
    val puntaje: Int,
    val nivel: String, // "seguro", "sospechoso", "peligroso"
    val categoria: String,
    val motivos: List<String>,
    val recomendaciones: List<String>
)

object PhishingEngine {

    private var cargado = false
    private var nombres: List<String> = emptyList()
    private var media: DoubleArray = DoubleArray(0)
    private var desv: DoubleArray = DoubleArray(0)
    private var pesos: DoubleArray = DoubleArray(0)
    private var sesgo: Double = 1.758093049549469
    private var umbralSospechoso: Double = 0.6
    private var umbralPeligroso: Double = 0.85
    private var dominiosConfiables: Set<String> = emptySet()

    private val KEYWORDS = listOf(
        "login", "signin", "verify", "secure", "account", "update",
        "bank", "confirm", "password", "paypal", "free", "bonus",
        "webscr", "ebay", "wallet", "token", "bono", "premio", "bloqueo", "tigomoney"
    )
    private val SHORTENERS = setOf(
        "bit.ly", "tinyurl.com", "t.co", "goo.gl", "ow.ly",
        "is.gd", "cutt.ly", "rebrand.ly", "shorturl.at", "rb.gy", "tiny.cc"
    )
    private val RE_ESQUEMA = Regex("^[a-z][a-z0-9+.-]*://")
    private val RE_IPV4 = Regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$")
    private val RE_URL = Regex("(?i)\\b(?:https?://|www\\.)[^\\s<>\"']+")

    @Synchronized
    private fun asegurarModelo(ctx: Context) {
        if (cargado) return
        val json = ctx.assets.open("modelo_phishing.json").bufferedReader().use { it.readText() }
        val o = JSONObject(json)
        fun arr(k: String): DoubleArray {
            val a = o.getJSONArray(k)
            return DoubleArray(a.length()) { a.getDouble(it) }
        }
        val f = o.getJSONArray("features")
        nombres = List(f.length()) { f.getString(it) }
        media = arr("mean")
        desv = arr("std")
        pesos = arr("weights")
        sesgo = o.getDouble("bias")
        umbralSospechoso = o.getDouble("umbral_sospechoso")
        umbralPeligroso = o.getDouble("umbral_peligroso")

        dominiosConfiables = ctx.assets.open("dominios_confiables.txt")
            .bufferedReader().use { it.readLines() }
            .map { it.trim().lowercase() }
            .filter { it.isNotEmpty() && !it.startsWith("#") }
            .toSet()
        cargado = true
    }

    fun extraerEnlaces(texto: String): List<String> =
        RE_URL.findAll(texto)
            .map { it.value.trimEnd('.', ',', ';', ':', '!', '?', ')') }
            .distinct()
            .toList()

    private fun partir(url: String): Pair<String, String> {
        val u = RE_ESQUEMA.replace(url.trim().lowercase(), "")
            .removePrefix("www.")
            .trimEnd('/')
        var fin = u.length
        for (ch in "/?#") {
            val i = u.indexOf(ch)
            if (i != -1) fin = min(fin, i)
        }
        var autoridad = u.substring(0, fin)
        if ('@' in autoridad) autoridad = autoridad.substringAfterLast('@')
        val host = autoridad.substringBefore(':')
        return host to u
    }

    private fun extraerCaracteristicas(url: String): Map<String, Double> {
        val (host, u) = partir(url)
        fun b(v: Boolean) = if (v) 1.0 else 0.0
        return mapOf(
            "url_length" to u.length.toDouble(),
            "host_length" to host.length.toDouble(),
            "num_dots" to u.count { it == '.' }.toDouble(),
            "num_hyphens_host" to host.count { it == '-' }.toDouble(),
            "num_digits" to u.count { it in '0'..'9' }.toDouble(),
            "has_at" to b('@' in u),
            "has_ip" to b(RE_IPV4.matches(host)),
            "num_subdomains" to max(0, host.split('.').size - 2).toDouble(),
            "num_keywords" to KEYWORDS.count { it in u }.toDouble(),
            "is_shortener" to b(host in SHORTENERS),
            "num_slashes" to u.count { it == '/' }.toDouble(),
            "num_equals" to u.count { it == '=' }.toDouble(),
            "num_percent" to u.count { it == '%' }.toDouble()
        )
    }

    private fun esConfiable(host: String): Boolean =
        dominiosConfiables.any { host == it || host.endsWith(".$it") }

    fun analizarUrl(ctx: Context, url: String, contextoTexto: String = url): ResultadoAnalisis {
        asegurarModelo(ctx)
        val limpia = url.trim()
        val host = partir(limpia).first

        if (!host.contains('.')) {
            return ResultadoAnalisis(
                entradaOriginal = contextoTexto,
                urlDetectada = limpia,
                puntaje = 50,
                nivel = "sospechoso",
                categoria = "Enlace invÃ¡lido",
                motivos = listOf("No parece una direcciÃ³n web vÃ¡lida"),
                recomendaciones = listOf("Verifica la direcciÃ³n antes de abrirla.")
            )
        }

        // Revisar aprendizaje previo del usuario en el dispositivo
        try {
            if (Aprendizaje.esBloqueado(ctx, host)) {
                return ResultadoAnalisis(
                    entradaOriginal = contextoTexto,
                    urlDetectada = limpia,
                    puntaje = 98,
                    nivel = "peligroso",
                    categoria = "Bloqueado por aprendizaje",
                    motivos = listOf("Marcaste anteriormente el dominio '$host' como estafa"),
                    recomendaciones = listOf("No abras este enlace ni entregues tus datos.")
                )
            }
            if (Aprendizaje.esConfiable(ctx, host)) {
                return ResultadoAnalisis(
                    entradaOriginal = contextoTexto,
                    urlDetectada = limpia,
                    puntaje = 2,
                    nivel = "seguro",
                    categoria = "Confiable por aprendizaje",
                    motivos = listOf("Marcaste anteriormente '$host' como sitio seguro"),
                    recomendaciones = listOf("Sitio autorizado por ti.")
                )
            }
        } catch (_: Exception) {}

        val c = extraerCaracteristicas(limpia)
        val conTrucos = (c["has_ip"] ?: 0.0) > 0 || (c["has_at"] ?: 0.0) > 0

        // Capa 1: Lista blanca oficial
        if (!conTrucos && esConfiable(host)) {
            return ResultadoAnalisis(
                entradaOriginal = contextoTexto,
                urlDetectada = limpia,
                puntaje = 2,
                nivel = "seguro",
                categoria = "Sitio Verificado",
                motivos = listOf("Pertenece a un sitio conocido y confiable ($host)"),
                recomendaciones = listOf("Dominio legÃ­timo verificado.")
            )
        }

        // Capa 2: Modelo de Regresion Logistica (modelo_phishing.json)
        var z = sesgo
        for (i in nombres.indices) {
            val x = c[nombres[i]] ?: 0.0
            val s = if (desv[i] == 0.0) 1.0 else desv[i]
            z += pesos[i] * ((x - media[i]) / s)
        }
        var prob = 1.0 / (1.0 + exp(-z))

        // Capa 3: Reglas de seguridad
        if (conTrucos) prob = max(prob, 0.95)
        if ((c["is_shortener"] ?: 0.0) > 0) prob = max(prob, 0.65)

        val nivel = when {
            prob >= umbralPeligroso -> "peligroso"
            prob >= umbralSospechoso -> "sospechoso"
            else -> "seguro"
        }

        val m = mutableListOf<String>()
        if ((c["has_ip"] ?: 0.0) > 0) m += "Usa una direcciÃ³n IP en lugar de un dominio"
        if ((c["has_at"] ?: 0.0) > 0) m += "Contiene '@', tÃ©cnica para ocultar el destino real"
        if ((c["is_shortener"] ?: 0.0) > 0) m += "Es un enlace acortado: oculta el destino real"
        if ((c["num_keywords"] ?: 0.0) > 0) m += "Contiene palabras tÃ­picas de phishing (login, verify, bank...)"
        if ((c["num_subdomains"] ?: 0.0) >= 3) m += "Tiene demasiados subdominios"
        if ((c["num_hyphens_host"] ?: 0.0) >= 2) m += "El dominio tiene varios guiones"
        if ((c["url_length"] ?: 0.0) > 75) m += "La URL es inusualmente larga"

        if (nivel == "seguro") {
            m += "No se detectaron seÃ±ales de phishing en el anÃ¡lisis ML"
        } else {
            m += "El dominio '$host' no estÃ¡ en la lista de sitios conocidos"
            m += "El modelo ML detectÃ³ un patrÃ³n similar a sitios de phishing"
        }

        val puntaje = (prob * 100.0).roundToInt().coerceIn(1, 99)
        val categoria = when (nivel) {
            "peligroso" -> "Phishing / Alto Riesgo"
            "sospechoso" -> "Enlace Sospechoso"
            else -> "Enlace Seguro"
        }
        val recs = when (nivel) {
            "peligroso" -> listOf("No lo abras ni ingreses contraseÃ±as o cÃ³digos.", "Elimina el mensaje.")
            "sospechoso" -> listOf("Verifica por un canal oficial antes de abrir este link.")
            else -> listOf("No se hallaron indicadores maliciosos en esta URL.")
        }

        return ResultadoAnalisis(
            entradaOriginal = contextoTexto,
            urlDetectada = limpia,
            puntaje = puntaje,
            nivel = nivel,
            categoria = categoria,
            motivos = m,
            recomendaciones = recs
        )
    }

    fun aPlano(texto: String): String =
        java.text.Normalizer.normalize(texto.lowercase(), java.text.Normalizer.Form.NFD)
            .replace(Regex("\\p{InCombiningDiacriticalMarks}+"), "")
            .replace(Regex("[^a-z0-9\\s]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()

    fun normalizar(url: String): String = partir(url).second

    fun hostDe(url: String): String = partir(url).first

    fun analizar(ctx: Context, texto: String, origen: String): ResultadoAnalisis {
        val enlaces = extraerEnlaces(texto)
        if (enlaces.isNotEmpty()) {
            return analizarUrl(ctx, enlaces.first(), texto)
        }
        return ResultadoAnalisis(
            entradaOriginal = texto,
            urlDetectada = "Texto sin enlace directo",
            puntaje = 5,
            nivel = "seguro",
            categoria = "Mensaje sin URL",
            motivos = listOf("El mensaje no contiene enlaces web"),
            recomendaciones = listOf("Sin enlaces detectados.")
        )
    }
}