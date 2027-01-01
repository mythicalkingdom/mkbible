#!/bin/sh
# Build the Debian packages:  tools/mkdeb.sh [arm64]   (or make deb)
#   build/mkbible_<version>_<arch>.deb      the tools (bibconv, dictconv, bibimp, bibdump, bibmk, bibepub) and mkbiblet, the text reader
#   build/mkbible-web_<version>_<arch>.deb  the web reader: the CGI program mkbible-web, mkbible-modules, mkbible.js / .css, the
#                                           example configuration and a setup guide; depends on libc only, no GUI libraries
#   build/mkbible-gui_<version>_<arch>.deb  the GUI reader with its menu entry (only if build/mkbible exists: make gui), amd64 only
# No argument: the programs in build/ for this machine's architecture (run ./build.sh and make gui first).
# arm64:       the programs in build/arm64 (tools/cross-arm64.sh), for Raspberry Pi and ARM servers; no GUI package.
set -e
cd "$(dirname "$0")/.."
VERSION=$(sed -n "s/^ *MkVersion = '\(.*\)';/\1/p" src/mkbibversion.pas | head -1)
if [ "$1" = arm64 ]; then
  ARCH=arm64; BIN=build/arm64; STRIP=aarch64-linux-gnu-strip
  [ -x build/arm64/mkbiblet ] || { echo "build first: tools/cross-arm64.sh"; exit 1; }
else
  ARCH=$(dpkg --print-architecture); BIN=build; STRIP=strip
  [ -x build/mkbiblet ] || { echo "build first: ./build.sh"; exit 1; }
fi
MAINT="${DEBFULLNAME:-mkbible} <${DEBEMAIL:-noreply@users.noreply.github.com}>"
PFX=/usr

# pkg NAME  -> stage directory with the documents every package carries (copyright, changelog)
stage() {
  S=build/deb-$1
  rm -rf "$S"
  mkdir -p "$S/usr/share/doc/$1" "$S/usr/bin"
  cat > "$S/usr/share/doc/$1/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: mkbible
Source: https://github.com/mythicalkingdom/mkbible

Files: *
Copyright: 2026 The mkbible authors
License: GPL-3
 This program is free software: you can redistribute it and/or modify it under the terms of the GNU General
 Public License version 3 as published by the Free Software Foundation.
 .
 On Debian systems the full text of the GNU General Public License version 3 is in
 /usr/share/common-licenses/GPL-3.
EOF
  cat > "$S/usr/share/doc/$1/changelog" <<EOF
mkbible ($VERSION) unstable; urgency=low

  * Release $VERSION. History: github.com/mythicalkingdom/mkbible

 -- $MAINT  $(date -R)
EOF
  gzip -9n "$S/usr/share/doc/$1/changelog"
}

# finish NAME DEPENDS RECOMMENDS EXTRA-FIELDS SHORT-DESCRIPTION LONG-DESCRIPTION
finish() {
  S=build/deb-$1
  for f in "$S"/usr/bin/*; do $STRIP --strip-unneeded "$f" 2> /dev/null || true; done
  SIZE=$(du -sk "$S" | cut -f1)
  mkdir -p "$S/DEBIAN"
  {
    echo "Package: $1"
    echo "Version: $VERSION"
    echo "Architecture: $ARCH"
    echo "Section: text"
    echo "Priority: optional"
    echo "Depends: $2"
    [ -n "$3" ] && echo "Recommends: $3"
    [ -n "$4" ] && printf '%s\n' "$4"
    echo "Installed-Size: $SIZE"
    echo "Maintainer: $MAINT"
    echo "Homepage: https://github.com/mythicalkingdom/mkbible"
    echo "Description: $5"
    printf '%s\n' "$6"
  } > "$S/DEBIAN/control"
  find "$S" -type d -exec chmod 755 {} +
  find "$S/usr/share" -type f -exec chmod 644 {} +
  [ -f "$S/DEBIAN/conffiles" ] && chmod 644 "$S/DEBIAN/conffiles"
  OUT=build/$1_${VERSION}_${ARCH}.deb
  fakeroot dpkg-deb --build --root-owner-group "$S" "$OUT" > /dev/null
  rm -rf "$S"
  echo "$OUT"
  dpkg-deb --info "$OUT" | grep -E "^ (Package|Version|Architecture|Depends|Installed-Size)" | sed 's/^ /   /'
}

# ---- mkbible: the tools and the text reader
stage mkbible
for p in mkbiblet bibconv dictconv bibimp bibdump bibmk bibepub; do install -m 755 $BIN/$p build/deb-mkbible/usr/bin/$p; done
install -m 644 README.md build/deb-mkbible/usr/share/doc/mkbible/README.md
finish mkbible "libc6" "libsqlite3-0" "" \
  "Bible module tools and a text mode Bible reader" \
" Free Pascal objects and programs for Bible modules: Sword, MySword, theWord,
 STEP, OSIS, Zefania, USFX, USFM, USX, Beblia, Unbound and verse-per-line files.
 Includes converters between the formats (bibconv, dictconv), inspection tools,
 an EPUB exporter (bibepub) and mkbiblet, a text mode reader.
 .
 The GUI reader is in the package mkbible-gui, the web reader in mkbible-web."

# ---- mkbible-web: the web reader (no GUI libraries)
stage mkbible-web
install -m 755 $BIN/mkbibleweb build/deb-mkbible-web/usr/bin/mkbible-web
install -m 755 $BIN/mkbiblemodules build/deb-mkbible-web/usr/bin/mkbible-modules
W=build/deb-mkbible-web/usr/share/doc/mkbible-web
install -m 644 web/mkbible.js web/mkbible.css web/mkbible-web.conf.example web/README.md web/getting-started.html web/demo.html web/reader.html web/mobile.html "$W/"
install -d "$W/offline"
install -m 644 web/offline/* "$W/offline/"
if [ -f build/mkbwasm.wasm ]; then install -m 644 build/mkbwasm.wasm "$W/offline/"; else echo "note: no build/mkbwasm.wasm (tools/build-wasm.sh): mkbible-web goes without reading offline"; fi
# the configuration is a conffile: upgrades keep the owner's changes
mkdir -p build/deb-mkbible-web/etc build/deb-mkbible-web/DEBIAN build/deb-mkbible-web/var/lib/mkbible/mods   # (the module folder of the example configuration)
install -m 644 web/mkbible-web.conf.example build/deb-mkbible-web/etc/mkbible-web.conf
echo /etc/mkbible-web.conf > build/deb-mkbible-web/DEBIAN/conffiles
finish mkbible-web "libc6" "libsqlite3-0, libssl3t64 | libssl3" \
"Suggests: apache2 | nginx
Replaces: mkbible (<< $VERSION)
Breaks: mkbible (<< $VERSION)" \
  "Bible web service: CGI program, hover-verse script and module installer" \
" mkbible-web is a CGI program that serves Bible passages and searches (JSON,
 HTML or text) from Sword and other Bible modules, with mkbible.js and
 mkbible.css to add hover verses, Strong's numbers and a search page to any
 web page, and mobile.html, a reader for e-readers, phones and tablets that can
 keep Bibles on the device. mkbible-modules downloads Sword modules. It needs only the C
 library: no GUI libraries. Start with /usr/share/doc/mkbible-web/getting-started.html."

# ---- mkbible-gui: the GUI reader (built with Lazarus, amd64 only)
if [ "$ARCH" != arm64 ] && [ -x build/mkbible ]; then
  stage mkbible-gui
  G=build/deb-mkbible-gui
  install -m 755 build/mkbible $G/usr/bin/mkbible
  [ -x build/mkbiblehelper ] && install -m 755 build/mkbiblehelper $G/usr/bin/mkbiblehelper
  install -d $G/usr/share/applications $G/usr/share/icons/hicolor/scalable/apps
  install -m 644 tools/mkbible.desktop $G/usr/share/applications/mkbible.desktop
  install -m 644 icons/mkbible.svg $G/usr/share/icons/hicolor/scalable/apps/mkbible.svg
  for n in 16 32 48 64 128 256; do
    install -d $G/usr/share/icons/hicolor/${n}x${n}/apps
    install -m 644 icons/mkbible-$n.png $G/usr/share/icons/hicolor/${n}x${n}/apps/mkbible.png
  done
  finish mkbible-gui "libc6, libgtk2.0-0t64 | libgtk2.0-0, libssl3t64 | libssl3 | libssl1.1" "mkbible, libsqlite3-0" \
"Replaces: mkbible (<< $VERSION)
Breaks: mkbible (<< $VERSION)" \
    "Graphical Bible reader for Sword and other Bible modules" \
" mkbible, a GTK2 Bible reader that opens Sword, MySword, theWord and other
 module formats, with search, cross references, Strong's numbers and
 dictionaries. Also mkbiblehelper, which lets the word processor mkwrite insert
 verses. The command line tools are in the package mkbible."
fi

# ---- keep only the newest KEEP_DEBS versions of every package and architecture in build/ (older ones are
# on the GitHub releases; KEEP_DEBS=0 keeps everything)
KEEP_DEBS=${KEEP_DEBS:-3}
if [ "$KEEP_DEBS" -gt 0 ]; then
  for k in $(ls build/*_*_*.deb 2>/dev/null | sed -E 's|^build/(.*)_[^_]+_([^_]+)\.deb$|\1_\2|' | sort -u); do
    pkg=${k%_*}; arch=${k##*_}
    ls build/${pkg}_*_${arch}.deb | sed -E "s|^build/${pkg}_(.*)_${arch}\.deb\$|\1|" | sort -V | head -n -"$KEEP_DEBS" |
      while read -r v; do echo "removing old build/${pkg}_${v}_${arch}.deb"; rm -f "build/${pkg}_${v}_${arch}.deb"; done
  done
fi
