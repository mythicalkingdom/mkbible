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
fun AidsScreen(aids: AidsStore, bible: Bible, dark: Boolean, onClose: () -> Unit, onGo: (Int, Int, Int) -> Unit) {
    val context = LocalContext.current
    var filter by remember { mutableIntStateOf(0) }            // 0 all, 1 bookmarks, 2 highlights, 3 notes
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

    val list = remember(tick, filter, order) {
        aids.all().filter {
            when (filter) { 1 -> it.bookmark > 0; 2 -> it.color > 0; 3 -> it.noteText.isNotEmpty(); else -> true }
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
                            }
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
    confirm?.let { a ->
        AlertDialog(onDismissRequest = { confirm = null },
            confirmButton = { TextButton({ aids.remove(a); confirm = null }) { Text("Remove", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton({ confirm = null }) { Text("Keep") } },
            text = { Text("Remove the bookmark, highlight and note on ${bible.books.firstOrNull { it.osis == a.osis }?.name ?: a.osis} ${a.chapter}:${a.verse}?") })
    }
    message?.let { m ->
        AlertDialog(onDismissRequest = { message = null }, confirmButton = { TextButton({ message = null }) { Text("OK") } }, text = { Text(m) })
    }
}
