#!/bin/sh
# How well the order of the hits puts the verse people expect near the top (tools/relevance.txt, tools/testrank.pas).
#   tools/test-rank.sh [-l] [--min-top3 PERCENT] [Bible module .conf]      (-l lists each search)
set -e
cd "$(dirname "$0")/.."
LIST=; MIN=
while [ $# -gt 0 ]; do
  case "$1" in
    -l) LIST=--list; shift;;
    --min-top3) MIN="--min-top3 $2"; shift 2;;
    *) break;;
  esac
done
BIBLE=${1:-$HOME/.sword/mods.d/asv.conf}
T=$(mktemp -d /tmp/mkbrank.XXXXXX)
fpc -B -Fusrc -Fisrc -FU$T -FE$T -vew tools/testrank.pas > $T/log 2>&1 || { tail -20 $T/log; rm -rf $T; exit 1; }
mkdir -p $T/home
HOME=$T/home SWORD_PATH=$(dirname "$(dirname "$BIBLE")") $T/testrank "$BIBLE" tools/relevance.txt $LIST $MIN; rc=$?
rm -rf $T
exit $rc
