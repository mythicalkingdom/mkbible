#!/bin/sh
# Builds and runs tools/testcore.pas: search scopes, reading plans, reading aids and their merging, verse of the day.
# Uses a throw-away HOME (the settings and aids are written there) and the module ASV of ~/.sword for the tests that need a Bible.
# Usage: tools/test-core.sh [path of a Bible module .conf]
set -e
cd "$(dirname "$0")/.."
BIBLE=${1:-$HOME/.sword/mods.d/asv.conf}
T=$(mktemp -d /tmp/mkbtest.XXXXXX)
fpc -B -Fusrc -Fisrc -FU$T -FE$T -vew tools/testcore.pas > $T/log 2>&1 || { tail -20 $T/log; rm -rf $T; exit 1; }
mkdir -p $T/home
HOME=$T/home SWORD_PATH=$(dirname "$(dirname "$BIBLE")") $T/testcore "$BIBLE"; rc=$?
rm -rf $T
exit $rc
