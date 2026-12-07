# mkbible

Bible module objects for Free Pascal (Turbo Pascal style `Object` types, in the manner of MKMsgAbs), the
tools built on them, `mkbible`, a graphical Bible reader, and `mkbiblet`, a text mode Bible reader.

## Formats

| Kind | Formats |
|---|---|
| Bibles | Sword (zText, RawText, LZSS / ZIP / bzip2, ciphers; no Apocrypha books, see License; Sword commentaries, zCom and RawCom, open like a Bible and are marked "(commentary)" in the module lists), MySword, theWord, STEP / QuickVerse, verse-per-line `.vpl`, OSIS, Zefania XML (and Haggai XML), USFX, USFM and USX 2 / 3 (folder or zip), Beblia XML, Unbound Bible text |
| Dictionaries | Sword zLD, MySword `.dct.mybible`, theWord `.dct.twm` |
| Commentaries, books | theWord `.cmt.twm`, `.gbk.twm` |

The markup translator (`MKBibMkp`) converts verse text between OSIS, ThML, GBF, MySword, theWord, STEP RTF,
USFM, USFX, USX, Zefania, HTML, TEI and plain text, keeping notes, headings, italics, words of Jesus, cross
references, Strong's numbers and morphology wherever the target can carry them.

## Programs (`./build.sh`, output in `build/`)

* `mkbiblet` - the text mode reader: always visible menu bar, Left/Right for chapters, Alt+B book and chapter lists,
  Alt+O module list from configured paths, Alt+C copy, `/` search (plain or regular expression), colors.
* `bibconv`, `dictconv` - convert modules between formats.  `bibdump`, `bibtest`, `bibimp`, `dicttest`,
  `comtest`, `boktest` - inspect and build modules.  `bibmk` - try the markup translator.
* `bibepub` - export any module as an EPUB 3 book: `bibepub NASB1995 -o nasb.epub`.  One XHTML file per book and a
  nested table of contents (Bible > Old / New Testament > book > chapter) in the EPUB 3 nav document, plus the EPUB 2
  `toc.ncx`.  Verse numbers are small superscripts, words of Jesus are red, section headings and poetry lines are
  kept, footnotes become pop-up notes.  `-t "Title"` sets the title, `-s` makes the contents books only, `-N` leaves
  the footnotes out, `-k <key>` unlocks an enciphered module.  Strong's numbers and cross references are not carried.
* `tools/regress.sh` - the regression suite: checks against Sword's own `mod2imp`, `diatheke` and
  `vpl2mod`, independent Python readers, and round trips.  Checks that need sample files on the
  author's machine are skipped when the files are not there.

Build with `make` (or `./build.sh`); `make install` puts `mkbiblet`, `bibconv`, `dictconv`, `bibimp`, `bibdump`, `bibmk` and `bibepub` (and `mkbible`, the graphical reader, if `make gui` built it) in
`$(PREFIX)/bin` (default `/usr/local`; `DESTDIR` works for packaging), `make uninstall` removes them, `make deb` builds a Debian package (`build/mkbible_<version>_<arch>.deb`, with `mkbible`
and its menu entry when it was built), `make check` runs the regression suite.

Needs Free Pascal 3.2 and `libsqlite3` at run time (MySword, theWord).  `NOTES` on formats that were looked at and
left alone (vendor-protected libraries) are not part of this repository.

## Bible text for web sites: mkbible-web

`mkbible-web` is a small CGI program that serves verses, passages and chapters from a configurable list of modules as
JSON, HTML or text; `mkbible.js` shows verses when a reader hovers over a reference on any page; and
`mkbible-modules` installs and updates Sword modules from a terminal (made for servers). See [web/README.md](web/README.md).

## The mkbiblet reader

![mkbiblet showing Genesis 1](docs/mkbiblet.png)

`mkbiblet [module]` is a small text mode Bible reader for a terminal (about 80x24 or larger). The menu bar and a
key hint line are always visible, so nothing has to be remembered. It reads any module the library can open:
Sword, MySword, theWord, STEP, VPL, OSIS, Zefania / Haggai, USFX, USFM, USX, Beblia and Unbound. Without an argument it resumes at the
module, book and chapter where you left off.

| Key | Action |
| --- | --- |
| Left / Right | previous / next chapter |
| Up / Down / PgUp / PgDn / Home / End | scroll the chapter |
| Alt+B | pick a book (all 66), then a chapter |
| Alt+O | pick a module from the configured module paths |
| Alt+C | copy the chapter to the system clipboard, to paste into other programs |
| `/` | search the whole Bible, a testament or the current book; the hits are listed, plain text or regular expression |
| n / N (F3 / Shift+F3) | next / previous hit |
| F10 or Esc, Alt+letter | the menu bar (File, Go, Search, Edit, Settings, Help) |
| F1 | key list |
| q | quit |

Module paths are added, edited (Enter) and deleted (Delete key) under File, Module Paths..., and Settings, Colors...
changes the screen colors. Searches highlight the matches in the text. The configuration is kept in
`~/.config/mkbible/mkbible.cfg`.

## The mkbible reader

![mkbible, light theme, with some text selected](docs/mkbible.png)

`mkbible` is a graphical reader on the same Bible objects, drawn with BGRABitmap / BGRAControls on Lazarus: a
a book and chapter picker (one pop-up with every book and chapter on screen), a centered reading column in a serif face with red letters, italics, headings
and small verse numbers, and light and dark themes. It opens the same modules as `mkbiblet` and shares its module
folders (`~/.config/mkbible/mkbible.cfg`, `%APPDATA%\mkbible` on Windows).

![mkbible, dark theme, with a Strong's pop-up](docs/mkbible-strongs.png)

![mkbible, the book and chapter picker](docs/mkbible-goto.png)

* **Tabs:** several texts open at once, each with its own module, location and search; font size, theme and the copy
  settings are shared. Ctrl+T opens a new tab (a copy of this one), Ctrl+W closes it, Ctrl+Shift+T brings back the tab closed last (at its old place), drag a tab to move it, Ctrl+Tab / Ctrl+Shift+Tab (or
  Ctrl+Page Down / Up) and Ctrl+1 .. 9 switch. A tab shows the module and place, like `NKJV John 3`, and the tabs are
  restored next time. To open a reference somewhere else: in a cross reference pop-up click *new tab* (or Ctrl+click the
  reference), Ctrl+click or middle-click a search hit, or right-click any verse for "open in a new tab" and "open it in
  another version". Tabs showing the same module share it, so a second tab costs little memory. (The theme moved to
  Ctrl+Shift+D.)
* **Go to:** the button next to the arrows (or Ctrl+G) opens every book as a grid, with the chapters of the chosen book
  beside it: two clicks (one for single-chapter books) to any chapter.
* **Select and copy:** drag across the text (or double-click a word) and press Ctrl+C or the Copy button; with nothing
  selected the whole chapter is copied. Settings, Copy with verse numbers: on / off chooses whether numbers are included.
* **Strong's numbers:** in a module that carries them (the Sword KJV with Strong's, for example) words with a number
  are underlined under the mouse, and a click opens a pop-up with the Greek or Hebrew dictionary entry. The Sword
  StrongsGreek / StrongsHebrew modules are found on the module folders, or pick others under Settings.
* **Notes:** footnotes (*) and cross references (†) are marked in the text; a click opens a pop-up with the note or the
  referenced verses. View, Hide cross references (Ctrl+R) removes the † marks, and the choice is remembered.
* **Download modules:** Settings, Download modules... lists what is available from the built in repositories
  (CrossWire main, beta, attic, Wycliffe and Lockman, which has the NASB, NBLA and LBLA, eBible.org as Sword modules, and eBible.org's USFM Bibles), with a language
  drop-down (it starts on your system language) and a search box, and installs the chosen one. Sword modules go into `~/.sword` (`%APPDATA%\Sword` on Windows) and USFM Bibles
  into `~/.local/share/mkbible/modules`; either folder is added to the module folders when needed. Locked modules
  (those that need a purchased key) are not listed. More repositories can be added to `mkbible.cfg` as
  `repo.1 = Name | sword | https://host/path` (or `ebible` for an eBible.org style Scriptures folder). Downloads use
  HTTPS (Windows' own on Windows; on Linux OpenSSL, `libssl3`, which the package depends on).
* **Module list order:** the open module list shows your pinned modules first (marked with a star), then the last five
  you opened, then everything else alphabetically. File, Pin this module (GUI) or Del in the Alt+O list (text reader)
  pins and unpins; the choices are kept in `mkbible.cfg` as `fav =` and `recent =` lines.
* **Commentaries:** a Sword commentary (the Download list has a *Commentary* kind: Matthew Henry, Barnes, Clarke ...) is opened like a
  Bible: its text for the current chapter, an entry that covers several verses shown once, and the chapter introduction first.
  Right-click a verse and "open it in another version" to see what a commentary says about it.
* **Reading aids:** right-click a verse to bookmark it (★), highlight it in one of five colours, or add a note (✎); View,
  Bookmarks and notes... lists them all in the order of the Bible, goes to one, removes one, and exports or imports them as a text
  file. They belong to the verse (by the book's OSIS id), not to a module, so they show in every version. They are kept in
  `readingaids.txt` next to `mkbible.cfg`, and the file format is the same as the Android app's, so an exported file imports on
  either (see the top of `src/mkbibaids.pas`).
* **Manage modules:** Settings, Manage modules... lists every Bible, commentary and dictionary in the module folders with its
  details (description, language, version, size on disk, copyright, where the files are, and the module's own About and terms
  text) and *Remove...*, which asks first and then deletes the module's files. A module that is open in a tab cannot be removed, and
  a USFM folder that is itself a module folder is left for you to delete by hand.
* **Dictionaries:** View, Dictionaries... browses the dictionaries and lexicons in the module folders (Sword zLD / RawLD, MySword
  `.dct.mybible`, theWord `.dct.twm`; the Strong's ones too): pick one, type the start of a word to jump to it, press *Search text*
  to find a word in the keys and the definitions, and click a word to read its entry. Words are shown 400 at a time.
* **Search** (Ctrl+F, or the Search menu) in the whole Bible, the Old or New Testament or the current book, with match case,
  whole words and regular expression options (kept between runs); the hits are highlighted (click one to go there); **text size** (A−, A+), a **reading font** chooser, **module
  folders** editing, HiDPI scaling, and a menu bar (File, View, Settings, Help).

Build it with `make gui` (needs Lazarus 4, BGRABitmap and BGRAControls, see `gui/README.md`). A Windows build is
described below.

## Windows

The converters and `mkbible` (the GUI) build on 64 bit Windows (the text mode `mkbiblet` reader is Unix only; the GUI has been
built and run there, but only lightly tested). Install Lazarus (it brings the Free Pascal compiler; the compiler on the
PATH must be the 64 bit one, `fpc -iTP` prints `x86_64`), put `fpc` and `lazbuild` on the PATH, install the BGRABitmap and
BGRAControls packages (see `gui\README.md`) and run `build.bat gui`; `build.bat` alone builds only the command line
tools. Downloading modules uses the HTTPS support that Windows has (WinInet), so no OpenSSL is needed. MySword and theWord modules use the `winsqlite3.dll` that Windows 10 and 11
include, or a 64 bit `sqlite3.dll` next to the programs. The configuration is kept in `%APPDATA%\mkbible`.

`installer\build-installer.bat` builds an [Inno Setup](https://jrsoftware.org/isinfo.php) installer (see
`installer\README.md`).

## License

GNU General Public License, version 3: see `LICENSE`.

Nothing in the repository is copied from Sword.  The 66 book tables (`src/MKBibVrs.pas`, from `tools/genvrs.py`) are
counted in a public domain Bible text.  The Apocrypha of the KJVA and NRSVA versifications are not included: Sword
indexes its modules by its own chapter and verse counts for them, and those tables are under version 2 of the GPL
only.  `src/MKBibVrA.pas` is therefore a stand-in with no Apocrypha books; the 66 canonical books of a Sword module
that has an Apocrypha still read and write.  `./build.sh --sword-apocrypha` writes a local `MKBibVrA.pas` from a copy
of Sword's include directory (`tools/genvra.py`) for your own use; a build with it is a combined work under version 2
and the file must not be committed or distributed.

`uScreen`, `uCP437`, `uKeys` and `uText` are shared with the MKEdit editor.
