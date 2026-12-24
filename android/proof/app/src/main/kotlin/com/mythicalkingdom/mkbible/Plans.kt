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
    PlanDef("bible365even", "Bible in a year, even days", "The whole Bible with the chapters grouped by length, so that every day is about the same amount of reading (a day may have one long chapter, or five short ones).", 365, listOf(OSIS66), true),
    PlanDef("mixed365", "Old Testament, New Testament and Psalms in a year", "Every day a piece of the Old Testament, of the New Testament and a Psalm or two.", 365,
        listOf(OT.filter { it != "Ps" }, NT, listOf("Ps"))),
    PlanDef("nt90", "New Testament in 90 days", "The New Testament, about three chapters a day.", 90, listOf(NT)),
    PlanDef("gospels30", "The Gospels in 30 days", "Matthew, Mark, Luke and John, three chapters a day.", 30, listOf(OSIS66.subList(39, 43))),
    PlanDef("psalms30", "Psalms in a month", "Five Psalms a day.", 30, listOf(listOf("Ps"))),
    PlanDef("proverbs31", "Proverbs in a month", "One chapter of Proverbs a day.", 31, listOf(listOf("Prov"))),
    PlanDef("bible730", "Bible in two years", "The whole Bible at a gentler pace, about a chapter and a half a day.", 730, listOf(OSIS66)),
)

/** The chapters (book number of [bible], chapter) of every day of a plan. */
fun planDays(def: PlanDef, bible: Bible, weights: Map<Pair<Int, Int>, Int>? = null): List<List<Pair<Int, Int>>> {
    val byOsis = bible.books.associateBy { it.osis }
    val perTrack = def.tracks.map { track -> track.flatMap { o -> byOsis[o]?.let { b -> (1..b.chapters).map { b.number to it } } ?: emptyList() } }
    if (def.even && weights != null) {
        // every chapter goes to the day its middle falls on, with the verses as the measure: the days weigh about the same
        val days = List(def.days) { ArrayList<Pair<Int, Int>>() }
        for (ch in perTrack) {
            val total = ch.sumOf { weights[it] ?: 1 }.toDouble()
            var before = 0
            for (c in ch) {
                val w = weights[c] ?: 1
                val d = ((before + w / 2.0) / total * def.days).toInt().coerceIn(0, def.days - 1)
                days[d].add(c)
                before += w
            }
        }
        return days
    }
    return (0 until def.days).map { d ->
        perTrack.flatMap { ch ->
            val from = (d.toLong() * ch.size / def.days).toInt()
            val to = ((d + 1).toLong() * ch.size / def.days).toInt()
            ch.subList(from, to)
        }
    }
}

/** The number of verses of every chapter of [bible] (found once per module: reading all the chapters takes a moment). */
private val weightCache = HashMap<Long, Map<Pair<Int, Int>, Int>>()
fun chapterWeights(bible: Bible): Map<Pair<Int, Int>, Int> = synchronized(weightCache) {
    weightCache.getOrPut(bible.handle) {
        val m = HashMap<Pair<Int, Int>, Int>()
        for (b in bible.books) for (c in 1..b.chapters) m[b.number to c] = bible.chapter(b.number, c).lineSequence().count { it.startsWith("V\t") }.coerceAtLeast(1)
        m
    }
}

/** "Genesis 1–3, Matthew 1" */
fun dayLabel(chapters: List<Pair<Int, Int>>, bible: Bible): String {
    if (chapters.isEmpty()) return "(rest day)"
    val out = ArrayList<String>()
    var i = 0
    while (i < chapters.size) {
        val (b, c) = chapters[i]
        var j = i
        while (j + 1 < chapters.size && chapters[j + 1].first == b && chapters[j + 1].second == chapters[j].second + 1) j++
        val name = bible.books.getOrNull(b - 1)?.name ?: ""
        out.add(if (j > i) "$name $c\u2013${chapters[j].second}" else "$name $c")
        i = j + 1
    }
    return out.joinToString(", ")
}

/** The plan in use, when it started and the days read, kept in the preferences. */
class PlanState(private val prefs: SharedPreferences) {
    var id: String
        get() = prefs.getString("plan", "") ?: ""
        set(v) { prefs.edit().putString("plan", v).apply() }
    var startDay: Long
        get() = prefs.getLong("planStart", 0L)
        set(v) { prefs.edit().putLong("planStart", v).apply() }
    var done: Set<Int>
        get() = (prefs.getString("planDone", "") ?: "").split(',').mapNotNull { it.toIntOrNull() }.toSet()
        set(v) { prefs.edit().putString("planDone", v.sorted().joinToString(",")).apply() }

    fun start(def: PlanDef) { id = def.id; startDay = today(); done = emptySet() }
    fun stop() { id = ""; done = emptySet() }
    companion object { fun today(): Long = java.time.LocalDate.now().toEpochDay() }
}

/** The reading plans: choose one, see what to read next (tap a chapter to read it), tick the days off. */
@Composable
fun PlansScreen(state: PlanState, bible: Bible, onClose: () -> Unit, onGo: (Int, Int) -> Unit) {
    var tick by remember { mutableIntStateOf(0) }
    var confirmStop by remember { mutableStateOf(false) }
    val def = remember(tick) { PLANS.firstOrNull { it.id == state.id } }
    val weights by produceState<Map<Pair<Int, Int>, Int>?>(null, bible, def?.even) {
        value = if (def?.even == true) kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { chapterWeights(bible) } else emptyMap()
    }
    val days = remember(def, bible, weights) { if (def == null || weights == null) emptyList() else planDays(def, bible, weights) }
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
                            days[next - 1].forEach { (b, c) ->
                                TextButton({ onGo(b, c) }, contentPadding = PaddingValues(horizontal = 0.dp)) {
                                    Text("${bible.books.getOrNull(b - 1)?.name ?: ""} $c")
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
