# MKBible

**Free Bible reading programs: on your computer, on your phone and on your own web site.**

MKBible reads the common free Bible module formats (Sword, MySword, theWord, OSIS, Zefania, USFM and more) and gives you
the same careful reading engine in three forms. It needs no account, shows no ads and collects nothing: your Bibles,
notes and highlights stay on your device. It is free software (GNU GPL version 3).

<p align="center"><img src="docs/mkbible.png" alt="MKBible, light theme, with some text selected" width="720"></p>

| | | |
|---|---|---|
| **[On your computer](#mkbible-for-linux-and-windows)** | **[On your phone](#mkbible-for-android)** | **[On your web site](#mkbible-web)** |
| A graphical reader for Linux and Windows, and a text mode reader for the terminal | An Android app that works offline, with the World English Bible built in | A small server program and a script that show a verse when a visitor points at a reference |

More with screenshots: <https://bible.lilacway.com/mkbible/>

**Guides:** the [desktop guide](docs/desktop-guide.md) (searching, study tools, notes and highlights, reading plans, sync, shortcuts) and the [web guide](docs/web-guide.md) (verses on hover, a reader page, search and the requests), each with screenshots; [docs/README.md](docs/README.md) lists what to look for by what you want to do.

## Which file do I need?

Everything is on the [releases page](https://github.com/mythicalkingdom/mkbible/releases/latest). Each file name says what it is.

| I want to... | Download |
|---|---|
| Read on an **Android phone or tablet** | `mkbible-<version>-universal.apk` (works on every phone); `-arm64-v8a.apk` is smaller and fits nearly all current phones. Open the file on the phone and allow the installation. Needs Android 7.0 or newer. |
| Read on a **Windows** PC | `mkbible-<version>-setup.exe` (64-bit Windows) |
| Read on **Linux** (Debian, Ubuntu and relatives) with the graphical reader | `mkbible-gui_<version>_amd64.deb` (`sudo apt install ./file.deb`) |
| Use the **command line tools** and the text mode reader on Linux, with no desktop | `mkbible_<version>_amd64.deb` (Intel/AMD) or `mkbible_<version>_arm64.deb` (ARM) |
| Show verses on **my own web site** | `mkbible-web_<version>_amd64.deb` (Intel/AMD) or `mkbible-web_<version>_arm64.deb` (ARM: many VPS plans, a Raspberry Pi) |

Not sure what your server is? `dpkg --print-architecture` prints `amd64` or `arm64`.

The Bible texts are separate files called *modules*. The programs download free ones (public domain and open licences)
from the CrossWire and eBible.org repositories and show each module's licence; the World English Bible is built into
the Android app.

## MKBible for Linux and Windows

A quiet, uncluttered reader: a centered reading column in a serif face, red letters for the words of Jesus, small verse
numbers, and light and dark themes. It opens the module formats directly, so there is nothing to convert.

<p align="center">
<img src="docs/mkbible-strongs.png" alt="Dark theme with a Strong's pop-up" width="48%">
<img src="docs/mkbible-goto.png" alt="The book and chapter picker" width="48%">
</p>

* **Tabs:** several texts open at once, each with its own module, location and search. Ctrl+T opens a new tab (a copy of
  this one), Ctrl+W closes it, Ctrl+Shift+T brings back the last closed tab, drag a tab to move it, Ctrl+Tab and
  Ctrl+1 .. 9 switch. To open a reference somewhere else: in a cross reference pop-up click *new tab* (or Ctrl+click the
  reference), Ctrl+click or middle-click a search hit, or right-click any verse for "open in a new tab" and "open it in
  another version". The tabs are restored next time.
* **Go to:** the button next to the arrows (or Ctrl+G) opens every book as a grid with the chapters of the chosen book
  beside it: two clicks to any chapter.
* **Search:** type words the way you would in a web search (Ctrl+F; recent searches drop down from the empty box). See [Searching](#searching) for what you can type, with examples. Chips under the toolbar choose where to search and how; the hits are highlighted and a click goes there.
* **Strong's numbers:** in a module that carries them (the Sword KJV with Strong's, for example) words with a number
  are underlined under the mouse, and a click opens the Greek or Hebrew dictionary entry.
* **Notes:** footnotes (\*) and cross references (†) are marked in the text; a click opens a pop-up with the note or the
  referenced verses. View, Hide cross references (Ctrl+R) removes the † marks.
* **Parallel versions:** View, Add a parallel version... shows a second (and a third) version beside the one of the tab, verse
  by verse in rows so that the same verse is always at the same height. View, Remove the parallel versions ends it;
  it is remembered. Headings come from the first version only.
* **Interlinear:** Settings, Interlinear puts the original word (Greek or Hebrew, with its transliteration if you like) under each
  English word that has a Strong's number, in a module that carries them (the Sword KJV): a phrase with one number gets it once.
  It is the Strong's dictionary's word for the number, not a separate Greek or Hebrew text. On Android the original word follows the
  English word in small type (a setting in the text settings). Both need the Strong's dictionaries.
* **Reading options** (Settings; on Android in the text settings, all off by default): each verse on its own line, words that have a
  Strong's number in a soft blue, and the Strong's numbers shown small after their words (G26).
* **Reading plans:** View, Reading plans... (the same plans as the Android app): pick one, see what to read next, double-click a
  chapter to read it, tick the days off; it tells you when you are behind and can start again from today. On Android the plan can remind
  you every day at a time you choose (a notification with the day's reading; none when today's reading is done).
* **Cross references:** right-click a verse, Cross references... lists the places the Treasury of Scripture Knowledge (module TSK, public domain) gives for it,
  in groups under the words of the verse, with their text; go to one, tag a selection (for a lesson list or a handout), copy them or search the Bible for the words of a group.
  On Android tap a verse number, Cross references.
* **Compare verses:** right-click a verse, Compare this verse in all versions... shows it in every installed version, one under the other,
  and copies them all. On Android tap a verse number, Compare in all versions (tap a version's name to open the verse in it).
* **Back and Forward:** each tab remembers the chapters you read. Desktop: Alt+Left and Alt+Right (also in the View menu); Android: the
  phone's back button steps back through them, and the menu shows Back and Forward.
* **Word study:** tap a word with a Strong's number, then Word study: how many verses use the original word (Old and New Testament),
  what it is translated with in this version and how often, and its dictionary entry (versions without Strong's numbers have none).
* **Commentary on a verse (Android):** tap a verse number, then the name of an installed commentary to read what it says about that verse
  (a commentary entry often covers several verses; Open in a tab shows the whole book).
* **Verse of the day:** one of the best known verses (the list that ranks search results), a different one each day and the same on the
  desktop and on Android, in the version you have open. Desktop: View, Verse of the day (it can also open at start). Android: the menu
  shows it, and can send a notification every day at a time you choose (off until you turn it on).
* **Tags:** give a verse tags of your own (prayer, anxiety, memorize): right-click it on the desktop, or tap its number on Android.
  The bookmarks and notes list can be filtered by tag and searched; tags travel in the export file with the notes.
* **Sync without an account:** View, Sync (desktop) or the menu, Sync (Android): choose a folder that your own tool (Syncthing,
  Nextcloud, Dropbox, OneDrive, a memory stick) carries to your other devices. MKBible keeps `mkbible-sync.txt` there with your bookmarks,
  highlights, notes, tags and reading plan, and merges it when it starts, when you return to the app and when you change something;
  for each verse the version changed last wins. Removing a verse from the list asks whether to remove it everywhere or only here.
* **Reading aids:** right-click a verse to bookmark it (★), highlight it in one of five colours, or add a note (✎). The list of bookmarks and notes can be limited to one colour of highlight.
  They belong to the verse, not to a module, so they show in every version. View, Bookmarks and notes... lists them,
  and exports or imports them as a text file that the Android app reads too. *Handout...* makes a PDF (A4 or Letter) or a Markdown file of the verses in the list,
  with their words, notes and tags, for a lesson or a small group: limit the list to a tag or a colour first. On Android the Bookmarks and notes screen has the same Handout, to share or save.
* **Dictionaries and commentaries:** View, Dictionaries... browses the dictionaries and lexicons in your module folders
  (Sword, MySword and theWord formats, the Strong's ones too); a Sword commentary opens like a Bible.
* **Select and copy:** drag across the text (or double-click a word) and press Ctrl+C. With nothing selected the whole
  chapter is copied. Settings, Copy with verse numbers chooses whether numbers are included.
* **Download modules:** Settings, Download modules... lists what the built in repositories offer (CrossWire main, beta,
  attic, Wycliffe and Lockman, eBible.org as Sword modules, and eBible.org's USFM Bibles), with a language drop-down and
  a search box. Locked modules (those that need a purchased key) are not listed. Add repositories in `mkbible.cfg` as
  `repo.1 = Name | sword | https://host/path` (or `ebible` for an eBible.org style Scriptures folder).
* **Manage modules:** Settings, Manage modules... shows each module's details (description, language, version, size,
  copyright, its own About and terms text) and removes the ones you no longer want.
* Text size, reading font, HiDPI screens, your own module folders, and a module list that shows your pinned modules (★)
  first, then the last five you opened.

The configuration is kept in `~/.config/mkbible/mkbible.cfg` (`%APPDATA%\mkbible` on Windows). On Windows the
installer sets everything up; downloads use Windows' own HTTPS, so no OpenSSL is needed, and MySword and theWord
modules use the `winsqlite3.dll` that Windows 10 and 11 include. The Windows version has had less testing than the Linux one.

### Searching

Search works like a web search, and the same words work in the desktop reader, the Android app, the text reader and
MKBible Web. Type what you remember; add the signs below when you want to be exact. (A fuller guide with screenshots:
[docs/desktop-guide.md](docs/desktop-guide.md#4-search).)

| You type | You get | Like in a web search |
|---|---|---|
| `love` | verses with *love* as a whole word and in its other forms (*loves*, *loved*, *loving*, *loveth*), not inside other words (*beloved*, *glove*); `ant` finds *ant* and *ants*, not *plant* or *servant* | a plain word |
| `love` with the **Inside words** chip, `lov*` | the letters anywhere in a word (*beloved*, *clove*), or words that begin so | partial match |
| `faith works` | verses with **both** words, in any order (if none has both, the verses with some of them, marked as such) | words together mean AND |
| `"love one another"` | exactly that phrase; a single word in quotes is exactly that word (not *loved*) | `"quotes"` |
| `faith -works` | verses with *faith* and without *works* (quote it, `-"works"`, to leave out only that exact word) | `-word` |
| `love OR charity` | verses with either word | `OR` (capitals) |
| `(love OR charity) neighbour` | *neighbour* and one of the two | brackets |
| `faith AND works` | the same as `faith works` | `AND` (optional) |
| `lov*`, `*ing`, `l*ve` | `*` is any letters | wildcard |
| `"the * of God"` | between spaces in a phrase, `*` is any one word | wildcard in a phrase |
| `faith NEAR/3 works` | the words at most 3 words apart, any order (`NEAR` alone: 5). `God NEAR/2 love NEAR/6 world` chains | `AROUND(3)` |
| `love in:nt` | only in the New Testament | `site:` |
| `faith in:james` | only in a book (`in:"1 cor"`, `in:"song of songs"`) | `site:` |
| `grace in:"romans 1-8"` | only in chapters 1 to 8 (`in:"john 3"` is one chapter, `in:genesis-deuteronomy` a run of books) | `site:` |
| `peace in:gospels` | `ot`, `nt`, `law`, `history`, `wisdom`, `prophets`, `gospels`, `letters` (`scope:` is the same) | `site:` |
| `(faith OR hope) NEAR/4 love in:nt -brotherly` | all of it together | combining operators |
| `anxiety`, `when I am afraid` | a subject: the verses about it first (from `data/topics.txt`), then verses with the words | featured results |
| `John 3:16`, `ps 23` | goes there, it is a place | a direct answer |
| `G26`, `H1254` | every verse where that Strong's number is used (through the fallback Bible when yours has no numbers) | |
| `"created heavens and earth"` | when no verse has the phrase as typed, verses with its words close together and in order | "did you mean" |

* Use capital letters for `OR`, `AND` and `NEAR` (*or* and *near* are words of the Bible); in quotes they are plain words.
* The scope chips (Bible, OT, NT, This book, Law, History, Wisdom, Prophets, Gospels, Letters, This chapter) **write the
  `in:` into the search box** when you click them, so you learn the words as you use the buttons. What you type wins.
* More chips: *Best match first* (the verses with your words as typed first, then the words close together, then the rest; the well known verses and the shorter verses first inside each group; on by default, switch off for Bible order), *All Bibles* (every installed
  Bible at once, each verse listing the Bibles that have it), *Within results* (the next search looks only in the verses already found, to narrow step by step), *Starts*
  (*own* finds own, owns, owner, not *down*), *Words* (exactly the word), *Case* and *Regex* (a regular expression).
* No hit? MKBible says why and suggests: a close spelling (*Moses* for *Mosses*), a wider scope, the Starts option, or the
  King James (or the Bible chosen in Settings) when your version words things differently.
* Searches take a fraction of a second: the plain text of each Bible is kept in a cache folder (`~/.cache/mkbible/text` on Linux),
  made in the background on the first start and again when a module changes; `MKBIBLE_NOCACHE=1` turns it off.
* MKBible Web answers the same text at `/search?q=...` (`q=love+in:nt`), see [web/README.md](web/README.md#search).

### The text mode reader

<p align="center"><img src="docs/mkbiblet.png" alt="mkbiblet showing Genesis 1" width="640"></p>

`mkbiblet [module]` is a reader for a terminal or an SSH session (about 80x24 or larger). The menu bar and a key hint
line are always visible, so nothing has to be remembered. It reads any module the library can open and, without an
argument, resumes where you left off.

| Key | Action |
| --- | --- |
| Left / Right | previous / next chapter |
| Up / Down / PgUp / PgDn / Home / End | scroll the chapter |
| Alt+B | pick a book (all 66), then a chapter |
| `[` / `]` (Alt+Left / Alt+Right) | back / forward through the chapters read |
| Alt+V | the verse of the day (the same as in the other readers) |
| Alt+P | reading plans: start one, see the days, mark them read (the same plan and progress as the graphical reader) |
| Alt+N | the bookmarks, highlights and notes made in the other readers; Enter goes to the verse |
| Alt+O | pick a module from the configured module paths |
| Alt+C | copy the chapter to the system clipboard |
| `/` | search the whole Bible, a testament, a part of it, the current book or the current chapter (plain text or regular expression) |
| n / N (F3 / Shift+F3) | next / previous hit |
| F10 or Esc, Alt+letter | the menu bar (File, Go, Search, Edit, Settings, Help) |
| F1 | key list |
| q | quit |

Settings, Sync folder... uses the same sync folder as the other readers (see Sync above): the plan, bookmarks and notes are merged at the start and with Sync now.

File, Module Paths... edits the module folders and Settings, Colors... changes the screen colors. `mkbiblet` is for
Unix-like systems only.

### Command line tools

The same package installs tools that convert, inspect and build Bible modules:

* `bibconv`, `dictconv` convert modules between formats. `bibimp` builds a Sword module from an `imp` text file (what Sword's
  `mod2imp` writes), `bibdump` dumps a module in the same layout, `bibmk` tries the markup translator.
* `bibepub` exports any module as an EPUB 3 book: `bibepub NASB1995 -o nasb.epub`. One file per book, a nested table
  of contents, verse numbers as small superscripts, words of Jesus in red, headings and poetry kept, footnotes as
  pop-up notes. `-t "Title"` sets the title, `-s` makes the contents books only, `-N` leaves the footnotes out,
  `-k <key>` unlocks an enciphered module.

### Formats

| Kind | Formats |
|---|---|
| Bibles | Sword (zText, RawText, LZSS / ZIP / bzip2, ciphers; no Apocrypha books, see License; Sword commentaries open like a Bible and are marked "(commentary)" in the module lists), MySword, theWord, STEP / QuickVerse, verse-per-line `.vpl`, OSIS, Zefania XML (and Haggai XML), USFX, USFM and USX 2 / 3 (folder or zip), Beblia XML, Unbound Bible text |
| Dictionaries | Sword zLD, MySword `.dct.mybible`, theWord `.dct.twm` |
| Commentaries, books | theWord `.cmt.twm`, `.gbk.twm` |

The markup translator converts verse text between OSIS, ThML, GBF, MySword, theWord, STEP RTF, USFM, USFX, USX,
Zefania, HTML, TEI and plain text, keeping notes, headings, italics, words of Jesus, cross references, Strong's numbers
and morphology wherever the target can carry them.

## MKBible for Android

A Bible reader for your phone that works offline. The World English Bible is built in, so the app is useful the first
time you open it. Everything stays on your device; the app goes online only when you ask it to download something.

<p align="center">
<img src="docs/android-reading.jpg" alt="Reading John 3" width="24%">
<img src="docs/android-dark.jpg" alt="Dark theme" width="24%">
<img src="docs/android-strongs.jpg" alt="A Strong's entry" width="24%">
</p>

* **Parallel versions:** the menu's Parallel versions... shows the same verse of up to two other installed versions under each verse, labelled and in a softer colour.
* **Reading plans:** the menu's Reading plans... offers the Bible in a year (also with days of equal length: the same number of verses, long chapters split, each day ending at a chapter, heading or paragraph) or in two years, the Old and New Testaments with a Psalm each day,
  the New Testament in 90 days, the Gospels, Psalms or Proverbs in a month. It shows what to read next (a tap opens the chapter), you tick
  the days off, and it tells you when you are behind or lets you start again from today. Everything stays on the phone.
* **Reading:** words of Jesus in red, footnotes and cross references, headings, paragraph and poetry layout. Swipe
  left or right, or use the Previous and Next buttons. Text size, line spacing, light or dark theme and fonts
  (the system fonts, Charis SIL and Atkinson Hyperlegible).
* **E-ink screens:** Settings, *E-ink screen* (on by itself on Boox and similar readers) gives black on white without
  colour, animation, ripple or coasting scrolls; tap the left or right edge of the page, or press the volume or page keys,
  to turn a page. Highlights show as greys.
* **Tabs:** several texts open at once; open any verse in another version in a new tab.
* **Study:** tap a word for its Strong's entry; browse and search dictionaries and Sword commentaries; search the whole
  Bible, a testament or one book, with the options inside words, word starts, exact word, match case and regular expressions, and step through the highlighted hits.
* **Your notes:** bookmark verses, highlight them in five colours, add notes. They belong to the verse, so they show in
  every version, and they export and import as a text file the desktop version reads too.
* **Modules:** download Bibles, commentaries and dictionaries from the CrossWire and eBible.org repositories, add a
  repository of your own, or import a file or folder (Sword, MySword, theWord, OSIS, Zefania, USFX, USFM, USX). Each
  module shows its licence and terms.

The Pascal core is cross-compiled into one JNI library and the screens are Kotlin and Jetpack Compose; see
[android/README.md](android/README.md).

## MKBible Web

<p align="center"><img src="docs/web-demo.jpg" alt="The MKBible Web demo page: a verse pop-up, a passage and a search form" width="560"></p>

<p align="center"><img src="docs/web-reader.jpg" alt="The example reader page: version, book and chapter menus, previous and next chapter, and verses picked by a click" width="720"><br><em>The example reader, <code>web/reader.html</code>: one file, with the place in the address (<code>reader.html#Matt/5/3-6/KJV</code>)</em></p>

MKBible Web puts Bible verses on your own web site. Point at a reference such as John 3:16 and the verse appears. It is
a small CGI program that your web server runs for each request, plus a script for your pages: nothing stays running, there is
no database and no outside service. The web server does the TLS.

* **Hover (or tap) verses:** `mkbible.js` finds references in your page text (`John 3:16`, `Rom 8:28-30`, even `v3` on
  a page about one chapter) and shows the verse in a pop-up. Or mark your own.
* **A passage service:** one request gives a passage as JSON, HTML or plain text. References are read the way people
  write them: `1 Cor 13`, `Gen 1:1-2:3`, `First John 4:8`.
* **Search:** all the words, any of them, `"whole phrases"` or `lov*`; the whole Bible, a testament, one book or one chapter; paged, with the hits marked.
* **Verse of the day, reading plans, compare:** `/votd` gives a well known verse, a different one each day (the same as in the apps); `/plan?id=gospels30&day=3` what to read on a day of a plan; `/compare?ref=John+3:16` the verse in several versions.
* **Strong's numbers and cross references:** a word with a number shows its dictionary entry, and a cross reference mark lists its verses.
* **You choose what is served:** only the modules named in the configuration can be reached from the web. Check the
  licence of anything you publish (`mkbible-modules info NAME`).
* **Previous and next chapter** in every answer, so a reader page is easy to build.

It needs only the C library (no graphical libraries). To start: install `mkbible-web_<version>_<arch>.deb`, then follow
`/usr/share/doc/mkbible-web/getting-started.html` (also [web/getting-started.html](web/getting-started.html)): it
takes about ten minutes and ends with a demo page ([web/demo.html](web/demo.html)) whose status box turns green when everything works. [web/reader.html](web/reader.html) is a one-file example Bible reader (versions, books and chapters, previous and next, click a verse number to link to it, search) that you can copy and adapt; its addresses look like `reader.html#John/3/16-18/KJV`.
The requests, options and HTML classes are in [web/README.md](web/README.md). `mkbible-modules` installs and updates the
Sword modules from a terminal (made for servers).

## Free software

MKBible is released under the GNU General Public License, version 3. The source is in this repository, and the sections
below are for people who want to build it or work on it.

---

# For developers

## The repository

| Folder | What is in it |
|---|---|
| `src/` | the Free Pascal units and the command line programs (about 24,000 lines) |
| `gui/` | the Lazarus GUI reader (`mkbible`): `uMain.pas`, `uDialogs.pas`, `uPicker.pas`, with the shared flat units from the [mkgui](https://github.com/mythicalkingdom/mkgui) submodule; see [gui/README.md](gui/README.md) |
| `android/` | the Android app (Kotlin, Jetpack Compose) with the Pascal core as `libmkbibjni.so`; see [android/README.md](android/README.md) |
| `web/` | `mkbible.js`, `mkbible.css`, the configuration example, the getting-started guide, the demo page, the example reader (`reader.html`) and the reader for e-readers and phones (`mobile.html`), which can keep Bibles on a phone or tablet to read without a connection; the engine itself is `src/mkbibweb.pas` |
| `tools/` | build, cross-compile, package, release and test scripts |
| `installer/` | the Inno Setup installer for Windows |
| `fastlane/`, `fdroid/` | store listing text and F-Droid metadata |
| `docs/` | screenshots used by this file |

## The units

The library is written in Turbo Pascal style `Object` types, in the manner of the MKMsgAbs message base objects.
One abstract object describes what any Bible module can do; each format is a descendant that supplies a few primitives.

* **`MKBibMod`** is the root (`AbsModObj`): the information every module has (name, description, language, copyright).
* **`MKBibAbs`** is the abstract Bible (`AbsBibObj`). A descendant supplies `OpenBible`, `CloseBible`, the module
  information and `GetRawVerse` (and the `Put...` methods if it can write). Navigation, reference parsing, plain-text
  extraction, word-wrapped reading and searching are built on those, and a descendant may override any of it.
  Books are numbered 1..66, chapters and verses from 1.
* **The formats:** `MKBibSwd` (Sword), `MKBibMys` (MySword), `MKBibTwd` (theWord), `MKBibStp` (STEP), `MKBibVpl`
  (verse per line) descend from `AbsBibObj` and read their module directly. `MKBibMem` is a base for the formats that are
  parsed into memory: `MKBibOsi`, `MKBibZef`, `MKBibUfx` (USFX), `MKBibUsf` (USFM), `MKBibUsx`, `MKBibBeb` (Beblia), `MKBibUnb` (Unbound).
  `MKBibAny` opens a module of any of these by looking at what it is (`BibKind`).
* **Other module kinds:** `MKBibCom` (commentaries, `MKComTwd`), `MKBibDic` (dictionaries, `MKDicSwd`, `MKDicMys`,
  `MKDicTwd`, opened by `MKDicAny`), `MKBibBok` (books, `MKBokTwd`).
* **`MKBibMkp`** is the markup translator: it parses verse text from any of the supported markups into one model
  (words, notes, headings, Strong's numbers, morphology, words of Jesus) and writes it out as plain text, HTML, XHTML for
  EPUB, or as simple line events for a front end that does its own drawing (the Android app).
* **`MKBibVrs`** holds the versification: the 66 book tables, counted in a public domain Bible text (`tools/genvrs.py`).
  `MKBibVrA` is a stand-in for the Apocrypha tables (see License).
* **Support units:** `MKBibZ` (zlib, LZSS and bzip2 for Sword's compressed modules), `MKBibCph` (Sword's cipher),
  `MKBibZip` (zip archives), `MKBibSql` / `MKBibSqlLd` (SQLite loaded at run time, for MySword and theWord),
  `MKBibSwc` (Sword `.conf` files), `MKBibTxt` (code page and text helpers).
* **Application units:** `mkbiblecfg` (the shared configuration file), `mkbiblescan` (finds modules in a folder),
  `mkbiblerepo` (downloads and installs modules), `mkbiblewinet` (HTTPS with WinInet on Windows), `mkbibaids` (bookmarks,
  highlights and notes), `mkbibweb` (the engine of MKBible Web), `mkbibversion` (the version number).
* `uScreen`, `uCP437`, `uKeys`, `uText` and `uPick` are the text mode user interface, shared with the MKEdit editor.

`MKBib.Def` holds the compiler directives every unit includes.

## Programs

| Source | Program | What it is |
|---|---|---|
| `mkbiblet.pas` | `mkbiblet` | the text mode reader |
| `bibconv`, `dictconv`, `bibimp`, `bibdump`, `bibmk`, `bibepub` | the same names | the command line tools |
| `mkbibleweb.pas` | `mkbible-web` | the CGI program (installed under that name) |
| `mkbiblemodules.pas` | `mkbible-modules` | the module installer for servers |
| `gui/mkbible.lpr` | `mkbible` | the GUI reader (Lazarus) |
| `bibtest`, `dicttest`, `comtest`, `boktest`, `comrt`, `bokrt`, `dictdump`, `stpdump`, `mkpcheck` | | test and inspection tools, built into `build/` but not installed |

## Building

You need Free Pascal 3.2 (3.2.2 or newer) and, at run time, `libsqlite3` for MySword and theWord modules.

    ./build.sh          # every unit and program into ./build   (or: make)
    make install        # PREFIX=/usr/local, DESTDIR works for packaging; make uninstall removes it
    make gui            # the GUI reader: needs Lazarus 4, BGRABitmap and BGRAControls (gui/README.md)
    make check          # the regression suite (below)
    make clean

Cross compiling and packaging, from a Linux x86-64 machine:

    make deb            # build/mkbible_<v>_<arch>.deb, mkbible-web_<v>_<arch>.deb and (after make gui) mkbible-gui_<v>_<arch>.deb
    make arm64          # tools/cross-arm64.sh then the arm64 packages; needs fpcupdeluxe's ppcrossa64 and the aarch64 binutils
    make win            # mkbible.exe and the tools for 64-bit Windows (tools/cross-win64.sh)
    make installer      # that, and the Inno Setup installer under wine (installer/README.md)

On Windows itself, `build.bat` builds the command line tools and `build.bat gui` adds the GUI (`gui\README.md`).
The Android app is built with `android/proof/build.sh release` (needs the Android SDK, an NDK r21e or r22b and the
Free Pascal Android cross compilers; see [android/README.md](android/README.md)).

`tools/release.sh` builds everything, tags the version and publishes the GitHub release; `tools/release.sh -n` is a
dry run. The release notes start with the table in `tools/release-notes.md`.

### Versions

The desktop programs and the Android app share one version number: `MkVersion` in `src/mkbibversion.pas` and
`versionName` in `android/proof/app/build.gradle.kts` (with `versionCode`, and a changelog file for it in
`fastlane/metadata/android/en-US/changelogs/`). `tools/release.sh` refuses to run if they differ.

## Tests

`tools/regress.sh` checks the library against Sword itself (every verse against `mod2imp`, `diatheke` and `vpl2mod`),
against independent Python readers, and with round trips (LZSS, bzip2 and ciphered modules made with libsword). Checks
that need sample files or Sword on the author's machine are skipped when they are not there. `tools/cmpweb.py` compares
MKBible Web's passages with Sword's `diatheke`. `tools/test-web.py` runs the example pages (`reader.html`, `mobile.html`, `demo.html`) in headless Chrome against the real program (needs Chrome or Chromium and the ASV and WEBU modules in `~/.sword`). `tools/build-wasm.sh` builds the same program for browsers
(`build/mkbwasm.wasm`, for reading without a connection; it fetches the development version of Free Pascal) and `tools/test-offline.js` tests that in Chrome and WebKit.

## Contributing

Issues and pull requests are welcome on GitHub. Keep to the existing style (Object types, one unit per format) and
leave the Pascal sources free of anything copied from Sword. The program and file names are all lower case
(`mkbible`, `mkbible-web`, `bibconv`, ...); *MKBible* is the display name used in text.

## License

GNU General Public License, version 3: see `LICENSE`.

Nothing in the repository is copied from Sword. The 66 book tables (`src/MKBibVrs.pas`, from `tools/genvrs.py`) are
counted in a public domain Bible text. The Apocrypha of the KJVA and NRSVA versifications are not included: Sword
indexes its modules by its own chapter and verse counts for them, and those tables are under version 2 of the GPL
only. `src/MKBibVrA.pas` is therefore a stand-in with no Apocrypha books; the 66 canonical books of a Sword module
that has an Apocrypha still read and write. `./build.sh --sword-apocrypha` writes a local `MKBibVrA.pas` from a copy
of Sword's include directory (`tools/genvra.py`) for your own use; a build with it is a combined work under version 2
and the file must not be committed or distributed.

`uScreen`, `uCP437`, `uKeys` and `uText` are shared with the MKEdit editor.
