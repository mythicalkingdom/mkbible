package com.mythicalkingdom.mkbible

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.BaselineShift
import androidx.compose.ui.unit.sp

class Book(val number: Int, val osis: String, val name: String, val abbrev: String, val chapters: Int)

/** A cross reference inside a note: the text as printed and the first verse it points to (0 = unparsed). */
class RefLink(val label: String, val book: Int, val chapter: Int, val verse: Int)

/** A footnote or cross reference note of a chapter. */
class NoteItem(val verse: Int, val crossRef: Boolean, val text: String, val refs: List<RefLink>)

class ChapterView(val text: AnnotatedString, val notes: List<NoteItem>, val verseOffsets: Map<Int, Int>)

class Hit(val book: Int, val chapter: Int, val verse: Int, val text: String, val src: List<String> = emptyList())   // src: a search of all Bibles: the Bibles that have the words in this verse

/** One opened module. Calls into the native library are serialized, the module object is not thread safe. */
class Bible(val handle: Long, label: String = "", val commentary: Boolean = false) {
    val books: List<Book>
    val name: String
    val description: String
    val lang: String
    val copyright: String

    init {
        val i = Native.info(handle).split('\t')
        name = label.ifEmpty { i.getOrElse(0) { "" } }
        description = i.getOrElse(1) { "" }
        lang = i.getOrElse(2) { "" }
        copyright = i.getOrElse(3) { "" }
        books = Native.books(handle).lines().filter { it.isNotBlank() }.mapIndexed { n, l ->
            val f = l.split('\t')
            Book(n + 1, f[0], f[1], f[2], f[3].toInt())
        }
    }

    @Synchronized fun chapter(book: Int, chap: Int): String = Native.chapter(handle, book, chap, commentary)

    /** scope: 0 all, 1 OT, 2 NT, 100 + n book n.  flags: SEARCH_CASE, SEARCH_WORDS, SEARCH_START, SEARCH_REGEX.  A bad regular expression throws. */
    /** True when the last [search] found no verse with all the words and lists the verses with some of them. */
    @Volatile var lastSearchPartial = false

    fun search(text: String, scope: Int, flags: Int = 0, max: Int = 300): List<Hit> {
        // the search hook in the native library is global: one search at a time
        val out = synchronized(searchLock) { synchronized(this) { Native.search(handle, text, scope, flags, max) } }
        if (out.startsWith("!")) throw IllegalArgumentException(out.substring(1).lines().first())
        // several words: a first line "~" says that no verse has all of them and these have some
        lastSearchPartial = out.startsWith("~")
        return out.lines().filter { it.isNotBlank() && it != "~" }.map {
            val f = it.split('\t')
            Hit(f[0].toInt(), f[1].toInt(), f[2].toInt(), f.getOrElse(3) { "" }.trimStart('\u00B6', ' '))   // a leading pilcrow only marks a paragraph
        }
    }

    /** "Did you mean": other searches for [text] with the words this module does not have replaced by close ones (empty if none). */
    fun suggest(text: String): List<String> {
        val out = synchronized(searchLock) { synchronized(this) { Native.suggest(handle, text) } }
        return out.lines().filter { it.isNotBlank() }
    }

    /** A search that is a subject (anxiety, when I am afraid): its name and the verses about it, null when it is not one. */
    fun topic(text: String, scope: Int, loose: Boolean): Pair<String, List<Hit>>? {
        val out = synchronized(this) { Native.topic(handle, text, scope, loose) }
        val lines = out.lines().filter { it.isNotBlank() }
        if (lines.size < 2) return null
        return lines[0] to lines.drop(1).map { val f = it.split('\t'); Hit(f[0].toInt(), f[1].toInt(), f[2].toInt(), f.getOrElse(3) { "" }.trimStart('\u00B6', ' ')) }
    }

    @Synchronized fun find(ref: String): Triple<Int, Int, Int>? {
        val f = Native.find(handle, ref).split('\t')
        return if (f.size == 3) Triple(f[0].toInt(), f[1].toInt(), f[2].toInt()) else null
    }

    /** "John.3.16", "Gen.1.1-Gen.1.3" or "Ps.23" (first verse) as book / chapter / verse, null if unknown. */
    fun parseOsis(r: String): Triple<Int, Int, Int>? {
        val f = r.substringBefore('-').split('.')
        if (f.size < 2) return null
        val bk = books.firstOrNull { it.osis.equals(f[0], true) } ?: return null
        val ch = f[1].toIntOrNull() ?: return null
        return Triple(bk.number, ch, f.getOrNull(2)?.toIntOrNull() ?: 1)
    }

    @Synchronized fun verseText(book: Int, chap: Int, verse: Int): String = Native.verseText(handle, book, chap, verse)

    fun bookName(n: Int) = books.getOrNull(n - 1)?.name ?: "?"
}


/** Turns the events of one chapter (see MkpToEvents) into styled text, with a tappable marker for each note. */
fun renderChapter(src: String, bible: Bible, showFoot: Boolean, showXref: Boolean, look: Look, dark: Boolean, strongOn: Boolean = true,
                  marks: Map<Int, Aid> = emptyMap()): ChapterView {
    val base = look.fontSize
    val jesusRed = if (dark) Color(0xFFFF8A80) else Color(0xFFB3261E)
    val numColor = if (dark) Color(0xFFC8B88A) else Color(0xFF6B5B3E)
    val xrefColor = if (dark) Color(0xFF7FB8E6) else Color(0xFF2E6F9E)
    val footColor = if (dark) Color(0xFFE0B050) else Color(0xFF8A5A00)
    val notes = ArrayList<NoteItem>()
    val offsets = HashMap<Int, Int>()
    val ends = HashMap<Int, Int>()          // where the text of each verse stops (for the highlights)
    val markColor = if (dark) Color(0xFFE0B050) else Color(0xFF8A5A00)
    val text = buildAnnotatedString {
        var italic = 0; var bold = 0; var jesus = 0; var head = 0
        var inNote = false; var noteX = false; var nb = StringBuilder(); var nrefs = ArrayList<RefLink>()
        var refOsis: String? = null; var refLabel = StringBuilder()
        var strong = 0   // number of annotations pushed for the current word (0 or 1)
        var verse = 0
        var atStart = true
        var needGap = false
        var pendingNum: String? = null
        fun style() = SpanStyle(
            fontStyle = if (italic > 0) FontStyle.Italic else null,
            fontWeight = if (bold > 0 || head > 0) FontWeight.Bold else null,
            color = if (jesus > 0 && look.redLetters) jesusRed else Color.Unspecified,
            fontSize = (if (head > 0) base - 1f else base).sp,
        )
        fun gap() { if (needGap) { if (!atStart) append("\n\n"); needGap = false } }
        for (line in src.lineSequence()) {
            if (line.isEmpty()) continue
            val tab = line.indexOf('\t')
            val code = if (tab < 0) line else line.substring(0, tab)
            val arg = if (tab < 0) "" else line.substring(tab + 1)
            if (inNote) {
                when (code) {
                    "T" -> { nb.append(arg); if (refOsis != null) refLabel.append(arg) }
                    "X+" -> { refOsis = arg; refLabel = StringBuilder() }
                    "X-" -> {
                        val o = refOsis
                        if (o != null) {
                            val p = bible.parseOsis(o)
                            nrefs.add(RefLink(refLabel.toString().trim().ifEmpty { o }, p?.first ?: 0, p?.second ?: 0, p?.third ?: 0))
                        }
                        refOsis = null
                    }
                    "N-" -> {
                        inNote = false
                        if (if (noteX) showXref else showFoot) {
                            val id = notes.size
                            notes.add(NoteItem(verse, noteX, nb.toString().trim(), nrefs))
                            pushStringAnnotation("note", id.toString())
                            withStyle(SpanStyle(fontSize = (base * 0.67f).sp, baselineShift = BaselineShift.Superscript,
                                color = if (noteX) xrefColor else footColor, fontWeight = FontWeight.Bold)) {
                                append(if (noteX) "\u2009*\u2009" else "\u2009\u2020\u2009")
                            }
                            pop()
                        }
                    }
                }
                continue
            }
            when (code) {
                "S" -> { if (!atStart) append("\n\n"); atStart = true }
                "V" -> {
                    gap()
                    if (!atStart) append(" ")
                    pendingNum = arg
                    verse = arg.toIntOrNull() ?: verse
                    offsets[verse] = length
                }
                "T" -> {
                    gap()
                    if (head == 0 && pendingNum != null) {
                        pushStringAnnotation("verse", verse.toString())
                        withStyle(SpanStyle(fontSize = (base * 0.62f).sp, baselineShift = BaselineShift.Superscript,
                            color = numColor, fontWeight = FontWeight.Bold)) { append(pendingNum!!) }
                        marks[verse]?.let { a ->
                            val g = (if (a.bookmark > 0) "\u2605" else "") + (if (a.noteText.isNotEmpty()) "\u270E" else "")
                            if (g.isNotEmpty()) withStyle(SpanStyle(fontSize = (base * 0.6f).sp, baselineShift = BaselineShift.Superscript, color = markColor)) { append(g) }
                        }
                        pop()
                        append("\u2009")
                        pendingNum = null
                    }
                    withStyle(style()) { append(arg) }
                    if (head == 0) ends[verse] = length
                    atStart = false
                }
                "P" -> if (!atStart) needGap = true
                "L" -> if (!atStart) append("\n")
                "W+" -> if (arg.isNotBlank() && strongOn) { pushStringAnnotation("strong", arg); strong = 1 }
                "W-" -> if (strong > 0) { pop(); strong = 0 }
                "I+" -> italic++
                "I-" -> if (italic > 0) italic--
                "B+" -> bold++
                "B-" -> if (bold > 0) bold--
                "J+" -> jesus++
                "J-" -> if (jesus > 0) jesus--
                "N+" -> { inNote = true; noteX = arg == "1"; nb = StringBuilder(); nrefs = ArrayList(); refOsis = null }
                "H+" -> { head++; if (!atStart) append("\n\n"); atStart = true }
                "H-" -> { if (head > 0) head--; append("\n"); atStart = true; needGap = false }
            }
        }
        for ((v, a) in marks) {
            val st = offsets[v] ?: continue
            val en = ends[v] ?: continue
            if (a.color > 0 && en > st) addStyle(SpanStyle(background = highlightColor(a.color, dark)), st, en)
        }
    }
    return ChapterView(text, notes, offsets)
}

/** The text with every occurrence of [term] (any case) marked with a background, other styles and tap targets kept. */
const val SEARCH_CASE = 1
const val SEARCH_WORDS = 2
const val SEARCH_REGEX = 4
const val SEARCH_START = 8                  // words that start with the text: own finds own, owns, owner, not down
const val SEARCH_NARROW = SEARCH_CASE or SEARCH_WORDS or SEARCH_START   // the options that only narrow a list found without them
private val searchLock = Any()

/** The words and "quoted phrases" of a search; one word or phrase is the term itself, as typed (the same rules as mkbibfind.pas). */
fun searchItems(term: String): List<String> {
    val items = ArrayList<String>()
    val cur = StringBuilder()
    var inQ = false
    var quoted = false
    fun push() { val t = cur.toString().trim(); if (t.isNotEmpty() && items.size < 8) items.add(t); cur.setLength(0) }
    for (c in term) {
        if (c == '"') { push(); inQ = !inQ; quoted = true }
        else if (c <= ' ' && !inQ) push()
        else cur.append(c)
    }
    push()
    return if (items.isEmpty() || (items.size == 1 && !quoted)) listOf(term) else items
}

/** The expression a search of this kind matches with (also used to highlight), null if it is not a valid regular expression.
 *  Without SEARCH_REGEX every word or phrase of the term is an alternative. */
private val formCache = HashMap<String, List<String>>()

/** The pattern of one word of a search: the word as typed (inside words, as ever) or any of its other forms (loving: love, loved;
 *  ran: run): a short form only as a whole word.  With Words on, exactly the word. */
fun itemPattern(item: String, flags: Int): String {
    val esc = Regex.escape(item)
    if (flags and SEARCH_WORDS != 0 || ' ' in item) return esc
    val forms = formCache.getOrPut(item) { Native.forms(item).lines().firstOrNull()?.split('\t')?.drop(1)?.filter { it.isNotBlank() } ?: emptyList() }
    if (forms.isEmpty()) return esc
    return "(?:" + esc + forms.joinToString("") { "|" + if (it.length < 4) "\\b" + Regex.escape(it) + "\\b" else Regex.escape(it) } + ")"
}

fun searchRegex(term: String, flags: Int): Regex? = try {
    val parts = if (flags and SEARCH_REGEX != 0) listOf(term) else searchItems(term).map { itemPattern(it, flags) }
    var p = parts.joinToString("|")
    if (flags and SEARCH_WORDS != 0) p = "\\b(?:$p)\\b" else if (flags and SEARCH_START != 0) p = "\\b(?:$p)"
    if (flags and SEARCH_CASE != 0) Regex(p) else Regex(p, RegexOption.IGNORE_CASE)
} catch (e: Exception) { null }

/** One expression per word or phrase of a search (a single expression with SEARCH_REGEX), made with the Case and Words options;
 *  a verse matches when it has them all (empty if the text is not a valid expression). */
/** The hits with the well known verses first (in the order of data/popular-verses.txt), then the others, shorter ones first. */
fun rankHits(list: List<Hit>): List<Hit> {
    val ranks = list.map { Native.popularRank(it.book, it.chapter, it.verse) }
    return list.indices.sortedWith(compareBy<Int>({ if (ranks[it] == 0) Int.MAX_VALUE else ranks[it] }, { if (ranks[it] == 0) list[it].text.length else 0 }, { it })).map { list[it] }
}

/** G26, h1254, strong:G0026: a search for the words that carry a Strong's number, not for text */
fun strongsNumber(q: String): String? {
    val m = Regex("^(?:strong'?s?:?\\s*)?([gh])\\s*0*(\\d{1,5})$", RegexOption.IGNORE_CASE).find(q.trim()) ?: return null
    val n = m.groupValues[2].toIntOrNull() ?: return null
    return if (n < 1) null else m.groupValues[1].uppercase() + n
}

fun searchMatchers(term: String, flags: Int): List<Regex> = if (strongsNumber(term) != null) emptyList() else try {
    val parts = if (flags and SEARCH_REGEX != 0) listOf(term) else searchItems(term).map { itemPattern(it, flags) }
    parts.map { var p = it; if (flags and SEARCH_WORDS != 0) p = "\\b(?:$p)\\b" else if (flags and SEARCH_START != 0) p = "\\b(?:$p)"
        if (flags and SEARCH_CASE != 0) Regex(p) else Regex(p, RegexOption.IGNORE_CASE) }
} catch (e: Exception) { emptyList() }

fun highlighted(text: AnnotatedString, term: String, color: Color, flags: Int = 0): AnnotatedString {
    val t = if (flags and SEARCH_REGEX != 0) term else term.trim()
    if (t.isEmpty()) return text
    val re = searchRegex(t, flags) ?: return text
    return buildAnnotatedString {
        append(text)
        for (m in re.findAll(text.text)) if (m.range.last >= m.range.first) addStyle(SpanStyle(background = color), m.range.first, m.range.last + 1)
    }
}
