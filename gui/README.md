# mkbible - the GUI Bible reader

A simple, modern looking Bible reader on the same Bible objects as the text mode `mkbiblet`: a pop-up book and
chapter picker, a centered reading column in a serif face (red letters, italics, verse numbers), search with
highlighted hits, Copy, text size, and light and dark themes.  Drawn with BGRABitmap / BGRAControls on Lazarus (LCL).

Build (Lazarus 4 and its LCL for GTK2 are needed; GTK3 / Qt6 only need a different `--ws`):

    git clone https://github.com/bgrabitmap/bgrabitmap ~/lazarus-packages/bgrabitmap
    git clone https://github.com/bgrabitmap/bgracontrols ~/lazarus-packages/bgracontrols
    lazbuild --add-package-link ~/lazarus-packages/bgrabitmap/bgrabitmap/bgrabitmappack.lpk
    lazbuild --add-package-link ~/lazarus-packages/bgracontrols/bgracontrols.lpk
    make gui          # build/mkbible
    git submodule update --init      # mkgui: the flat widgets and theme shared with the other MK programs
    make gui          # build/mkbible
It reads the module paths of `mkbiblet` (`~/.config/mkbible/mkbible.cfg`) and keeps its own `gui.*` settings there.
Strong's numbers: in a module that carries them (for example the Sword KJV with Strong's), words with a number are
underlined when the mouse is over them; a click opens a pop-up with the dictionary entry (Esc or Close dismisses it).
The Sword StrongsGreek / StrongsHebrew modules on the module folders are found automatically; Settings, Strong's
dictionaries picks others (a Sword .conf, a theWord or MySword dictionary).

Notes: a footnote shows as a small * and a cross reference note as a † after its word; a click opens a pop-up with the
note, or with the referenced verses (ranges such as John 1:1-3 included).  Options `--note` / `--xref` try them out.

Menus: File (open module, copy, select text, quit), View (text size, theme, go to, dictionaries), Search (find, the best known verses first (the list is data/popular-verses.txt, about 1000 references, no text), also a place such as John 3:16 or a Strong's number such as G26, recent searches under the empty box; scope: whole Bible, Old Testament, New Testament, this book, Law, History, Wisdom and poetry, Prophets, Gospels or Letters; match case, word starts (own finds owner, not down), whole words, regular expression), Settings (module folders, manage modules, reading
font, Strong's dictionaries, copy with or without verse numbers), Help.  Text in the reading pane is selected with the mouse (drag, or double-click a word) and copied with Ctrl+C.
Go to: the book button between the arrows (or Ctrl+G) opens a picker with every book as a grid and the chapters of the
chosen book beside it.
Keys: Left / Right chapter, Up / Down / PgUp / PgDn / Home / End scroll, Ctrl+F search, Ctrl+O modules, Ctrl+C copy.
Options for trying it out: `--dark`, `--search WORD`, `--chapter BOOK CHAPTER`, `--menu N`, `--select`, `--dialog font|paths|keys|download|dict|modules|aids|note|about`, `--strong`.

Known limits: the module list is a native pop-up menu; searching stops at 400 verses, and whole words and regular expressions work on bytes, so accented letters count as non-word characters there.

HiDPI: every size is scaled by the screen's dpi / 96 (checked at 96 and 144 dpi).  Windows: nothing in the GUI is
Unix specific, the config goes to `%APPDATA%\\mkbible`, and the font lists include Georgia and Segoe UI; build it
there with `build.bat gui` (or `lazbuild --ws=win32 gui\mkbible.lpi`).  MySword and theWord modules need `sqlite3.dll`
next to the program.  That build has not been tried.
