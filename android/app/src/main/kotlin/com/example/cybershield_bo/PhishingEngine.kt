package com.example.cybershield_bo

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.text.Normalizer

class ResultadoAnalisis(
    val entradaOriginal: String,
    val urlDetectada: String,
    val puntaje: Int,
    val nivel: String,
    val categoria: String,
    val motivos: List<String>,
    val recomendaciones: List<String>
)

private fun icono(pts: Int): String = if (pts >= 25) "🔴" else if (pts >= 15) "🟠" else "🟡"

object PhishingEngine {
    private class Senal(val id: String, val categoria: String, val peso: Int, val explicacion: String, val patrones: List<String>)
    private class Marca(val nombre: String, val fuertes: List<String>, val exactos: List<String>, val dominios: List<String>)
    private class Partes(val esquema: String, val host: String, val tieneArroba: Boolean, val puerto: String, val ruta: String)
    private class ResUrl(val url: String) {
        var score = 0
        var oficial = false
        var marca: String? = null
        val motivos = mutableListOf<Pair<Int, String>>()
        fun add(pts: Int, texto: String) {
            score += pts
            motivos.add(Pair(pts, icono(pts) + " " + texto))
        }
    }

    private var cargado = false
    private var umbralSospechoso = 30
    private var umbralPeligroso = 60
    private val senales = mutableListOf<Senal>()
    private val marcas = mutableListOf<Marca>()
    private var acortadores = listOf<String>()
    private var tlds = listOf<String>()
    private var palabrasDominio = listOf<String>()
    private var extPeligrosas = listOf<String>()
    private var oficiales = listOf<String>()

    private val urlRegex = Regex(
        """(?:https?://|www\.)[^\s<>\x22\x27]+|\b[a-z0-9][a-z0-9\-]*(?:\.[a-z0-9\-]+)*\.(?:com\.bo|gob\.bo|com|bo|net|org|xyz|info|site|online|tk|ly|top|club|click|pw|cc|link|app|me|co|io|ru|cn|shop|live|vip|icu|buzz)\b(?:[:/][^\s<>\x22\x27]*)?""",
        RegexOption.IGNORE_CASE
    )

    private fun leerAsset(ctx: Context, ruta: String): String =
        ctx.assets.open(ruta).bufferedReader(Charsets.UTF_8).use { it.readText() }.removePrefix("\uFEFF")

    private fun lista(a: JSONArray?): List<String> {
        if (a == null) return emptyList()
        val r = mutableListOf<String>()
        for (i in 0 until a.length()) r.add(a.getString(i))
        return r
    }

    @Synchronized
    private fun cargar(ctx: Context) {
        if (cargado) return
        val j = JSONObject(leerAsset(ctx, "flutter_assets/assets/modelo_phishing.json"))
        umbralSospechoso = j.optInt("umbral_sospechoso", 30)
        umbralPeligroso = j.optInt("umbral_peligroso", 60)
        val ss = j.getJSONArray("senales_texto")
        for (i in 0 until ss.length()) {
            val o = ss.getJSONObject(i)
            senales.add(Senal(o.getString("id"), o.getString("categoria"), o.getInt("peso"), o.getString("explicacion"), lista(o.optJSONArray("patrones"))))
        }
        val ms = j.getJSONArray("marcas")
        for (i in 0 until ms.length()) {
            val o = ms.getJSONObject(i)
            marcas.add(Marca(o.getString("nombre"), lista(o.optJSONArray("fuertes")), lista(o.optJSONArray("exactos")), lista(o.optJSONArray("dominios"))))
        }
        acortadores = lista(j.optJSONArray("acortadores"))
        tlds = lista(j.optJSONArray("tlds_riesgosos"))
        palabrasDominio = lista(j.optJSONArray("palabras_en_dominio"))
        extPeligrosas = lista(j.optJSONArray("extensiones_peligrosas"))
        val txt = leerAsset(ctx, "flutter_assets/assets/dominios_confiables.txt")
        val conf = txt.lines().map { it.trim().lowercase() }.filter { it.isNotEmpty() }
        oficiales = (conf + marcas.flatMap { it.dominios }).distinct()
        cargado = true
    }

    private fun aprendidos(ctx: Context, clave: String): Set<String> {
        val sp = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        return (sp.getString(clave, "") ?: "").split(",").filter { it.isNotEmpty() }.toSet()
    }

    fun normalizar(s: String): String {
        val n = Normalizer.normalize(s.lowercase(), Normalizer.Form.NFD)
        return n.replace(Regex("\\p{Mn}+"), "")
    }

    fun aPlano(norm: String): String = " " + norm.replace(Regex("[^a-z0-9]+"), " ") + " "

    private fun buscar(plano: String, patrones: List<String>): String? {
        for (p in patrones) {
            val wild = p.endsWith("*")
            val base = if (wild) p.dropLast(1) else p
            val needle = if (wild) " $base" else " $base "
            if (plano.contains(needle)) return base
        }
        return null
    }

    private fun extraerUrls(texto: String): List<String> {
        val res = mutableListOf<String>()
        for (m in urlRegex.findAll(texto)) {
            if (m.range.first > 0 && texto[m.range.first - 1] == '@') continue
            val u = m.value.trimEnd('.', ',', ';', ':', ')', '!', '?', ']', '"', '\'')
            if (u.length >= 4 && !res.contains(u)) res.add(u)
        }
        return res
    }

    private fun partir(url: String): Partes {
        var u = url.trim()
        var esquema = ""
        val idx = u.indexOf("://")
        if (idx > 0) {
            esquema = u.substring(0, idx).lowercase()
            u = u.substring(idx + 3)
        }
        var fin = u.indexOfFirst { it == '/' || it == '?' || it == '#' }
        if (fin < 0) fin = u.length
        var aut = u.substring(0, fin)
        val ruta = u.substring(fin).lowercase()
        val at = aut.lastIndexOf('@')
        val tieneArroba = at >= 0
        if (tieneArroba) aut = aut.substring(at + 1)
        var puerto = ""
        val dp = aut.lastIndexOf(':')
        if (dp >= 0) {
            puerto = aut.substring(dp + 1)
            aut = aut.substring(0, dp)
        }
        var host = aut.lowercase().trimEnd('.')
        if (host.startsWith("www.")) host = host.substring(4)
        return Partes(esquema, host, tieneArroba, puerto, ruta)
    }

    fun hostDe(url: String): String = partir(url).host

    private fun leet(s: String): String {
        val sb = StringBuilder()
        for (c in s) {
            sb.append(
                when (c) {
                    '0' -> 'o'
                    '1' -> 'i'
                    '3' -> 'e'
                    '4' -> 'a'
                    '5' -> 's'
                    '7' -> 't'
                    else -> c
                }
            )
        }
        return sb.toString()
    }

    private fun lev(a: String, b: String): Int {
        val dp = IntArray(b.length + 1) { it }
        for (i in 1..a.length) {
            var prev = dp[0]
            dp[0] = i
            for (j in 1..b.length) {
                val tmp = dp[j]
                val costo = if (a[i - 1] == b[j - 1]) 0 else 1
                dp[j] = minOf(dp[j] + 1, dp[j - 1] + 1, prev + costo)
                prev = tmp
            }
        }
        return dp[b.length]
    }

    private fun coincide(host: String, d: String): Boolean = host == d || host.endsWith(".$d")

    private fun detectarMarca(host: String): Marca? {
        val leetPlano = leet(host.replace(Regex("[^a-z0-9]"), ""))
        val tokens = host.split(Regex("[.\\-]"))
        for (m in marcas) {
            if (m.fuertes.any { leetPlano.contains(it) } || m.exactos.any { tokens.contains(it) }) return m
        }
        return null
    }

    private fun detectarTypo(host: String): Marca? {
        for (label in host.split(".")) {
            val l = leet(label.replace("-", ""))
            if (l.length < 5) continue
            for (m in marcas) {
                for (t in m.fuertes) {
                    if (t.length < 7) continue
                    val d = lev(l, t)
                    val maxD = if (t.length >= 8) 2 else 1
                    if (d in 1..maxD) return m
                }
            }
        }
        return null
    }

    private fun analizarUrl(url: String, malos: Set<String>, buenos: Set<String>): ResUrl {
        val r = ResUrl(url)
        val p = partir(url)
        val host = p.host
        if (host.isEmpty()) return r
        if (malos.any { coincide(host, it) }) {
            r.add(60, "Marcaste \"$host\" como estafa anteriormente")
        }
        if (buenos.any { coincide(host, it) } || oficiales.any { coincide(host, it) }) {
            r.oficial = r.score == 0
            if (r.oficial) {
                r.motivos.add(Pair(1000, "✅ Dominio oficial/confiable verificado: $host"))
                if (p.esquema == "http") r.add(10, "El enlace usa HTTP sin cifrar")
                return r
            }
        }
        r.add(8, "Dominio no verificado: no está en la lista oficial, confírmalo antes de ingresar datos")
        val marca = detectarMarca(host)
        if (marca != null) {
            r.marca = marca.nombre
            val of = if (marca.dominios.isNotEmpty()) marca.dominios[0] else "su web oficial"
            r.add(35, "Suplanta a ${marca.nombre}: usa su nombre en \"$host\", que NO es su dominio oficial ($of)")
        } else {
            val t = detectarTypo(host)
            if (t != null) {
                r.marca = t.nombre
                r.add(35, "Nombre casi idéntico a ${t.nombre} (typosquatting): \"$host\"")
            } else {
                val rp = leet(p.ruta.replace(Regex("[^a-z0-9]"), ""))
                for (m in marcas) {
                    if (m.fuertes.any { it.length >= 4 && rp.contains(it) }) {
                        r.marca = m.nombre
                        r.add(15, "La ruta del enlace menciona \"${m.nombre}\" para parecer legítimo")
                        break
                    }
                }
            }
        }
        for (d in oficiales) {
            if (d.length >= 8 && p.ruta.contains(d)) {
                r.add(30, "Esconde un dominio oficial ($d) dentro del enlace para engañarte")
                break
            }
        }
        if (p.tieneArroba) r.add(30, "El enlace usa \"@\" para disfrazar el destino real ($host)")
        val esIp = Regex("^\\d{1,3}(\\.\\d{1,3}){3}$").matches(host)
        if (esIp) r.add(40, "Apunta a una dirección IP numérica en vez de un dominio")
        if (host.contains("xn--")) r.add(35, "Dominio con caracteres disfrazados (punycode) para imitar otro sitio")
        if (acortadores.any { coincide(host, it) }) r.add(25, "Acortador de enlaces: oculta el sitio real de destino")
        val tld = tlds.firstOrNull { host.endsWith(it) }
        if (tld != null) r.add(22, "Extensión de dominio barata y muy usada en phishing ($tld)")
        if (p.esquema == "http") r.add(18, "Conexión HTTP sin cifrado: pueden ver o alterar lo que escribas")
        if (p.puerto.isNotEmpty() && p.puerto != "80" && p.puerto != "443") r.add(15, "Usa un puerto no estándar (:${p.puerto})")
        val rutaLimpia = p.ruta.substringBefore('?').substringBefore('#')
        val ext = extPeligrosas.firstOrNull { rutaLimpia.endsWith(it) }
        if (ext != null) r.add(40, "Descarga directa de un archivo $ext: las estafas bancarias reparten APK falsos")
        val niveles = host.split(".").size
        if (niveles > 4) r.add(12, "Demasiados subdominios ($niveles niveles): truco para aparentar ser oficial")
        val guiones = host.count { it == '-' }
        if (guiones >= 2) r.add(10, "Dominio con $guiones guiones, típico de sitios falsos")
        val digitos = host.count { it.isDigit() }
        if (digitos >= 3 && !esIp) r.add(8, "Mezcla números en el dominio, común en sitios clonados")
        val pal = palabrasDominio.firstOrNull { host.contains(it) }
        if (pal != null) r.add(10, "Palabra de engaño en el dominio: \"$pal\"")
        if (url.length > 75) r.add(10, "URL anormalmente larga (${url.length} caracteres)")
        return r
    }

    private fun recomendar(nivel: String, marca: String?): List<String> {
        val l = mutableListOf<String>()
        if (nivel == "peligroso") {
            l.add("No abras el enlace ni respondas el mensaje.")
            l.add("Nunca compartas claves, PIN, tokens ni códigos de verificación.")
            l.add("Bloquea al remitente y elimina el mensaje.")
            if (marca != null) l.add("Si ya ingresaste datos, llama de inmediato a $marca desde su número oficial y cambia tus claves.")
            l.add("Repórtalo en bloquealaestafa.att.gob.bo (ATT Bolivia).")
        } else if (nivel == "sospechoso") {
            l.add("No abras el enlace desde el mensaje: escribe tú mismo la dirección oficial.")
            l.add("Confirma con la entidad por su canal oficial antes de actuar.")
            l.add("Ante la duda, no compartas datos personales ni códigos.")
        } else {
            l.add("No se detectaron señales de estafa, pero nunca compartas tu token, PIN ni códigos.")
        }
        return l
    }

    fun analizar(ctx: Context, texto: String, tipo: String): ResultadoAnalisis {
        cargar(ctx)
        val modeloAp = Aprendizaje.cargar(ctx)
        val malos: Set<String> = modeloAp.malos
        val buenos: Set<String> = modeloAp.buenos
        val limpio = texto.trim()
        val plano = aPlano(normalizar(limpio))
        var score = 0
        val motivos = mutableListOf<Pair<Int, String>>()
        val activas = mutableListOf<Senal>()
        for (s in senales) {
            val hit = buscar(plano, s.patrones)
            if (hit != null) {
                activas.add(s)
                score += s.peso
                motivos.add(Pair(s.peso, icono(s.peso) + " " + s.categoria + ": " + s.explicacion + " (\"" + hit + "\")"))
            }
        }
        val urls = extraerUrls(limpio)
        var peorTmp: ResUrl? = null
        var hayOficial = false
        for (u in urls) {
            val r = analizarUrl(u, malos, buenos)
            if (r.oficial) hayOficial = true
            if (peorTmp == null || r.score > peorTmp.score) peorTmp = r
        }
        val peor = peorTmp
        val urlRiesgosa = peor != null && !peor.oficial
        if (peor != null) {
            score += peor.score
            motivos.addAll(peor.motivos)
            if (urls.size > 1) {
                score += 5
                motivos.add(Pair(5, "🟡 El mensaje trae ${urls.size} enlaces; se muestra el más peligroso"))
            }
        }
        fun tiene(id: String) = activas.any { it.id == id }
        if (urlRiesgosa && tiene("credenciales")) {
            score += 15
            motivos.add(Pair(15, "🟠 Te pide datos confidenciales y te manda a un sitio NO oficial: combinación típica de phishing"))
        }
        if (urlRiesgosa && (tiene("urgencia") || tiene("bloqueo"))) {
            score += 10
            motivos.add(Pair(10, "🟡 Mezcla presión de tiempo con un enlace desconocido"))
        }
        if (peor?.marca != null && urlRiesgosa && activas.isNotEmpty()) {
            score += 10
            motivos.add(Pair(10, "🟡 Dice ser ${peor.marca} pero el enlace va a otro dominio"))
        }
        if (urls.isEmpty() && activas.size >= 3) {
            score += 10
            motivos.add(Pair(10, "🟡 Varias tácticas de engaño juntas en un solo mensaje"))
        }
        val ap = Aprendizaje.puntos(ctx, limpio)
        if (ap != null) {
            score += ap.first
            motivos.add(Pair(ap.first, ap.second))
        }
        if (hayOficial && !urlRiesgosa && score > 0) score = maxOf(0, score - 35)
        score = score.coerceIn(0, 100)
        val nivel = if (score >= umbralPeligroso) "peligroso" else if (score >= umbralSospechoso) "sospechoso" else "seguro"
        val categoria: String = if (peor?.marca != null && urlRiesgosa) {
            "Suplantación de " + peor.marca
        } else if (activas.isNotEmpty()) {
            activas.sortedByDescending { it.peso }.first().categoria
        } else if (urlRiesgosa && score >= umbralSospechoso) {
            "Enlace malicioso"
        } else if (score >= umbralSospechoso) {
            "Contenido sospechoso"
        } else {
            "Sin amenaza detectada"
        }
        val finales = motivos.sortedByDescending { it.first }.map { it.second }.toMutableList()
        if (finales.isEmpty()) finales.add("✅ No se detectaron enlaces maliciosos ni patrones de estafa conocidos")
        val marcaRec = if (urlRiesgosa) peor?.marca else null
        return ResultadoAnalisis(
            limpio,
            if (peor != null) peor.url else "Texto sin enlace directo",
            score, nivel, categoria, finales, recomendar(nivel, marcaRec)
        )
    }
}