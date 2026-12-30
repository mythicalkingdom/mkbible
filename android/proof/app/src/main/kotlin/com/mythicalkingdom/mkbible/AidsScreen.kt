package com.mythicalkingdom.mkbible

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import android.content.Intent
import java.io.File
import java.util.Locale

/** All the bookmarks, highlights and notes, in the order of the Bible: tap one to go there; export and import them as a text file. */
@Composable
fun AidsScreen(aids: AidsStore, bible: Bible, dark: Boolean, eink: Boolean, syncOn: Boolean, onClose: () -> Unit, onGo: (Int, Int, Int) -> Unit) {
    val context = LocalContext.current
    var filter by remember { mutableIntStateOf(0) }            // 0 all, 1 bookmarks, 2 highlights, 3 notes
    var tagFilter by remember { mutableStateOf<String?>(null) }
    var colorFilter by remember { mutableIntStateOf(0) }       // 0 any colour, 1..5 one colour of highlight
    var query by remember { mutableStateOf("") }
    var tagging by remember { mutableStateOf<Aid?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var confirm by remember { mutableStateOf<Aid?>(null) }
    val tick = aids.version
    var handoutOpen by remember { mutableStateOf(false) }
    var handoutFile by remember { mutableStateOf<Pair<File, Boolean>?>(null) }      // the file made, and whether it is a PDF
    val prefs = remember { context.getSharedPreferences("mkbible", android.content.Context.MODE_PRIVATE) }
    val order = remember(bible) { bible.books.associate { it.osis to it.number } }

    val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/plain")) { uri ->
        if (uri != null) message = try {
            context.contentResolver.openOutputStream(uri)?.use { it.write(aids.exportText().toByteArray(Charsets.UTF_8)) }
            "Exported ${aids.all().size} verses"
        } catch (e: Exception) { "Export failed: ${e.message}" }
    }
    val saver = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri ->
        val f = handoutFile?.first
        if (uri != null && f != null) message = try {
            context.contentResolver.openOutputStream(uri)?.use { o -> f.inputStream().use { it.copyTo(o) } }
            "Saved"
        } catch (e: Exception) { "Saving failed: ${e.message}" }
    }
    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) message = try {
            val t = context.contentResolver.openInputStream(uri)?.use { String(it.readBytes(), Charsets.UTF_8) } ?: ""
            if (!t.startsWith("mkbible-aids")) "That is not a mkbible bookmarks and notes file."
            else "Imported ${aids.importText(t)} verses"
        } catch (e: Exception) { "Import failed: ${e.message}" }
    }

    val tagCounts = remember(tick) { aids.tagCounts() }
    if (tagFilter != null && tagCounts.none { it.first.equals(tagFilter, true) }) tagFilter = null
    val colorNames = listOf("Yellow", "Green", "Blue", "Pink", "Orange")
    val colorsUsed = remember(tick) { aids.all().map { it.color }.filter { it > 0 }.toSortedSet() }
    if (colorFilter != 0 && colorFilter !in colorsUsed) colorFilter = 0
    val list = remember(tick, filter, tagFilter, colorFilter, query, order) {
        aids.all().filter {
            when (filter) { 1 -> it.bookmark > 0; 2 -> it.color > 0; 3 -> it.noteText.isNotEmpty(); else -> true }
        }.filter { colorFilter == 0 || it.color == colorFilter }.filter { tagFilter == null || it.hasTag(tagFilter!!) }.filter {
            query.isBlank() || (it.noteText + " " + it.tags + " " + (bible.books.firstOrNull { b -> b.osis == it.osis }?.name ?: it.osis) + " " + it.chapter + ":" + it.verse).contains(query.trim(), true)
        }.sortedWith(compareBy({ order[it.osis] ?: 999 }, { it.chapter }, { it.verse }))
    }

    FullScreen(onClose) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().padding(16.dp)) {
                Text("Bookmarks and notes", fontSize = 20.sp)
                Row(Modifier.fillMaxWidth().padding(top = 8.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("All", "Bookmarks", "Highlights", "Notes").forEachIndexed { i, n ->
                        FilterChip(filter == i, { filter = i }, { Text(n, maxLines = 1, fontSize = 13.sp) })
                    }
                }
                if (colorsUsed.size > 1) Row(Modifier.fillMaxWidth().padding(top = 4.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (c in colorsUsed)
                        FilterChip(colorFilter == c, { colorFilter = if (colorFilter == c) 0 else c },
                            { Text(colorNames[c - 1], maxLines = 1, fontSize = 13.sp) },
                            leadingIcon = { Box(Modifier.size(12.dp).clip(CircleShape).background(highlightColor(c, dark, eink))) })
                }
                if (tagCounts.isNotEmpty()) Row(Modifier.fillMaxWidth().padding(top = 4.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for ((t, n) in tagCounts)
                        FilterChip(tagFilter?.equals(t, true) == true, { tagFilter = if (tagFilter?.equals(t, true) == true) null else t }, { Text("#$t ($n)", maxLines = 1, fontSize = 13.sp) })
                }
                OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().padding(top = 4.dp), singleLine = true,
                    placeholder = { Text("Search the references, notes and tags", fontSize = 14.sp) })
                LazyColumn(Modifier.weight(1f).padding(top = 4.dp)) {
                    items(list) { a ->
                        val bk = bible.books.firstOrNull { it.osis == a.osis }
                        Row(Modifier.fillMaxWidth().clickable(enabled = bk != null) { onGo(bk!!.number, a.chapter, a.verse) }.padding(vertical = 8.dp),
                            verticalAlignment = Alignment.Top) {
                            Column(Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text("${bk?.name ?: a.osis} ${a.chapter}:${a.verse}", fontSize = 15.sp, color = MaterialTheme.colorScheme.primary)
                                    if (a.bookmark > 0) Text("★", fontSize = 14.sp)
                                    if (a.color > 0) Box(Modifier.size(14.dp).clip(CircleShape).background(highlightColor(a.color, dark, eink)))
                                }
                                if (bk != null)
                                    Text(bible.verseText(bk.number, a.chapter, a.verse), fontSize = 14.sp, maxLines = 2,
                                        modifier = if (a.color > 0) Modifier.background(highlightColor(a.color, dark, eink)) else Modifier)
                                if (a.noteText.isNotEmpty()) Text("✎ " + a.noteText, fontSize = 14.sp, modifier = Modifier.padding(top = 2.dp))
                                if (a.tags.isNotEmpty()) Text(a.tagList.joinToString(" ") { "#$it" }, fontSize = 13.sp, color = MaterialTheme.colorScheme.secondary, modifier = Modifier.padding(top = 2.dp))
                            }
                            TextButton({ tagging = a }, contentPadding = PaddingValues(horizontal = 8.dp)) { Text("#") }
                            TextButton({ confirm = a }, contentPadding = PaddingValues(horizontal = 8.dp)) { Text("✕") }
                        }
                        HorizontalDivider()
                    }
                    if (list.isEmpty()) item {
                        Text(if (aids.all().isEmpty()) "Nothing yet. Tap a verse number to bookmark, highlight or add a note." else "Nothing in this list.",
                            Modifier.padding(vertical = 16.dp))
                    }
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton({ exporter.launch("mkbible-notes.txt") }, Modifier.weight(1f), enabled = aids.all().isNotEmpty()) { Text("Export…") }
                    OutlinedButton({ importer.launch(arrayOf("*/*")) }, Modifier.weight(1f)) { Text("Import…") }
                }
                OutlinedButton({ handoutOpen = true }, Modifier.fillMaxWidth(), enabled = list.isNotEmpty()) { Text("Handout (PDF or Markdown)…") }
                TextButton(onClose) { Text("Close") }
            }
        }
    }
    tagging?.let { a ->
        TagsDialog(aids, "${bible.books.firstOrNull { it.osis == a.osis }?.name ?: a.osis} ${a.chapter}:${a.verse}", a.osis, a.chapter, a.verse) { tagging = null }
    }
    confirm?.let { a ->
        AlertDialog(onDismissRequest = { confirm = null },
            confirmButton = { TextButton({ aids.remove(a, true); confirm = null }) { Text(if (syncOn) "Remove on all devices" else "Remove", color = MaterialTheme.colorScheme.error) } },
            dismissButton = {
                Row {
                    if (syncOn) TextButton({ aids.remove(a, false); confirm = null }) { Text("Here only") }
                    TextButton({ confirm = null }) { Text("Keep") }
                }
            },
            text = { Text("Remove the bookmark, highlight, note and tags on ${bible.books.firstOrNull { it.osis == a.osis }?.name ?: a.osis} ${a.chapter}:${a.verse}?" +
                if (syncOn) "\n\nSyncing is on: remove it on all your devices, or only on this one (the others keep it)." else "") })
    }
    if (handoutOpen) {
        var title by remember { mutableStateOf("Bookmarks and notes" + (tagFilter?.let { ": #$it" } ?: "")) }
        var withText by remember { mutableStateOf(prefs.getBoolean("handoutText", true)) }
        var pdf by remember { mutableStateOf(prefs.getBoolean("handoutPdf", true)) }
        var letter by remember { mutableStateOf(prefs.getBoolean("handoutLetter", Locale.getDefault().country in listOf("US", "CA", "MX"))) }
        AlertDialog(onDismissRequest = { handoutOpen = false },
            title = { Text("Handout of ${list.size} verses", fontSize = 18.sp) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    Text("The verses in the list, with their notes and tags, in the order of the Bible. Limit the list first (a tag, a colour, a word).", fontSize = 13.sp)
                    OutlinedTextField(title, { title = it }, Modifier.fillMaxWidth().padding(top = 8.dp), label = { Text("Heading") }, singleLine = true)
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
                        Checkbox(withText, { withText = it }); Text("The words of each verse (${bible.name})", fontSize = 14.sp)
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        FilterChip(pdf, { pdf = true }, { Text("PDF") })
                        FilterChip(!pdf, { pdf = false }, { Text("Markdown") })
                    }
                    if (pdf) Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 4.dp)) {
                        FilterChip(!letter, { letter = false }, { Text("A4") })
                        FilterChip(letter, { letter = true }, { Text("US Letter") })
                    }
                }
            },
            confirmButton = { TextButton({
                prefs.edit().putBoolean("handoutText", withText).putBoolean("handoutPdf", pdf).putBoolean("handoutLetter", letter).apply()
                fun esc(s: String) = s.replace("\\", "\\\\").replace("\t", "\\t").replace("\r", "").replace("\n", "\\n")
                val data = list.joinToString("\n") { "${it.osis}\t${it.chapter}\t${it.verse}\t${if (it.bookmark > 0) 1 else 0}\t${it.color}\t${esc(it.tags)}\t${esc(it.noteText)}" }
                val dir = File(context.cacheDir, "handouts").also { it.mkdirs() }
                dir.listFiles()?.forEach { it.delete() }
                val name = title.trim().replace(Regex("[^\\p{L}\\p{N} _-]"), "-").ifBlank { "mkbible-notes" } + if (pdf) ".pdf" else ".md"
                val f = File(dir, name)
                val err = try { Native.handout(bible.handle, data, title.trim(), bible.name, withText, pdf, letter, f.absolutePath) } catch (e: Throwable) { "!" + e.message }
                handoutOpen = false
                if (err.startsWith("!")) message = "The handout could not be made: ${err.drop(1)}" else handoutFile = f to pdf
            }) { Text("Make it") } },
            dismissButton = { TextButton({ handoutOpen = false }) { Text("Cancel") } })
    }
    handoutFile?.let { (f, isPdf) ->
        AlertDialog(onDismissRequest = { handoutFile = null },
            title = { Text("Handout ready", fontSize = 18.sp) },
            text = { Text(f.name + "  (${f.length() / 1024 + 1} KB)", fontSize = 15.sp) },
            confirmButton = { TextButton({
                val uri = FileProvider.getUriForFile(context, context.packageName + ".files", f)
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = if (isPdf) "application/pdf" else "text/markdown"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                context.startActivity(Intent.createChooser(send, "Share the handout"))
            }) { Text("Share…") } },
            dismissButton = { Row {
                TextButton({ saver.launch(f.name) }) { Text("Save…") }
                TextButton({ handoutFile = null }) { Text("Close") }
            } })
    }
    message?.let { m ->
        AlertDialog(onDismissRequest = { message = null }, confirmButton = { TextButton({ message = null }) { Text("OK") } }, text = { Text(m) })
    }
}

/** Edit the tags of a verse: words separated by commas, with the tags already in use to tap. */
@Composable
fun TagsDialog(aids: AidsStore, title: String, osis: String, chapter: Int, verse: Int, onClose: () -> Unit) {
    var text by remember { mutableStateOf(aids.get(osis, chapter, verse)?.tags ?: "") }
    val known = remember { aids.tagCounts() }
    AlertDialog(onDismissRequest = onClose,
        title = { Text("Tags, $title", fontSize = 18.sp) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), label = { Text("Tags, separated by commas") }, singleLine = true)
                if (known.isNotEmpty()) {
                    Text("In use (tap to add)", Modifier.padding(top = 8.dp), fontSize = 13.sp)
                    @OptIn(ExperimentalLayoutApi::class)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        for ((t, n) in known) AssistChip({ text = cleanTags("$text, $t") }, { Text("#$t ($n)", fontSize = 13.sp) })
                    }
                }
            }
        },
        confirmButton = { TextButton({ aids.setTags(osis, chapter, verse, text); onClose() }) { Text("Save") } },
        dismissButton = { TextButton(onClose) { Text("Cancel") } })
}
