package com.mythicalkingdom.mkbible

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import java.io.File

/**
 * What the reader has added to one verse: a bookmark, a highlight colour and a note.  The verse is named by the book's OSIS id
 * (Gen, John, 1John), chapter and verse, so it does not depend on the module: a note made in the KJV shows in the WEB.
 */
class Aid(
    val osis: String, val chapter: Int, val verse: Int,
    var bookmark: Long = 0,          // when it was bookmarked (milliseconds), 0 = not bookmarked
    var color: Int = 0,              // 0 none, 1..AIDS_COLORS
    var noteText: String = "", var noteCreated: Long = 0, var noteModified: Long = 0,
    var tags: String = "",
    var modified: Long = 0,          // when it was last changed (milliseconds), 0 = not known          // "prayer, hope": the reader's own words to sort verses by
) {
    val key get() = "$osis|$chapter|$verse"
    val empty get() = bookmark == 0L && color == 0 && noteText.isEmpty() && tags.isEmpty()
    val tagList get() = tags.split(',').map { it.trim() }.filter { it.isNotEmpty() }
    /** The version of the verse that syncing compares: when it was last changed (an old file has no times: its newest bookmark or note). */
    val version get() = if (modified > 0) modified else maxOf(bookmark, noteModified, 1L)
    fun hasTag(t: String) = tagList.any { it.equals(t, true) }
}

/** "Prayer;  hope,prayer" -> "Prayer, hope": any separators, no two tags alike (capitals do not count). */
fun cleanTags(s: String): String {
    val out = ArrayList<String>()
    for (t in s.replace(';', ',').replace('\t', ' ').replace("#", "").replace("\"", "").split(',').map { it.trim() })
        if (t.isNotEmpty() && out.none { it.equals(t, true) }) out.add(t)
    return out.joinToString(", ")
}

const val AIDS_COLORS = 5
val COLOR_NAMES = listOf("Yellow", "Green", "Blue", "Pink", "Orange")

/** The highlight colours: 1 yellow, 2 green, 3 blue, 4 pink, 5 orange; paler or deeper to suit the theme. */
fun highlightColor(i: Int, dark: Boolean, eink: Boolean = false): Color = if (eink) when (i) {
    // greys that stay apart on a screen without colour, and light enough for black text
    1 -> Color(0xFFEAEAEA); 2 -> Color(0xFFDADADA); 3 -> Color(0xFFCACACA); 4 -> Color(0xFFBABABA); else -> Color(0xFFA8A8A8)
} else if (dark) when (i) {
    1 -> Color(0xFF6B5E00); 2 -> Color(0xFF2E5E34); 3 -> Color(0xFF2A4F7A); 4 -> Color(0xFF7A2E55); else -> Color(0xFF7A4A1E)
} else when (i) {
    1 -> Color(0xFFFFF176); 2 -> Color(0xFFB9F6CA); 3 -> Color(0xFFBBDEFB); 4 -> Color(0xFFF8BBD0); else -> Color(0xFFFFCC80)
}

/**
 * The reading aids of this device, kept in one text file (filesDir/readingaids.txt).  The file format is shared with the desktop
 * programs, so a file exported here can be imported there and the other way round:
 *
 *     mkbible-aids 1
 *     A TAB osis TAB chapter TAB verse TAB bookmark TAB colour TAB noteCreated TAB noteModified TAB note text
 *
 *     T TAB osis TAB chapter TAB verse TAB tag, tag    (the tags of a verse; older versions skip these lines)
 *     M TAB osis TAB chapter TAB verse TAB time        (when the verse was last changed: syncing keeps the newest version)
 *     D TAB osis TAB chapter TAB verse TAB time        (the verse was removed then: so that the removal reaches the other devices)
 *     X TAB ...                                       (this device only: removed 'here only'; never exported)
 *
 * one A line per verse; times are milliseconds since 1970; in the note text \\ is a backslash, \t a tab and \n a line break.
 */
class AidsStore(private val file: File) {
    private val map = LinkedHashMap<String, Aid>()
    private val tombs = HashMap<String, Long>()         // removed verses (shared with the other devices)
    private val hush = HashMap<String, Long>()          // removed "here only": what the other devices have of them is ignored until they change it
    /** Changes whenever something is edited, so that screens showing aids redraw. */
    var version by mutableIntStateOf(0)
        private set

    init { load() }

    fun get(osis: String, chapter: Int, verse: Int): Aid? = map["$osis|$chapter|$verse"]
    fun chapter(osis: String, chapter: Int): Map<Int, Aid> = map.values.filter { it.osis == osis && it.chapter == chapter }.associateBy { it.verse }
    fun all(): List<Aid> = map.values.toList()

    private fun edit(osis: String, chapter: Int, verse: Int, f: (Aid) -> Unit) {
        val key = "$osis|$chapter|$verse"
        val a = map.getOrPut(key) { Aid(osis, chapter, verse) }
        f(a)
        a.modified = System.currentTimeMillis()
        tombs.remove(key); hush.remove(key)
        if (a.empty) { map.remove(key); tombs[key] = a.modified }       // nothing is left of it: that is a removal too
        save(); version++
    }

    fun toggleBookmark(osis: String, chapter: Int, verse: Int) =
        edit(osis, chapter, verse) { it.bookmark = if (it.bookmark > 0) 0 else System.currentTimeMillis() }

    fun setColor(osis: String, chapter: Int, verse: Int, color: Int) = edit(osis, chapter, verse) { it.color = color }

    /** An empty text deletes the note. */
    fun setNote(osis: String, chapter: Int, verse: Int, text: String) = edit(osis, chapter, verse) {
        val t = text.trim()
        val now = System.currentTimeMillis()
        if (t.isEmpty()) { it.noteText = ""; it.noteCreated = 0; it.noteModified = 0 }
        else { if (it.noteText.isEmpty()) it.noteCreated = now; it.noteText = t; it.noteModified = now }
    }

    /** Any separators; an empty text takes the tags away. */
    fun setTags(osis: String, chapter: Int, verse: Int, text: String) = edit(osis, chapter, verse) { it.tags = cleanTags(text) }

    /** Every tag in use with the number of verses that have it, the most used first. */
    fun tagCounts(): List<Pair<String, Int>> {
        val m = LinkedHashMap<String, Int>()
        val names = HashMap<String, String>()
        for (a in map.values) for (t in a.tagList) { val k = t.lowercase(); names.putIfAbsent(k, t); m[k] = (m[k] ?: 0) + 1 }
        return m.entries.sortedByDescending { it.value }.map { names[it.key]!! to it.value }
    }

    /** [everywhere]: the removal reaches the other devices that sync; otherwise only this device forgets the verse. */
    fun remove(a: Aid, everywhere: Boolean = true) {
        map.remove(a.key)
        if (everywhere) { tombs[a.key] = System.currentTimeMillis(); hush.remove(a.key) } else hush[a.key] = System.currentTimeMillis()
        save(); version++
    }

    private fun esc(s: String) = s.replace("\\", "\\\\").replace("\t", "\\t").replace("\r", "").replace("\n", "\\n")
    private fun unesc(s: String): String {
        val sb = StringBuilder()
        var i = 0
        while (i < s.length) {
            val c = s[i]
            if (c == '\\' && i + 1 < s.length) {
                when (s[i + 1]) { 't' -> sb.append('\t'); 'n' -> sb.append('\n'); else -> sb.append(s[i + 1]) }
                i += 2
            } else { sb.append(c); i++ }
        }
        return sb.toString()
    }

    fun exportText(): String {
        val sb = StringBuilder("mkbible-aids 1\n")
        for (a in map.values)
            sb.append("A\t${a.osis}\t${a.chapter}\t${a.verse}\t${a.bookmark}\t${a.color}\t${a.noteCreated}\t${a.noteModified}\t${esc(a.noteText)}\n")
        for (a in map.values) if (a.tags.isNotEmpty()) sb.append("T\t${a.osis}\t${a.chapter}\t${a.verse}\t${esc(a.tags)}\n")
        for (a in map.values) if (a.modified > 0) sb.append("M\t${a.osis}\t${a.chapter}\t${a.verse}\t${a.modified}\n")
        for ((k, t) in tombs) { val f = k.split('|'); sb.append("D\t${f[0]}\t${f[1]}\t${f[2]}\t$t\n") }
        return sb.toString()
    }

    /** What a file holds: the verses, which of them have a time of last change, the removals and (this device's own file) the hushed ones. */
    private class Parsed(val aids: LinkedHashMap<String, Aid> = LinkedHashMap(), val hasTime: HashSet<String> = HashSet(),
                         val tombs: HashMap<String, Long> = HashMap(), val hush: HashMap<String, Long> = HashMap(), var lines: Int = 0)

    private fun parse(text: String): Parsed {
        val p = Parsed()
        for (line in text.lineSequence()) {
            if (line.length < 2 || line[1] != '\t') continue
            val f = line.split('\t')
            if (f.size < 5 || f[1].isBlank()) continue
            val ch = f[2].toIntOrNull() ?: continue
            val v = f[3].toIntOrNull() ?: continue
            val key = "${f[1]}|$ch|$v"
            when (line[0]) {
                'A' -> if (f.size >= 9) {
                    val a = p.aids.getOrPut(key) { Aid(f[1], ch, v) }
                    a.bookmark = f[4].toLongOrNull() ?: 0; a.color = (f[5].toIntOrNull() ?: 0).coerceIn(0, AIDS_COLORS)
                    a.noteCreated = f[6].toLongOrNull() ?: 0; a.noteModified = f[7].toLongOrNull() ?: 0
                    a.noteText = unesc(f.subList(8, f.size).joinToString("\t"))
                    p.lines++
                }
                'T' -> p.aids.getOrPut(key) { Aid(f[1], ch, v) }.tags = cleanTags(unesc(f.subList(4, f.size).joinToString("\t")))
                'M' -> { val t = f[4].toLongOrNull() ?: 0; if (t > 0) { p.aids.getOrPut(key) { Aid(f[1], ch, v) }.modified = t; p.hasTime.add(key) } }
                'D' -> p.tombs[key] = f[4].toLongOrNull() ?: 0
                'X' -> p.hush[key] = f[4].toLongOrNull() ?: 0
            }
        }
        return p
    }

    /**
     * Merges a file of another device (or an exported file) into these aids: of each verse the version that was changed last is kept
     * (a removal counts as a change); a file without times (an old export) is added to what is here.  Returns how many verses are
     * different now, and in [read] how many verse lines the file had.
     */
    private fun merge(text: String, read: IntArray? = null): Int {
        val p = parse(text)
        read?.set(0, p.lines)
        var changed = 0
        for ((key, r) in p.aids) {
            val mine = map[key]
            if (key !in p.hasTime) {
                val a = mine ?: Aid(r.osis, r.chapter, r.verse).also { map[key] = it }
                a.bookmark = maxOf(a.bookmark, r.bookmark)
                if (a.color == 0) a.color = r.color
                if (r.noteText.isNotEmpty() && r.noteModified >= a.noteModified) {
                    a.noteText = r.noteText; a.noteCreated = if (a.noteCreated > 0) minOf(a.noteCreated, r.noteCreated) else r.noteCreated; a.noteModified = r.noteModified
                }
                if (r.tags.isNotEmpty()) a.tags = cleanTags(a.tags + "," + r.tags)
                if (r.version > a.modified) a.modified = r.version
                tombs.remove(key)
                if (a.empty) map.remove(key) else changed++
                continue
            }
            val tr = r.modified
            val tl = mine?.version ?: tombs[key] ?: 0L
            val sup = hush[key] ?: 0L
            if (sup > 0) { if (tr > sup) hush.remove(key) else continue }       // removed here only: ignored until it is changed over there
            if (tr > tl) { map[key] = r; tombs.remove(key); changed++ }
        }
        for ((key, t) in p.tombs) {
            val mine = map[key]
            val tl = mine?.version ?: tombs[key] ?: 0L
            if (t > tl) { if (mine != null) { map.remove(key); changed++ }; tombs[key] = t }
        }
        val cut = System.currentTimeMillis() - 365L * 86400_000L
        tombs.entries.removeAll { it.value < cut }
        map.entries.removeAll { it.value.empty }
        return changed
    }

    /** The import of a file chosen by the reader: returns how many verse lines it had. */
    fun importText(text: String): Int {
        val read = IntArray(1)
        merge(text, read)
        save(); version++
        return read[0]
    }

    /** The merge of the sync file; returns how many verses changed here. */
    fun mergeSync(text: String): Int {
        if (!text.startsWith("mkbible-aids")) return 0
        val n = merge(text)
        if (n > 0) { save(); version++ }
        return n
    }

    private fun load() {
        try {
            if (!file.exists()) return
            val p = parse(file.readText())
            for ((k, a) in p.aids) map[k] = a
            tombs.putAll(p.tombs); hush.putAll(p.hush)
            map.entries.removeAll { it.value.empty }
        } catch (e: Exception) { }
    }

    private fun save() {
        try {
            val text = exportText() + hush.entries.joinToString("") { val f = it.key.split('|'); "X\t${f[0]}\t${f[1]}\t${f[2]}\t${it.value}\n" }
            val tmp = File(file.path + ".tmp")
            tmp.writeText(text)
            if (!tmp.renameTo(file)) { file.writeText(text); tmp.delete() }
        } catch (e: Exception) { }
    }
}
