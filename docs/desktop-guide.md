# MKBible for Linux and Windows: the guide

This guide goes through the desktop reader, `mkbible`, from the first start to the less obvious features. Read it from
the top, or use the contents to jump to what you need. [Find a feature](README.md#find-a-feature) lists what to look for
by what you want to do.

**Contents**

1. [Install and first start](#1-install-and-first-start)
2. [The window](#2-the-window)
3. [Getting around: chapters, tabs, history](#3-getting-around-chapters-tabs-history)
4. [Search](#4-search)
5. [More than one version](#5-more-than-one-version)
6. [Study: notes, Strong's numbers, word study, interlinear, dictionaries](#6-study)
7. [Your notes: bookmarks, highlights, notes, tags](#7-your-notes-bookmarks-highlights-notes-tags)
8. [Reading plans](#8-reading-plans)
9. [Verse of the day](#9-verse-of-the-day)
10. [Sync between your devices](#10-sync-between-your-devices)
11. [Modules: download, manage, folders](#11-modules-download-manage-folders)
12. [Appearance and settings](#12-appearance-and-settings)
13. [Keyboard shortcuts](#13-keyboard-shortcuts)
14. [Files, and where your data is](#14-files-and-where-your-data-is)
15. [Questions and troubleshooting](#15-questions-and-troubleshooting)

---

## 1. Install and first start

**Linux (Debian, Ubuntu, Mint ...):** download `mkbible-gui_<version>_amd64.deb` (or `mkbible_..._arm64.deb`
for ARM) from the [releases page](https://github.com/mythicalkingdom/mkbible/releases) and install it with your software
installer or `sudo apt install ./mkbible-gui_*.deb`. `dpkg --print-architecture` tells you `amd64` or `arm64`.

**Windows:** run `mkbible-<version>-setup.exe`. Everything is set up by the installer; downloads use Windows' own HTTPS.

The Bible texts are separate files called *modules*. When MKBible finds no Bible on the first start, it offers a few free
ones to tick and download (the World English Bible, the King James Version and others) and opens the first that arrives.
You can skip that and use **Settings, Download modules...** later (see [section 11](#11-modules-download-manage-folders)),
or point MKBible at modules you already have.

It reads these formats directly, so there is nothing to convert: Sword (what CrossWire and eBible.org publish), MySword,
theWord, STEP, OSIS, Zefania, USFX, USFM, USX, Beblia, Unbound and verse-per-line text files.

## 2. The window

![The reading window](images/reading.png)

From the top:

* **The menu bar:** File, View, Search, Settings, Help. Every feature is in a menu; this guide names them as
  *View, Reading plans...*.
* **Tabs:** one per text you have open. Each has its own version, place and search. The **+** opens a new one.
* **The toolbar:** the **version button** (left; click it to choose a module), **‹ ›** for the previous and next chapter, the
  **place button** (*John 3 ▾*; click for the book and chapter picker), the **search box**, **Copy**, and **A− / A+** for the text size.
* **The reading column:** a centred column in a serif face. Verse numbers are small and blue. The words of Jesus are red in
  modules that mark them. *Italic* words are words the translators added. Headings from the translation are shown
  in a quiet grey. Footnotes (**\***) and cross references (**†**) are small marks you can click.
* **Scroll** with the wheel, the arrow keys, Page Up and Page Down, Home and End.

Everything that opens (a pop-up, a list, a dialog) closes with **Esc** or its Close button.

## 3. Getting around: chapters, tabs, history

### Go to a book and chapter

![The book and chapter picker](images/goto.png)

Click the place button (or press **Ctrl+G**): every book is a button in a grid, and the chapters of the book you point at
appear beside it. Two clicks reach any chapter. You can also type a place into the search box: `John 3:16`, `1 cor 13`,
`ps 23`, `gen 1:1-3`. MKBible understands abbreviations and goes there instead of searching.

The **‹** and **›** buttons and the **Left** and **Right** keys step to the previous and next chapter, across book boundaries.

### Back and Forward

Each tab remembers the chapters you read. **Alt+Left** goes back to the one you came from, **Alt+Right** forward again.
They are also in the View menu as *Back* and *Forward*. Following a cross reference, a search hit or a plan
reading is a "jump" that Back undoes.

### Tabs

![Three tabs open](images/tabs.png)

* **Ctrl+T** opens a new tab (a copy of the current one), **Ctrl+W** closes it, **Ctrl+Shift+T** brings back the last closed one.
* **Drag** a tab to move it. **Ctrl+Tab** and **Ctrl+Shift+Tab** (or Ctrl+Page Down and Up) switch; **Ctrl+1 ... 9** jump to a tab.
* To open something in another tab: **Ctrl+click** (or middle-click) a reference in a pop-up or a search hit, or right-click a verse
  for *Open John 3:3 in a new tab*.
* The tabs are restored the next time you start.

### The File and View menus

![The File menu](images/menu-file.png)

![The View menu](images/menu-view.png)

*File* opens a module, opens a tab, copies, and *pins a module to the top of the list* (pinned modules, marked ★, come first
in the module list, then the last five you opened).

## 4. Search

![Search results](images/search.png)

Type in the search box (or press **Ctrl+F**) and press Enter. The hits are listed with the words marked; click one to go
there (Ctrl+click for a new tab). The row of **chips** under the toolbar sets how to search. An empty box shows your recent searches.

### What you can type

MKBible searches the way Google does. You do not have to learn anything for ordinary use; this table is for when you want to be precise.

| You type | It finds |
|---|---|
| `love` | verses with *love* as a whole word, and also its other forms (*loves*, *loved*, *loving*, *loveth*): `ran` finds *run*, `has` finds *hath*. Not inside other words: `ant` finds *ant* and *ants*, not *plant* or *servant*. The **Inside words** chip (or `lov*`) finds the letters anywhere in a word |
| `love neighbour` | verses that have **all** the words, in any order (if no verse has all of them, the verses with most of them) |
| `"love one another"` | exactly that phrase; a word in quotes is exactly that word (whole word, no other forms) |
| `faith -works` | leaves out verses with *works* (and its other forms; quote the word, `-"works"`, to leave out only that word) |
| `love OR charity` | verses with either word. `OR` is written in capitals (*or* is a word of the Bible; `"or"` in quotes is that word) |
| `(love OR charity) neighbour` | brackets group the alternatives: verses with *neighbour* and one of the two. Brackets can be used twice, `(a OR b) (c OR d)`, and with `-word`, quotes and NEAR: `(faith OR hope) NEAR/4 love -brotherly` |
| `faith AND works` | the same as `faith works`: AND is allowed, but a space already means all of them |
| `love in:nt` | only in a part of the Bible, like `site:` in Google. After `in:` (or `scope:`) you can put `ot`, `nt`, `law`, `history`, `wisdom`, `prophets`, `gospels`, `letters`, a **book** (`in:john`, `in:"1 cor"`), **books** (`in:genesis-deuteronomy`), a **chapter** (`in:"john 3"`) or **chapters** (`in:"romans 1-8"`). Two places mean both: `in:matthew in:john`. It works with the rest: `(love OR charity) in:nt`, `love in:ot OR charity in:nt` |
| `lov*`, `*ing`, `l*ve` | `*` stands for any letters |
| `"the * of God"` | between spaces in a phrase, `*` is any one word |
| `faith NEAR works` | the words close together, in any order (5 words apart; write `NEAR/3` for 3). `God NEAR/2 love NEAR/6 world` works too. Write NEAR in capitals |
| `"created heavens and earth"` | when no verse has the quoted phrase exactly as typed, verses with those words near each other and in order are shown |
| `anxiety`, `when I am afraid` | a **subject**: the verses about it come first (from the topic list), then verses with the words |
| `John 3:16` | goes there |
| `G26` or `H1254` | every verse where the Greek or Hebrew word with that Strong's number is used (see section 6) |

![Searching for words close together](images/search-near.png)

![OR and brackets together with NEAR: the words of every alternative are marked](images/search-or.png)

![The Gospels chip writes in:gospels into the search box](images/search-in.png)

### The chips

| Chip | What it does |
|---|---|
| **Best match first** | the verses that have your words as typed (a phrase, next to each other) come first, then those that have them close together, then the rest; inside each group the well known verses, then the ones where the words are most of the verse. On by default; turn it off for Bible order |
| **All Bibles** | searches every installed Bible at once; each verse lists the Bibles that have the words, and the text shown is the one you have open |
| **Within results** | the next search looks only in the verses already found, so you can narrow a search step by step |
| **Inside words** | the letters may be inside other words too (*ant* finds plant, pleasant, servant). With the chips off, a word is found as a *whole word* and in its *other forms*: *ant* finds ant and ants; *love* finds love, loves, loved, loving and loveth, but not beloved |
| **Starts** | the words must *begin* with what you typed (*ant* finds ant, ants, antlers, antichrist, not plant) |
| **Exact** | exactly the word you typed (*love* finds love, not loved or loveth) |
| **Regex** | what you typed is a regular expression |
| **Case** | match capital letters |
| **Bible, OT, NT, This book, Law, History, Wisdom, Prophets, Gospels, Letters, This chapter** | where to search. Clicking one **writes it into the search box** as `in:...` (*love* becomes *love in:gospels*; *This book* becomes `in:john`) and searches again, so you learn the words as you use the chips. The chip that matches the `in:` in the box is lit; Bible takes the `in:` out. What you type wins over the chip |

The **Search menu** has the same choices and a *Search fallback Bible* setting: when your Bible has nothing for what you typed, the
fallback (the KJV by default) is searched and its verses are shown in your version.

![The Search menu](images/menu-search.png)

### When nothing is found

If an `in:` names nothing (*in:matheu*) MKBible says so and lists what it understands. Otherwise MKBible suggests what to change: a close spelling (*did you mean Moses?*), searching the whole Bible when the scope is only
a part of it, the *Inside words* chip or a star (`merc*`) when a part of a word might help, or dropping the quotes.

Searching is fast because MKBible keeps the plain text of each Bible in a cache folder (`~/.cache/mkbible/text` on Linux),
made in the background the first time and again when a module changes. `MKBIBLE_NOCACHE=1` turns the cache off.

## 5. More than one version

### Compare a verse in every version

![Compare a verse](images/compare.png)

Right-click a verse, **Compare this verse in all versions...**: the verse in every installed version, one under the other. *Copy all*
puts them on the clipboard.

### Parallel versions

![Parallel versions](images/parallel.png)

**View, Add a parallel version...** shows a second and a third version beside the one in the tab, verse by verse in rows so
that the same verse is always at the same height. **View, Remove the parallel versions** ends it. The choice is remembered. Headings
come from the first version only.

### Open a verse in another version

Right-click a verse: **Open it in another version...** opens it in a new tab in the version you pick.

## 6. Study

### Footnotes and cross references

![A cross reference pop-up](images/xref-popup.png)

**\*** marks a footnote and **†** a cross reference. A click opens a pop-up with the note or the verses it points to; click
a reference there to go to it (Ctrl+click for a new tab). **View, Hide cross references** (Ctrl+R) removes the † marks if you find them distracting.

### All the cross references of a verse

![The cross references of a verse](images/xref.png)

Right-click a verse, **Cross references...** lists every place the *Treasury of Scripture Knowledge* gives for it: about 380 000 places in all, in
groups under the words of the verse they are about (for John 3:16: *God*, *gave*, *that whosoever*...), each with its words from the Bible you have
open. Select places (Ctrl+click, Shift+click, or *All*) to read them on the right, then

* **Go to** (or double-click) opens the first one,
* **Tag...** adds a tag of your own to the selected places, so that they are listed under it in *Bookmarks and notes* and can go in a handout,
* **Copy** puts the places and their words on the clipboard,
* **Search these words** searches the Bible for the words of the selected group, which is a quick way to more verses on the same subject.

The Treasury is the module **TSK** (public domain, about 3 MB): if it is not installed, *Cross references...* offers to open *Manage modules* to
download it. It works with every Bible, since the places are given by book, chapter and verse. The † marks in the text are a different thing:
the cross references that a Bible's own notes have.

### Strong's numbers

![A Strong's pop-up](images/strongs-popup.png)

In a module that carries Strong's numbers (the Sword KJV with Strong's, for example) the words that have a number are underlined
under the mouse. A click opens the Greek or Hebrew dictionary entry. The pop-up has two buttons:

* **Find G1722:** lists every verse where that Greek (or Hebrew) word is used.
* **Word study:** see below.

This needs the Strong's dictionaries: *Settings, Strong's dictionaries...* chooses them (from the CrossWire repository: *StrongsGreek* and *StrongsHebrew*).

### Word study

![Word study](images/word-study.png)

For a word with a Strong's number: in how many verses the original word is used (Old and New Testament), what this version translates it
with and how often, and the dictionary entry. *Find the verses* lists them. A module without Strong's numbers has none.

### Interlinear

![Interlinear display](images/interlinear.png)

**Settings, Interlinear: the original words under the text** puts the original word under each English word that has a Strong's number, and
with *Interlinear with transliteration* also how to say it. It is the dictionary's word for the number, not a separate Greek or Hebrew text, and it
needs the Strong's dictionaries. Other reading options in the Settings menu: *Each verse on its own line*, *Color words that have a Strong's number*
and *Show Strong's numbers in the text*.

![Each verse on its own line, Strong's words in blue](images/verse-lines.png)

### Dictionaries and commentaries

![The dictionary browser](images/dictionaries.png)

**View, Dictionaries...** browses the dictionaries and lexicons in your module folders (Sword, MySword and theWord formats): pick one, type the
start of a word or search the text. A Sword *commentary* opens like a Bible: choose it with the version button.

## 7. Your notes: bookmarks, highlights, notes, tags

Right-click a verse:

![The verse menu](images/context-menu.png)

* **Bookmark this verse** (★)
* **Highlight** in one of five colours: yellow, green, blue, pink, orange
* **Edit the note...** (✎): write anything
* **Add tags...** (#): words of your own (*prayer*, *anxiety*, *memorize*), separated by commas; the tags already in use are offered
* **Copy**

They belong to the **verse**, not to a module, so they show in every version.

![A note](images/note-dialog.png)

### The list

**View, Bookmarks and notes...** lists everything. The drop-down at the top limits the list to bookmarks, highlights (all colours or one), notes or
one tag (with the number of verses each has); the box on the right searches the references, the notes and the tags. Select a verse to see its text,
*Go to* opens it, *Tags...* changes its tags, *Remove...* removes it (if you sync, it asks whether to remove it everywhere or only here).

![Bookmarks, highlights and notes](images/aids.png)

*Export...* and *Import...* save or merge a plain text file that the Android app reads too.

### A handout of your notes

*Handout...* turns **the verses in the list** into a document: a PDF to print or hand out, or a Markdown file for a notes program. What the list shows is
what goes in, so limit it first: the verses with the tag *lesson-3*, the green highlights, the notes that mention *grace*. Then *Handout...* asks for

* a **heading** (it starts as *Bookmarks and notes* plus the filter you set),
* whether to include **the words of each verse** (from the Bible that is open),
* **PDF** or **Markdown**, and for a PDF **A4** or **US Letter** (US Letter is the first choice on a US or Canadian system).

![The handout dialog](images/handout.png)

The verses come in the order of the Bible, under a heading for each book. Each has its reference, a coloured mark for a highlight and a line saying
*bookmark* or the colour, the words of the verse, your note and your tags. A PDF has page numbers and keeps each verse on one page; it is written in
the standard Times and Helvetica fonts, so it needs no font on the machine that prints it (letters outside Western European languages, such as Greek
in a note, print as ?). *Open it* shows the file when it is saved.

![A page of a handout](images/handout-pdf.png)

The Android app makes the same handouts: **Bookmarks and notes**, **Handout (PDF or Markdown)...**, then *Share...* (mail, messages, a printer, a drive) or *Save...*.

A Markdown file has `#` headings for the title, the books and the verses, the verse as a `>` quotation, `**Note:**` before your note, and
`Tags: #love #hope`.

## 8. Reading plans

![Reading plans](images/plans.png)

**View, Reading plans...** offers:

* **the Bible in a year** (about three chapters a day) and **the Bible in a year, even days**: every day the same number of verses; a long
  chapter is split over two days (Psalm 119:1–88),
* **the Old Testament, New Testament and Psalms in a year**: a bit of each every day,
* the Bible in two years, the New Testament in 90 days, the Gospels in 30 days, Psalms in a month, Proverbs in a month.

Pick one and the dialog shows the days, with the next day to read selected, how many days you have read and whether you are behind. **Read this chapter**
(or double-click) opens the reading; tick the day with **Day read** or **Tick / untick the day**. **Start today from here** moves the start
so that today is that day: no guilt about missed days. Your progress is kept (and synced; section 10). The same plans are in the Android app,
where they can also remind you every day.

## 9. Verse of the day

![The verse of the day](images/votd.png)

**View, Verse of the day...** shows one of the best known verses, a different one each day, the same on every device, in the version you have open.
*Read in context* opens its chapter; *Copy* copies it. **Show the verse of the day at start** (View menu) opens it each time you start MKBible.

## 10. Sync between your devices

![Sync](images/sync.png)

There is no server and no account. **View, Sync...** lets you choose a folder, and MKBible keeps one small file, `mkbible-sync.txt`, in it: your
bookmarks, highlights, notes, tags and reading plan. A tool you already use (Syncthing, Nextcloud, Dropbox, OneDrive, or just a memory stick) carries the folder to your
other devices; choose the same folder in MKBible there (on Android: menu, Sync).

MKBible merges the file with what is on the device when it starts, when you come back to the window and when you change something. For each verse
the version changed last wins; removing a verse is carried over too. *Sync now* merges at once, *Turn off* stops.

## 11. Modules: download, manage, folders

![Manage modules](images/modules.png)

* **Settings, Download modules...** lists what the built-in repositories offer (CrossWire main, beta and attic, Wycliffe and Lockman, eBible.org as Sword modules, and
  eBible.org's USFM Bibles) with a language drop-down and a search box, and each module's licence. Modules that need a purchased key are not listed.
  Add a repository in `mkbible.cfg` as `repo.1 = Name | sword | https://host/path`.
* **Settings, Manage modules...** shows each module's details (description, language, version, size, copyright, its own About and terms text) and removes the ones you do
  not want.
* **Settings, Module folders...** says where to look for modules (add the folder of a module you already have).

![Module folders](images/paths.png)

* **File, Pin this module to the top of the list** keeps your main Bibles first.
* **Locked modules** (Online Bible, theWord with a key, e-Sword and others that need a purchased key) are not supported.

## 12. Appearance and settings

![The Settings menu](images/menu-settings.png)

* **Text size:** A− and A+ in the toolbar, or Ctrl+- and Ctrl++.
* **Reading font:** *Settings, Reading font...* lists the fonts installed on the computer and shows a sample.

![Choose the reading font](images/font.png)

* **Dark theme:** *View, Dark theme* (Ctrl+Shift+D).

![The dark theme](images/dark.png)

* **Copy with verse numbers:** whether copied text includes the numbers.
* **Select and copy:** drag across the text (or double-click a word) and press Ctrl+C. With nothing selected the whole chapter is copied. **Ctrl+A** selects the chapter.
* Screens with a high pixel density are scaled automatically.

## 13. Keyboard shortcuts

![Keyboard shortcuts](images/keys.png)

| Keys | What |
|---|---|
| Left / Right | previous / next chapter |
| Alt+Left / Alt+Right | back / forward through the chapters read |
| Alt+F, Alt+V, Alt+S, Alt+T, Alt+H | open the File, View, Search, Settings or Help menu; then Up and Down choose, Left and Right change menu, Enter runs, Esc closes |
| Up, Down, Page Up, Page Down, Home, End | scroll |
| Ctrl+G | go to a book and chapter |
| Ctrl+F | search (Esc clears it) |
| Ctrl+O | open a module |
| Ctrl+C / Ctrl+A | copy / select the chapter text |
| Ctrl++ / Ctrl+- | text size |
| Ctrl+Shift+D | light or dark theme |
| Ctrl+R | show or hide the cross references |
| Ctrl+T / Ctrl+W / Ctrl+Shift+T | new tab / close tab / reopen the last closed tab |
| Ctrl+Tab, Ctrl+Shift+Tab, Ctrl+1 ... 9 | switch tabs |
| Ctrl+Q | quit |

## 14. Files, and where your data is

| What | Where (Linux; Windows: `%APPDATA%\mkbible`) |
|---|---|
| Settings, tabs, plan progress | `~/.config/mkbible/mkbible.cfg` |
| Bookmarks, highlights, notes, tags | `~/.config/mkbible/readingaids.txt` (plain text; Export... makes the same format) |
| Search cache | `~/.cache/mkbible/text` |
| Sync file | `mkbible-sync.txt` in the folder you chose |
| Modules | the folders in *Settings, Module folders...* (`~/.sword` is the usual one) |

Your notes and highlights stay on your devices. Nothing is sent anywhere unless you set up a sync folder, and then it goes only where your own tool carries it.

![About](images/about.png)

## 15. Questions and troubleshooting

**The window opens with "Choose a module to begin".** No Bible was found. *Settings, Download modules...* installs one; or *Settings, Module folders...* adds the folder where
yours are.

**A module I have is not in the list.** Check that its folder is in *Settings, Module folders...*; for a Sword module the folder is the one that contains `mods.d` and `modules`.
Locked modules are not shown.

**Words with Strong's numbers are not underlined.** The module has to carry the numbers (the Sword KJV with Strong's does; the NKJV and most modern translations do not).
Then the Strong's dictionaries have to be set (*Settings, Strong's dictionaries...*).

**The search says "Nothing found" for a word that must be there.** Look at the scope chips (a part of the Bible, or *This chapter*, is probably chosen), and at
*Words* or quotes (they mean exactly that word). *Search all Bibles* and the fallback Bible help when your version is a translation that uses other words.

**Search is slow the first time.** The text cache is being built in the background (a few seconds per Bible). It is fast after that.

**The text is too small or large.** A− and A+ in the toolbar. For a different font: *Settings, Reading font...*.

**How do I get my notes onto my phone?** Use sync (section 10), or *Export...* here and *Import...* in the Android app.

**Is there a version without a graphical window?** Yes: `mkbiblet`, for a terminal or an SSH session, with search, plans, the verse of the day and the same sync.
It is described in the [README](../README.md#the-text-mode-reader).

---

[Documentation home](README.md) · [Web guide](web-guide.md) · [Project README](../README.md)
