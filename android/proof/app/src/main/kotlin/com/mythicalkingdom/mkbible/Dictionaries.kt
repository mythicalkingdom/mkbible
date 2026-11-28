package com.mythicalkingdom.mkbible

import android.content.SharedPreferences
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The installed dictionaries: tap one to browse it; the (i) button shows its details and removes it. */
@Composable
fun DictionariesScreen(store: ModuleStore, prefs: SharedPreferences, onClose: () -> Unit, onChanged: () -> Unit) {
    var list by remember { mutableStateOf(store.listDictionaries()) }
    var open by remember { mutableStateOf<ModInfo?>(null) }
    var info by remember { mutableStateOf<ModInfo?>(null) }
    var downloading by remember { mutableStateOf(false) }
    FullScreen(onClose) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().padding(16.dp)) {
                Text("Dictionaries", fontSize = 20.sp, modifier = Modifier.padding(bottom = 4.dp))
                LazyColumn(Modifier.weight(1f)) {
                    items(list) { m ->
                        Row(Modifier.fillMaxWidth().clickable { open = m }, verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f).padding(vertical = 10.dp)) {
                                Text(m.label, fontSize = 18.sp)
                                Text(m.description, fontSize = 14.sp, maxLines = 2)
                            }
                            TextButton({ info = m }, contentPadding = PaddingValues(horizontal = 8.dp)) {
                                Text("ⓘ", fontSize = 22.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                        HorizontalDivider()
                    }
                    if (list.isEmpty()) item { Text("No dictionary is installed yet.", Modifier.padding(vertical = 12.dp)) }
                }
                Button({ downloading = true }, Modifier.fillMaxWidth().padding(top = 8.dp)) { Text("Download dictionaries…") }
                TextButton(onClose) { Text("Close") }
            }
        }
    }
    open?.let { DictionaryViewer(it) { open = null } }
    info?.let { m ->
        ModuleInfoDialog(m, null, store.sizeOf(m), store.terms(m), { info = null }) {
            info = null; store.remove(m); list = store.listDictionaries(); onChanged()
        }
    }
    if (downloading) DownloadScreen(store, prefs, { downloading = false; list = store.listDictionaries() }, KIND_DICTIONARY) { list = store.listDictionaries(); onChanged() }
}

/** One dictionary: its keys in a list (type the start of a word to jump there), a text search, and each entry full screen. */
@Composable
fun DictionaryViewer(m: ModInfo, onClose: () -> Unit) {
    val handle = remember(m) { Native.dictOpen(m.conf) }
    DisposableEffect(m) { onDispose { if (handle != 0L) Native.dictClose(handle) } }
    val count = remember(handle) { if (handle == 0L) 0 else Native.dictCount(handle) }
    var query by remember { mutableStateOf("") }
    var results by remember { mutableStateOf<List<Pair<Int, String>>?>(null) }
    var searching by remember { mutableStateOf(false) }
    var entry by remember { mutableStateOf<Pair<String, String>?>(null) }
    val listState = rememberLazyListState()
    val scope = rememberCoroutineScope()

    fun show(i: Int) { entry = Native.dictKeyAt(handle, i) to Native.dictTextAt(handle, i) }
    fun go() {
        val q = query.trim()
        if (q.isEmpty()) return
        results = null
        val i = Native.dictSeek(handle, q)
        if (i > 0) scope.launch { listState.scrollToItem(i - 1) }
    }
    fun searchText() {
        val q = query.trim()
        if (q.isEmpty()) return
        scope.launch {
            searching = true
            results = withContext(Dispatchers.Default) {
                Native.dictSearch(handle, q, 2, 300).lines().filter { it.isNotBlank() }.map { val f = it.split('\t'); f[0].toInt() to f.getOrElse(1) { "" } }
            }
            searching = false
        }
    }

    FullScreen(onClose) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().imePadding().padding(16.dp)) {
                Text(m.label, fontSize = 20.sp)
                Text("$count entries", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().padding(top = 8.dp), label = { Text("Word") }, singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go), keyboardActions = KeyboardActions(onGo = { go() }))
                Row(Modifier.padding(vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton({ go() }, enabled = query.isNotBlank()) { Text("Go to word") }
                    OutlinedButton({ searchText() }, enabled = query.isNotBlank() && !searching) { Text(if (searching) "Searching…" else "Search text") }
                }
                val r = results
                if (r != null) {
                    Text("${r.size}${if (r.size >= 300) "+" else ""} entries", fontSize = 13.sp)
                    LazyColumn(Modifier.weight(1f)) {
                        items(r) { (i, k) -> Text(k, Modifier.fillMaxWidth().clickable { show(i) }.padding(vertical = 12.dp), fontSize = 17.sp); HorizontalDivider() }
                    }
                    TextButton({ results = null }) { Text("Back to the list") }
                } else {
                    LazyColumn(Modifier.weight(1f), state = listState) {
                        items(count) { n ->
                            val key = remember(n) { Native.dictKeyAt(handle, n + 1) }
                            Text(key, Modifier.fillMaxWidth().clickable { show(n + 1) }.padding(vertical = 12.dp), fontSize = 17.sp)
                            HorizontalDivider()
                        }
                    }
                }
                TextButton(onClose) { Text("Close") }
            }
        }
    }
    entry?.let { (k, t) ->
        FullScreen({ entry = null }) {
            Surface(Modifier.fillMaxSize()) {
                Column(Modifier.systemBarsPadding().padding(16.dp)) {
                    Text(k, fontSize = 20.sp)
                    SelectionContainer(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(top = 8.dp)) { Text(t, fontSize = 16.sp, lineHeight = 24.sp) }
                    TextButton({ entry = null }) { Text("Close") }
                }
            }
        }
    }
}
