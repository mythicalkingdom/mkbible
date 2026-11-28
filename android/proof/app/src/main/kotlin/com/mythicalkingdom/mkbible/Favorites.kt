package com.mythicalkingdom.mkbible

import android.content.SharedPreferences

fun loadNames(p: SharedPreferences, key: String): List<String> =
    p.getString(key, "")!!.split('\n').filter { it.isNotEmpty() }

fun saveNames(p: SharedPreferences, key: String, names: List<String>) {
    p.edit().putString(key, names.joinToString("\n")).apply()
}

/** The module list in the order shown: pinned modules, then the last few used, then everything else alphabetically. */
class ModSections(val pinned: List<ModInfo>, val recent: List<ModInfo>, val rest: List<ModInfo>)

const val RECENT_COUNT = 5

fun sectionModules(mods: List<ModInfo>, pinned: List<String>, recent: List<String>): ModSections {
    val byName = mods.associateBy { it.name }
    val pin = mods.filter { it.name in pinned }                                   // already sorted by label
    val rec = recent.mapNotNull { byName[it] }.filter { it.name !in pinned }.take(RECENT_COUNT)
    val shown = (pin + rec).map { it.name }.toSet()
    return ModSections(pin, rec, mods.filter { it.name !in shown })
}
