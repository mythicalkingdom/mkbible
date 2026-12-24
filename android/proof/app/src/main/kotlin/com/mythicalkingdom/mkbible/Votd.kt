package com.mythicalkingdom.mkbible

/** Today's verse in [bible]: the heading ("Psalm 23:1-3"), the text and the place (book number, chapter, first verse), or null if this Bible lacks it. */
data class Votd(val heading: String, val text: String, val book: Int, val chap: Int, val verse: Int)

fun votdFor(bible: Bible, date: java.time.LocalDate = java.time.LocalDate.now()): Votd? {
    // one of the verses people know best, a different one each day (the same walk through the list as the desktop program)
    val count = Native.popularRef(-1).toIntOrNull() ?: 0
    if (count == 0) return null
    val day = date.toEpochDay() - java.time.LocalDate.of(2020, 1, 1).toEpochDay()
    for (skip in 0 until 10) {
        val r = votdOne(bible, Native.popularRef((((day + skip) * 397) % count).toInt()))
        if (r != null) return r
    }
    return null
}

private fun votdOne(bible: Bible, ref: String): Votd? {
    val parts = ref.split('.')
    if (parts.size < 3) return null
    val book = bible.books.firstOrNull { it.osis.equals(parts[0], true) } ?: return null
    val chap = parts[1].toIntOrNull() ?: return null
    val vs = parts[2].split('-')
    val v1 = vs[0].toIntOrNull() ?: return null
    val v2 = vs.getOrNull(1)?.toIntOrNull() ?: v1
    if (chap < 1 || chap > book.chapters || v2 < v1) return null
    val text = (v1..v2).map { cleanForCopy(bible.verseText(book.number, chap, it), false).trim().trimStart('\u00B6', ' ') }.filter { it.isNotEmpty() }.joinToString(" ")
    if (text.isEmpty()) return null
    return Votd(book.name + " " + chap + ":" + v1 + (if (v2 > v1) "\u2013$v2" else ""), text, book.number, chap, v1)
}

/** The daily reminder: an alarm once a day that shows the verse of the day as a notification (off until the reader turns it on). */
object VotdReminder {
    const val CHANNEL = "votd"

    fun schedule(context: android.content.Context) {
        val prefs = context.getSharedPreferences("mkbible", android.content.Context.MODE_PRIVATE)
        val am = context.getSystemService(android.content.Context.ALARM_SERVICE) as android.app.AlarmManager
        val pi = pending(context)
        am.cancel(pi)
        if (!prefs.getBoolean("votdNotify", false)) return
        val now = java.util.Calendar.getInstance()
        val at = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, prefs.getInt("votdHour", 8)); set(java.util.Calendar.MINUTE, 0); set(java.util.Calendar.SECOND, 0)
            if (!after(now)) add(java.util.Calendar.DAY_OF_YEAR, 1)
        }
        am.setInexactRepeating(android.app.AlarmManager.RTC, at.timeInMillis, android.app.AlarmManager.INTERVAL_DAY, pi)
    }

    private fun pending(context: android.content.Context) = android.app.PendingIntent.getBroadcast(
        context, 7, android.content.Intent(context, VotdReceiver::class.java),
        android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)

    fun show(context: android.content.Context) {
        try { post(context) } catch (e: Exception) { android.util.Log.w("mkbible", "verse of the day: " + e) }
    }

    private fun post(context: android.content.Context) {
        val prefs = context.getSharedPreferences("mkbible", android.content.Context.MODE_PRIVATE)
        if (!prefs.getBoolean("votdNotify", false)) return
        if (android.os.Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) return
        val store = ModuleStore(java.io.File(context.filesDir, "sword"))
        val mods = store.list()
        val mod = mods.firstOrNull { it.name == prefs.getString("votdModule", "") } ?: mods.firstOrNull() ?: return
        val h = Native.open(mod.conf)
        if (h == 0L) return
        val v = try { votdFor(Bible(h, mod.label)) } finally { Native.close(h) } ?: return
        val nm = context.getSystemService(android.content.Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        nm.createNotificationChannel(android.app.NotificationChannel(CHANNEL, "Verse of the day", android.app.NotificationManager.IMPORTANCE_DEFAULT))
        val open = android.content.Intent(context, MainActivity::class.java).putExtra("votd", true)
        val pi = android.app.PendingIntent.getActivity(context, 8, open, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)
        nm.notify(7, android.app.Notification.Builder(context, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle(v.heading).setContentText(v.text)
            .setStyle(android.app.Notification.BigTextStyle().bigText(v.text)).setContentIntent(pi).setAutoCancel(true).build())
    }
}

class VotdReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(context: android.content.Context, intent: android.content.Intent) { VotdReminder.show(context) }
}

/** After a restart the alarm has to be set again. */
class VotdBootReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(context: android.content.Context, intent: android.content.Intent) { VotdReminder.schedule(context); PlanReminder.schedule(context) }
}
