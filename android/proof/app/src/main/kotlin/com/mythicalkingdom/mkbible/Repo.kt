package com.mythicalkingdom.mkbible

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.zip.GZIPInputStream

/** [kind] "sword": a CrossWire style repository (mods.d.tar.gz, packages/); "usfm": eBible.org translations that are not in its Sword list. */
class Repo(val name: String, val url: String, val kind: String = "sword")

class RepoItem(val id: String, val description: String, val lang: String, val version: String, val lexicon: Boolean = false, val kind: Int = KIND_BIBLE) {
    val language: String get() = langName(lang)
}

/** The Sword repositories the desktop programs offer (same list as mkbiblerepo.pas). */
val DEFAULT_REPOS = listOf(
    Repo("CrossWire (main)", "https://www.crosswire.org/ftpmirror/pub/sword/raw"),
    Repo("CrossWire (beta)", "https://www.crosswire.org/ftpmirror/pub/sword/betaraw"),
    Repo("CrossWire (attic)", "https://www.crosswire.org/ftpmirror/pub/sword/atticraw"),
    Repo("CrossWire (Wycliffe)", "https://www.crosswire.org/ftpmirror/pub/sword/wyclifferaw"),
    Repo("CrossWire (Lockman: NASB, NBLA, LBLA)", "https://www.crosswire.org/ftpmirror/pub/sword/lockmanraw"),
    Repo("eBible.org", "https://ebible.org/sword"),
    Repo("eBible.org (USFM, translations not in the list above)", "https://ebible.org/Scriptures", "usfm"),
)

/** Repositories the user added: one per line, name TAB address. */
fun loadCustomRepos(p: android.content.SharedPreferences): List<Repo> =
    p.getString("customRepos", "")!!.lines().filter { it.contains('\t') }.map { val f = it.split('\t'); Repo(f[0], f[1]) }

fun saveCustomRepos(p: android.content.SharedPreferences, list: List<Repo>) {
    p.edit().putString("customRepos", list.joinToString("\n") { it.name.replace('\t', ' ').replace('\n', ' ') + "\t" + it.url }).apply()
}

/** The base address of a Sword repository, from what a person may paste (the mods.d.tar.gz link, a folder link with a slash ...). */
fun cleanRepoUrl(u: String): String {
    var t = u.trim().trimEnd('/')
    for (tail in listOf("/mods.d.tar.gz", "/mods.d", "/packages", "/raw")) if (t.endsWith(tail) && tail != "/raw") t = t.removeSuffix(tail).trimEnd('/')
    if (!t.contains("://")) t = "https://$t"
    return t
}

fun langName(code: String): String {
    if (code.isBlank()) return "Unknown"
    val base = code.substringBefore('-')
    val n = Locale.forLanguageTag(base).getDisplayLanguage(Locale.ENGLISH)
    return if (n.isNullOrBlank() || n.equals(base, true)) base.uppercase() else n
}

object RepoClient {
    private fun open(url: String): HttpURLConnection {
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 30000
        c.readTimeout = 30000
        c.instanceFollowRedirects = true
        c.setRequestProperty("User-Agent", "mkbible-android")
        return c
    }

    /** Bytes of a URL; throws with a readable message. [onProgress] gets (bytes so far, total or -1). */
    fun get(url: String, onProgress: ((Long, Long) -> Unit)? = null): ByteArray {
        val c = open(url)
        try {
            if (c.responseCode != 200) throw RuntimeException("Server answered ${c.responseCode} for $url")
            val total = c.contentLengthLong
            val out = ByteArrayOutputStream()
            c.inputStream.use { i ->
                val buf = ByteArray(32768)
                var n: Int
                var sum = 0L
                while (i.read(buf).also { n = it } > 0) {
                    out.write(buf, 0, n); sum += n
                    onProgress?.invoke(sum, total)
                }
            }
            return out.toByteArray()
        } catch (e: java.io.IOException) {
            throw RuntimeException("Network problem: ${e.message}")
        } finally {
            c.disconnect()
        }
    }

    /** The Bible modules a repository offers (locked ones, commentaries, dictionaries and so on left out). */
    fun list(r: Repo): List<RepoItem> {
        if (r.kind == "usfm") return listUsfm(r)
        val tar = GZIPInputStream(get(r.url + "/mods.d.tar.gz").inputStream()).use { it.readBytes() }
        val items = ArrayList<RepoItem>()
        var p = 0
        var longName: String? = null
        while (p + 512 <= tar.size) {
            if (tar[p].toInt() == 0) break
            val name = String(tar, p, 100, Charsets.ISO_8859_1).substringBefore('\u0000')
            val size = String(tar, p + 124, 12, Charsets.ISO_8859_1).trim('\u0000', ' ').ifEmpty { "0" }.toInt(8)
            val type = tar[p + 156].toInt().toChar()
            val data = p + 512
            if ((type == '0' || type == '\u0000') && (longName ?: name).endsWith(".conf")) {
                parseConf(String(tar, data, size, Charsets.UTF_8))?.let { items.add(it) }
            }
            longName = if (type == 'L') String(tar, data, size, Charsets.ISO_8859_1).trimEnd('\u0000') else null
            p = data + (size + 511) / 512 * 512
        }
        return items.sortedBy { it.id.lowercase() }
    }

    private fun parseConf(text: String): RepoItem? {
        var id = ""; var desc = ""; var lang = ""; var ver = ""; var drv = ""; var cat = ""
        var locked = false; var lex = false
        for (line in text.lineSequence()) {
            val l = line.trimEnd('\r')
            when {
                l.startsWith("[") && id.isEmpty() -> id = l.trim('[', ']', ' ')
                l.startsWith("Description=") -> desc = l.substringAfter('=').trim()
                l.startsWith("Lang=") -> lang = l.substringAfter('=').trim()
                l.startsWith("Version=") -> ver = l.substringAfter('=').trim()
                l.startsWith("ModDrv=") -> drv = l.substringAfter('=').trim()
                l.startsWith("Category=") -> cat = l.substringAfter('=').trim()
                l.startsWith("Feature=") -> { val f = l.substringAfter('=').trim(); if (f == "GreekDef" || f == "HebrewDef") lex = true }
                l.startsWith("CipherKey=") -> locked = l.substringAfter('=').isBlank()
            }
        }
        if (id.isEmpty() || locked) return null
        if (lex) return RepoItem(id, desc.ifEmpty { id }, lang, ver, lexicon = true, kind = KIND_DICTIONARY)
        val kind = swordKind(drv)
        if (kind < 0) return null
        if (kind == KIND_BIBLE && cat.isNotEmpty() && !cat.contains("Bible", true) && !cat.contains("Biblical", true)) return null
        return RepoItem(id, desc.ifEmpty { id }, lang, ver, kind = kind)
    }

    /** Downloads one module (packages/<id>.zip) and returns its bytes. */
    fun download(r: Repo, id: String, onProgress: (Long, Long) -> Unit): ByteArray =
        if (r.kind == "usfm") get(r.url + "/" + id + "_usfm.zip", onProgress) else get(r.url + "/packages/" + id + ".zip", onProgress)

    /** eBible.org's own list (translations.csv) minus what its Sword repository already has: those can be had as USFM. */
    private fun listUsfm(r: Repo): List<RepoItem> {
        val inSword = list(DEFAULT_REPOS[5]).map { it.id.lowercase() }.toHashSet()
        val rows = parseCsv(String(get(r.url + "/translations.csv"), Charsets.UTF_8).removePrefix("\uFEFF"))
        if (rows.isEmpty()) return emptyList()
        val h = rows[0].withIndex().associate { it.value to it.index }
        fun col(row: List<String>, n: String) = h[n]?.let { row.getOrNull(it) } ?: ""
        return rows.drop(1).filter { col(it, "downloadable") == "True" && col(it, "translationId").isNotBlank() &&
                col(it, "swordName").lowercase() !in inSword && col(it, "translationId").lowercase() !in inSword }
            .map { RepoItem(col(it, "translationId"), col(it, "title").ifBlank { col(it, "description") }, col(it, "languageCode"), col(it, "UpdateDate")) }
            .sortedBy { it.id.lowercase() }
    }

    /** Comma separated values with quoted fields (which may hold commas, doubled quotes and line breaks). */
    fun parseCsv(text: String): List<List<String>> {
        val rows = ArrayList<List<String>>(); var row = ArrayList<String>(); val f = StringBuilder()
        var q = false; var i = 0
        while (i < text.length) {
            val c = text[i]
            if (q) {
                if (c == '"') { if (i + 1 < text.length && text[i + 1] == '"') { f.append('"'); i++ } else q = false } else f.append(c)
            } else when (c) {
                '"' -> q = true
                ',' -> { row.add(f.toString()); f.setLength(0) }
                '\n' -> { row.add(f.toString().trimEnd('\r')); f.setLength(0); rows.add(row); row = ArrayList() }
                else -> f.append(c)
            }
            i++
        }
        if (f.isNotEmpty() || row.isNotEmpty()) { row.add(f.toString()); rows.add(row) }
        return rows
    }
}
