package com.mythicalkingdom.mkbible

import android.net.ConnectivityManager
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.Locale

/** A module the first-run screen offers. [size] is the download in bytes, 0 when not known. */
class Offer(val id: String, val title: String, val note: String, val size: Long, val repo: Repo)

/** The modules offered to everyone (English); sizes are those of the packages on the CrossWire server. */
val STANDARD_OFFERS = listOf(
    Offer("ASV", "American Standard Version (1901)", "Public domain.", 3_285_762, DEFAULT_REPOS[0]),
    Offer("KJV", "King James Version with Strong's numbers", "Tap a word for its Strong's entry (needs the dictionaries below).", 4_026_621, DEFAULT_REPOS[0]),
    Offer("NASB1995", "New American Standard Bible 1995",
        "Copyright The Lockman Foundation; CrossWire has their permission to distribute it. The module's information shows its copyright terms.",
        4_472_092, DEFAULT_REPOS[4]),
    Offer("StrongsGreek", "Strong's Greek dictionary", "Needed to tap Strong's numbers in the New Testament.", 561_494, DEFAULT_REPOS[0]),
    Offer("StrongsHebrew", "Strong's Hebrew dictionary", "Needed to tap Strong's numbers in the Old Testament.", 532_370, DEFAULT_REPOS[0]),
)

/**
 * Shown once on a new install, over the reader (which already has the bundled World English Bible).  Nothing is sent over the
 * network until the user taps Download (or looks for modules in their own language); Skip leaves the app fully usable.
 */
@Composable
fun FirstRunScreen(store: ModuleStore, onDone: () -> Unit, onInstalled: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val phoneLang = Locale.getDefault().language
    val english = phoneLang == "en" || phoneLang.isBlank()
    val checked = remember { mutableStateMapOf<String, Boolean>() }
    var found by remember { mutableStateOf<List<Offer>>(emptyList()) }       // modules in the phone's language, once asked for
    var looking by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf<String?>(null) }
    var errors by remember { mutableStateOf<List<String>>(emptyList()) }
    val offers = remember(found) { found + STANDARD_OFFERS.filter { !store.isInstalled(it.id) } }
    val picked = offers.filter { checked[it.id] == true }
    val total = picked.sumOf { it.size }
    val metered = remember { try { context.getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered } catch (e: Exception) { false } }
    val langName = Locale.getDefault().getDisplayLanguage(Locale.getDefault()).replaceFirstChar { it.uppercase() }

    fun lookForLanguage() {
        scope.launch {
            looking = true; errors = emptyList()
            try {
                val list = withContext(Dispatchers.IO) {
                    listOf(DEFAULT_REPOS[5], DEFAULT_REPOS[6], DEFAULT_REPOS[0]).flatMap { r ->
                        try { RepoClient.list(r).filter { it.kind == KIND_BIBLE && it.lang.substringBefore('-').equals(phoneLang, true) }.map { Offer(it.id, it.description, it.version, 0, r) } }
                        catch (e: Exception) { emptyList() }
                    }
                }.distinctBy { it.id }.filter { !store.isInstalled(it.id) }
                found = list
                if (list.isEmpty()) errors = listOf("No modules found in $langName (or the repositories could not be reached).")
            } finally { looking = false }
        }
    }

    fun download() {
        val todo = picked
        scope.launch {
            errors = emptyList()
            val bad = ArrayList<String>()
            for ((n, o) in todo.withIndex()) {
                busy = "Downloading ${o.title} (${n + 1} of ${todo.size})…"
                try {
                    val err = withContext(Dispatchers.IO) {
                        val zip = RepoClient.download(o.repo, o.id) { got, all ->
                            busy = "Downloading ${o.title} (${n + 1} of ${todo.size})… " + (if (all > 0) "${got * 100 / all}%" else "${got / 1024} KB")
                        }
                        store.importPackage(zip, o.id + ".zip")
                    }
                    if (err != null) bad.add("${o.title}: $err") else checked[o.id] = false
                } catch (e: Exception) { bad.add("${o.title}: ${e.message}") }
            }
            busy = null
            onInstalled()
            if (bad.isEmpty()) onDone() else errors = bad + "Tap Download to try the unfinished ones again, or Skip."
        }
    }

    FullScreen(onDone) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().padding(16.dp)) {
                Text("Welcome to mkbible", fontSize = 22.sp)
                Text("The World English Bible is included and works without a network. You can add more versions now, or " +
                    "any time from the module list. Nothing is downloaded unless you choose it here.",
                    Modifier.padding(top = 8.dp, bottom = 8.dp), fontSize = 15.sp)
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                    if (!english) {
                        OutlinedButton({ lookForLanguage() }, enabled = !looking && busy == null && found.isEmpty(), modifier = Modifier.fillMaxWidth()) {
                            Text(if (looking) "Looking…" else "Find Bibles in $langName")
                        }
                    }
                    for (o in offers) {
                        Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.Top) {
                            Checkbox(checked[o.id] == true, { checked[o.id] = it }, enabled = busy == null)
                            Column(Modifier.weight(1f).padding(top = 12.dp)) {
                                Text(o.title, fontSize = 16.sp)
                                if (o.note.isNotBlank()) Text(o.note, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                if (o.size > 0) Text(sizeText(o.size), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                        HorizontalDivider()
                    }
                    if (offers.isEmpty()) Text("Everything on this list is already installed.", Modifier.padding(vertical = 8.dp))
                    for (e in errors) Text(e, Modifier.padding(top = 8.dp), color = MaterialTheme.colorScheme.error, fontSize = 14.sp)
                }
                busy?.let { Text(it, Modifier.padding(top = 8.dp), fontSize = 14.sp) }
                if (busy == null && picked.isNotEmpty() && metered) Text("You are on a metered connection (mobile data).", Modifier.padding(top = 8.dp), fontSize = 13.sp)
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    val all = offers.isNotEmpty() && picked.size == offers.size
                    OutlinedButton({ offers.forEach { checked[it.id] = !all } }, enabled = busy == null && offers.isNotEmpty()) { Text(if (all) "Select none" else "Select all") }
                    Button({ download() }, enabled = busy == null && picked.isNotEmpty(), modifier = Modifier.weight(1f)) {
                        Text("Download (${picked.size}${if (total > 0) ", " + sizeText(total) else ""})", maxLines = 1)
                    }
                }
                TextButton(onDone, enabled = busy == null) { Text("Skip") }
            }
        }
    }
}
