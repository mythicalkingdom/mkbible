# mkbible for Android (work in progress)

A Kotlin / Jetpack Compose reader on top of the same Pascal core the desktop programs use. The Pascal units are
cross-compiled into `libmkbibjni.so` (one JNI library, `proof/native/mkbibjni.pas`); the app calls it for modules,
chapters (as styled events), search, notes and Strong's lookups.

What works: reading (red letters, notes, cross references, headings), go to / search, Strong's lookup, importing
Bible modules in Sword, MySword, theWord, OSIS, Zefania, USFX, USFM / USX (zip), verse-per-line and other formats
(imported from a file, or downloaded from the CrossWire and eBible.org Sword repositories), select and copy,
search with highlighted matches, text size, spacing, font and light / dark theme.

## Build
Needs, all free:
- the Android SDK (platform 35, build-tools 35) and **NDK r21e or r22b** (FPC 3.2.x needs GNU `as` / `ld`, which newer
  NDKs no longer ship),
- JDK 17 or newer (a full JDK, not just the JRE),
- the Free Pascal Android cross compilers (aarch64 and x86_64), for instance from `fpcupdeluxe`.

    cd android/proof
    ./build.sh                       # SQLite and the Pascal library for arm64 and x86_64, then ./gradlew assembleDebug

`native/build-sqlite.sh` builds `libsqlite3.so` (MySword modules are SQLite files and Android does not let an app use its own
copy) from SQLite's public domain amalgamation, which is kept in `proof/native/third_party/sqlite` so that nothing is downloaded
while building.
The paths in `native/build.sh` can be overridden with `FPC`, `ANDROID_CROSS_BIN` and `NDK_SYSROOT_LIB`.
The one module the app ships with, the World English Bible Updated from eBible.org (public domain), is kept in the repository under `proof/app/src/main/assets/sword`, so the build downloads nothing.  On a new install the app offers to download more (ASV, KJV with Strong's numbers,
NASB 1995, the Strong's dictionaries, and modules in the phone's language): nothing is downloaded unless the user ticks it
and taps Download, and Skip leaves the app fully usable.  `local.properties` must point `sdk.dir` at your Android SDK.

For a smaller APK: `./build.sh release` makes one APK per CPU (arm64-v8a for phones, x86_64 for emulators) and a
universal one, about 9 MB each (R8 code shrinking).  The release APKs are signed with your own key when
`~/.config/mkbible/keystore.properties` (or `$MKBIBLE_KEYSTORE_PROPERTIES`) exists: it holds `storeFile`, `storePassword`,
`keyAlias` and `keyPassword`. Keep that key outside the repository and back it up: apps signed with it can only be updated
with the same key.  Without it the build falls back to the debug key.

Install on an emulator or phone: `adb install -r app/build/outputs/apk/debug/app-debug.apk`.

## Bookmarks, highlights and notes

Tap a verse number: bookmark the verse, highlight it in one of five colours, or add a note. The menu has *Bookmarks and notes...*, which
lists them in the order of the Bible, goes to one, removes one, and exports or imports them as a text file (the same format as the
desktop reader, see `src/mkbibaids.pas`, so the two can exchange them). They are kept in the app's private storage in
`readingaids.txt` and belong to the verse, not to a module.

## Fonts

The reader can use the system serif or sans fonts, or two bundled fonts: Charis SIL and Atkinson Hyperlegible. Both are
under the SIL Open Font License; the licence texts are in `android/fonts/` and the font files in
`proof/app/src/main/res/font/`.
