package com.mythicalkingdom.mkbible

import android.content.SharedPreferences
import android.os.Bundle
import android.widget.Toast
import androidx.compose.ui.text.AnnotatedString
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Search
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.horizontalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateListOf
import kotlinx.coroutines.launch
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File

@OptIn(ExperimentalMaterial3Api::class)
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // the USFM / USX zip readers unpack into the temp folder, which Android does not provide by itself
        android.system.Os.setenv("TMPDIR", cacheDir.absolutePath, true)
        android.system.Os.setenv("TMP", cacheDir.absolutePath, true)
        android.system.Os.setenv("XDG_CACHE_HOME", cacheDir.absolutePath, true)      // the plain text of the Bibles for searching (mkbibcache)
        val root = File(filesDir, "sword")
        val prefs = getSharedPreferences("mkbible", MODE_PRIVATE)
        // a brand new install gets the first-run download screen (decided once: an update never shows it)
        if (!prefs.contains("tabs") && !prefs.contains("firstRunDone")) prefs.edit().putBoolean("firstRunPending", true).apply()
        // the bundled module is copied once, so removing it later sticks
        if (!prefs.getBoolean("assetsCopied", false)) {
            if (assets.list("")?.contains("sword") == true) copyAssets("sword", root)
            prefs.edit().putBoolean("assetsCopied", true).apply()
        }
        val store = ModuleStore(root)
        setContent {
            var look by remember { mutableStateOf(loadLook(prefs)) }
            val dark = !look.eink && (look.theme == 2 || (look.theme == 0 && isSystemInDarkTheme()))
            val view = LocalView.current
            SideEffect {
                androidx.core.view.WindowCompat.getInsetsController(window, view).isAppearanceLightStatusBars = !dark
            }
            MaterialTheme(colorScheme = if (look.eink) EInkColors else if (dark) darkColorScheme() else lightColorScheme()) {
                // on e-ink a press shows nothing until the action happens: no ripple
                androidx.compose.runtime.CompositionLocalProvider(
                    androidx.compose.material3.LocalRippleConfiguration provides (if (look.eink) null else androidx.compose.material3.RippleConfiguration())) {
                    Surface(Modifier.fillMaxSize()) {
                        Reader(store, prefs, look, dark) { look = it; saveLook(prefs, it) }
                    }
                }
            }
        }
    }

    /** Set by the reader while the e-ink mode is on and the text is what is shown: turns a page (true = forward). */
    var pageKeys: ((Boolean) -> Unit)? = null

    override fun onKeyDown(keyCode: Int, event: android.view.KeyEvent): Boolean {
        val h = pageKeys
        if (h != null) when (keyCode) {
            android.view.KeyEvent.KEYCODE_VOLUME_DOWN, android.view.KeyEvent.KEYCODE_PAGE_DOWN -> { if (event.repeatCount == 0) h(true); return true }
            android.view.KeyEvent.KEYCODE_VOLUME_UP, android.view.KeyEvent.KEYCODE_PAGE_UP -> { if (event.repeatCount == 0) h(false); return true }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: android.view.KeyEvent): Boolean {
        if (pageKeys != null && (keyCode == android.view.KeyEvent.KEYCODE_VOLUME_DOWN || keyCode == android.view.KeyEvent.KEYCODE_VOLUME_UP ||
                keyCode == android.view.KeyEvent.KEYCODE_PAGE_DOWN || keyCode == android.view.KeyEvent.KEYCODE_PAGE_UP)) return true
        return super.onKeyUp(keyCode, event)
    }

    private fun copyAssets(path: String, dest: File) {
        val kids = assets.list(path) ?: return
        if (kids.isEmpty()) {
            if (!dest.exists()) {
                dest.parentFile?.mkdirs()
                assets.open(path).use { i -> dest.outputStream().use { o -> i.copyTo(o) } }
            }
        } else {
            dest.mkdirs()
            for (k in kids) copyAssets("$path/$k", File(dest, k))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Reader(store: ModuleStore, prefs: SharedPreferences, look: Look, dark: Boolean, onLook: (Look) -> Unit) {
    val context = LocalContext.current
    var mods by remember { mutableStateOf(store.list()) }
    var comms by remember { mutableStateOf(store.listCommentaries()) }
    var dictionaries by remember { mutableStateOf(false) }          // the dictionary pages are open
    val tabs = remember { mutableStateListOf<Tab>().also { it.addAll(loadTabs(prefs)) } }
    var active by remember { mutableIntStateOf(prefs.getInt("tabActive", 0).coerceIn(0, tabs.size - 1)) }
    val closedTabs = remember { ArrayList<Tab>() }
    val bibles = remember { HashMap<String, Bible>() }     // opened modules, shared by all tabs
    var curBible by remember { mutableStateOf<Bible?>(null) }
    var curModule by remember { mutableStateOf("") }
    var fallback by remember { mutableStateOf(prefs.getString("searchFallback", "KJV") ?: "KJV") }     // the module name, "none" = no fallback
    var message by remember { mutableStateOf<String?>(null) }
    var book by remember { mutableIntStateOf(tabs[active].book) }
    var chap by remember { mutableIntStateOf(tabs[active].chap) }
    var modPicker by remember { mutableStateOf(false) }
    var showFoot by remember { mutableStateOf(prefs.getBoolean("foot", true)) }
    var showXref by remember { mutableStateOf(prefs.getBoolean("xref", true)) }
    var viewMenu by remember { mutableStateOf(false) }
    var openNote by remember { mutableStateOf<NoteItem?>(null) }
    var downloading by remember { mutableStateOf(false) }
    var settings by remember { mutableStateOf(false) }
    var parallelPick by remember { mutableStateOf(false) }
    var parallel by remember { mutableStateOf(prefs.getString("parallel", "")!!.split(';').filter { it.isNotBlank() }) }   // the other versions shown under each verse
    var pinned by remember { mutableStateOf(loadNames(prefs, "pinned")) }
    var recent by remember { mutableStateOf(loadNames(prefs, "recent")) }
    var about by remember { mutableStateOf(false) }
    var firstRun by remember { mutableStateOf(prefs.getBoolean("firstRunPending", false)) }
    var infoFor by remember { mutableStateOf<ModInfo?>(null) }
    val aids = remember { AidsStore(File(context.filesDir, "readingaids.txt")) }
    var noteFor by remember { mutableIntStateOf(0) }                 // verse whose note is being edited, 0 = none
    var aidsScreen by remember { mutableStateOf(false) }
    var plansScreen by remember { mutableStateOf((context as? android.app.Activity)?.intent?.getBooleanExtra("plans", false) == true) }
    var votdOpen by remember { mutableStateOf((context as? android.app.Activity)?.intent?.getBooleanExtra("votd", false) == true) }
    var tagFor by remember { mutableIntStateOf(0) }                                   // the verse whose tags are being edited, 0 = none
    var commentFor by remember { mutableStateOf<Pair<ModInfo, Int>?>(null) }      // a commentary and the verse it is read for
    var xrefVerse by remember { mutableIntStateOf(0) }          // the verse whose cross references are shown, 0 = none
    var compareVerse by remember { mutableIntStateOf(0) }       // the verse shown in every version, 0 = none
    val planState = remember { PlanState(prefs) }
    val syncStore = remember { SyncStore(context, prefs) }
    var syncOpen by remember { mutableStateOf(false) }
    var syncText by remember { mutableStateOf(syncStore.last) }
    var syncBusy by remember { mutableStateOf(false) }
    var syncOn by remember { mutableStateOf(syncStore.on) }
    val syncScope = androidx.compose.runtime.rememberCoroutineScope()
    fun runSync() {
        if (!syncStore.on || syncBusy) return
        syncBusy = true
        syncScope.launch { syncText = syncStore.syncNow(aids, planState); syncBusy = false }
    }
    // sync when the app comes back to the front, and a moment after the aids are changed
    val lifecycleOwner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    androidx.compose.runtime.DisposableEffect(lifecycleOwner) {
        val obs = androidx.lifecycle.LifecycleEventObserver { _, e -> if (e == androidx.lifecycle.Lifecycle.Event.ON_RESUME) runSync() }
        lifecycleOwner.lifecycle.addObserver(obs)
        onDispose { lifecycleOwner.lifecycle.removeObserver(obs) }
    }
    LaunchedEffect(aids.version, syncOn) { if (syncOn) { kotlinx.coroutines.delay(1500); runSync() } }
    val pickSyncFolder = rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.OpenDocumentTree()) { uri ->
        if (uri != null) { syncStore.choose(uri); syncOn = true; syncText = ""; runSync() }
    }
    var verseMenu by remember { mutableIntStateOf(0) }               // verse whose number was tapped, 0 = none
    val lexicons = remember { Lexicons(store, prefs) }
    var strongOn by remember { mutableStateOf(prefs.getBoolean("strong", true)) }
    var openStrong by remember { mutableStateOf<Pair<String, String>?>(null) }
    var targetVerse by remember { mutableIntStateOf(if (tabs[active].scroll > 0) tabs[active].scroll else 0) }   // verse to scroll to once laid out, -1 the top
    var hitList by remember { mutableStateOf<List<Hit>>(emptyList()) }     // the hits of the last search, to step through
    var hitIndex by remember { mutableIntStateOf(0) }
    var hitFlags by remember { mutableIntStateOf(0) }
    var hitTerm by remember { mutableStateOf("") }                           // what to highlight in the text
    // the verse at the top of the screen (0 = the very top): remembered per tab and between runs, survives a change of text size
    var topVerse by remember { mutableIntStateOf(tabs[active].scroll) }
    var layout by remember { mutableStateOf<androidx.compose.ui.text.TextLayoutResult?>(null) }
    var viewH by remember { mutableIntStateOf(0) }                    // the height of the page, for turning pages
    var picking by remember { mutableStateOf(false) }
    var searching by remember { mutableStateOf(false) }
    var searchStart by remember { mutableStateOf("") }      // a search to run when the search screen opens (a Strong's number)
    val scroll = rememberScrollState()
    val tabBarState = androidx.compose.foundation.lazy.rememberLazyListState()
    val clipboard = androidx.compose.ui.platform.LocalClipboardManager.current

    fun bibleFor(id: String): Bible? {
        bibles[id]?.let { return it }
        val m = mods.firstOrNull { it.name == id } ?: comms.firstOrNull { it.name == id } ?: return null
        val h = Native.open(m.conf)
        if (h == 0L) return null
        return Bible(h, m.label, m.kind == KIND_COMMENTARY).also { bibles[id] = it }
    }
    // the module of a tab if it is still installed, otherwise the first one
    fun resolve(id: String): String? = if (mods.any { it.name == id } || comms.any { it.name == id }) id else mods.firstOrNull()?.name

    fun openModule(m: ModInfo) {
        val nb = bibleFor(m.name)
        if (nb == null) { message = "Cannot open ${m.label}"; return }
        if (book > nb.books.size) { book = 1; chap = 1 }
        curBible = nb
        curModule = m.name
    }
    if (curBible == null) {
        val id = resolve(tabs[active].module)
        val nb = id?.let { bibleFor(it) }
        if (nb != null && id != null) { curBible = nb; curModule = id; if (book > nb.books.size) { book = 1; chap = 1 } }
    }

    fun saveActive() {
        if (active in tabs.indices && curModule.isNotEmpty()) tabs[active] = Tab(curModule, book, chap, topVerse)
    }
    fun loadTab(t: Tab, verse: Int = 0) {
        val id = resolve(t.module) ?: return
        val nb = bibleFor(id) ?: return
        curBible = nb; curModule = id
        book = t.book.coerceIn(1, nb.books.size); chap = t.chap
        targetVerse = if (verse > 0) verse else if (t.scroll > 0) t.scroll else -1
        topVerse = if (verse > 0) verse else t.scroll
    }
    fun activate(i: Int) { saveActive(); active = i; loadTab(tabs[i]) }
    fun newTab(bk: Int, ch: Int, v: Int = 0, module: String = curModule) {
        saveActive()
        tabs.add(Tab(module, bk, ch, 0)); active = tabs.size - 1
        loadTab(tabs[active], v)
    }
    // the same verse in another module, in a new tab (book numbers differ between modules: match by the OSIS book id)
    fun openVerseIn(m: ModInfo, bk: Book, ch: Int, v: Int) {
        val nb = bibleFor(m.name)
        val target = nb?.books?.firstOrNull { bk.osis.isNotEmpty() && it.osis.equals(bk.osis, true) }
        if (target == null) { message = "${bk.name} is not in ${m.label}"; return }
        if (ch > target.chapters) { message = "${bk.name} $ch is not in ${m.label}"; return }
        newTab(target.number, ch, v, m.name)
    }
    fun removeModule(m: ModInfo) {
        bibles.remove(m.name)?.let { Native.close(it.handle) }
        store.remove(m)
        mods = store.list(); comms = store.listCommentaries()
        if (curModule == m.name) {
            val next = mods.firstOrNull()
            val nb = next?.let { bibleFor(it.name) }
            if (next != null && nb != null) { curBible = nb; curModule = next.name; if (book > nb.books.size) { book = 1; chap = 1 } }
            else { curBible = null; curModule = "" }
        }
    }
    fun closeTab(i: Int) {
        if (tabs.size <= 1) return
        if (i == active) saveActive()
        closedTabs.add(tabs[i]); if (closedTabs.size > 10) closedTabs.removeAt(0)
        tabs.removeAt(i)
        if (i < active) active--
        else if (i == active) { active = minOf(i, tabs.size - 1); loadTab(tabs[active]) }
    }
    fun moveTab(i: Int, d: Int) {
        val j = i + d
        if (j !in tabs.indices) return
        saveActive()
        val t = tabs[i]; tabs[i] = tabs[j]; tabs[j] = t
        if (active == i) active = j else if (active == j) active = i
    }
    fun reopenTab() {
        if (closedTabs.isEmpty()) return
        saveActive()
        tabs.add(closedTabs.removeAt(closedTabs.size - 1)); active = tabs.size - 1
        loadTab(tabs[active])
    }
    // the tab set is remembered between runs (with the verse at the top of the screen)
    LaunchedEffect(tabs.toList(), active, book, chap, curModule, topVerse) {
        val snapshot = tabs.toMutableList()
        if (active in snapshot.indices && curModule.isNotEmpty()) snapshot[active] = Tab(curModule, book, chap, topVerse)
        saveTabs(prefs, snapshot, active)
        prefs.edit().putString("module", curModule).apply()
    }
    LaunchedEffect(active, tabs.size) {
        if (tabs.size > 1) { val at = active.coerceIn(0, tabs.size - 1); if (look.eink) tabBarState.scrollToItem(at) else tabBarState.animateScrollToItem(at) }
    }

    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            val err = store.importFile(context.contentResolver, uri, displayName(context, uri))
            mods = store.list(); comms = store.listCommentaries()
            message = err ?: "Module imported"
        }
    }
    val importScope = androidx.compose.runtime.rememberCoroutineScope()
    var importing by remember { mutableStateOf(false) }
    val folderImporter = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
        if (uri != null) importScope.launch {
            importing = true
            val err = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { store.importFolder(context, uri) }
            importing = false
            mods = store.list(); comms = store.listCommentaries(); lexicons.reset()
            message = err ?: "Folder imported"
        }
    }
    val bb = curBible
    if (bb == null) {
        Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.Center) {
            Text("No Bible module yet.", fontSize = 20.sp)
            Button({ importer.launch(arrayOf("*/*")) },
                Modifier.padding(top = 16.dp)) { Text("Import a module file…") }
            message?.let { Text(it, Modifier.padding(top = 12.dp)) }
        }
        return
    }
    val bible = bb
    val b = bible.books[book - 1]
    val aidsVersion = aids.version
    val view = remember(bible, book, chap, showFoot, showXref, look, dark, strongOn, hitTerm, hitFlags, aidsVersion, parallel) {
        var src = bible.chapter(book, chap)
        if (parallel.isNotEmpty() && !bible.commentary) {
            val extras = parallel.filter { it != curModule }.mapNotNull { id ->
                val m = mods.firstOrNull { it.name == id } ?: return@mapNotNull null
                val ob = bibleFor(id) ?: return@mapNotNull null
                val k = ob.books.indexOfFirst { it.osis == b.osis } + 1
                m.label.uppercase() to (if (k > 0 && chap <= ob.books[k - 1].chapters) ob.chapter(k, chap) else "")
            }
            if (extras.isNotEmpty()) src = mergeParallel(src, extras)
        }
        val v = renderChapter(src, bible, showFoot, showXref, look, dark, strongOn,
            if (bible.commentary) emptyMap() else aids.chapter(b.osis, chap), if (look.original) { n -> lexicons.original(n) } else { _ -> "" })
        if (hitTerm.isBlank()) v else ChapterView(highlighted(v.text, hitTerm, if (dark) Color(0xFF6B5E00) else Color(0xFFFFF176), hitFlags, look.eink), v.notes, v.verseOffsets)
    }
    LaunchedEffect(book, chap) { scroll.scrollTo(0) }
    // a jump to a verse (or back to the top, -1): once this chapter's text has been laid out, scroll there
    LaunchedEffect(view, layout, targetVerse) {
        val l = layout
        if (targetVerse != 0 && l != null && l.layoutInput.text.text == view.text.text) {
            // a commentary has no entry of its own for every verse: go to the nearest one before it
            val off = if (targetVerse > 0) (view.verseOffsets[targetVerse]
                ?: view.verseOffsets.entries.filter { it.key <= targetVerse }.maxByOrNull { it.key }?.value) else null
            if (off != null) {
                val o = off.coerceAtMost(view.text.length)
                val line = l.getLineForOffset(o)
                scroll.scrollTo(l.getLineTop(line).toInt())
            } else scroll.scrollTo(0)
            targetVerse = 0
        }
    }
    // follow the scrolling: which verse is at the top
    LaunchedEffect(view) {
        androidx.compose.runtime.snapshotFlow { scroll.value }.collect { y ->
            val l = layout
            if (l != null && l.layoutInput.text.text == view.text.text && targetVerse == 0) {
                topVerse = if (y <= 0) 0 else {
                    val off = l.getOffsetForPosition(androidx.compose.ui.geometry.Offset(0f, y.toFloat()))
                    view.verseOffsets.entries.filter { it.value <= off }.maxByOrNull { it.value }?.key ?: 0
                }
            }
        }
    }
    fun tabTitle(i: Int): String {
        val t = if (i == active) Tab(curModule, book, chap) else tabs[i]
        val label = (mods + comms).firstOrNull { it.name == t.module }?.label ?: t.module
        val ab = bibleFor(t.module)?.books?.getOrNull(t.book - 1)?.abbrev ?: "?"
        return "$label $ab ${t.chap}"
    }

    fun go(bk: Int, ch: Int, v: Int = 0) { book = bk; chap = ch; targetVerse = v; topVerse = v }
    fun pickHit(list: List<Hit>, i: Int, term: String, flags: Int, inNewTab: Boolean) {
        hitFlags = flags; hitList = list; hitIndex = i; hitTerm = term
        val h = list[i]
        if (inNewTab) newTab(h.book, h.chapter, h.verse) else go(h.book, h.chapter, h.verse)
    }
    fun stepHit(d: Int) {
        if (hitList.isEmpty()) return
        hitIndex = (hitIndex + d).coerceIn(0, hitList.size - 1)
        val h = hitList[hitIndex]
        go(h.book, h.chapter, h.verse)
    }
    // the list of hits belongs to the module it was found in
    LaunchedEffect(curModule) { hitList = emptyList(); hitTerm = "" }
    // the chapters read in this tab, for Back and Forward (the phone's back button steps back through them too)
    val hist = remember { mutableStateListOf<Pair<Int, Int>>() }
    var histPos by remember { mutableIntStateOf(-1) }
    var histMoving by remember { mutableStateOf(false) }
    var histTab by remember { mutableIntStateOf(active) }
    LaunchedEffect(active, book, chap) {
        if (histTab != active) { hist.clear(); histPos = -1; histTab = active }
        if (histMoving) { histMoving = false; return@LaunchedEffect }
        if (histPos >= 0 && hist[histPos] == (book to chap)) return@LaunchedEffect
        while (hist.size > histPos + 1) hist.removeAt(hist.size - 1)      // going somewhere new drops what was ahead
        hist.add(book to chap)
        if (hist.size > 100) hist.removeAt(0)
        histPos = hist.size - 1
    }
    fun histGo(d: Int) {
        val n = histPos + d
        if (n < 0 || n >= hist.size) return
        histPos = n; histMoving = true
        book = hist[n].first; chap = hist[n].second; targetVerse = 0; topVerse = 0
    }
    androidx.activity.compose.BackHandler(enabled = histPos > 0) { histGo(-1) }
    fun next() {
        topVerse = 0
        if (chap < b.chapters) chap++
        else if (book < bible.books.size) { book++; chap = 1 }
    }
    fun prev() {
        topVerse = 0
        if (chap > 1) chap--
        else if (book > 1) { book--; chap = bible.books[book - 1].chapters }
    }

    // e-ink: a page at a time instead of a scroll.  One jump, no animation, the first line of the page is a whole line, and the last
    // line of the page before is repeated at the top.  At the end of the chapter the next page is the next chapter.
    val pageScope = androidx.compose.runtime.rememberCoroutineScope()
    val density = androidx.compose.ui.platform.LocalDensity.current
    fun pageTurn(down: Boolean) {
        pageScope.launch {
            val lh = with(density) { (look.fontSize * look.lineFactor).sp.toPx() }
            val pad = with(density) { 8.dp.toPx() }
            val step = (viewH - lh).coerceAtLeast(lh)
            val here = scroll.value
            val l = layout
            if (down) {
                if (here >= scroll.maxValue) { next(); return@launch }
                var t = (here + step).coerceAtMost(scroll.maxValue.toFloat())
                if (l != null && t < scroll.maxValue) {
                    val s = l.getLineTop(l.getLineForVerticalPosition(t - pad)) + pad
                    if (s > here) t = s
                }
                scroll.scrollTo(Math.round(t))
            } else {
                if (here <= 0) { prev(); return@launch }
                var t = (here - step).coerceAtLeast(0f)
                if (l != null && t > 0f) t = (l.getLineTop(l.getLineForVerticalPosition(t - pad)) + pad).coerceIn(0f, here.toFloat())
                scroll.scrollTo(Math.round(t))
            }
        }
    }
    fun edgeTap(x: Float, w: Float) { if (x < w * 0.3f) pageTurn(false) else if (x > w * 0.7f) pageTurn(true) }
    // the volume keys and the page keys of the device turn the page too (the activity passes them on), unless another page is open
    val covered = searching || aidsScreen || plansScreen || votdOpen || dictionaries || firstRun || downloading || modPicker || settings || about ||
        syncOpen || parallelPick || openNote != null || openStrong != null || verseMenu != 0 || noteFor != 0 || tagFor != 0 || xrefVerse != 0 ||
        compareVerse != 0 || commentFor != null || infoFor != null || viewMenu
    SideEffect { (context as? MainActivity)?.pageKeys = if (look.eink && !covered) { down -> pageTurn(down) } else null }

    Scaffold(
        topBar = {
          Column {
            TopAppBar(
                // full book name and chapter on the left (tap to go elsewhere); search and menu icons, module selector at the far right
                title = {
                    // the chapter number must never be cut off: only the book name gives way
                    val size = (if (b.name.length > 11) 17 else 20).sp
                    Row(Modifier.clickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null) { picking = true }
                        .padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(b.name, Modifier.weight(1f, fill = false), fontSize = size, maxLines = 1,
                            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                        Text(" $chap", fontSize = size, maxLines = 1, softWrap = false)
                    }
                },
                actions = {
                    androidx.compose.material3.IconButton({ searching = true }, Modifier.width(40.dp)) {
                        androidx.compose.material3.Icon(Icons.Default.Search, contentDescription = "Search")
                    }
                    TextButton({ modPicker = true }, contentPadding = PaddingValues(horizontal = 4.dp)) {
                        Text(bible.name.take(8) + " \u25BE", fontSize = 16.sp, maxLines = 1)
                    }
                    Box {
                        androidx.compose.material3.IconButton({ viewMenu = true }, Modifier.width(36.dp)) {
                            androidx.compose.material3.Icon(Icons.Default.MoreVert, contentDescription = "Menu")
                        }
                        androidx.compose.material3.DropdownMenu(viewMenu, { viewMenu = false }) {
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("New tab") }, onClick = { viewMenu = false; newTab(book, chap) })
                            if (closedTabs.isNotEmpty()) androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Reopen closed tab") }, onClick = { viewMenu = false; reopenTab() })
                            if (histPos > 0) androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Back to ${bible.books[hist[histPos - 1].first - 1].name} ${hist[histPos - 1].second}") }, onClick = { viewMenu = false; histGo(-1) })
                            if (histPos in 0 until hist.size - 1) androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Forward to ${bible.books[hist[histPos + 1].first - 1].name} ${hist[histPos + 1].second}") }, onClick = { viewMenu = false; histGo(1) })
                            HorizontalDivider()
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Copy chapter") }, onClick = {
                                    viewMenu = false
                                    clipboard.setText(AnnotatedString("${b.name} $chap (${bible.name})\n" + cleanForCopy(view.text.text, look.copyNums)))
                                    Toast.makeText(context, "Chapter copied", Toast.LENGTH_SHORT).show()
                                })
                            HorizontalDivider()
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text((if (showFoot) "\u2713 " else "    ") + "Footnotes") },
                                onClick = { showFoot = !showFoot; prefs.edit().putBoolean("foot", showFoot).apply() })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text((if (showXref) "\u2713 " else "    ") + "Cross references") },
                                onClick = { showXref = !showXref; prefs.edit().putBoolean("xref", showXref).apply() })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text((if (strongOn) "\u2713 " else "    ") + "Strong's (tap a word)") },
                                onClick = { strongOn = !strongOn; prefs.edit().putBoolean("strong", strongOn).apply() })
                            HorizontalDivider()
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text(if (parallel.isEmpty()) "Parallel versions…" else "Parallel versions (${parallel.size})…") },
                                onClick = { viewMenu = false; parallelPick = true })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Reading plans…") }, onClick = { viewMenu = false; plansScreen = true })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Verse of the day…") }, onClick = { viewMenu = false; votdOpen = true })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Sync…") }, onClick = { viewMenu = false; syncOpen = true })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Bookmarks and notes…") }, onClick = { viewMenu = false; aidsScreen = true })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Dictionaries…") }, onClick = { viewMenu = false; dictionaries = true })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("Settings…") }, onClick = { viewMenu = false; settings = true })
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text("About") }, onClick = { viewMenu = false; about = true })
                        }
                    }
                },
            )
            if (tabs.size > 1) TabBar(tabs.indices.map { tabTitle(it) }, active, tabBarState,
                { activate(it) }, { closeTab(it) }, { newTab(book, chap) }, { i, d -> moveTab(i, d) })
            if (hitTerm.isNotBlank()) HitBar(hitTerm, if (hitList.isEmpty()) "" else "${hitIndex + 1} / ${hitList.size}",
                hitIndex > 0, hitIndex < hitList.size - 1, { stepHit(-1) }, { stepHit(1) }, { hitList = emptyList(); hitTerm = "" })
          }
        },
        bottomBar = {
            // the app draws edge to edge: keep the buttons clear of the system navigation bar
            if (!look.navAtEnd) Box(Modifier.windowInsetsPadding(WindowInsets.navigationBars).padding(8.dp)) {
                PrevNext({ prev() }, { next() })
            }
        },
    ) { pad ->
        var drag = 0f
        val fling = androidx.compose.foundation.gestures.ScrollableDefaults.flingBehavior()
        Column(Modifier.padding(pad).fillMaxSize()
            .onSizeChanged { viewH = it.height }
            // e-ink: a tap near the left or right edge turns the page
            .pointerInput(look.eink, book, chap, curModule) {
                if (look.eink) detectTapGestures { pos -> edgeTap(pos.x, size.width.toFloat()) }
            }
            // swipe right for the previous chapter, left for the next
            .pointerInput(book, chap, curModule) {
                detectHorizontalDragGestures(onDragStart = { drag = 0f }, onDragCancel = { drag = 0f },
                    onDragEnd = {
                        val limit = 90.dp.toPx()
                        if (drag > limit) prev() else if (drag < -limit) next()
                        drag = 0f
                    }) { _, d -> drag += d }
            }
            .verticalScroll(scroll, flingBehavior = if (look.eink) NoFling else fling).padding(horizontal = 16.dp, vertical = 8.dp)) {
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.ui.platform.LocalTextToolbar provides rememberCleaningToolbar(look.copyNums)) {
              androidx.compose.foundation.text.selection.SelectionContainer {
            Text(view.text, fontFamily = fontFamilyFor(look.font), lineHeight = (look.fontSize * look.lineFactor).sp,
                onTextLayout = { layout = it },
                modifier = Modifier.pointerInput(view) {
                    detectTapGestures { pos ->
                        val l = layout ?: return@detectTapGestures
                        val off = l.getOffsetForPosition(pos)
                        // the marker is small: accept a tap on it or right next to it
                        val hit = (off - 2..off + 1).firstNotNullOfOrNull { o ->
                            view.text.getStringAnnotations("note", o.coerceAtLeast(0), (o + 1).coerceAtMost(view.text.length)).firstOrNull()
                        }
                        val vn = view.text.getStringAnnotations("verse", (off - 1).coerceAtLeast(0), (off + 1).coerceAtMost(view.text.length)).firstOrNull()
                        if (hit != null) openNote = view.notes[hit.item.toInt()]
                        else if (vn != null) verseMenu = vn.item.toInt()
                        else {
                            val w = view.text.getStringAnnotations("strong", off, (off + 1).coerceAtMost(view.text.length)).firstOrNull()
                            if (w != null) openStrong = w.item to view.text.text.substring(w.start, w.end).trim().trimStart { it.isDigit() || it == '\u2009' || it.isWhitespace() }
                            else if (look.eink) edgeTap(pos.x, size.width.toFloat())
                        }
                    }
                })
              }
            }
            // with "only at the end of the chapter" the buttons are the last thing on the page
            if (look.navAtEnd) Box(Modifier.padding(vertical = 20.dp)) { PrevNext({ prev() }, { next() }) }
        }
    }
    openStrong?.let { (nums, word) -> StrongsDialog(lexicons, store, bible, nums, word, { n -> openStrong = null; searchStart = n; searching = true }) { openStrong = null } }
    if (parallelPick) {
        androidx.compose.material3.AlertDialog(onDismissRequest = { parallelPick = false },
            confirmButton = { TextButton({ parallelPick = false }) { Text("Done") } },
            title = { Text("Parallel versions") },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    Text("The same verse of up to two other versions is shown under each verse.", Modifier.padding(bottom = 8.dp))
                    mods.filter { it.name != curModule }.forEach { mo ->
                        val on = mo.name in parallel
                        Row(Modifier.fillMaxWidth().clickable {
                            val n = if (on) parallel - mo.name else if (parallel.size < 2) parallel + mo.name else parallel
                            parallel = n
                            prefs.edit().putString("parallel", n.joinToString(";")).apply()
                        }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            androidx.compose.material3.Checkbox(on, null)
                            Text(mo.label + "  " + mo.description.take(40), Modifier.padding(start = 8.dp), maxLines = 1)
                        }
                    }
                }
            })
    }
    if (about) {
        val version = remember { try { context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: "" } catch (e: Exception) { "" } }
        androidx.compose.material3.AlertDialog(onDismissRequest = { about = false },
            confirmButton = { TextButton({ about = false }) { Text("OK") } },
            text = {
                Column(Modifier.widthIn(max = 250.dp)) {
                    // name and version on the left, the logo on the right (pixel art: scaled without smoothing)
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("mkbible", fontSize = 26.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium)
                            Text("Version $version", fontSize = 16.sp)
                        }
                        androidx.compose.foundation.Image(
                            androidx.compose.ui.graphics.ImageBitmap.imageResource(R.drawable.smcastle), contentDescription = "Mythical Kingdom Software",
                            Modifier.width(100.dp), filterQuality = androidx.compose.ui.graphics.FilterQuality.None)
                    }
                    Text("Free software, GNU GPL version 3.", Modifier.padding(top = 16.dp), fontSize = 14.sp)
                    Text("github.com/mythicalkingdom/mkbible", fontSize = 14.sp, color = MaterialTheme.colorScheme.primary)
                }
            })
    }
    if (verseMenu > 0) {
        val v = verseMenu
        val sec = sectionModules(mods, pinned, recent)
        val others = (sec.pinned + sec.recent + sec.rest + comms).filter { it.name != curModule }
        androidx.compose.material3.AlertDialog(onDismissRequest = { verseMenu = 0 },
            confirmButton = { TextButton({ verseMenu = 0 }) { Text("Close") } },
            title = { Text("${b.name} $chap:$v", fontSize = 18.sp) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    Text(bible.verseText(book, chap, v), fontSize = 15.sp, maxLines = 6)
                    val aid = aids.get(b.osis, chap, v)
                    val aidTick = aids.version
                    if (aid != null && aid.noteText.isNotEmpty())
                        Text(aid.noteText, Modifier.padding(top = 6.dp), fontSize = 14.sp, color = MaterialTheme.colorScheme.primary)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        TextButton({ aids.toggleBookmark(b.osis, chap, v) }) { Text(if ((aid?.bookmark ?: 0L) > 0) "\u2605 Remove bookmark" else "\u2606 Bookmark") }
                        TextButton({ noteFor = v; verseMenu = 0 }) { Text(if (aid != null && aid.noteText.isNotEmpty()) "Edit note\u2026" else "Add note\u2026") }
                    }
                    TextButton({ tagFor = v; verseMenu = 0 }) { Text(if (aid != null && aid.tags.isNotEmpty()) "Tags: ${aid.tags}\u2026" else "Add tags\u2026") }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("Highlight", fontSize = 14.sp)
                        for (c in 1..AIDS_COLORS) {
                            val on = (aid?.color ?: 0) == c
                            Box(Modifier.size(30.dp).clip(androidx.compose.foundation.shape.CircleShape)
                                .background(highlightColor(c, dark, look.eink))
                                .border(if (on) 3.dp else 1.dp, if (on) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline, androidx.compose.foundation.shape.CircleShape)
                                .clickable { aids.setColor(b.osis, chap, v, if (on) 0 else c) })
                        }
                    }
                    TextButton({
                        clipboard.setText(AnnotatedString("${b.name} $chap:$v (${bible.name})\n" + bible.verseText(book, chap, v)))
                        Toast.makeText(context, "Verse copied", Toast.LENGTH_SHORT).show(); verseMenu = 0
                    }) { Text("Copy verse") }
                    TextButton({ compareVerse = v; verseMenu = 0 }) { Text("Compare in all versions\u2026") }
                    TextButton({ xrefVerse = v; verseMenu = 0 }) { Text("Cross references\u2026") }
                    if (comms.isNotEmpty()) {
                        HorizontalDivider()
                        Text("Commentary on this verse:", Modifier.padding(top = 8.dp), fontSize = 14.sp)
                        for (m in comms) Text(m.label, Modifier.fillMaxWidth().clickable { verseMenu = 0; commentFor = m to v }.padding(vertical = 10.dp),
                            fontSize = 16.sp, color = MaterialTheme.colorScheme.primary)
                    }
                    if (others.isNotEmpty()) {
                        HorizontalDivider()
                        Text("Open in a new tab in:", Modifier.padding(top = 8.dp), fontSize = 14.sp)
                        for (m in others) Text(if (m.kind == KIND_COMMENTARY) m.label + "  (commentary)" else m.label, Modifier.fillMaxWidth().clickable { verseMenu = 0; openVerseIn(m, b, chap, v) }.padding(vertical = 10.dp),
                            fontSize = 16.sp, color = MaterialTheme.colorScheme.primary)
                    }
                }
            })
    }
    if (tagFor > 0) TagsDialog(aids, "${b.name} $chap:$tagFor", b.osis, chap, tagFor) { tagFor = 0 }
    if (syncOpen) {
        androidx.compose.material3.AlertDialog(onDismissRequest = { syncOpen = false },
            confirmButton = { TextButton({ syncOpen = false }) { Text("Close") } },
            title = { Text("Sync", fontSize = 18.sp) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    Text(if (syncOn) "Sync folder: ${syncStore.folderName()}" else "Syncing is off.", fontSize = 15.sp)
                    Text(if (syncBusy) "Syncing\u2026" else if (syncOn) syncText.ifEmpty { "Not synced yet." } else "", fontSize = 13.sp, color = MaterialTheme.colorScheme.primary)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 8.dp)) {
                        OutlinedButton({ pickSyncFolder.launch(null) }) { Text(if (syncOn) "Change folder\u2026" else "Choose folder\u2026") }
                        if (syncOn) OutlinedButton({ runSync() }) { Text("Sync now") }
                    }
                    if (syncOn) TextButton({ syncStore.off(); syncOn = false; syncText = "" }, contentPadding = PaddingValues(horizontal = 0.dp)) { Text("Turn syncing off") }
                    HorizontalDivider(Modifier.padding(vertical = 8.dp))
                    Text("Sync your bookmarks, highlights, notes, tags and reading plan between your devices. There is no server and no account: " +
                        "MKBible keeps one small file, mkbible-sync.txt, in a folder you choose, and merges it with what is on this device when the app " +
                        "opens and when you change something. Your own tool (Syncthing, Nextcloud, Dropbox, OneDrive ...) carries that folder to your other " +
                        "devices; choose the same folder in the app there.\n\nThe version changed last wins for each verse. Removing a verse from the list " +
                        "asks whether to remove it on every device or only here.", fontSize = 14.sp)
                }
            })
    }
    if (votdOpen) {
        val vd = remember(bible, book) { votdFor(bible) }
        var notify by remember { mutableStateOf(prefs.getBoolean("votdNotify", false)) }
        var hour by remember { mutableIntStateOf(prefs.getInt("votdHour", 8)) }
        val askPerm = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { }
        fun setNotify(on: Boolean) {
            notify = on
            prefs.edit().putBoolean("votdNotify", on).putInt("votdHour", hour).putString("votdModule", curModule).apply()
            if (on && android.os.Build.VERSION.SDK_INT >= 33) askPerm.launch(android.Manifest.permission.POST_NOTIFICATIONS)
            VotdReminder.schedule(context)
        }
        androidx.compose.material3.AlertDialog(onDismissRequest = { votdOpen = false },
            confirmButton = { TextButton({ votdOpen = false }) { Text("Close") } },
            dismissButton = { if (vd != null) TextButton({ votdOpen = false; newTab(vd.book, vd.chap, vd.verse) }) { Text("Read in context") } },
            title = { Text("Verse of the day", fontSize = 18.sp) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    if (vd == null) Text("${bible.name} does not have today's verse. Try another version.", fontSize = 15.sp)
                    else {
                        Text(vd.heading, fontSize = 17.sp, color = MaterialTheme.colorScheme.primary)
                        Text(vd.text, fontSize = 16.sp, modifier = Modifier.padding(top = 6.dp))
                        Text(bible.name, fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp))
                        TextButton({
                            clipboard.setText(AnnotatedString("${vd.heading} (${bible.name})\n${vd.text}"))
                            Toast.makeText(context, "Verse copied", Toast.LENGTH_SHORT).show()
                        }, contentPadding = PaddingValues(horizontal = 0.dp)) { Text("Copy") }
                    }
                    HorizontalDivider(Modifier.padding(vertical = 8.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Remind me every day", Modifier.weight(1f), fontSize = 15.sp)
                        androidx.compose.material3.Switch(notify, { setNotify(it) })
                    }
                    if (notify) Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("At ${hour}:00", Modifier.weight(1f), fontSize = 15.sp)
                        TextButton({ hour = (hour + 23) % 24; setNotify(true) }) { Text("Earlier") }
                        TextButton({ hour = (hour + 1) % 24; setNotify(true) }) { Text("Later") }
                    }
                }
            })
    }
    commentFor?.let { (cm, v) ->
        // the commentary's entry for the verse; a commentary has no entry for every verse, so the nearest one before it is shown
        val found = remember(cm, v, book, chap) {
            val ob = bibleFor(cm.name)
            val k = (ob?.books?.indexOfFirst { it.osis == b.osis } ?: -1) + 1
            var text = ""
            var at = v
            if (ob != null && k > 0 && chap <= ob.books[k - 1].chapters) {
                while (at >= 1) {
                    text = cleanForCopy(ob.verseText(k, chap, at), false).trim()
                    if (text.isNotEmpty()) break
                    at--
                }
            }
            text to at
        }
        androidx.compose.material3.AlertDialog(onDismissRequest = { commentFor = null },
            confirmButton = { TextButton({ commentFor = null }) { Text("Close") } },
            dismissButton = { TextButton({ commentFor = null; openVerseIn(cm, b, chap, v) }) { Text("Open in a tab") } },
            title = { Text("${cm.label}\n${b.name} $chap:$v", fontSize = 17.sp) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    if (found.first.isEmpty()) Text("This commentary has nothing on this verse.", fontSize = 15.sp)
                    else {
                        if (found.second != v) Text("(the entry that begins at verse ${found.second})", fontSize = 13.sp, color = MaterialTheme.colorScheme.primary)
                        Text(found.first, fontSize = 15.sp, modifier = Modifier.padding(top = 4.dp))
                    }
                }
            })
    }
    if (xrefVerse > 0) {
        val v = xrefVerse
        val tsk = comms.firstOrNull { it.name.equals("TSK", true) }
        val groups = remember(v, book, chap, tsk) { tsk?.let { bibleFor(it.name)?.xrefs(b.osis, chap, v) } ?: emptyList() }
        // each place with its words in the open Bible; one the Bible does not have is left out
        class Row(val ref: XRef, val bk: Int, val label: String, val text: String)
        val rows = remember(groups, bible) {
            groups.map { g ->
                g.phrase to g.refs.mapNotNull { r ->
                    val k = bible.books.indexOfFirst { it.osis == r.osis } + 1
                    if (k == 0 || r.chapter > bible.books[k - 1].chapters) return@mapNotNull null
                    var t = ""
                    var last = r.v1
                    for (x in r.v1..minOf(r.v2, r.v1 + 11)) {
                        val s = bible.verseText(k, r.chapter, x).trimStart('\u00B6', ' ').trim()
                        if (s.isEmpty()) break
                        t += (if (t.isEmpty()) "" else " ") + (if (r.v2 > r.v1 && r.v2 < 999) "$x " else "") + s
                        last = x
                    }
                    if (t.isEmpty()) return@mapNotNull null
                    val bn = bible.books[k - 1].name
                    Row(r, k, if (r.v1 == 1 && r.v2 >= 999) "$bn ${r.chapter}" else if (last > r.v1) "$bn ${r.chapter}:${r.v1}\u2013$last" else "$bn ${r.chapter}:${r.v1}", t)
                }
            }.filter { it.second.isNotEmpty() }
        }
        var tagging by remember { mutableStateOf(false) }
        val picked = remember { mutableStateListOf<Row>() }
        if (tsk == null) {
            androidx.compose.material3.AlertDialog(onDismissRequest = { xrefVerse = 0 },
                title = { Text("Cross references", fontSize = 18.sp) },
                text = { Text("The cross references come from the Treasury of Scripture Knowledge (module TSK, public domain, about 3 MB: five hundred thousand places).\n\nIt is not installed yet. Download it under Manage modules.", fontSize = 15.sp) },
                confirmButton = { TextButton({ xrefVerse = 0; downloading = true }) { Text("Manage modules") } },
                dismissButton = { TextButton({ xrefVerse = 0 }) { Text("Not now") } })
        } else if (rows.isEmpty()) {
            androidx.compose.material3.AlertDialog(onDismissRequest = { xrefVerse = 0 },
                title = { Text("${b.name} $chap:$v", fontSize = 18.sp) },
                text = { Text("The Treasury has no cross references for this verse.", fontSize = 15.sp) },
                confirmButton = { TextButton({ xrefVerse = 0 }) { Text("Close") } })
        } else if (tagging) {
            var text by remember { mutableStateOf("") }
            val known = remember { aids.tagCounts() }
            androidx.compose.material3.AlertDialog(onDismissRequest = { tagging = false },
                title = { Text("Tag ${picked.size} places", fontSize = 18.sp) },
                text = {
                    Column(Modifier.verticalScroll(rememberScrollState())) {
                        OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), label = { Text("Tags, separated by commas") }, singleLine = true)
                        Text("They are added to the tags the verses have. Bookmarks and notes lists them.", Modifier.padding(top = 8.dp), fontSize = 13.sp)
                        if (known.isNotEmpty()) {
                            @OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
                            androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                for ((t, n) in known) androidx.compose.material3.AssistChip({ text = cleanTags("$text, $t") }, { Text("#$t ($n)", fontSize = 13.sp) })
                            }
                        }
                    }
                },
                confirmButton = { TextButton({
                    var n = 0
                    for (r in picked) for (x in r.ref.v1..minOf(r.ref.v2, r.ref.v1 + 11)) {
                        if (bible.verseText(r.bk, r.ref.chapter, x).isBlank()) break
                        aids.setTags(r.ref.osis, r.ref.chapter, x, cleanTags((aids.get(r.ref.osis, r.ref.chapter, x)?.tags ?: "") + ", " + text)); n++
                    }
                    Toast.makeText(context, "Tagged $n verses", Toast.LENGTH_SHORT).show()
                    tagging = false; picked.clear()
                }) { Text("Tag") } },
                dismissButton = { TextButton({ tagging = false }) { Text("Cancel") } })
        } else {
            androidx.compose.material3.AlertDialog(onDismissRequest = { xrefVerse = 0 },
                confirmButton = { TextButton({ xrefVerse = 0 }) { Text("Close") } },
                dismissButton = { Row {
                    TextButton({ tagging = true }, enabled = picked.isNotEmpty()) { Text("Tag (${picked.size})") }
                    TextButton({
                        clipboard.setText(AnnotatedString(picked.joinToString("\n") { it.label + " " + it.text }))
                        Toast.makeText(context, "Copied", Toast.LENGTH_SHORT).show()
                    }, enabled = picked.isNotEmpty()) { Text("Copy") }
                } },
                title = { Text("Cross references\n${b.name} $chap:$v", fontSize = 17.sp) },
                text = {
                    androidx.compose.foundation.lazy.LazyColumn(Modifier.heightIn(max = 430.dp)) {
                        for ((phrase, list) in rows) {
                            item {
                                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Text("\u25B8 ${phrase.ifEmpty { "More" }} (${list.size})", Modifier.weight(1f), fontSize = 14.sp, color = MaterialTheme.colorScheme.primary)
                                    if (phrase.isNotEmpty()) TextButton({ xrefVerse = 0; searchStart = phrase; searching = true }, contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)) { Text("Search", fontSize = 13.sp) }
                                }
                            }
                            items(list) { r ->
                                Row(Modifier.fillMaxWidth().clickable { xrefVerse = 0; go(r.bk, r.ref.chapter, r.ref.v1) }.padding(vertical = 4.dp), verticalAlignment = Alignment.Top) {
                                    androidx.compose.material3.Checkbox(r in picked, { if (it) picked.add(r) else picked.remove(r) })
                                    Column(Modifier.weight(1f)) {
                                        Text(r.label, fontSize = 14.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium)
                                        Text(r.text, fontSize = 14.sp, maxLines = 3, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                                    }
                                }
                            }
                        }
                    }
                })
        }
    }
    if (compareVerse > 0) {
        val v = compareVerse
        val rows = remember(v, book, chap, mods) {
            mods.mapNotNull { mo ->
                val ob = bibleFor(mo.name) ?: return@mapNotNull null
                val k = ob.books.indexOfFirst { it.osis == b.osis } + 1
                if (k == 0 || chap > ob.books[k - 1].chapters) return@mapNotNull null
                val t = ob.verseText(k, chap, v).trimStart('\u00B6', ' ').trim()
                if (t.isEmpty()) null else Triple(mo, mo.label, t)
            }
        }
        androidx.compose.material3.AlertDialog(onDismissRequest = { compareVerse = 0 },
            confirmButton = { TextButton({ compareVerse = 0 }) { Text("Close") } },
            dismissButton = { TextButton({
                clipboard.setText(AnnotatedString("${b.name} $chap:$v\n" + rows.joinToString("\n") { it.second + ": " + it.third }))
                Toast.makeText(context, "Copied", Toast.LENGTH_SHORT).show()
            }) { Text("Copy all") } },
            title = { Text("${b.name} $chap:$v", fontSize = 18.sp) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    for ((mo, label, t) in rows) {
                        Text(label, fontSize = 13.sp, color = MaterialTheme.colorScheme.primary,
                            modifier = Modifier.padding(top = 8.dp).clickable { compareVerse = 0; openVerseIn(mo, b, chap, v) })
                        Text(t, fontSize = 15.sp)
                    }
                }
            })
    }
    if (noteFor > 0) {
        val v = noteFor
        var text by remember(v) { mutableStateOf(aids.get(b.osis, chap, v)?.noteText ?: "") }
        androidx.compose.material3.AlertDialog(onDismissRequest = { noteFor = 0 },
            title = { Text("Note, ${b.name} $chap:$v", fontSize = 18.sp) },
            text = { OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), minLines = 4, label = { Text("Your note") }) },
            confirmButton = { TextButton({ aids.setNote(b.osis, chap, v, text); noteFor = 0 }) { Text("Save") } },
            dismissButton = {
                Row {
                    if (aids.get(b.osis, chap, v)?.noteText?.isNotEmpty() == true)
                        TextButton({ aids.setNote(b.osis, chap, v, ""); noteFor = 0 }) { Text("Delete", color = MaterialTheme.colorScheme.error) }
                    TextButton({ noteFor = 0 }) { Text("Cancel") }
                }
            })
    }
    if (plansScreen) PlansScreen(planState, bible, prefs, curModule, { plansScreen = false; runSync() }) { bk, ch, vs -> plansScreen = false; go(bk, ch, vs) }
    if (aidsScreen) AidsScreen(aids, bible, dark, look.eink, syncOn, { aidsScreen = false }) { bk, ch, vs -> aidsScreen = false; go(bk, ch, vs) }
    if (importing) androidx.compose.material3.AlertDialog(onDismissRequest = {}, confirmButton = {}, text = { Text("Importing the folder…") })
    if (dictionaries) DictionariesScreen(store, prefs, { dictionaries = false }) { lexicons.reset() }
    if (settings) SettingsDialog(look, dark, lexicons, mods, fallback, { fallback = it; prefs.edit().putString("searchFallback", it).apply() }, onLook) { settings = false }
    if (firstRun) FirstRunScreen(store, { firstRun = false; prefs.edit().putBoolean("firstRunPending", false).putBoolean("firstRunDone", true).apply() }) {
        mods = store.list(); comms = store.listCommentaries(); lexicons.reset()
    }
    if (downloading) DownloadScreen(store, prefs, { downloading = false }) { mods = store.list(); comms = store.listCommentaries(); lexicons.reset() }
    openNote?.let { n ->
        NoteDialog(bible, n, { openNote = null }) { bk, ch, v, nt -> openNote = null; if (nt) newTab(bk, ch, v) else go(bk, ch, v) }
    }
    infoFor?.let { m ->
        ModuleInfoDialog(m, bibleFor(m.name), store.sizeOf(m), store.terms(m), { infoFor = null }) { infoFor = null; removeModule(m) }
    }
    if (modPicker) ModulePicker(mods, comms, bible.name, pinned, recent, { infoFor = it },
        { name -> pinned = if (name in pinned) pinned - name else pinned + name; saveNames(prefs, "pinned", pinned) },
        { modPicker = false }, { modPicker = false; downloading = true },
        { modPicker = false; importer.launch(arrayOf("*/*")) }, { modPicker = false; folderImporter.launch(null) }) {
        modPicker = false
        recent = (listOf(it.name) + recent.filter { n -> n != it.name }).take(20); saveNames(prefs, "recent", recent)
        openModule(it)
    }
    message?.let { m ->
        androidx.compose.material3.AlertDialog(onDismissRequest = { message = null },
            confirmButton = { TextButton({ message = null }) { Text("OK") } }, text = { Text(m) })
    }
    if (picking) Picker(bible, { picking = false }) { bk, ch, v -> go(bk, ch, v); picking = false }
    // the fallback Bible (the KJV until the user chooses another, if it is installed) as the second place to look when a search finds nothing
    val kjvForSearch = if (searching) mods.firstOrNull { it.name.equals(fallback, true) || it.label.equals(fallback, true) }
        ?.takeIf { it.name != curModule }?.let { bibleFor(it.name) } else null
    if (searching) SearchScreen(bible, kjvForSearch, book, chap, prefs, searchStart, curModule.uppercase(), { mods.filter { it.name != curModule }.mapNotNull { m -> bibleFor(m.name)?.let { m.name.uppercase() to it } } }, { searching = false; searchStart = "" }) { list, i, term, fl, nt -> searching = false; searchStart = ""; pickHit(list, i, term, fl, nt) }
}

@Composable
fun Picker(bible: Bible, onClose: () -> Unit, onPick: (Int, Int, Int) -> Unit) {
    var chosen by remember { mutableStateOf<Book?>(null) }
    var ref by remember { mutableStateOf("") }
    FullScreen(onClose) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().imePadding().padding(16.dp)) {
                val c = chosen
                if (c == null) {
                    OutlinedTextField(ref, { ref = it }, Modifier.fillMaxWidth(), label = { Text("Go to (John 3:16)") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                        keyboardActions = KeyboardActions(onGo = {
                            bible.find(ref)?.let { (bk, ch, v) -> onPick(bk, ch, if (ref.contains(':') || ref.contains('.')) v else 0) }
                        }))
                    LazyVerticalGrid(GridCells.Fixed(4), Modifier.weight(1f)) {
                        items(bible.books) { k ->
                            Box(Modifier.fillMaxWidth().clickable {
                                if (k.chapters == 1) onPick(k.number, 1, 0) else chosen = k
                            }.padding(vertical = 8.dp), contentAlignment = Alignment.Center) {
                                Text(k.abbrev.ifBlank { k.name }, fontSize = 16.sp, maxLines = 1)
                            }
                        }
                    }
                } else {
                    Text(c.name, fontSize = 20.sp, modifier = Modifier.padding(bottom = 8.dp))
                    LazyVerticalGrid(GridCells.Adaptive(56.dp), Modifier.weight(1f),
                        contentPadding = PaddingValues(4.dp)) {
                        items((1..c.chapters).toList()) { n ->
                            Box(Modifier.clickable { onPick(c.number, n, 0) }.padding(vertical = 14.dp).fillMaxWidth(),
                                contentAlignment = Alignment.Center) { Text("$n", fontSize = 20.sp) }
                        }
                    }
                    TextButton({ chosen = null }) { Text("Back to books") }
                }
                TextButton(onClose) { Text("Cancel") }
            }
        }
    }
}

/** the most verses one search collects (they are ranked, and listed, from these) */
const val SEARCH_MAX = 2000

/** what the native search is given for a scope: 0 Bible, 1 OT, 2 NT, 100 + book, 200 + 4..9 for Law, History, Wisdom, Prophets, Gospels, Letters, 10000 + 1000 * book + chapter */
fun scopeCode(scope: Int, book: Int, chap: Int = 1): Int = when { scope == 3 -> 100 + book; scope == 10 -> 10000 + 1000 * book + chap; scope >= 4 -> 200 + scope; else -> scope }

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun SearchScreen(bible: Bible, kjv: Bible?, curBook: Int, curChap: Int, prefs: SharedPreferences, initial: String, curName: String, otherBibles: () -> List<Pair<String, Bible>>, onClose: () -> Unit, onPick: (List<Hit>, Int, String, Int, Boolean) -> Unit) {
    var query by remember { mutableStateOf(initial) }
    var history by remember { mutableStateOf(prefs.getString("searchHistory", "")!!.split('\t').filter { it.isNotBlank() }) }
    fun rememberSearch(q: String) {
        history = (listOf(q) + history.filterNot { it.equals(q, true) }).take(12)
        prefs.edit().putString("searchHistory", history.joinToString("\t")).apply()
    }
    var scope by remember { mutableIntStateOf(prefs.getInt("searchScope", 0)) }      // 0 whole Bible, 1 OT, 2 NT, 3 this book
    var popular by remember { mutableStateOf(prefs.getBoolean("searchPopular", true)) }   // the well known verses first
    var flags by remember { mutableIntStateOf(0) }          // all options off (whole words and their forms) for every search
    var error by remember { mutableStateOf<String?>(null) }
    var fetched by remember { mutableStateOf<List<Hit>?>(null) }   // what the engine found, with the options in fetchedWith
    var fetchedWith by remember { mutableIntStateOf(0) }
    var fetchedBest by remember { mutableStateOf(true) }   // the engine put the best matches first (SEARCH_BEST)
    var truncated by remember { mutableStateOf(false) }     // the engine stopped at its limit, so a narrower list cannot be cut from it
    var partial by remember { mutableStateOf(false) }       // no verse has all the words: these have some of them
    var topicName by remember { mutableStateOf<String?>(null) }      // the search is a subject (Anxiety): topicHits are the verses about it
    var topicHits by remember { mutableStateOf<List<Hit>>(emptyList()) }
    var didYouMean by remember { mutableStateOf<List<String>>(emptyList()) }   // close spellings, when nothing (or not everything) was found
    // The King James words people think in: when the open module has no verse (or none with all the words), the verses of the KJV
    // that do are listed, shown with their text in the open module.
    var kjvRaw by remember { mutableStateOf<List<Pair<String, Hit>>>(emptyList()) }   // the KJV's text of the verse, and the verse of the open module
    var showKjv by remember { mutableStateOf(false) }
    var searched by remember { mutableStateOf("") }          // the text the list was searched with
    var run by remember { mutableIntStateOf(0) }
    var allBibles by remember { mutableStateOf(prefs.getBoolean("searchAll", false)) }   // search every installed Bible, not only the open one
    var fetchedAll by remember { mutableStateOf(false) }
    var within by remember { mutableStateOf(false) }          // the next search looks only in the verses of this one
    var refined by remember { mutableStateOf<List<String>>(emptyList()) }   // the searches made within the results
    var fuzzy by remember { mutableStateOf(false) }          // the phrase in quotes was matched loosely: the list is not narrowed here
    var allTotal by remember { mutableIntStateOf(0) }
    fun allOn() = allBibles && flags and SEARCH_REGEX == 0
    // The engine is asked with the options on screen.  When an option is changed so that the search gets narrower (Inside to Starts
    // to the default to Exact, Case on), the verses already found are cut here at once, if the engine did not stop at its limit.
    // Regex changes the meaning of the text: a new search.
    fun usable(): Boolean = fetched != null && (!isCompoundTerm(searched) || fetchedWith == flags) && (fetchedWith and SEARCH_REGEX) == (flags and SEARCH_REGEX) && fetchedAll == allOn() && fetchedBest == (popular && flags and SEARCH_REGEX == 0) &&
        (fetchedWith == flags || (!allOn() && !fuzzy && !truncated && narrowsTo(fetchedWith, flags)))
    LaunchedEffect(Unit) { if (initial.isNotBlank()) run++ }
    LaunchedEffect(run) {
        if (run > 0 && query.isNotBlank()) {
            prefs.edit().putInt("searchScope", scope).apply()
            // a place (John 3:16, jn 3): go there instead of searching; Strong's numbers (G26) are searched
            val q0 = query.trim()
            if (strongsNumber(q0) == null && q0.any { it.isDigit() } && flags and SEARCH_REGEX == 0) {
                val at = bible.find(q0.substringBefore('-').substringBefore(';').substringBefore(','))
                if (at != null) { onPick(listOf(Hit(at.first, at.second, at.third, "")), 0, "", 0, false); return@LaunchedEffect }
            }
            rememberSearch(q0)
            refined = emptyList()
            error = null
            didYouMean = emptyList()
            topicName = null; topicHits = emptyList()
            kjvRaw = emptyList()
            showKjv = false
            try {
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {
                    val q = if (flags and SEARCH_REGEX != 0) query else query.trim()
                    searched = q
                    val sc = scopeCode(scope, curBook, curChap)
                    val used = flags
                    // all the Bibles: the verses found in any of them, once each, with the Bibles that have the words
                    val wantAll = allOn() && strongsNumber(q) == null
                    fetchedAll = allOn()
                    if (wantAll) {
                        val src = LinkedHashMap<Triple<Int, Int, Int>, MutableList<String>>()
                        val txt = HashMap<Triple<Int, Int, Int>, String>()
                        val pos = HashMap<Triple<Int, Int, Int>, Int>()
                        val list = listOf(curName to bible) + otherBibles()
                        allTotal = list.size
                        val ob = if (scope == 3 || scope == 10) bible.books.getOrNull(curBook - 1)?.osis else null
                        for ((nm, b) in list) {
                            val kb = if (b === bible) curBook else if (ob != null) b.books.indexOfFirst { it.osis == ob } + 1 else 0
                            if ((scope == 3 || scope == 10) && kb == 0) continue
                            val br = try { b.search(q, scopeCode(scope, kb, curChap), if (popular) flags or SEARCH_BEST else flags, SEARCH_MAX) } catch (e: Exception) { emptyList() }
                            if (b.lastSearchPartial) continue
                            for ((pi, k) in br.withIndex()) {
                                val bk = if (b === bible) k.book else bible.books.indexOfFirst { it.osis == b.books.getOrNull(k.book - 1)?.osis } + 1
                                if (bk == 0) continue
                                val key = Triple(bk, k.chapter, k.verse)
                                if (key !in txt) {
                                    val t = if (b === bible) k.text else bible.verseText(bk, k.chapter, k.verse).trimStart('\u00B6', ' ')
                                    if (t.isBlank()) continue
                                    txt[key] = t
                                }
                                src.getOrPut(key) { mutableListOf() }.add(nm)
                                pos[key] = minOf(pos[key] ?: Int.MAX_VALUE, pi)          // the place in the best order of the Bible that ranks it best
                            }
                        }
                        if (src.isNotEmpty()) {
                            partial = false
                            fuzzy = false
                            truncated = false
                            fetchedWith = flags
                            fetchedBest = popular
                            fetched = src.map { (k, v) -> Hit(k.first, k.second, k.third, txt[k]!!, v) }.let { l -> if (popular) l.sortedBy { pos[Triple(it.book, it.chapter, it.verse)] ?: Int.MAX_VALUE } else l }
                            return@withContext
                        }
                    }
                    fetchedBest = popular && flags and SEARCH_REGEX == 0
                    val r = bible.search(q, sc, if (fetchedBest) used or SEARCH_BEST else used, SEARCH_MAX)
                    partial = bible.lastSearchPartial
                    fuzzy = bible.lastSearchFuzzy
                    if (fuzzy) searched = q.replace("\"", " ")
                    if (flags and SEARCH_REGEX == 0) bible.topic(q, sc, r.isEmpty() || partial)?.let { topicName = it.first; topicHits = it.second }
                    didYouMean = if (flags and SEARCH_REGEX == 0 && strongsNumber(q) == null && (r.isEmpty() || partial)) bible.suggest(q) else emptyList()
                    if (kjv != null && flags and SEARCH_REGEX == 0 && (r.isEmpty() || partial)) {
                        val ob = if (scope == 3 || scope == 10) bible.books.getOrNull(curBook - 1)?.osis else null
                        val kb = if (ob != null) kjv.books.indexOfFirst { it.osis == ob } + 1 else 0
                        if ((scope != 3 && scope != 10) || kb > 0) {
                            val kr = kjv.search(q, scopeCode(scope, kb, curChap), used, SEARCH_MAX)
                            if (!kjv.lastSearchPartial) kjvRaw = kr.mapNotNull { k ->
                                val osis = kjv.books.getOrNull(k.book - 1)?.osis ?: return@mapNotNull null
                                val bk = bible.books.indexOfFirst { it.osis == osis } + 1
                                if (bk == 0) return@mapNotNull null
                                val t = bible.verseText(bk, k.chapter, k.verse).trimStart('\u00B6', ' ')
                                if (t.isBlank()) null else k.text to Hit(bk, k.chapter, k.verse, t)
                            }
                        }
                    }
                    truncated = r.size >= SEARCH_MAX
                    fetchedWith = used
                    fetched = r
                }
            } catch (e: IllegalArgumentException) { error = "Not a valid expression: ${e.message}"; fetched = emptyList(); fetchedWith = flags; truncated = false }
        }
    }
    LaunchedEffect(flags, allBibles, popular) { if (run > 0 && query.isNotBlank() && fetched != null && !usable()) run++ }
    val hits: List<Hit>? = remember(fetched, fetchedWith, flags, partial, error, popular, allBibles) {
        val f0 = fetched
        val f1 = f0            // already in the order asked for: the engine ranks (SEARCH_BEST)
        val f = if (f1 != null && f1.any { it.src.isNotEmpty() }) f1.sortedByDescending { it.src.size } else f1      // all Bibles: found in most of them first
        if (f == null) null
        else if (fetchedWith == flags || error != null) f
        else {
            val res = searchMatchers(searched, flags)
            if (res.isEmpty()) f
            else if (partial) f.filter { h -> res.any { it.containsMatchIn(h.text) } }
            else f.filter { h -> res.all { it.containsMatchIn(h.text) } }
        }
    }
    val kjvHits: List<Hit> = remember(kjvRaw, flags, fetchedWith, popular) {
        val res = if (fetchedWith != flags) searchMatchers(searched, flags) else emptyList()
        val l = kjvRaw.filter { (t, _) -> res.isEmpty() || res.all { it.containsMatchIn(t) } }.map { it.second }
        if (popular) rankHits(l) else l
    }
    val focus = remember { androidx.compose.ui.focus.FocusRequester() }
    FullScreen(onClose) {
        LaunchedEffect(Unit) { focus.requestFocus() }
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().imePadding().padding(16.dp)) {
                OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().focusRequester(focus), label = { Text("Search") },
                    singleLine = true,
                    trailingIcon = { if (query.isNotEmpty()) TextButton({ query = ""; focus.requestFocus() }) { Text("✕") } },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = {
                        if (within && fetched != null && query.isNotBlank() && flags and SEARCH_REGEX == 0 && hits?.isNotEmpty() == true) refined = refined + query.trim()
                        else { fetched = null; run++ }
                    }))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(vertical = 8.dp).horizontalScroll(rememberScrollState())) {
                    // a scope button writes in:... into the search text (and searches again), so that people learn it; it is lit when the text names it
                    val bookLow = bible.books.getOrNull(curBook - 1)?.name?.lowercase() ?: ""
                    val named = inFilters(query).map { it.lowercase() }
                    fun scopeValue(i: Int) = when (i) { 0 -> ""; 1 -> "ot"; 2 -> "nt"; 3 -> bookLow; 4 -> "law"; 5 -> "history"; 6 -> "wisdom"; 7 -> "prophets"; 8 -> "gospels"; 9 -> "letters"; else -> "$bookLow $curChap" }
                    val lit = if (named.isEmpty()) scope else if (named.size == 1) (0..10).firstOrNull { it > 0 && scopeValue(it) == named[0] } ?: -2 else -2
                    fun pickScope(i: Int) {
                        if (query.isBlank()) { scope = i; return }
                        scope = 0
                        query = replaceInFilter(query, scopeValue(i))
                        fetched = null; run++
                    }
                    listOf("Bible", "OT", "NT", "This book", "Law", "History", "Wisdom", "Prophets", "Gospels", "Letters", "This chapter").forEachIndexed { i, s ->
                        if (i == lit) Button({ pickScope(i) }, contentPadding = PaddingValues(horizontal = 12.dp)) { Text(s, maxLines = 1) }
                        else OutlinedButton({ pickScope(i) }, contentPadding = PaddingValues(horizontal = 12.dp)) { Text(s, maxLines = 1) }
                    }
                }
                // All off is a web-like search: the whole word and its forms (ant: ant, ants; love: loved, loveth).  Inside words, Starts and
                // Exact exclude each other; Case is last: most people do not know what case a translation uses
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 8.dp).horizontalScroll(rememberScrollState())) {
                    listOf("Inside words" to SEARCH_INSIDE, "Starts" to SEARCH_START, "Exact" to SEARCH_WORDS, "Regex" to SEARCH_REGEX, "Case" to SEARCH_CASE).forEach { (n, bit) ->
                        androidx.compose.material3.FilterChip(flags and bit != 0, {
                            val mode = SEARCH_INSIDE or SEARCH_START or SEARCH_WORDS
                            flags = if (flags and bit != 0) flags and bit.inv() else if (bit and mode != 0) (flags and mode.inv()) or bit else flags or bit
                        }, { Text(n, maxLines = 1) })
                    }
                    androidx.compose.material3.FilterChip(allBibles, { allBibles = !allBibles; prefs.edit().putBoolean("searchAll", allBibles).apply() }, { Text("All Bibles", maxLines = 1) })
                    androidx.compose.material3.FilterChip(within, { within = !within; if (!within && refined.isNotEmpty()) refined = emptyList() }, { Text("Within results", maxLines = 1) })
                }
                val own = if (usable()) hits?.let { l -> if (refined.isEmpty()) l else l.filter { h -> refined.all { refineMatches(h.text, it, flags) } } } else null
                val viaKjv = (topicName == null || (flags and SEARCH_NARROW) != 0) && own != null && kjv != null && kjvHits.isNotEmpty() && (own.isEmpty() || (partial && showKjv))
                val h0 = if (viaKjv) kjvHits else own
                val topicN = if (!viaKjv && topicName != null && h0 != null && (flags and SEARCH_NARROW) == 0) topicHits.size else 0
                val h = if (h0 != null && topicN > 0) topicHits + (if (partial) emptyList() else h0.filter { x -> topicHits.none { it.book == x.book && it.chapter == x.chapter && it.verse == x.verse } }) else h0
                if (run > 0 && h == null && error == null) Text("Searching…")
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
                if (h != null && error == null) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("${h.size}${if (!viaKjv && truncated && fetchedWith == flags && h.size >= SEARCH_MAX) "+" else ""} verses", Modifier.weight(1f))
                        if (h.size > 1 && !(partial && !viaKjv))
                            TextButton({ popular = !popular; prefs.edit().putBoolean("searchPopular", popular).apply() }, contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)) {
                                Text(if (popular) "Best match first ✓" else "Bible order", fontSize = 14.sp) }
                    }
                    if (viaKjv && kjv != null) Text("${bible.name} has no verse with ${if (partial) "all of " else ""}these words, but the ${kjv.name} does: these verses of the ${kjv.name} are shown here in ${bible.name}.",
                        fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (!viaKjv && partial && kjv != null && kjvHits.isNotEmpty())
                        TextButton({ showKjv = true }, contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)) {
                            Text("${kjvHits.size} verses of the ${kjv.name} have all the words: show them in ${bible.name}", fontSize = 14.sp) }
                    val wide = fetched
                    if (!viaKjv && wide != null && fetchedWith != flags && wide.size > h.size) {
                        val was = listOfNotNull(
                            when (modeRank(fetchedWith)) { 3 -> "Inside words"; 2 -> "Starts"; 1 -> "whole words"; else -> null }.takeIf { modeRank(fetchedWith) > modeRank(flags) },
                            "Case off".takeIf { (fetchedWith and SEARCH_CASE) == 0 && (flags and SEARCH_CASE) != 0 }).joinToString(" and ")
                        Text("${wide.size - h.size} more verses with $was", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (!viaKjv && topicN == 0 && didYouMean.isNotEmpty() && (h.isEmpty() || partial)) {
                        Text("Did you mean", fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        didYouMean.forEach { sg ->
                            TextButton({ query = sg; fetched = null; run++ }, contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)) { Text(sg, fontSize = 16.sp, maxLines = 1) }
                        }
                    }
                    if (fuzzy && h.isNotEmpty()) Text("No verse has the phrase as typed; these have its words close together, in order.", fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (partial && !viaKjv && topicN == 0) Text("No verse has all the words; these verses have some of them.", fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (h.isEmpty() && flags and SEARCH_REGEX != 0 && query.trim().contains(' '))
                        Text("Regex is on, so the whole text is one expression. Turn Regex off to search for several words.",
                            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (h.isEmpty() && query.isNotBlank()) {
                        val tips = buildList {
                            val on = listOfNotNull("Exact".takeIf { flags and SEARCH_WORDS != 0 }, "Case".takeIf { flags and SEARCH_CASE != 0 })
                            if (flags and SEARCH_REGEX != 0) add("Check the pattern: a bracket or backslash that is not closed matches nothing.")
                            else {
                                if (on.isNotEmpty()) add("Turn off ${on.joinToString(" and ")}: they only allow the words as typed.")
                                if (flags and (SEARCH_INSIDE or SEARCH_START) == 0) add("A word is found as a whole word and in its other forms: Inside words also finds it inside other words (merc: mercy), or type merc*.")
                                if (scope != 0 || inFilters(query).isNotEmpty()) add("Search the whole Bible: only part of it is searched now.")
                                add(if (query.trim().contains(' ')) "Try fewer or different words: a verse has to have all of them." else "Try a shorter word, or a part of it with a star: merc* finds mercy and merciful.")
                                add("The words may differ in this Bible: try another one, or a subject (anxiety), a Strong's number (G26) or a place (John 3:16).")
                            }
                        }
                        Text("Nothing found", fontSize = 16.sp, modifier = Modifier.padding(top = 8.dp))
                        tips.forEach { Text(it, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 4.dp)) }
                    }
                    LazyColumn(Modifier.weight(1f)) {
                        itemsIndexed(h) { idx, x ->
                            if (topicN > 0 && (idx == 0 || idx == topicN))
                                Text(if (idx == 0) "About “$topicName”" else "Verses with the words", fontSize = 14.sp, fontStyle = androidx.compose.ui.text.font.FontStyle.Italic,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
                            Column(Modifier.fillMaxWidth().combinedClickable(
                                onClick = { onPick(h, idx, query.trim(), flags, false) },
                                onLongClick = { onPick(h, idx, query.trim(), flags, true) }).padding(vertical = 8.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("${bible.bookName(x.book)} ${x.chapter}:${x.verse}" + (if (x.src.isEmpty()) "" else "   " + (if (x.src.size > 4) "${x.src.size} of $allTotal Bibles" else x.src.joinToString(" "))), Modifier.weight(1f),
                                        fontSize = 14.sp, color = MaterialTheme.colorScheme.primary)
                                    TextButton({ onPick(h, idx, query.trim(), flags, true) }) { Text("New tab", fontSize = 13.sp) }
                                }
                                Text(x.text, fontSize = 16.sp, maxLines = 3)
                            }
                            HorizontalDivider()
                        }
                    }
                } else if (run == 0 && query.isBlank() && history.isNotEmpty()) {
                    Text("Recent searches", fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    LazyColumn(Modifier.weight(1f)) {
                        items(history.size) { i ->
                            TextButton({ query = history[i]; fetched = null; run++ }, contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)) { Text(history[i], fontSize = 17.sp, maxLines = 1) }
                        }
                        item { TextButton({ history = emptyList(); prefs.edit().remove("searchHistory").apply() }) { Text("Clear recent searches", fontSize = 13.sp) } }
                    }
                } else Box(Modifier.weight(1f))
                TextButton(onClose) { Text("Close") }
            }
        }
    }
}

@Composable
fun ModulePicker(mods: List<ModInfo>, comms: List<ModInfo>, current: String, pinned: List<String>, recent: List<String>, onInfo: (ModInfo) -> Unit, onTogglePin: (String) -> Unit,
                 onClose: () -> Unit, onDownload: () -> Unit, onImport: () -> Unit, onImportFolder: () -> Unit, onPick: (ModInfo) -> Unit) {
    val sec = sectionModules(mods, pinned, recent)
    @Composable
    fun Row(m: ModInfo) {
        androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().clickable { onPick(m) }, verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).padding(vertical = 10.dp)) {
                Text(m.label + if (m.label == current) "  (open)" else "", fontSize = 18.sp,
                    color = if (m.label == current) MaterialTheme.colorScheme.primary else Color.Unspecified)
                Text(m.description, fontSize = 14.sp, maxLines = 2)
            }
            val on = m.name in pinned
            TextButton({ onInfo(m) }, contentPadding = PaddingValues(horizontal = 8.dp)) {
                Text("\u24D8", fontSize = 22.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            TextButton({ onTogglePin(m.name) }, contentPadding = PaddingValues(horizontal = 8.dp)) {
                Text(if (on) "\u2605" else "\u2606", fontSize = 22.sp, color = if (on) Color(0xFFE0A000) else MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        HorizontalDivider()
    }
    @Composable
    fun Header(t: String) = Text(t, Modifier.padding(top = 12.dp, bottom = 2.dp), fontSize = 13.sp, color = MaterialTheme.colorScheme.primary)
    FullScreen(onClose) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().imePadding().padding(16.dp)) {
                Text("Bible modules", fontSize = 20.sp, modifier = Modifier.padding(bottom = 4.dp))
                LazyColumn(Modifier.weight(1f)) {
                    if (sec.pinned.isNotEmpty()) { item { Header("Pinned") }; items(sec.pinned) { Row(it) } }
                    if (sec.recent.isNotEmpty()) { item { Header("Recent") }; items(sec.recent) { Row(it) } }
                    if (sec.rest.isNotEmpty()) {
                        if (sec.pinned.isNotEmpty() || sec.recent.isNotEmpty()) item { Header("All modules") }
                        items(sec.rest) { Row(it) }
                    }
                    if (comms.isNotEmpty()) { item { Header("Commentaries") }; items(comms) { Row(it) } }
                }
                Button(onDownload, Modifier.fillMaxWidth().padding(top = 8.dp)) { Text("Download modules…") }
                OutlinedButton(onImport, Modifier.fillMaxWidth()) { Text("Import a module file…") }
                OutlinedButton(onImportFolder, Modifier.fillMaxWidth()) { Text("Import a folder…") }
                TextButton(onClose) { Text("Close") }
            }
        }
    }
}

fun sizeText(b: Long): String = when {
    b >= 1_000_000 -> "%.1f MB".format(b / 1_000_000.0)
    b >= 1000 -> "${b / 1000} KB"
    else -> "$b bytes"
}

/** Details of an installed module, and Remove (asks once more). */
@Composable
fun ModuleInfoDialog(m: ModInfo, bible: Bible?, size: Long, terms: Map<String, String>, onClose: () -> Unit, onRemove: () -> Unit) {
    var confirm by remember { mutableStateOf(false) }
    androidx.compose.material3.AlertDialog(
        onDismissRequest = onClose,
        confirmButton = { TextButton(onClose) { Text("Close") } },
        dismissButton = { if (!confirm) TextButton({ confirm = true }) { Text("Remove\u2026", color = MaterialTheme.colorScheme.error) } },
        title = { Text(m.label, fontSize = 20.sp) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                if (confirm) {
                    Text("Remove ${m.label} from this device? You can download or import it again later.")
                    Row(Modifier.padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onRemove, colors = androidx.compose.material3.ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error)) { Text("Remove") }
                        OutlinedButton({ confirm = false }) { Text("Keep") }
                    }
                } else {
                    @Composable fun line(k: String, v: String) { if (v.isNotBlank()) Text("$k: $v", Modifier.padding(bottom = 4.dp), fontSize = 15.sp) }
                    Text(m.description, Modifier.padding(bottom = 8.dp), fontSize = 16.sp)
                    line("Id", m.name)
                    line("Language", bible?.lang ?: "")
                    line("Books", bible?.books?.size?.toString() ?: "")
                    line("Size on disk", sizeText(size))
                    val labels = mapOf("DistributionLicense" to "Licence", "ShortCopyright" to "Copyright", "Copyright" to "Copyright",
                        "DistributionNotes" to "Notes", "CopyrightNotes" to "Notes", "TextSource" to "Source", "About" to "About and terms of use")
                    if (terms.isEmpty()) line("Copyright / licence", bible?.copyright ?: "")
                    for ((k, v) in terms) {
                        Text(labels[k] ?: k, Modifier.padding(top = 8.dp), fontSize = 13.sp, color = MaterialTheme.colorScheme.primary)
                        Text(v, fontSize = 14.sp)
                    }
                }
            }
        })
}

@Composable
fun NoteDialog(bible: Bible, note: NoteItem, onClose: () -> Unit, onGo: (Int, Int, Int, Boolean) -> Unit) {
    androidx.compose.material3.AlertDialog(
        onDismissRequest = onClose,
        confirmButton = { TextButton(onClose) { Text("Close") } },
        title = { Text(if (note.crossRef) "Cross references, verse ${note.verse}" else "Note, verse ${note.verse}", fontSize = 18.sp) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                if (!note.crossRef && note.text.isNotEmpty()) Text(note.text, fontSize = 16.sp)
                for (r in note.refs) {
                    Column(Modifier.fillMaxWidth().clickable(enabled = r.book > 0) { onGo(r.book, r.chapter, r.verse, false) }.padding(vertical = 8.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(r.label, Modifier.weight(1f), fontSize = 15.sp, color = MaterialTheme.colorScheme.primary)
                            if (r.book > 0) TextButton({ onGo(r.book, r.chapter, r.verse, true) }) { Text("New tab", fontSize = 13.sp) }
                        }
                        if (r.book > 0) Text(bible.verseText(r.book, r.chapter, r.verse), fontSize = 14.sp, maxLines = 4)
                    }
                    HorizontalDivider()
                }
                if (note.crossRef && note.refs.isEmpty()) Text(note.text)
            }
        },
    )
}

@Composable
fun DownloadScreen(store: ModuleStore, prefs: SharedPreferences, onClose: () -> Unit, initialKind: Int = KIND_BIBLE, onInstalled: () -> Unit) {
    var kind by remember { mutableIntStateOf(initialKind) }
    var custom by remember { mutableStateOf(loadCustomRepos(prefs)) }
    var addRepo by remember { mutableStateOf(false) }
    var repo by remember { mutableStateOf(DEFAULT_REPOS[0]) }
    var items by remember { mutableStateOf<List<RepoItem>?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var query by remember { mutableStateOf("") }
    var lang by remember { mutableStateOf("") }          // "" = all languages
    var repoMenu by remember { mutableStateOf(false) }
    var langMenu by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf<String?>(null) }
    var installedTick by remember { mutableIntStateOf(0) }
    var status by remember { mutableStateOf<String?>(null) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()

    LaunchedEffect(repo) {
        items = null; error = null
        try {
            val got = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { RepoClient.list(repo) }
            // start with the phone's language when this repository has modules in it
            val mine = java.util.Locale.getDefault().getDisplayLanguage(java.util.Locale.ENGLISH)
            lang = if (got.any { it.language == mine }) mine else ""
            items = got
        } catch (e: Exception) { error = e.message ?: "Cannot read the repository" }
    }
    fun install(it: RepoItem) {
        scope.launch {
            busy = "Downloading ${it.id}…"; status = null
            try {
                val err = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                    val zip = RepoClient.download(repo, it.id) { n, t ->
                        busy = "Downloading ${it.id}… " + (if (t > 0) "${n * 100 / t}%" else "${n / 1024} KB")
                    }
                    store.importPackage(zip, it.id + ".zip")
                }
                status = err ?: "${it.id} installed"
                if (err == null) { installedTick++; onInstalled() }
            } catch (e: Exception) { status = e.message ?: "Download failed" }
            busy = null
        }
    }

    FullScreen(onClose) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().imePadding().padding(16.dp)) {
                Text("Download modules", fontSize = 20.sp)
                Box {
                    OutlinedButton({ repoMenu = true }, Modifier.fillMaxWidth()) { Text(repo.name, maxLines = 1) }
                    androidx.compose.material3.DropdownMenu(repoMenu, { repoMenu = false }) {
                        (DEFAULT_REPOS + custom).forEach { r ->
                            androidx.compose.material3.DropdownMenuItem(text = { Text(r.name) },
                                onClick = { repo = r; repoMenu = false })
                        }
                        HorizontalDivider()
                        androidx.compose.material3.DropdownMenuItem(text = { Text("Add a repository\u2026", color = MaterialTheme.colorScheme.primary) },
                            onClick = { repoMenu = false; addRepo = true })
                    }
                }
                if (repo in custom) Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(repo.url, Modifier.weight(1f), fontSize = 12.sp, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    TextButton({
                        custom = custom - repo; saveCustomRepos(prefs, custom); repo = DEFAULT_REPOS[0]
                    }) { Text("Remove", color = MaterialTheme.colorScheme.error) }
                }
                if (addRepo) AddRepoDialog(custom + DEFAULT_REPOS, { addRepo = false }) { r ->
                    custom = custom + r; saveCustomRepos(prefs, custom); repo = r; addRepo = false
                }
                Row(Modifier.fillMaxWidth().padding(top = 4.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("Bibles" to KIND_BIBLE, "Commentaries" to KIND_COMMENTARY, "Dictionaries" to KIND_DICTIONARY).forEach { (n, k) ->
                        androidx.compose.material3.FilterChip(kind == k, { kind = k; lang = "" }, { Text(n, maxLines = 1, fontSize = 13.sp) })
                    }
                }
                val all = items?.filter { it.kind == kind }
                if (all != null) {
                    val langs = remember(all) { all.map { it.language }.distinct().sorted() }
                    Row(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Box(Modifier.weight(1f)) {
                            OutlinedButton({ langMenu = true }, Modifier.fillMaxWidth()) { Text(if (lang.isEmpty()) "All languages" else lang, maxLines = 1) }
                            androidx.compose.material3.DropdownMenu(langMenu, { langMenu = false }) {
                                androidx.compose.material3.DropdownMenuItem(text = { Text("All languages") }, onClick = { lang = ""; langMenu = false })
                                langs.forEach { l ->
                                    androidx.compose.material3.DropdownMenuItem(text = { Text(l) }, onClick = { lang = l; langMenu = false })
                                }
                            }
                        }
                    }
                    OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().padding(top = 4.dp),
                        label = { Text("Filter by name") }, singleLine = true)
                    val shown = all.filter { (lang.isEmpty() || it.language == lang) &&
                        (query.isBlank() || it.id.contains(query, true) || it.description.contains(query, true)) }
                    Text("${shown.size} of ${all.size} modules", fontSize = 13.sp, modifier = Modifier.padding(top = 4.dp))
                    LazyColumn(Modifier.weight(1f)) {
                        items(shown) { m ->
                            val inst = remember(installedTick, m) { store.isInstalled(m.id) }
                            Column(Modifier.fillMaxWidth().clickable(enabled = busy == null && !inst) { install(m) }.padding(vertical = 8.dp)) {
                                Text(m.id + (if (inst) "  (installed)" else ""), fontSize = 17.sp,
                                    color = if (inst) MaterialTheme.colorScheme.primary else Color.Unspecified)
                                Text(m.description + " · " + (if (m.lexicon) "Strong's / lexicon" else m.language), fontSize = 13.sp, maxLines = 2)
                            }
                            HorizontalDivider()
                        }
                    }
                } else {
                    Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                        Text(error ?: "Loading the list…", color = if (error != null) MaterialTheme.colorScheme.error else Color.Unspecified)
                    }
                }
                busy?.let { Text(it, Modifier.padding(vertical = 4.dp)) }
                status?.let { Text(it, Modifier.padding(vertical = 4.dp)) }
                Text("Tap a module to install it.", fontSize = 12.sp)
                TextButton(onClose) { Text("Close") }
            }
        }
    }
}

/** Asks for the address of a Sword repository (the folder that holds mods.d.tar.gz and packages/), checks it, and hands it back. */
@Composable
fun AddRepoDialog(existing: List<Repo>, onClose: () -> Unit, onAdd: (Repo) -> Unit) {
    var name by remember { mutableStateOf("") }
    var url by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    fun check() {
        val u = cleanRepoUrl(url)
        if (existing.any { it.url.equals(u, true) }) { error = "That repository is already in the list."; return }
        val r = Repo(name.trim().ifBlank { u.substringAfter("://").substringBefore('/') }, u)
        scope.launch {
            busy = true; error = null
            try {
                val n = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { RepoClient.list(r).size }
                if (n == 0) error = "That address answered, but it lists no Bible modules." else onAdd(r)
            } catch (e: Exception) { error = (e.message ?: "Cannot read that address") + "\nIt needs to hold mods.d.tar.gz and a packages folder, like a CrossWire repository." }
            busy = false
        }
    }
    androidx.compose.material3.AlertDialog(onDismissRequest = { if (!busy) onClose() },
        confirmButton = { TextButton({ check() }, enabled = !busy && url.isNotBlank()) { Text(if (busy) "Checking\u2026" else "Add") } },
        dismissButton = { TextButton(onClose, enabled = !busy) { Text("Cancel") } },
        title = { Text("Add a repository", fontSize = 18.sp) },
        text = {
            Column {
                OutlinedTextField(url, { url = it }, Modifier.fillMaxWidth(), label = { Text("Address") }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Uri))
                OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth().padding(top = 8.dp), label = { Text("Name (optional)") }, singleLine = true)
                if (url.trim().startsWith("http://")) Text("This address is not encrypted: others on the network can see what you download.", Modifier.padding(top = 8.dp), fontSize = 13.sp)
                error?.let { Text(it, Modifier.padding(top = 8.dp), color = MaterialTheme.colorScheme.error, fontSize = 13.sp) }
            }
        })
}

@Composable
fun SettingsDialog(look: Look, dark: Boolean, lex: Lexicons, mods: List<ModInfo>, fallback: String, onFallback: (String) -> Unit, onLook: (Look) -> Unit, onClose: () -> Unit) {
    FullScreen(onClose) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.systemBarsPadding().imePadding().padding(16.dp).verticalScroll(rememberScrollState())) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("Settings", fontSize = 20.sp, modifier = Modifier.weight(1f))
                    TextButton(onClose) { Text("Done") }
                }
                Text("Text size  ${look.fontSize.toInt()}", Modifier.padding(top = 12.dp))
                androidx.compose.material3.Slider(look.fontSize, { onLook(look.copy(fontSize = Math.round(it).toFloat())) },
                    valueRange = 12f..32f)
                Text("Line spacing  ${"%.2f".format(look.lineFactor)}")
                androidx.compose.material3.Slider(look.lineFactor, { onLook(look.copy(lineFactor = Math.round(it * 20f) / 20f)) },
                    valueRange = 1.1f..2.1f)
                Text("Font", Modifier.padding(top = 4.dp))
                var fontMenu by remember { mutableStateOf(false) }
                Box {
                    OutlinedButton({ fontMenu = true }, Modifier.fillMaxWidth()) { Text(FONT_NAMES[look.font.coerceIn(0, FONT_NAMES.size - 1)]) }
                    androidx.compose.material3.DropdownMenu(fontMenu, { fontMenu = false }) {
                        FONT_NAMES.forEachIndexed { i, n ->
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text((if (i == look.font) "\u2713 " else "    ") + n, fontFamily = fontFamilyFor(i)) },
                                onClick = { fontMenu = false; onLook(look.copy(font = i)) })
                        }
                    }
                }
                Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("E-ink screen", Modifier.weight(1f))
                    androidx.compose.material3.Switch(look.eink, { onLook(look.copy(eink = it)) })
                }
                if (look.eink) Text("Black on white, no animation. Tap the left or right edge of the page, or press the volume or page keys, to turn a page.",
                    fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (!look.eink) {
                    Text("Theme", Modifier.padding(top = 12.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("System" to 0, "Light" to 1, "Dark" to 2).forEach { (n, v) ->
                            if (look.theme == v) Button({ }) { Text(n) } else OutlinedButton({ onLook(look.copy(theme = v)) }) { Text(n) }
                        }
                    }
                }
                Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Words of Jesus in red", Modifier.weight(1f))
                    androidx.compose.material3.Switch(look.redLetters, { onLook(look.copy(redLetters = it)) })
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Verse numbers in copied text", Modifier.weight(1f))
                    androidx.compose.material3.Switch(look.copyNums, { onLook(look.copy(copyNums = it)) })
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Each verse on its own line", Modifier.weight(1f))
                    androidx.compose.material3.Switch(look.verseLines, { onLook(look.copy(verseLines = it)) })
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Color words that have a Strong's number", Modifier.weight(1f))
                    androidx.compose.material3.Switch(look.strongColor, { onLook(look.copy(strongColor = it)) })
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Show the original Greek or Hebrew word after the words (needs the Strong's dictionaries)", Modifier.weight(1f))
                    androidx.compose.material3.Switch(look.original, { onLook(look.copy(original = it)) })
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Show Strong's numbers in the text", Modifier.weight(1f))
                    androidx.compose.material3.Switch(look.strongNums, { onLook(look.copy(strongNums = it)) })
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Previous / Next only at the end of the chapter", Modifier.weight(1f))
                    androidx.compose.material3.Switch(look.navAtEnd, { onLook(look.copy(navAtEnd = it)) })
                }
                for ((feature, title) in listOf("GreekDef" to "Strong's Greek dictionary", "HebrewDef" to "Strong's Hebrew dictionary")) {
                    val choices = lex.choices(feature)
                    if (choices.size > 1) {
                        var cur by remember { mutableStateOf(lex.current(feature)) }
                        var open by remember { mutableStateOf(false) }
                        Text(title, Modifier.padding(top = 12.dp))
                        Box {
                            OutlinedButton({ open = true }, Modifier.fillMaxWidth()) {
                                Text(choices.firstOrNull { it.first == cur }?.second ?: "", maxLines = 1,
                                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                            }
                            androidx.compose.material3.DropdownMenu(open, { open = false }) {
                                for ((conf, label) in choices) androidx.compose.material3.DropdownMenuItem(
                                    text = { Text((if (conf == cur) "\u2713 " else "    ") + label) },
                                    onClick = { open = false; cur = conf; lex.choose(feature, conf) })
                            }
                        }
                    }
                }
                // the Bible a search also looks in when the open one has no verse with the words (people think in KJV words)
                run {
                    var open by remember { mutableStateOf(false) }
                    val cur = mods.firstOrNull { it.name.equals(fallback, true) || it.label.equals(fallback, true) }
                    Text("Search fallback Bible", Modifier.padding(top = 12.dp))
                    Text("When your Bible has no verse with the words, a search also looks here and shows those verses in your Bible.",
                        fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Box {
                        OutlinedButton({ open = true }, Modifier.fillMaxWidth()) {
                            Text(if (fallback == "none") "None" else cur?.label ?: "$fallback (not installed)", maxLines = 1,
                                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                        }
                        androidx.compose.material3.DropdownMenu(open, { open = false }) {
                            androidx.compose.material3.DropdownMenuItem(text = { Text((if (fallback == "none") "\u2713 " else "    ") + "None") },
                                onClick = { open = false; onFallback("none") })
                            for (m in mods) androidx.compose.material3.DropdownMenuItem(
                                text = { Text((if (m == cur) "\u2713 " else "    ") + m.label) },
                                onClick = { open = false; onFallback(m.name) })
                        }
                    }
                }
                HorizontalDivider(Modifier.padding(vertical = 12.dp))
                Text(buildAnnotatedString {
                    withStyle(SpanStyle(fontSize = (look.fontSize * 0.62f).sp, baselineShift = androidx.compose.ui.text.style.BaselineShift.Superscript)) { append("16") }
                    append("\u2009For God so loved the world, that he gave his only Son, ")
                    withStyle(SpanStyle(color = if (look.redLetters) (if (dark) Color(0xFFFF8A80) else Color(0xFFB3261E)) else Color.Unspecified)) {
                        append("that whoever believes in him should not perish but have eternal life.")
                    }
                }, fontSize = look.fontSize.sp, lineHeight = (look.fontSize * look.lineFactor).sp,
                    fontFamily = fontFamilyFor(look.font))
            }
        }
    }
}

@Composable
fun StrongsDialog(lex: Lexicons, store: ModuleStore, bible: Bible, numbers: String, word: String, onFind: (String) -> Unit, onClose: () -> Unit) {
    var tick by remember { mutableIntStateOf(0) }
    var busy by remember { mutableStateOf<String?>(null) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val keys = numbers.split(' ').filter { it.isNotBlank() }
    val entries = remember(numbers, tick) { keys.map { it to lex.entry(it) } }
    val missing = entries.any { it.second == null }
    val studies = remember { androidx.compose.runtime.mutableStateMapOf<String, String>() }       // the word study of a number, once asked for

    fun fetch() {
        scope.launch {
            try {
                for (id in listOf("StrongsGreek", "StrongsHebrew")) {
                    if (store.lexiconConf(if (id.endsWith("Greek")) "GreekDef" else "HebrewDef") != null) continue
                    busy = "Downloading $id…"
                    val err = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                        store.importStream(RepoClient.download(DEFAULT_REPOS[0], id) { _, _ -> }.inputStream())
                    }
                    if (err != null) { busy = err; return@launch }
                }
                lex.reset(); tick++; busy = null
            } catch (e: Exception) { busy = e.message ?: "Download failed" }
        }
    }

    androidx.compose.material3.AlertDialog(
        onDismissRequest = onClose,
        confirmButton = { TextButton(onClose) { Text("Close") } },
        title = { Text("$numbers   $word", fontSize = 18.sp) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                for ((k, e) in entries) {
                    if (keys.size > 1) Text(k, color = MaterialTheme.colorScheme.primary, fontSize = 15.sp)
                    when {
                        e == null -> Text("No Strong's ${if (k.firstOrNull()?.uppercaseChar() == 'G') "Greek" else "Hebrew"} dictionary is installed.")
                        e.isEmpty() -> Text("No entry for $k in this dictionary.")
                        else -> Text(e, fontSize = 15.sp)
                    }
                    Row {
                        TextButton({ onFind(k) }, contentPadding = PaddingValues(horizontal = 0.dp)) { Text("Find verses with $k") }
                        androidx.compose.foundation.layout.Spacer(Modifier.width(16.dp))
                        if (k !in studies) TextButton({
                            studies[k] = "\u2026"
                            scope.launch { studies[k] = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { Native.studyWord(bible.handle, k) } }
                        }, contentPadding = PaddingValues(horizontal = 0.dp)) { Text("Word study") }
                    }
                    studies[k]?.let { st -> WordStudyText(st, bible.name) }
                    HorizontalDivider(Modifier.padding(vertical = 8.dp))
                }
                if (missing) {
                    Button({ fetch() }, enabled = busy == null || busy!!.startsWith("Cannot") || busy!!.contains("fail", true),
                        modifier = Modifier.fillMaxWidth()) { Text("Download Strong's dictionaries") }
                }
                busy?.let { Text(it, Modifier.padding(top = 8.dp)) }
            }
        },
    )
}

/** The result of a word study (see StudyText): how often the word is used and what it is translated with. */
@Composable
fun WordStudyText(raw: String, module: String) {
    if (raw == "\u2026") { Text("Counting\u2026", fontSize = 14.sp); return }
    val lines = raw.lines().filter { it.isNotEmpty() }
    val head = lines.firstOrNull { it.startsWith("S\t") }?.split('\t') ?: return
    val verses = head[1].toIntOrNull() ?: 0
    Text("Used in $verses verses (${head[2]} times) of $module" + if (verses > 0) ": ${head[3]} in the Old Testament, ${head[4]} in the New." else "", fontSize = 14.sp, color = MaterialTheme.colorScheme.primary)
    if (verses == 0) { Text("This version may not mark the words with Strong's numbers.", fontSize = 13.sp); return }
    val rend = lines.filter { it.startsWith("R\t") }.map { it.split('\t') }
    if (rend.isNotEmpty()) {
        Text("Translated as", Modifier.padding(top = 6.dp), fontSize = 13.sp)
        Text(rend.joinToString(", ") { "${it[1]} (${it[2]})" }, fontSize = 14.sp)
    }
}

/** A full-screen page drawn over the reader (not a separate dialog window, so the system bar insets work); Back closes it. */
@Composable
fun FullScreen(onClose: () -> Unit, content: @Composable () -> Unit) {
    androidx.activity.compose.BackHandler(onBack = onClose)
    // the page covers the reader: touches that land on it must not reach what is underneath
    Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { } }) { content() }
}

@Composable
fun PrevNext(onPrev: () -> Unit, onNext: () -> Unit) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        OutlinedButton(onPrev) { Text("< Previous", maxLines = 1, softWrap = false) }
        OutlinedButton(onNext) { Text("Next >", maxLines = 1, softWrap = false) }
    }
}

/** The file name behind a picked document. */
fun displayName(context: android.content.Context, uri: android.net.Uri): String {
    context.contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) c.getString(0)?.let { return it }
    }
    return uri.lastPathSegment ?: "module"
}

/** Under the tabs while a search is active: the word being highlighted, which hit this is, previous / next, and clear. */
@Composable
fun HitBar(term: String, position: String, hasPrev: Boolean, hasNext: Boolean, onPrev: () -> Unit, onNext: () -> Unit, onClear: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("\u201C$term\u201D  $position", Modifier.weight(1f), fontSize = 14.sp, maxLines = 1,
            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        TextButton(onPrev, enabled = hasPrev, contentPadding = PaddingValues(horizontal = 10.dp)) { Text("\u2039 Prev") }
        TextButton(onNext, enabled = hasNext, contentPadding = PaddingValues(horizontal = 10.dp)) { Text("Next \u203A") }
        TextButton(onClear, contentPadding = PaddingValues(horizontal = 10.dp)) { Text("\u2715") }
    }
}

/** Black on white with a few greys: the colour scheme of the e-ink mode (nothing tinted, nothing that is only a shade of purple). */
val EInkColors = lightColorScheme(
    primary = Color.Black, onPrimary = Color.White, primaryContainer = Color(0xFFE6E6E6), onPrimaryContainer = Color.Black,
    secondary = Color.Black, onSecondary = Color.White, secondaryContainer = Color(0xFFE6E6E6), onSecondaryContainer = Color.Black,
    tertiary = Color.Black, onTertiary = Color.White, tertiaryContainer = Color(0xFFE6E6E6), onTertiaryContainer = Color.Black,
    background = Color.White, onBackground = Color.Black, surface = Color.White, onSurface = Color.Black,
    surfaceVariant = Color(0xFFEDEDED), onSurfaceVariant = Color(0xFF111111), surfaceTint = Color.White,
    inverseSurface = Color.Black, inverseOnSurface = Color.White, inversePrimary = Color.White,
    error = Color.Black, onError = Color.White, errorContainer = Color(0xFFE6E6E6), onErrorContainer = Color.Black,
    outline = Color.Black, outlineVariant = Color(0xFF808080), scrim = Color.Black,
    surfaceBright = Color.White, surfaceDim = Color(0xFFF2F2F2), surfaceContainerLowest = Color.White, surfaceContainerLow = Color.White,
    surfaceContainer = Color.White, surfaceContainerHigh = Color.White, surfaceContainerHighest = Color(0xFFEDEDED),
)

/** No coasting after a swipe: on e-ink every frame of a fling is a redraw. */
object NoFling : androidx.compose.foundation.gestures.FlingBehavior {
    override suspend fun androidx.compose.foundation.gestures.ScrollScope.performFling(initialVelocity: Float): Float = initialVelocity
}
