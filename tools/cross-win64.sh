#!/bin/sh
# Cross-compile the 64 bit Windows programs on Linux, and optionally build the installer with Inno Setup under wine.
#   tools/cross-win64.sh            build/mkbible.exe (the GUI reader), build/mkbiblehelper.exe (its helper for mkwrite) and the command line tools (bibconv.exe, dictconv.exe,
#                                   bibimp.exe, bibdump.exe, bibmk.exe, bibepub.exe); the text reader mkbiblet is Unix only
#   tools/cross-win64.sh installer  that, and installer/Output/mkbible-<version>-setup.exe
# Needs what tools/lazbuild-win64.sh needs (cross compiler, mingw-w64 binutils, Lazarus sources, BGRA packages; its
# Windows units are cached once for all projects), and for the installer wine with Inno Setup in C:\Program Files.
set -e
cd "$(dirname "$0")/.."
PFX=x86_64-w64-mingw32-
FPCUP=${FPCUP:-$HOME/fpcupdeluxe}
WIN64=${WIN64:-$HOME/.local/share/fpc-win64}
PPC=$FPCUP/fpc/bin/x86_64-linux/ppcrossx64
mkdir -p build/gui-units build/win-units build/helper-units
# the GUI (this also makes the shared cache of Windows units, with its fpc.cfg, on the first run)
LOG=$(mktemp)
tools/lazbuild-win64.sh gui/mkbible.lpi > "$LOG" 2>&1 || { grep -i "error\|fatal" "$LOG" | tail; echo "build failed, full log: $LOG"; exit 1; }
tools/lazbuild-win64.sh gui/mkbiblehelper.lpi > "$LOG" 2>&1 || { grep -i "error\|fatal" "$LOG" | tail; echo "helper build failed, full log: $LOG"; exit 1; }
rm -f "$LOG"
# the command line tools, with the cross compiler and the same cache
for p in bibconv dictconv bibimp bibdump bibmk bibepub; do
  PPC_CONFIG_PATH=$WIN64 $PPC -Twin64 -Px86_64 -O2 -XX -CX -Xs -Fusrc -Fisrc -FUbuild/win-units -FEbuild -vew src/$p.pas > build/win-$p.log 2>&1 \
    || { tail -5 build/win-$p.log; echo "$p failed"; exit 1; }
  rm -f build/win-$p.log
done
for f in mkbible mkbiblehelper bibconv dictconv bibimp bibdump bibmk bibepub; do
  ${PFX}strip --strip-unneeded build/$f.exe
done
echo "build/mkbible.exe  ($(du -h build/mkbible.exe | cut -f1)) and the command line tools"
if [ "$1" = installer ]; then
  VERSION=$(sed -n "s/^ *MkVersion = '\(.*\)';/\1/p" src/mkbibversion.pas | head -1)
  ISCC=$(ls -d "$HOME"/.wine/drive_c/Program\ Files*/Inno\ Setup*/ISCC.exe 2>/dev/null | tail -1)
  [ -n "$ISCC" ] || { echo "Inno Setup not found under wine ($HOME/.wine)"; exit 1; }
  (cd installer && wine "$ISCC" /DMyVersion="$VERSION" mkbible.iss 2>&1 | tail -3)
  echo "installer/Output/mkbible-$VERSION-setup.exe"
fi
