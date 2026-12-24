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

/** All the bookmarks, highlights and notes, in the order of the Bible: tap one to go there; export and import them as a text file. */
@Composable
fun AidsScreen(aids: AidsStore, bible: Bible, dark: Boolean, syncOn: Boolean, onClose: () -> Unit, onGo: (Int, Int, Int) -> Unit) {
    val context = LocalContext.current
    var filter by remember { mutableIntStateOf(0) }            // 0 all, 1 bookmarks, 2 highlights, 3 notes
    var tagFilter by remember { mutableStateOf<String?>(null) }
    var colorFilter by remember { mutableIntStateOf(0) }       // 0 any colour, 1..5 one colour of highlight
    var query by remember { mutableStateOf("") }
    var tagging by remember { mutableStateOf<Aid?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var confirm by remember { mutableStateOf<Aid?>(null) }
    val tick = aids.version
    val order = remember(bible) { bible.books.associate { it.osis to it.number } }

    val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/plain")) { uri ->
        if (uri != null) message = try {
            context.contentResolver.openOutputStream(uri)?.use { it.write(aids.exportText().toByteArray(Charsets.UTF_8)) }
            "Exported ${aids.all().size} verses"
        } catch (e: Exception) { "Export failed: ${e.message}" }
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
                            leadingIcon = { Box(Modifier.size(12.dp).clip(CircleShape).background(highlightColor(c, dark))) })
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
                                    if (a.color > 0) Box(Modifier.size(14.dp).clip(CircleShape).background(highlightColor(a.color, dark)))
                                }
                                if (bk != null)
                                    Text(bible.verseText(bk.number, a.chapter, a.verse), fontSize = 14.sp, maxLines = 2,
                                        modifier = if (a.color > 0) Modifier.background(highlightColor(a.color, dark)) else Modifier)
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
