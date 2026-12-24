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
fun PlansScreen(state: PlanState, bible: Bible, prefs: SharedPreferences, curModule: String, onClose: () -> Unit, onGo: (Int, Int, Int) -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var notify by remember { mutableStateOf(prefs.getBoolean("planNotify", false)) }
    var hour by remember { mutableIntStateOf(prefs.getInt("planHour", 19)) }
    val askPerm = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { }
    fun setNotify(on: Boolean) {
        notify = on
        prefs.edit().putBoolean("planNotify", on).putInt("planHour", hour).putString("planModule", curModule).apply()
        if (on && android.os.Build.VERSION.SDK_INT >= 33) askPerm.launch(android.Manifest.permission.POST_NOTIFICATIONS)
        PlanReminder.schedule(context)
    }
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
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
                        Text("Remind me every day", Modifier.weight(1f), fontSize = 14.sp)
                        Switch(notify, { setNotify(it) })
                    }
                    if (notify) Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("At ${hour}:00 (not when today's reading is done)", Modifier.weight(1f), fontSize = 13.sp)
                        TextButton({ hour = (hour + 23) % 24; setNotify(true) }, contentPadding = PaddingValues(horizontal = 8.dp)) { Text("Earlier") }
                        TextButton({ hour = (hour + 1) % 24; setNotify(true) }, contentPadding = PaddingValues(horizontal = 8.dp)) { Text("Later") }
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

/** The daily reminder of the reading plan: an alarm once a day that says what to read next (off until the reader turns it on).
 *  There is no notification when the plan is finished, when none is in use, or when the reading of today is already done. */
object PlanReminder {
    const val CHANNEL = "plan"

    fun schedule(context: android.content.Context) {
        val prefs = context.getSharedPreferences("mkbible", android.content.Context.MODE_PRIVATE)
        val am = context.getSystemService(android.content.Context.ALARM_SERVICE) as android.app.AlarmManager
        val pi = pending(context)
        am.cancel(pi)
        if (!prefs.getBoolean("planNotify", false)) return
        val now = java.util.Calendar.getInstance()
        val at = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, prefs.getInt("planHour", 19)); set(java.util.Calendar.MINUTE, 0); set(java.util.Calendar.SECOND, 0)
            if (!after(now)) add(java.util.Calendar.DAY_OF_YEAR, 1)
        }
        am.setInexactRepeating(android.app.AlarmManager.RTC, at.timeInMillis, android.app.AlarmManager.INTERVAL_DAY, pi)
    }

    private fun pending(context: android.content.Context) = android.app.PendingIntent.getBroadcast(
        context, 9, android.content.Intent(context, PlanReceiver::class.java),
        android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)

    /** What the notification says, or null when there is nothing to remind of: (title, text). */
    fun message(bible: Bible, state: PlanState, info: () -> PlanInfo): Pair<String, String>? {
        val def = PLANS.firstOrNull { it.id == state.id } ?: return null
        val days = planDays(def, bible, if (def.even) info() else PlanInfo(emptyMap(), emptyMap()))
        val done = state.done
        val next = (1..days.size).firstOrNull { it !in done } ?: return null
        val todayNo = (PlanState.today() - state.startDay).toInt() + 1
        if (next > todayNo) return null                       // the reading of today (and more) is done
        val behind = todayNo - next
        val head = "Day $next of ${days.size}: ${dayLabel(days[next - 1], bible)}"
        return def.name to (if (behind > 0) "$head (you are $behind day${if (behind > 1) "s" else ""} behind)" else head)
    }

    fun show(context: android.content.Context) {
        try { post(context) } catch (e: Exception) { android.util.Log.w("mkbible", "plan reminder: " + e) }
    }

    private fun post(context: android.content.Context) {
        val prefs = context.getSharedPreferences("mkbible", android.content.Context.MODE_PRIVATE)
        if (!prefs.getBoolean("planNotify", false)) return
        if (android.os.Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) return
        val store = ModuleStore(java.io.File(context.filesDir, "sword"))
        val mods = store.list()
        val mod = mods.firstOrNull { it.name == prefs.getString("planModule", "") } ?: mods.firstOrNull() ?: return
        val h = Native.open(mod.conf)
        if (h == 0L) return
        val bible = Bible(h, mod.label)
        val msg = try { message(bible, PlanState(prefs)) { planInfo(bible) } } finally { Native.close(h) } ?: return
        val nm = context.getSystemService(android.content.Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        nm.createNotificationChannel(android.app.NotificationChannel(CHANNEL, "Reading plan", android.app.NotificationManager.IMPORTANCE_DEFAULT))
        val open = android.content.Intent(context, MainActivity::class.java).putExtra("plans", true)
        val pi = android.app.PendingIntent.getActivity(context, 10, open, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)
        nm.notify(9, android.app.Notification.Builder(context, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle(msg.first).setContentText(msg.second)
            .setStyle(android.app.Notification.BigTextStyle().bigText(msg.second)).setContentIntent(pi).setAutoCancel(true).build())
    }
}

class PlanReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(context: android.content.Context, intent: android.content.Intent) {
        // reading all the chapters of an even plan takes a moment: not on the main thread
        val pending = goAsync()
        Thread { try { PlanReminder.show(context) } finally { pending.finish() } }.start()
    }
}
