#!/bin/sh
# Takes the screenshots of docs/images (the desktop reader) in a virtual X display with a throw-away HOME and only public
# domain modules (KJV with Strong's, ASV, WEB), so that nothing private shows.  Needs Xvfb, xdotool and ImageMagick (import, convert),
# the built GUI (build/mkbible) and the modules kjv, asv and engwebu2025eb in /usr/share/sword or ~/.sword.
#   tools/docshots.sh [name ...]      all shots, or the ones named
cd "$(dirname "$0")/.." || exit 1
OUT=docs/images
W=/tmp/mkbible-docs
rm -rf $W
DISP=:98
mkdir -p $OUT $W/pub/mods.d $W/pub/modules/texts/ztext $W/pub/modules/lexdict/zld $W/home/.config/mkbible
for c in /usr/share/sword/mods.d/kjv.conf $HOME/.sword/mods.d/asv.conf $HOME/.sword/mods.d/engwebu2025eb.conf \
         /usr/share/sword/mods.d/strongsgreek.conf /usr/share/sword/mods.d/strongshebrew.conf $HOME/.cache/mkbible-docs/tsk/mods.d/tsk.conf; do
  [ -f "$c" ] || continue
  dp=$(grep -i "^DataPath" $c | cut -d= -f2 | tr -d '\r'); dp=${dp%/}; dp=${dp#./}
  case $dp in modules/lexdict/*) dp=$(dirname $dp);; esac        # a dictionary's DataPath is a file prefix inside its folder
  cp $c $W/pub/mods.d/; mkdir -p "$W/pub/$(dirname $dp)"; rm -rf "$W/pub/$dp"; ln -sfn "$(dirname $(dirname $c))/$dp" "$W/pub/$dp"
done
Xvfb $DISP -screen 0 1280x860x24 >/dev/null 2>&1 &
XPID=$!
sleep 1
cfg() {   # cfg book chapter [extra lines...]
  b=$1; c=$2; shift 2
  { echo "gui.fontsize = 18"; echo "gui.module = $W/pub/mods.d/kjv.conf"; echo "gui.book = $b"; echo "gui.chapter = $c"
    echo "gui.strongs.greek = $W/pub/mods.d/strongsgreek.conf"; echo "gui.strongs.hebrew = $W/pub/mods.d/strongshebrew.conf"
    echo "path = $W/pub"; for l in "$@"; do echo "$l"; done; } > $W/home/.config/mkbible/mkbible.cfg
}
# shot name wait "app args" [xdotool commands run after the wait]
shot() {
  name=$1; wait=$2; args=$3; act=$4
  case " $ONLY " in *" all "*|*" $name "*) ;; *) return;; esac
  rm -f $W/home/.config/mkbible/readingaids.txt; [ -n "$AIDS" ] && cp "$AIDS" $W/home/.config/mkbible/readingaids.txt
  env HOME=$W/home NO_AT_BRIDGE=1 DISPLAY=$DISP sh -c "exec build/mkbible $args" >/dev/null 2>&1 &
  P=$!
  sleep $wait
  [ -n "$act" ] && { DISPLAY=$DISP sh -c "$act"; sleep 1; }
  DISPLAY=$DISP import -window root $W/raw.png
  convert $W/raw.png -fuzz 1% -trim +repage $OUT/$name.png
  kill $P 2>/dev/null; wait $P 2>/dev/null
  echo "$name"
}
ONLY=${*:-all}
. "$(dirname "$0")/docshots.list"
kill $XPID 2>/dev/null
rm -rf $W
