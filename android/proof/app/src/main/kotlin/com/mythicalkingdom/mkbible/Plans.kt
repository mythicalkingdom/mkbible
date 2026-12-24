package com.mythicalkingdom.mkbible

import android.content.SharedPreferences
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** The books in the order of the Bible (OSIS ids), for the tracks of the plans. */
private val OSIS66 = ("Gen Exod Lev Num Deut Josh Judg Ruth 1Sam 2Sam 1Kgs 2Kgs 1Chr 2Chr Ezra Neh Esth Job Ps Prov Eccl Song Isa Jer Lam Ezek Dan Hos Joel Amos " +
    "Obad Jonah Mic Nah Hab Zeph Hag Zech Mal Matt Mark Luke John Acts Rom 1Cor 2Cor Gal Eph Phil Col 1Thess 2Thess 1Tim 2Tim Titus Phlm Heb Jas 1Pet 2Pet 1John 2John 3John Jude Rev").split(' ')
private val OT = OSIS66.subList(0, 39)
private val NT = OSIS66.subList(39, 66)

/** A reading plan: the chapters of each track are spread evenly over the days; a day has a part of every track. */
class PlanDef(val id: String, val name: String, val description: String, val days: Int, val tracks: List<List<String>>, val even: Boolean = false)

val PLANS = listOf(
    PlanDef("bible365", "Bible in a year", "The whole Bible from Genesis to Revelation, about three chapters a day.", 365, listOf(OSIS66)),
    PlanDef("bible365even", "Bible in a year, even days", "The whole Bible cut into days of about the same number of verses, ending at a chapter, a heading or a paragraph: a long chapter is split over two days (Psalm 119:1–88), and a day may go from the end of one chapter into the next.", 365, listOf(OSIS66), true),
    PlanDef("mixed365", "Old Testament, New Testament and Psalms in a year", "Every day a piece of the Old Testament, of the New Testament and a Psalm or two.", 365,
        listOf(OT.filter { it != "Ps" }, NT, listOf("Ps"))),
    PlanDef("nt90", "New Testament in 90 days", "The New Testament, about three chapters a day.", 90, listOf(NT)),
    PlanDef("gospels30", "The Gospels in 30 days", "Matthew, Mark, Luke and John, three chapters a day.", 30, listOf(OSIS66.subList(39, 43))),
    PlanDef("psalms30", "Psalms in a month", "Five Psalms a day.", 30, listOf(listOf("Ps"))),
    PlanDef("proverbs31", "Proverbs in a month", "One chapter of Proverbs a day.", 31, listOf(listOf("Prov"))),
    PlanDef("bible730", "Bible in two years", "The whole Bible at a gentler pace, about a chapter and a half a day.", 730, listOf(OSIS66)),
)

/** A part of the reading of a day: the verses [v1]..[v2] of a chapter, or the whole chapter when v1 is 0. */
data class Seg(val book: Int, val chap: Int, val v1: Int = 0, val v2: Int = 0)

/** The verses of every chapter, and how natural a place to stop it is before each verse (3 a chapter starts, 2 a heading, 1 a paragraph). */
class PlanInfo(val verses: Map<Pair<Int, Int>, Int>, val breaks: Map<Pair<Int, Int>, IntArray>)

/** The chapters (book number of [bible], chapter) of every day of a plan. */
fun planDays(def: PlanDef, bible: Bible, info: PlanInfo? = null): List<List<Seg>> {
    val byOsis = bible.books.associateBy { it.osis }
    val perTrack = def.tracks.map { track -> track.flatMap { o -> byOsis[o]?.let { b -> (1..b.chapters).map { b.number to it } } ?: emptyList() } }
    if (def.even && info != null) {
        // every day gets about the same number of verses, but a day ends at a natural break near the exact place
        val days = List(def.days) { ArrayList<Seg>() }
        for (ch in perTrack) {
            val total = ch.sumOf { info.verses[it] ?: 1 }
            val str = IntArray(total)
            var g = 0
            for (c in ch) {
                val n = info.verses[c] ?: 1
                val br = info.breaks[c]
                for (v in 1..n) { str[g] = if (v == 1) 3 else (br?.getOrNull(v - 1) ?: 0); g++ }
            }
            val cut = IntArray(def.days + 1)
            cut[def.days] = total
            val win = maxOf(3, total / def.days / 4)
            for (d in 1 until def.days) {
                val ideal = Math.round(d.toDouble() * total / def.days).toInt()
                var best = ideal
                var bestScore = -1000
                for (i in maxOf(cut[d - 1] + 1, ideal - win)..minOf(total - 1, ideal + win)) {
                    val sc = str[i] * 6 - Math.abs(i - ideal)
                    if (sc > bestScore) { bestScore = sc; best = i }
                }
                cut[d] = if (best <= cut[d - 1]) minOf(total, cut[d - 1] + 1) else best
            }
            var before = 0
            var d = 0
            for (c in ch) {
                val n = info.verses[c] ?: 1
                var v = 1
                while (v <= n) {
                    while (d < def.days - 1 && cut[d + 1] <= before + v - 1) d++
                    var e = v
                    while (e < n && !(d < def.days - 1 && cut[d + 1] <= before + e)) e++
                    days[d].add(if (v == 1 && e == n) Seg(c.first, c.second) else Seg(c.first, c.second, v, e))
                    v = e + 1
                }
                before += n
            }
        }
        return days
    }
    return (0 until def.days).map { d ->
        perTrack.flatMap { ch ->
            val from = (d.toLong() * ch.size / def.days).toInt()
            val to = ((d + 1).toLong() * ch.size / def.days).toInt()
            ch.subList(from, to).map { Seg(it.first, it.second) }
        }
    }
}

/** The verses of every chapter and the natural breaks (found once per module: reading all the chapters takes a moment). */
private val infoCache = HashMap<Long, PlanInfo>()
fun planInfo(bible: Bible): PlanInfo = synchronized(infoCache) {
    infoCache.getOrPut(bible.handle) {
        val verses = HashMap<Pair<Int, Int>, Int>()
        val breaks = HashMap<Pair<Int, Int>, IntArray>()
        for (b in bible.books) for (c in 1..b.chapters) {
            var n = 0
            var br = 0
            val arr = ArrayList<Int>()
            for (line in bible.chapter(b.number, c).lineSequence()) {
                val code = line.substringBefore('\t')
                when (code) {
                    "H+" -> br = maxOf(br, 2)
                    "S", "P" -> br = maxOf(br, 1)
                    "V" -> { arr.add(br); br = 0; n++ }
                }
            }
            verses[b.number to c] = n.coerceAtLeast(1)
            breaks[b.number to c] = arr.toIntArray()
        }
        PlanInfo(verses, breaks)
    }
}

/** "Genesis 1–3, Psalms 119:1–88, Matthew 1" */
fun dayLabel(segs: List<Seg>, bible: Bible): String {
    if (segs.isEmpty()) return "(rest day)"
    val out = ArrayList<String>()
    var i = 0
    while (i < segs.size) {
        val s = segs[i]
        val name = bible.books.getOrNull(s.book - 1)?.name ?: ""
        if (s.v1 > 0) { out.add("$name ${s.chap}:${s.v1}\u2013${s.v2}"); i++; continue }
        var j = i
        while (j + 1 < segs.size && segs[j + 1].v1 == 0 && segs[j + 1].book == s.book && segs[j + 1].chap == segs[j].chap + 1) j++
        out.add(if (j > i) "$name ${s.chap}\u2013${segs[j].chap}" else "$name ${s.chap}")
        i = j + 1
    }
    return out.joinToString(", ")
}

/** The plan in use, when it started and the days read, kept in the preferences. */
class PlanState(private val prefs: SharedPreferences) {
    private fun touched() { prefs.edit().putLong("planMod", System.currentTimeMillis()).apply() }
    var id: String
        get() = prefs.getString("plan", "") ?: ""
        set(v) { prefs.edit().putString("plan", v).apply(); touched() }
    var startDay: Long
        get() = prefs.getLong("planStart", 0L)
        set(v) { prefs.edit().putLong("planStart", v).apply(); touched() }
    var done: Set<Int>
        get() = (prefs.getString("planDone", "") ?: "").split(',').mapNotNull { it.toIntOrNull() }.toSet()
        set(v) { prefs.edit().putString("planDone", v.sorted().joinToString(",")).apply(); touched() }
    val modified: Long get() = prefs.getLong("planMod", 0L)

    fun start(def: PlanDef) { id = def.id; startDay = today(); done = emptySet() }
    fun stop() { id = ""; done = emptySet() }

    /** For syncing: the plan as one line "P id start(days since 1970) days-read time" (the same as the desktop program writes). */
    fun syncLine() = "P\t$id\t$startDay\t${done.sorted().joinToString(",")}\t$modified"

    /** The line of another device: the newer choice of plan wins; days read on the same plan are added.  True if this device changed. */
    fun mergeSync(text: String): Boolean {
        var changed = false
        for (line in text.lineSequence()) {
            if (!line.startsWith("P\t")) continue
            val f = line.split('\t')
            if (f.size < 5) continue
            val rId = f[1]; val rStart = f[2].toLongOrNull() ?: continue
            val rDone = f[3].split(',').mapNotNull { it.toIntOrNull() }.toSet()
            val rMod = f[4].toLongOrNull() ?: 0L
            if (rId == id && rId.isNotEmpty() && rStart == startDay) {
                val all = done + rDone
                if (all != done) { prefs.edit().putString("planDone", all.sorted().joinToString(",")).apply(); changed = true }
                if (rMod > modified) prefs.edit().putLong("planMod", rMod).apply()
            } else if (rMod > modified) {
                prefs.edit().putString("plan", rId).putLong("planStart", rStart).putString("planDone", rDone.sorted().joinToString(",")).putLong("planMod", rMod).apply()
                changed = true
            }
        }
        return changed
    }
    companion object { fun today(): Long = java.time.LocalDate.now().toEpochDay() }
}

/** The reading plans: choose one, see what to read next (tap a chapter to read it), tick the days off. */
@Composable
fun PlansScreen(state: PlanState, bible: Bible, onClose: () -> Unit, onGo: (Int, Int, Int) -> Unit) {
    var tick by remember { mutableIntStateOf(0) }
    var confirmStop by remember { mutableStateOf(false) }
    val def = remember(tick) { PLANS.firstOrNull { it.id == state.id } }
    val info by produceState<PlanInfo?>(null, bible, def?.even) {
        value = if (def?.even == true) kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { planInfo(bible) } else PlanInfo(emptyMap(), emptyMap())
    }
    val days = remember(def, bible, info) { if (def == null || info == null) emptyList() else planDays(def, bible, info) }
    val done = remember(tick) { state.done }

    FullScreen(onClose) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().padding(16.dp)) {
                Text("Reading plans", fontSize = 20.sp)
                if (def == null) {
                    Text("Pick a plan. Your place is kept on this phone; you can read at your own pace.", Modifier.padding(vertical = 8.dp), fontSize = 14.sp)
                    LazyColumn(Modifier.weight(1f)) {
                        itemsIndexed(PLANS) { _, p ->
                            Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                                Text(p.name, fontSize = 17.sp)
                                Text(p.description + " (${p.days} days)", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                OutlinedButton({ state.start(p); tick++ }, Modifier.padding(top = 4.dp)) { Text("Start") }
                            }
                            HorizontalDivider()
                        }
                    }
                } else if (days.isEmpty()) {
                    Text("Preparing the plan…", Modifier.padding(vertical = 16.dp))
                    Spacer(Modifier.weight(1f))
                } else {
                    val total = days.size
                    val next = (1..total).firstOrNull { it !in done }
                    val todayNo = ((PlanState.today() - state.startDay).toInt() + 1).coerceIn(1, total)
                    Text(def.name, fontSize = 17.sp, modifier = Modifier.padding(top = 8.dp))
                    Text("${done.size} of $total days read (${done.size * 100 / total}%)", fontSize = 13.sp)
                    LinearProgressIndicator(progress = { done.size.toFloat() / total }, modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp))
                    if (next == null) {
                        Text("You have finished this plan.", fontSize = 16.sp, modifier = Modifier.padding(vertical = 8.dp))
                    } else {
                        val behind = todayNo - next
                        Text(if (behind > 0) "Next to read: day $next (you are $behind day${if (behind > 1) "s" else ""} behind; the plan is at day $todayNo)"
                             else if (behind < 0) "Next to read: day $next (ahead of the plan)" else "Today: day $next",
                            fontSize = 14.sp, color = MaterialTheme.colorScheme.primary)
                        Column(Modifier.padding(top = 4.dp)) {
                            days[next - 1].forEach { sg ->
                                TextButton({ onGo(sg.book, sg.chap, maxOf(1, sg.v1)) }, contentPadding = PaddingValues(horizontal = 0.dp)) {
                                    Text("${bible.books.getOrNull(sg.book - 1)?.name ?: ""} ${sg.chap}" + (if (sg.v1 > 0) ":${sg.v1}\u2013${sg.v2}" else ""))
                                }
                            }
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button({ state.done = done + next; tick++ }) { Text("Day $next read") }
                            if (behind > 0) OutlinedButton({ state.startDay = PlanState.today() - (next - 1); tick++ }) { Text("Start today from day $next") }
                        }
                    }
                    HorizontalDivider(Modifier.padding(vertical = 8.dp))
                    LazyColumn(Modifier.weight(1f)) {
                        itemsIndexed(days) { i, ch ->
                            val n = i + 1
                            Row(Modifier.fillMaxWidth().clickable { state.done = if (n in done) done - n else done + n; tick++ }.padding(vertical = 4.dp),
                                verticalAlignment = Alignment.CenterVertically) {
                                Checkbox(n in done, null)
                                Text("Day $n  ${dayLabel(ch, bible)}", Modifier.padding(start = 8.dp), fontSize = 14.sp,
                                    color = if (n == todayNo) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface)
                            }
                        }
                    }
                    TextButton({ confirmStop = true }) { Text("Stop this plan") }
                }
                TextButton(onClose) { Text("Close") }
            }
        }
    }
    if (confirmStop) AlertDialog(onDismissRequest = { confirmStop = false },
        confirmButton = { TextButton({ state.stop(); confirmStop = false; tick++ }) { Text("Stop the plan") } },
        dismissButton = { TextButton({ confirmStop = false }) { Text("Keep it") } },
        title = { Text("Stop this plan?") }, text = { Text("Your progress in it is forgotten.") })
}
