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
    var tags: String = "",          // "prayer, hope": the reader's own words to sort verses by
) {
    val key get() = "$osis|$chapter|$verse"
    val empty get() = bookmark == 0L && color == 0 && noteText.isEmpty() && tags.isEmpty()
    val tagList get() = tags.split(',').map { it.trim() }.filter { it.isNotEmpty() }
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
fun highlightColor(i: Int, dark: Boolean): Color = if (dark) when (i) {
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
 *
 * one A line per verse; times are milliseconds since 1970; in the note text \\ is a backslash, \t a tab and \n a line break.
 */
class AidsStore(private val file: File) {
    private val map = LinkedHashMap<String, Aid>()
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
        if (a.empty) map.remove(key)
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

    fun remove(a: Aid) { map.remove(a.key); save(); version++ }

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
        return sb.toString()
    }

    private fun parse(text: String): List<Aid> {
        val out = ArrayList<Aid>()
        for (line in text.lineSequence()) {
            if (line.startsWith("T\t")) {
                val f = line.split('\t')
                if (f.size >= 5 && f[1].isNotBlank()) {
                    val ch = f[2].toIntOrNull(); val v = f[3].toIntOrNull()
                    if (ch != null && v != null) out.add(Aid(f[1], ch, v, tags = unesc(f.subList(4, f.size).joinToString("\t"))))
                }
                continue
            }
            if (!line.startsWith("A\t")) continue
            val f = line.split('\t')
            if (f.size < 9) continue
            val ch = f[2].toIntOrNull() ?: continue
            val v = f[3].toIntOrNull() ?: continue
            if (f[1].isBlank()) continue
            out.add(Aid(f[1], ch, v, f[4].toLongOrNull() ?: 0, (f[5].toIntOrNull() ?: 0).coerceIn(0, AIDS_COLORS),
                unesc(f.subList(8, f.size).joinToString("\t")), f[6].toLongOrNull() ?: 0, f[7].toLongOrNull() ?: 0))
        }
        return out
    }

    /** Merges the aids of an exported file into these: a bookmark is kept if either has it, an existing colour stays, the newer note wins.  Returns how many verses were touched. */
    fun importText(text: String): Int {
        var n = 0
        for (i in parse(text)) {
            val a = map.getOrPut(i.key) { Aid(i.osis, i.chapter, i.verse) }
            a.bookmark = maxOf(a.bookmark, i.bookmark)
            if (a.color == 0) a.color = i.color
            if (i.noteText.isNotEmpty() && i.noteModified >= a.noteModified) {
                a.noteText = i.noteText; a.noteCreated = if (a.noteCreated > 0) minOf(a.noteCreated, i.noteCreated) else i.noteCreated; a.noteModified = i.noteModified
            }
            if (i.tags.isNotEmpty()) a.tags = cleanTags(a.tags + "," + i.tags)      // the tags of both sides are kept
            if (a.empty) map.remove(i.key)
            n++
        }
        save(); version++
        return n
    }

    private fun load() {
        try {
            if (file.exists()) for (a in parse(file.readText())) {
                val old = map[a.key]
                if (old == null) map[a.key] = a
                else if (a.tags.isNotEmpty() && a.bookmark == 0L && a.color == 0 && a.noteText.isEmpty()) old.tags = a.tags      // a tags line
                else { a.tags = old.tags; map[a.key] = a }
            }
        } catch (e: Exception) { }
    }

    private fun save() {
        try {
            val tmp = File(file.path + ".tmp")
            tmp.writeText(exportText())
            if (!tmp.renameTo(file)) { file.writeText(exportText()); tmp.delete() }
        } catch (e: Exception) { }
    }
}
