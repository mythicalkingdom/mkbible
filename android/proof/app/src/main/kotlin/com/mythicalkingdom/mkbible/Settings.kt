package com.mythicalkingdom.mkbible

import android.content.SharedPreferences

/** How the text looks. theme: 0 follow the system, 1 light, 2 dark. */
data class Look(
    val fontSize: Float = 18f,
    val lineFactor: Float = 1.55f,
    val font: Int = 0,                // FONT_NAMES: 0 serif, 1 sans, 2 Charis, 3 Atkinson Hyperlegible
    val theme: Int = 0,
    val redLetters: Boolean = true,
    val copyNums: Boolean = true,     // verse numbers in copied text
    val navAtEnd: Boolean = false,    // Previous / Next only at the end of the chapter, not as a permanent bottom bar
    val verseLines: Boolean = false,  // every verse starts on a new line
    val strongColor: Boolean = false, // the words that carry a Strong's number are blue
    val strongNums: Boolean = false,  // the Strong's numbers are shown after their words
    val original: Boolean = false,    // the original (Greek, Hebrew) word is shown after each word that has a Strong's number
    val eink: Boolean = false,        // an e-ink screen: black on white, no animation, pages turned by tapping the edges or the volume keys
)

/** Devices made for e-ink get the e-ink mode at the first start; everyone else turns it on in Settings. */
fun looksLikeEink(): Boolean {
    val s = (android.os.Build.MANUFACTURER + " " + android.os.Build.BRAND + " " + android.os.Build.MODEL).lowercase()
    return listOf("onyx", "boox", "supernote", "bigme", "meebook", "ireader", "hanvon", "likebook", "mobiscribe", "inkpalm").any { it in s }
}

fun loadLook(p: SharedPreferences) = Look(
    fontSize = p.getFloat("fontSize", 18f),
    lineFactor = p.getFloat("lineFactor", 1.55f),
    font = if (p.contains("font")) p.getInt("font", 0) else if (p.getBoolean("serif", true)) 0 else 1,
    theme = p.getInt("theme", 0),
    redLetters = p.getBoolean("redLetters", true),
    copyNums = p.getBoolean("copyNums", true),
    navAtEnd = p.getBoolean("navAtEnd", false),
    verseLines = p.getBoolean("verseLines", false),
    strongColor = p.getBoolean("strongColor", false),
    strongNums = p.getBoolean("strongNums", false),
    original = p.getBoolean("original", false),
    eink = if (p.contains("eink")) p.getBoolean("eink", false) else looksLikeEink(),
)

fun saveLook(p: SharedPreferences, l: Look) {
    p.edit().putFloat("fontSize", l.fontSize).putFloat("lineFactor", l.lineFactor).putInt("font", l.font)
        .putInt("theme", l.theme).putBoolean("redLetters", l.redLetters).putBoolean("navAtEnd", l.navAtEnd).putBoolean("copyNums", l.copyNums)
        .putBoolean("verseLines", l.verseLines).putBoolean("strongColor", l.strongColor).putBoolean("strongNums", l.strongNums).putBoolean("original", l.original).putBoolean("eink", l.eink).apply()
}

val FONT_NAMES = listOf("Serif (system)", "Sans (system)", "Charis SIL", "Atkinson Hyperlegible")

/** Charis and Atkinson Hyperlegible are bundled (SIL Open Font License, see android/fonts). */
fun fontFamilyFor(i: Int): androidx.compose.ui.text.font.FontFamily = when (i) {
    1 -> androidx.compose.ui.text.font.FontFamily.SansSerif
    2 -> CharisFamily
    3 -> AtkinsonFamily
    else -> androidx.compose.ui.text.font.FontFamily.Serif
}

private val CharisFamily by lazy {
    androidx.compose.ui.text.font.FontFamily(
        androidx.compose.ui.text.font.Font(R.font.charis_regular, androidx.compose.ui.text.font.FontWeight.Normal),
        androidx.compose.ui.text.font.Font(R.font.charis_bold, androidx.compose.ui.text.font.FontWeight.Bold),
        androidx.compose.ui.text.font.Font(R.font.charis_italic, androidx.compose.ui.text.font.FontWeight.Normal, androidx.compose.ui.text.font.FontStyle.Italic))
}
private val AtkinsonFamily by lazy {
    androidx.compose.ui.text.font.FontFamily(
        androidx.compose.ui.text.font.Font(R.font.atkinson_regular, androidx.compose.ui.text.font.FontWeight.Normal),
        androidx.compose.ui.text.font.Font(R.font.atkinson_bold, androidx.compose.ui.text.font.FontWeight.Bold),
        androidx.compose.ui.text.font.Font(R.font.atkinson_italic, androidx.compose.ui.text.font.FontWeight.Normal, androidx.compose.ui.text.font.FontStyle.Italic))
}
