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
/** A place the Treasury of Scripture Knowledge gives for a verse (v2 = 999: a whole chapter) and the words of the verse it is about. */
class XRef(val osis: String, val chapter: Int, val v1: Int, val v2: Int)
class XGroup(val phrase: String, val refs: List<XRef>)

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

    /** The cross references of a verse, when this is the Treasury of Scripture Knowledge (a commentary); empty otherwise. */
    @Synchronized fun xrefs(osis: String, chap: Int, verse: Int): List<XGroup> {
        val out = ArrayList<XGroup>()
        var phrase = ""
        var refs = ArrayList<XRef>()
        fun flush() { if (refs.isNotEmpty()) out.add(XGroup(phrase, refs)); refs = ArrayList() }
        for (l in Native.xrefs(handle, osis, chap, verse).lines()) {
            val f = l.split('\t')
            if (f[0] == "G") { flush(); phrase = f.getOrElse(1) { "" } }
            else if (f[0] == "R" && f.size >= 5) refs.add(XRef(f[1], f[2].toIntOrNull() ?: continue, f[3].toIntOrNull() ?: continue, f[4].toIntOrNull() ?: continue))
        }
        flush()
        return out
    }

    /** scope: 0 all, 1 OT, 2 NT, 100 + n book n.  flags: SEARCH_CASE, SEARCH_WORDS, SEARCH_START, SEARCH_INSIDE, SEARCH_REGEX.  A bad regular expression throws. */
    /** True when the last [search] found no verse with all the words and lists the verses with some of them. */
    @Volatile var lastSearchPartial = false
    /** True when the last [search] had a phrase in quotes that no verse has as typed: these have its words close together, in order. */
    @Volatile var lastSearchFuzzy = false

    fun search(text: String, scope: Int, flags: Int = 0, max: Int = 300): List<Hit> {
        // the search hook in the native library is global: one search at a time
        val out = synchronized(searchLock) { synchronized(this) { Native.search(handle, text, scope, flags, max) } }
        if (out.startsWith("!")) throw IllegalArgumentException(out.substring(1).lines().first())
        // several words: a first line "~" says that no verse has all of them and these have some
        lastSearchPartial = out.startsWith("~")
        lastSearchFuzzy = out.startsWith("=")
        return out.lines().filter { it.isNotBlank() && it != "~" && it != "=" }.map {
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
                  marks: Map<Int, Aid> = emptyMap(), original: (String) -> String = { "" }): ChapterView {
    val base = look.fontSize
    val ink = look.eink                     // no colours: black text, the words of Jesus in bold, Strong's words underlined
    val jesusRed = if (ink) Color.Black else if (dark) Color(0xFFFF8A80) else Color(0xFFB3261E)
    val numColor = if (ink) Color.Black else if (dark) Color(0xFFC8B88A) else Color(0xFF6B5B3E)
    val xrefColor = if (ink) Color.Black else if (dark) Color(0xFF7FB8E6) else Color(0xFF2E6F9E)
    val footColor = if (ink) Color.Black else if (dark) Color(0xFFE0B050) else Color(0xFF8A5A00)
    val notes = ArrayList<NoteItem>()
    val offsets = HashMap<Int, Int>()
    val ends = HashMap<Int, Int>()          // where the text of each verse stops (for the highlights)
    val markColor = if (ink) Color.Black else if (dark) Color(0xFFE0B050) else Color(0xFF8A5A00)
    val secColor = if (ink) Color(0xFF333333) else if (dark) Color(0xFFB8B2C8) else Color(0xFF55506A)
    val strongBlue = if (ink) Color.Black else if (dark) Color(0xFF87ACE1) else Color(0xFF446CAA)
    val text = buildAnnotatedString {
        var italic = 0; var bold = 0; var jesus = 0; var head = 0
        var inNote = false; var noteX = false; var nb = StringBuilder(); var nrefs = ArrayList<RefLink>()
        var refOsis: String? = null; var refLabel = StringBuilder()
        var strong = 0   // number of annotations pushed for the current word (0 or 1)
        var strongArg = ""
        var lastOrig = ""      // the numbers of the last word that got its original word shown (a phrase of several words shows it once)
        var verse = 0
        var atStart = true
        var needGap = false
        var pendingNum: String? = null
        var sec = false          // inside the text of another version (parallel view)
        var afterSec = false
        fun style() = SpanStyle(
            fontStyle = if (italic > 0) FontStyle.Italic else null,
            fontWeight = if (bold > 0 || head > 0 || (ink && jesus > 0 && look.redLetters)) FontWeight.Bold else null,
            textDecoration = if (ink && strong > 0 && look.strongColor) androidx.compose.ui.text.style.TextDecoration.Underline else null,
            color = if (sec) secColor else if (jesus > 0 && look.redLetters) jesusRed else if (strong > 0 && look.strongColor) strongBlue else Color.Unspecified,
            fontSize = (if (head > 0) base - 1f else if (sec) base - 1f else base).sp,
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
                    if (!atStart && !afterSec) append(if (look.verseLines && head == 0) "\n" else " ")
                    afterSec = false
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
                    if (strong == 0 && arg.isNotBlank() && arg.any { it.isLetterOrDigit() }) lastOrig = ""
                    if (head == 0 && !sec) ends[verse] = length
                    atStart = false
                }
                "Q+" -> {
                    append("\n")
                    withStyle(SpanStyle(fontSize = (base - 3f).sp, fontWeight = FontWeight.Bold, color = secColor)) { append(arg + "  ") }
                    sec = true
                }
                "Q-" -> { sec = false; append("\n"); afterSec = true; atStart = false }
                "P" -> if (!atStart) needGap = true
                "L" -> if (!atStart) append("\n")
                "W+" -> if (arg.isNotBlank() && strongOn) { pushStringAnnotation("strong", arg); strong = 1; strongArg = arg }
                "W-" -> if (strong > 0) {
                    pop(); strong = 0
                    if (look.original && strongArg != lastOrig) original(strongArg).takeIf { it.isNotEmpty() }?.let { o ->
                        withStyle(SpanStyle(fontSize = (base * 0.78f).sp, color = strongBlue)) { append("\u2009" + o + "\u2009") }
                        lastOrig = strongArg
                    }
                    if (look.strongNums) withStyle(SpanStyle(fontSize = (base * 0.6f).sp, baselineShift = BaselineShift.Superscript, color = strongBlue)) {
                        append("\u2009" + strongArg.split(' ', ',').filter { it.isNotBlank() }.joinToString(",") + "\u2009")
                    }
                }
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
            if (a.color > 0 && en > st) addStyle(SpanStyle(background = highlightColor(a.color, dark, ink)), st, en)
        }
    }
    return ChapterView(text, notes, offsets)
}

/** The text with every occurrence of [term] (any case) marked with a background, other styles and tap targets kept. */
const val SEARCH_CASE = 1
const val SEARCH_WORDS = 2
const val SEARCH_REGEX = 4
const val SEARCH_START = 8                  // words that start with the text: own finds own, owns, owner, not down
const val SEARCH_BEST = 32                  // the engine puts the best matches first (tiers, density, the well known verses); not an option of the search, so not in SEARCH_NARROW
const val SEARCH_INSIDE = 16                // the letters inside other words count: ant finds plant, servant (without Inside, Starts and Words: the whole word and its forms)
const val SEARCH_NARROW = SEARCH_CASE or SEARCH_WORDS or SEARCH_START or SEARCH_INSIDE   // the options that are not the default search

/** how wide a search is: Inside finds the most, then Starts, then the default (whole words and their forms), then Words (exactly the word) */
fun modeRank(f: Int) = when { f and SEARCH_INSIDE != 0 -> 3; f and SEARCH_START != 0 -> 2; f and SEARCH_WORDS != 0 -> 0; else -> 1 }

/** whether the verses found with `from` include every verse of a search with `to`, so that `to` can be cut from them here */
fun narrowsTo(from: Int, to: Int): Boolean =
    from == to || ((from and SEARCH_REGEX) == (to and SEARCH_REGEX) &&
        (if (from and SEARCH_REGEX != 0) (from and (SEARCH_WORDS or SEARCH_START or SEARCH_INSIDE)) == (to and (SEARCH_WORDS or SEARCH_START or SEARCH_INSIDE)) else modeRank(from) >= modeRank(to)) &&
        ((from and SEARCH_CASE) == 0 || (to and SEARCH_CASE) != 0))
private val searchLock = Any()

/** The atoms of a search text: runs without blanks or brackets (a quoted part may have them), and each bracket (the same as mkbibfind.pas NextAtom). */
private fun termAtoms(t: String): List<IntRange> {
    val out = ArrayList<IntRange>()
    var i = 0
    while (i < t.length) {
        if (t[i] <= ' ') { i++; continue }
        if (t[i] == '(' || t[i] == ')') { out.add(i..i); i++; continue }
        val st = i
        var q = false
        while (i < t.length) {
            val c = t[i]
            if (c == '"') q = !q else if (!q && (c <= ' ' || c == '(' || c == ')')) break
            i++
        }
        out.add(st until i)
    }
    return out
}

/** The value of an in: / scope: atom (quotes taken out), null when the atom is no such thing. */
private fun inValue(a: String): String? {
    if (a.isEmpty() || a[0] == '"') return null
    val low = a.lowercase()
    val v = if (low.startsWith("in:")) a.substring(3) else if (low.startsWith("scope:")) a.substring(6) else return null
    return v.replace("\"", "").trim()
}

/** The places a search names with in: (love in:nt, grace in:"romans 1-8"). */
fun inFilters(term: String): List<String> = termAtoms(term).mapNotNull { inValue(term.substring(it.first, it.last + 1)) }.filter { it.isNotEmpty() }

/** The search has OR, brackets or in:, which the engine (mkbibsearch) handles: the text is not narrowed here. */
fun isCompoundTerm(term: String): Boolean = termAtoms(term).any { val a = term.substring(it.first, it.last + 1); a == "(" || a == ")" || a == "OR" || inValue(a) != null }

/** The words to mark in a verse: the search without its OR, AND, brackets and in: places. */
fun flattenTerm(term: String): String {
    val atoms = termAtoms(term).map { term.substring(it.first, it.last + 1) }
    if (atoms.none { it == "(" || it == ")" || it == "OR" || it == "AND" || inValue(it) != null }) return term
    return atoms.filterNot { it == "(" || it == ")" || it == "OR" || it == "AND" || inValue(it) != null }.joinToString(" ")
}

/** The search with its in: parts replaced by in:[value] (nothing for ""): what the scope buttons write into the search box. */
fun replaceInFilter(term: String, value: String): String {
    val sb = StringBuilder()
    var prev = 0
    for (r in termAtoms(term)) {
        val a = term.substring(r.first, r.last + 1)
        if (inValue(a) != null) { prev = r.last + 1; continue }
        sb.append(term, prev, r.last + 1)
        prev = r.last + 1
    }
    var res = sb.toString().trim()
    if (value.isEmpty()) return res
    var depth = 0; var topOr = false
    for (r in termAtoms(res)) { val a = res.substring(r.first, r.last + 1); if (a == "(") depth++ else if (a == ")") { if (depth > 0) depth-- } else if (a == "OR" && depth == 0) topOr = true }
    if (topOr) res = "($res)"
    if (res.isNotEmpty()) res += " "
    return res + if (value.contains(' ')) "in:\"$value\"" else "in:$value"
}

/** The words and "quoted phrases" of a search; one word or phrase is the term itself, as typed (the same rules as mkbibfind.pas). */
fun searchItems(term0: String): List<String> {
    val term = flattenTerm(term0)
    val items = ArrayList<String>()
    val cur = StringBuilder()
    var inQ = false
    var quoted = false
    var exNext = false          // -"a phrase": left out
    var excluded = 0            // words and phrases left out (-word): the engine does that, nothing is marked here
    // in quotes: exactly this, whole words (marked with \u0001, as in mkbibfind)
    fun push(opening: Boolean) {
        var t = cur.toString().trim()
        if (!inQ && t.length > 1 && t[0] == '-' && t[1] !in '0'..'9' && t[1] != '-') { t = t.substring(1); exNext = true }
        if (t.isNotEmpty() && items.size + excluded < 8) {
            if (exNext) excluded++ else items.add(if (inQ) "\u0001" + t else t)
        }
        if (!opening) exNext = false
        cur.setLength(0)
    }
    for (c in term) {
        if (c == '"') {
            if (!inQ && cur.toString() == "-") { exNext = true; cur.setLength(0) }
            push(!inQ); inQ = !inQ; quoted = true
        }
        else if (c <= ' ' && !inQ) push(false)
        else cur.append(c)
    }
    push(false)
    if (excluded == 0 && (items.isEmpty() || (items.size == 1 && !quoted))) return listOf(term)
    if (items.isEmpty()) return listOf(term)      // only exclusions: the words as typed
    // NEAR / NEAR/5 between the words (the engine finds them close together): only the words are marked
    val isNear = { t: String -> t == "NEAR" || (t.startsWith("NEAR/") && t.substring(5).toIntOrNull() != null) }
    if (items.size >= 3 && items.any(isNear) && !isNear(items.first()) && !isNear(items.last())) {
        val words = items.filterNot(isNear)
        if (words.size >= 2) return words
    }
    return items
}

/** The expression a search of this kind matches with (also used to highlight), null if it is not a valid regular expression.
 *  Without SEARCH_REGEX every word or phrase of the term is an alternative. */
private val formCache = HashMap<String, List<String>>()

/** The pattern of one word of a search: the word as typed (inside words, as ever) or any of its other forms (loving: love, loved;
 *  ran: run): a short form only as a whole word.  With Words on, exactly the word. */
/** lov*, *ing, l*ve, "the * of God": * is any letters in a word, a * between spaces is any one word (whole words) */
fun wildPattern(t: String): String {
    val sb = StringBuilder()
    val wc = "[\\p{L}\\p{N}']"
    for ((i, c) in t.withIndex()) when {
        c == '*' -> sb.append(if ((i == 0 || t[i - 1] == ' ') && (i == t.length - 1 || t[i + 1] == ' ') && ' ' in t) "$wc+" else "$wc*")
        c == ' ' -> sb.append("\\s+")
        else -> sb.append(Regex.escape(c.toString()))
    }
    return (if (t.first().isLetterOrDigit() || t.first() == '*') "\\b" else "") + sb + (if (t.last().isLetterOrDigit() || t.last() == '*') "\\b" else "")
}

fun itemPattern(item: String, flags: Int): String {
    val plain = item.removePrefix("\u0001")
    if ('*' in plain && plain.length > 1) return wildPattern(plain)
    if (item.startsWith("\u0001")) {
        val t = item.substring(1)
        return (if (t.first().isLetterOrDigit()) "\\b" else "") + Regex.escape(t) + (if (t.last().isLetterOrDigit()) "\\b" else "")
    }
    val esc = Regex.escape(item)
    // the default (none of Words, Starts, Inside): the whole word, and its other forms as whole words
    val word = flags and (SEARCH_WORDS or SEARCH_START or SEARCH_INSIDE) == 0
    fun wb(t: String, p: String) = (if (t.first().isLetterOrDigit()) "\\b" else "") + p + (if (t.last().isLetterOrDigit()) "\\b" else "")
    if (flags and SEARCH_WORDS != 0) return esc
    if (' ' in item) return if (word) wb(item, esc) else esc
    val forms = formCache.getOrPut(item) { Native.forms(item).lines().firstOrNull()?.split('\t')?.drop(1)?.filter { it.isNotBlank() } ?: emptyList() }
    if (word) return wb(item, "(?:" + esc + forms.joinToString("") { "|" + Regex.escape(it) } + ")")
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

fun searchMatchers(term: String, flags: Int): List<Regex> = if (strongsNumber(term) != null || isCompoundTerm(term)) emptyList() else try {
    val parts = if (flags and SEARCH_REGEX != 0) listOf(term) else searchItems(term).map { itemPattern(it, flags) }
    parts.map { var p = it; if (flags and SEARCH_WORDS != 0) p = "\\b(?:$p)\\b" else if (flags and SEARCH_START != 0) p = "\\b(?:$p)"
        if (flags and SEARCH_CASE != 0) Regex(p) else Regex(p, RegexOption.IGNORE_CASE) }
} catch (e: Exception) { emptyList() }

fun highlighted(text: AnnotatedString, term: String, color: Color, flags: Int = 0, eink: Boolean = false): AnnotatedString {
    val t = if (flags and SEARCH_REGEX != 0) term else term.trim()
    if (t.isEmpty()) return text
    val re = searchRegex(t, flags) ?: return text
    return buildAnnotatedString {
        append(text)
        for (m in re.findAll(text.text)) if (m.range.last >= m.range.first) addStyle(if (eink) SpanStyle(fontWeight = FontWeight.Bold, textDecoration = androidx.compose.ui.text.style.TextDecoration.Underline) else SpanStyle(background = color), m.range.first, m.range.last + 1)
    }
}

/** A verse of the results that also matches a search made within them: the words and phrases of it, none of the -words */
fun refineMatches(text: String, term: String, flags: Int): Boolean {
    val keep = ArrayList<String>()
    val drop = ArrayList<String>()
    var inQ = false
    val cur = StringBuilder()
    var neg = false
    fun push() {
        val t = cur.toString().trim()
        if (t.isNotEmpty()) { if (neg) drop.add(t) else keep.add(t) }
        neg = false; cur.setLength(0)
    }
    for (c in term) {
        if (c == '"') { if (!inQ && cur.toString() == "-") { neg = true; cur.setLength(0) } else if (inQ) { val t = cur.toString().trim(); cur.setLength(0); if (t.isNotEmpty()) { if (neg) drop.add("\"$t\"") else keep.add("\"$t\"") }; neg = false } else push(); inQ = !inQ }
        else if (c <= ' ' && !inQ) push()
        else cur.append(c)
    }
    push()
    val keep2 = keep.map { if (it.length > 1 && it[0] == '-' && it[1].isLetter()) { drop.add(it.substring(1)); "" } else it }.filter { it.isNotEmpty() }
    val ms = { w: String -> searchMatchers(w, flags) }
    return keep2.all { w -> ms(w).all { it.containsMatchIn(text) } } && drop.none { w -> ms(w).any { it.containsMatchIn(text) } }
}

/** The chapter of the main version with, under each verse, the same verse of the other versions: "Q+" label ... "Q-" (the text
 *  of an other version without its verse numbers, headings, notes and Strong's numbers).  Each of [extras] is its label and chapter text. */
fun mergeParallel(main: String, extras: List<Pair<String, String>>): String {
    fun groups(src: String): Pair<List<String>, Map<Int, List<String>>> {
        val head = ArrayList<String>()
        val map = LinkedHashMap<Int, ArrayList<String>>()
        var cur: ArrayList<String>? = null
        for (line in src.lineSequence()) {
            if (line.isEmpty()) continue
            if (line.startsWith("V\t")) { cur = ArrayList(); map[line.substring(2).trim().toIntOrNull() ?: 0] = cur }
            (cur ?: head).add(line)
        }
        return head to map
    }
    val (head, verses) = groups(main)
    val others = extras.map { (label, src) -> label to groups(src).second }
    val out = StringBuilder()
    head.forEach { out.append(it).append('\n') }
    for ((v, lines) in verses) {
        lines.forEach { out.append(it).append('\n') }
        for ((label, map) in others) {
            val g = map[v] ?: continue
            val body = ArrayList<String>()
            var depth = 0
            var inHead = false
            for (line in g) {
                val code = line.substringBefore('\t')
                if (depth > 0) { if (code == "N-") depth--; else if (code == "N+") depth++; continue }
                if (inHead) { if (code == "H-") inHead = false; continue }
                when (code) {
                    "N+" -> depth = 1
                    "H+" -> inHead = true
                    "T", "I+", "I-", "B+", "B-", "J+", "J-" -> body.add(line)
                }
            }
            if (body.any { it.startsWith("T\t") && it.length > 2 }) {
                out.append("Q+\t").append(label).append('\n')
                body.forEach { out.append(it).append('\n') }
                out.append("Q-\n")
            }
        }
    }
    return out.toString()
}
