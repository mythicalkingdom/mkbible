package com.mythicalkingdom.mkbible

import android.content.ContentResolver
import android.net.Uri
import java.io.File
import java.util.zip.ZipInputStream

/** [name] is the module id (the conf section); [label] is what the app shows: the Abbreviation from the conf when it has one. */
const val KIND_BIBLE = 0
const val KIND_COMMENTARY = 1
const val KIND_DICTIONARY = 2

class ModInfo(val name: String, val description: String, val conf: String, val label: String = name, val kind: Int = KIND_BIBLE)

/** Which kind of module a Sword ModDrv names, -1 for the ones this app does not use (general books ...). */
fun swordKind(drv: String): Int = when {
    drv.contains("Text") -> KIND_BIBLE
    drv.contains("Com") -> KIND_COMMENTARY
    drv.endsWith("LD") || drv.endsWith("LD4") -> KIND_DICTIONARY
    else -> -1
}

/** The Sword module folder inside the app's own storage (filesDir/sword: mods.d + modules). */
class ModuleStore(private val root: File) {
    val confDir get() = File(root, "mods.d")
    /** Modules that are a single file (MySword, theWord, OSIS, USFM zip ...): filesDir/modules/<file>, plus <file>.meta (label, description). */
    val fileDir get() = File(root.parentFile, "modules").also { it.mkdirs() }

    /** Installed Bible modules, sorted by name. Commentaries, dictionaries and the like are not supported yet. */
    fun list(): List<ModInfo> = (listSword(KIND_BIBLE) + listFiles(KIND_BIBLE)).sortedBy { it.label.lowercase() }

    /** Installed commentaries (Sword zCom / RawCom). They open like a Bible: one entry per verse. */
    fun listCommentaries(): List<ModInfo> = listSword(KIND_COMMENTARY).sortedBy { it.label.lowercase() }

    /** Installed dictionaries and lexicons (Sword zLD / RawLD, MySword and theWord dictionary files). */
    fun listDictionaries(): List<ModInfo> = (listSword(KIND_DICTIONARY) + listFiles(KIND_DICTIONARY)).sortedBy { it.label.lowercase() }

    private fun listFiles(kind: Int): List<ModInfo> =
        (fileDir.listFiles { f -> f.isFile && !f.name.endsWith(".meta") } ?: emptyArray()).mapNotNull { f ->
            val meta = File(f.path + ".meta").takeIf { it.exists() }?.readLines() ?: emptyList()
            val isDict = meta.getOrNull(2) == "dict"
            if ((kind == KIND_DICTIONARY) != isDict) return@mapNotNull null
            val label = meta.getOrNull(0)?.ifBlank { null } ?: f.name.substringBefore('.')
            ModInfo(f.name, meta.getOrNull(1)?.ifBlank { null } ?: f.name, f.path, label, kind)
        }

    /** Copies a picked file into the module folder and checks the library can open it. Returns an error message or null. */
    fun importFile(cr: ContentResolver, uri: Uri, displayName: String): String? {
        val name = displayName.substringAfterLast('/').ifBlank { "module" }
        if (name.endsWith(".zip", true)) {
            // a Sword module zip (mods.d + modules) is unpacked into the Sword folder; any other zip is a USFM / USX Bible
            val tmp = File(root.parentFile, "import.tmp")
            try {
                (cr.openInputStream(uri) ?: return "Cannot read that file").use { i -> tmp.outputStream().use { o -> i.copyTo(o) } }
                var sword = false
                ZipInputStream(tmp.inputStream()).use { z ->
                    while (true) { val e = z.nextEntry ?: break; if (e.name.startsWith("mods.d/") && e.name.endsWith(".conf")) { sword = true; break } }
                }
                if (sword) return tmp.inputStream().use { importStream(it) }
                return finishFile(tmp, name)
            } catch (e: Exception) { return "Import failed: ${e.message}" }
        }
        val dest = File(fileDir, name)
        try {
            (cr.openInputStream(uri) ?: return "Cannot read that file").use { i -> dest.outputStream().use { o -> i.copyTo(o) } }
        } catch (e: Exception) { dest.delete(); return "Import failed: ${e.message}" }
        return check(dest)
    }

    private fun finishFile(tmp: File, name: String): String? {
        val dest = File(fileDir, name)
        dest.delete()
        if (!tmp.renameTo(dest)) { tmp.copyTo(dest, overwrite = true); tmp.delete() }
        return check(dest)
    }

    /** Opens the file with the native library; keeps it and writes its label and description, or deletes it and says why. */
    private fun check(f: File): String? {
        val h = Native.open(f.path)
        if (h == 0L) {
            // not a Bible: a dictionary (MySword .dct.mybible, theWord .dct.twm)?
            val d = Native.dictOpen(f.path)
            if (d != 0L && Native.dictCount(d) > 0) {
                Native.dictClose(d)
                File(f.path + ".meta").writeText(f.name.substringBefore('.') + "\n" + f.name + "\ndict\n")
                return null
            }
            if (d != 0L) Native.dictClose(d)
            f.delete()
            return "${f.name} is not a module this app can read (Bibles: Sword, MySword, theWord, STEP, OSIS, Zefania, USFX, USFM or USX, Unbound, verse-per-line; dictionaries: Sword, MySword, theWord)."
        }
        val info = Native.info(h).split('\t')
        Native.close(h)
        File(f.path + ".meta").writeText((info.getOrElse(0) { "" }.ifBlank { f.name.substringBefore('.') }) + "\n" + info.getOrElse(1) { "" } + "\n")
        return null
    }

    private fun listSword(kind: Int): List<ModInfo> =
        (confDir.listFiles { f -> f.name.endsWith(".conf") } ?: emptyArray()).mapNotNull { f ->
            var name = ""; var desc = ""; var drv = ""; var abbr = ""
            for (line in f.readLines()) {
                if (line.startsWith("[")) name = line.trim('[', ']', ' ', '\r')
                else if (line.startsWith("Description=")) desc = line.substringAfter('=').trim()
                else if (line.startsWith("Abbreviation=")) abbr = line.substringAfter('=').trim()
                else if (line.startsWith("ModDrv=")) drv = line.substringAfter('=').trim()
            }
            if (name.isNotEmpty() && swordKind(drv) == kind) ModInfo(name, desc.ifEmpty { name }, f.path, abbr.ifEmpty { name }, kind) else null
        }

    /** Unpacks a Sword module zip (mods.d/x.conf and modules/...). Returns an error message or null. */
    fun importZip(cr: ContentResolver, uri: Uri): String? {
        val raw = try { cr.openInputStream(uri) } catch (e: Exception) { null } ?: return "Cannot read that file"
        return importStream(raw)
    }

    fun isInstalled(id: String) = File(confDir, id.lowercase() + ".conf").exists() || File(confDir, "$id.conf").exists() ||
        File(fileDir, "$id.zip").exists()

    /** A downloaded package: a Sword zip (mods.d + modules) is unpacked, any other zip is kept as a USFM / USX Bible named [name]. */
    fun importPackage(zip: ByteArray, name: String): String? {
        var sword = false
        ZipInputStream(zip.inputStream()).use { z ->
            while (true) { val e = z.nextEntry ?: break; if (e.name.startsWith("mods.d/") && e.name.endsWith(".conf")) { sword = true; break } }
        }
        if (sword) return importStream(zip.inputStream())
        val tmp = File(root.parentFile, "import.tmp")
        tmp.writeBytes(zip)
        return finishFile(tmp, name)
    }

    /**
     * A folder chosen with the system folder picker: a Sword library (mods.d and modules), a folder of USFM / USX files
     * (packed into one zip), or single module files.  Returns an error message or null.
     */
    fun importFolder(ctx: android.content.Context, tree: Uri): String? {
        val dir = androidx.documentfile.provider.DocumentFile.fromTreeUri(ctx, tree) ?: return "Cannot read that folder"
        val cr = ctx.contentResolver
        val kids = dir.listFiles()
        val modsD = kids.firstOrNull { it.name == "mods.d" && it.isDirectory }
        if (modsD != null) {
            var n = 0
            n += copyTree(cr, modsD, File(root, "mods.d"))
            kids.firstOrNull { it.name == "modules" && it.isDirectory }?.let { n += copyTree(cr, it, File(root, "modules")) }
            return if (n == 0) "That folder has no Sword module files" else null
        }
        // USFM / USX books (also one folder level down)
        val books = ArrayList<Pair<String, androidx.documentfile.provider.DocumentFile>>()
        fun scan(d: androidx.documentfile.provider.DocumentFile, prefix: String, depth: Int) {
            for (k in d.listFiles()) {
                val n = k.name ?: continue
                if (k.isDirectory) { if (depth < 2) scan(k, "$prefix$n/", depth + 1) }
                else if (n.lowercase().let { it.endsWith(".usfm") || it.endsWith(".sfm") || it.endsWith(".usx") }) books.add("$prefix$n" to k)
            }
        }
        scan(dir, "", 0)
        if (books.isNotEmpty()) {
            val tmp = File(root.parentFile, "import.tmp")
            try {
                java.util.zip.ZipOutputStream(tmp.outputStream()).use { z ->
                    for ((n, f) in books) {
                        z.putNextEntry(java.util.zip.ZipEntry(n))
                        (cr.openInputStream(f.uri) ?: continue).use { it.copyTo(z) }
                        z.closeEntry()
                    }
                }
            } catch (e: Exception) { tmp.delete(); return "Import failed: ${e.message}" }
            return finishFile(tmp, (dir.name ?: "folder").replace(Regex("[^A-Za-z0-9._-]"), "_") + ".zip")
        }
        // otherwise every file in the folder that is a module of its own
        var ok = 0; var last: String? = null
        for (k in kids) {
            if (k.isDirectory) continue
            val err = importFile(cr, k.uri, k.name ?: "module")
            if (err == null) ok++ else last = err
        }
        return if (ok > 0) null else (last ?: "That folder holds no module this app can read")
    }

    private fun copyTree(cr: ContentResolver, from: androidx.documentfile.provider.DocumentFile, to: File): Int {
        var n = 0
        to.mkdirs()
        for (k in from.listFiles()) {
            val name = (k.name ?: continue).replace('/', '_').replace('\\', '_')
            if (name == "." || name == "..") continue
            val dest = File(to, name)
            if (k.isDirectory) n += copyTree(cr, k, dest)
            else {
                if (!dest.canonicalPath.startsWith(root.canonicalPath + File.separator)) continue
                try { (cr.openInputStream(k.uri) ?: continue).use { i -> dest.outputStream().use { o -> i.copyTo(o) } }; n++ } catch (e: Exception) { }
            }
        }
        return n
    }

    fun importStream(raw: java.io.InputStream): String? {
        var files = 0
        try {
            raw.use { raw ->
                ZipInputStream(raw).use { z ->
                    while (true) {
                        val e = z.nextEntry ?: break
                        val n = e.name.replace('\\', '/').trimStart('/')
                        if (e.isDirectory || !(n.startsWith("mods.d/") || n.startsWith("modules/"))) continue
                        val dest = File(root, n)
                        if (!dest.canonicalPath.startsWith(root.canonicalPath + File.separator)) return "Unsafe path in zip: $n"
                        dest.parentFile?.mkdirs()
                        dest.outputStream().use { o -> z.copyTo(o) }
                        files++
                    }
                }
            }
        } catch (e: Exception) {
            return "Import failed: ${e.message}"
        }
        return if (files == 0) "No Sword module found in that zip (it needs mods.d/ and modules/)" else null
    }

    /** The folder holding a Sword module's data (from DataPath in its conf), null if it is not inside the module folder. */
    private fun swordDataDir(conf: File): File? {
        val dp = conf.readLines().firstOrNull { it.startsWith("DataPath=") }?.substringAfter('=')?.trim() ?: return null
        var f = File(root, dp.removePrefix("./"))
        if (!f.isDirectory) f = f.parentFile ?: return null      // DataPath may name a file prefix (RawLD style)
        val ok = f.canonicalPath.startsWith(File(root, "modules").canonicalPath + File.separator)
        return if (ok && f.isDirectory) f else null
    }

    /** The licence and copyright fields of a Sword module's conf (RTF and HTML tidied into plain text); empty for single-file modules. */
    fun terms(m: ModInfo): Map<String, String> {
        val c = File(m.conf)
        if (!c.name.endsWith(".conf")) return emptyMap()
        val want = listOf("DistributionLicense", "ShortCopyright", "Copyright", "DistributionNotes", "CopyrightNotes", "TextSource", "About")
        val out = LinkedHashMap<String, String>()
        val lines = c.readLines()
        var i = 0
        while (i < lines.size) {
            val l = lines[i]; i++
            val key = l.substringBefore('=', "").trim()
            if (key !in want) continue
            val sb = StringBuilder(l.substringAfter('='))
            while (sb.endsWith("\\") && i < lines.size) { sb.setLength(sb.length - 1); sb.append('\n').append(lines[i]); i++ }
            val t = sb.toString().replace(Regex("\\\\(par|pard|qc|ql|qr)\\b ?"), "\n").replace(Regex("<[^>]+>"), "")
                .replace(Regex("\\\\[a-z]+-?\\d* ?"), "").replace(Regex("\n{3,}"), "\n\n").trim()
            if (t.isNotEmpty()) out[key] = t
        }
        return out
    }

    /** Bytes the module takes on disk. */
    fun sizeOf(m: ModInfo): Long {
        val c = File(m.conf)
        return if (c.name.endsWith(".conf")) (swordDataDir(c)?.walkTopDown()?.filter { it.isFile }?.sumOf { it.length() } ?: 0L) + c.length()
        else c.length()
    }

    /** Deletes an installed module (its conf and data, or its file). */
    fun remove(m: ModInfo) {
        val c = File(m.conf)
        if (c.name.endsWith(".conf")) {
            swordDataDir(c)?.deleteRecursively()
            c.delete()
        } else {
            c.delete(); File(c.path + ".meta").delete()
        }
    }

    /** Installed Strong's dictionaries of a kind (Feature=GreekDef or HebrewDef): conf file name to the name shown. */
    fun lexiconChoices(feature: String): List<Pair<String, String>> =
        (confDir.listFiles { f -> f.name.endsWith(".conf") } ?: emptyArray())
            .filter { f -> f.readText().replace(" ", "").contains("Feature=$feature", true) }
            .sortedBy { it.name.lowercase() }
            .map { f ->
                val t = f.readLines()
                val id = t.firstOrNull { it.startsWith("[") }?.trim('[', ']', ' ', '\r') ?: f.nameWithoutExtension
                val desc = t.firstOrNull { it.startsWith("Description=") }?.substringAfter('=')?.trim().orEmpty()
                f.name to (if (desc.isEmpty()) id else "$id - $desc")
            }

    /** The .conf path of the dictionary to use: the one named [preferred] if installed, else StrongsGreek / StrongsHebrew, else any. */
    fun lexiconConf(feature: String, preferred: String? = null): String? {
        val confs = lexiconChoices(feature).map { it.first }
        val wanted = if (feature == "GreekDef") "strongsgreek.conf" else "strongshebrew.conf"
        val name = confs.firstOrNull { it == preferred } ?: confs.firstOrNull { it.lowercase() == wanted } ?: confs.firstOrNull()
        return name?.let { File(confDir, it).path }
    }
}

/** Strong's dictionaries, opened when first needed. A key like "G26" goes to the Greek one, "H7225" to the Hebrew one. */
class Lexicons(private val store: ModuleStore, private val prefs: android.content.SharedPreferences) {
    private val handles = HashMap<String, Long>()

    @Synchronized fun reset() { handles.values.forEach { if (it != 0L) Native.dictClose(it) }; handles.clear(); orthCache.clear() }

    fun choices(feature: String) = store.lexiconChoices(feature)
    /** The conf file name in use for a kind, as shown in the settings. */
    fun current(feature: String): String? = store.lexiconConf(feature, prefs.getString("lex$feature", null))?.let { java.io.File(it).name }
    fun choose(feature: String, confName: String) { prefs.edit().putString("lex$feature", confName).apply(); reset() }

    private val orthCache = HashMap<String, String>()
    /** The original word of a Strong's number (the first one or two of "G3588 G2424"), "" when there is none or no dictionary. */
    @Synchronized fun original(numbers: String): String {
        val out = ArrayList<String>()
        for (key in numbers.split(' ', ',').filter { it.isNotBlank() }) {
            val l = orthCache.getOrPut(key) {
                val feature = if (key.first().uppercaseChar() == 'G') "GreekDef" else "HebrewDef"
                val h = handles.getOrPut(feature) { store.lexiconConf(feature, prefs.getString("lex$feature", null))?.let { Native.dictOpen(it) } ?: 0L }
                if (h == 0L) "" else Native.dictOrth(h, key).substringBefore('\t')
            }
            if (l.isNotEmpty()) out.add(l)
            if (out.size >= 2) break
        }
        return out.joinToString(" ")
    }

    /** Entry text, or null when no dictionary is installed for that language. Empty string: not in the dictionary. */
    @Synchronized fun entry(key: String): String? {
        val feature = if (key.firstOrNull()?.uppercaseChar() == 'G') "GreekDef" else "HebrewDef"
        val h = handles.getOrPut(feature) { store.lexiconConf(feature, prefs.getString("lex$feature", null))?.let { Native.dictOpen(it) } ?: 0L }
        if (h == 0L) return null
        var e = Native.dictEntry(h, key)
        // some dictionaries (Abbott-Smith) answer a Strong's number with "@LINK headword": follow it
        var hops = 0
        while (e.startsWith("@LINK") && hops++ < 3) {
            val to = e.substring(5).trim()
            // headword keys are stored in upper case (Greek letters included)
            e = Native.dictEntry(h, to).ifEmpty { Native.dictEntry(h, to.uppercase()) }
        }
        return e
    }
}
