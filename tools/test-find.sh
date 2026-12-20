#!/bin/sh
# Builds and runs the tests of src/mkbibfind.pas (the word search of the readers).  Usage: tools/test-find.sh
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d)
fpc -B -Fusrc -FU$T -FE$T -vew tools/testfind.pas > $T/log 2>&1 || { tail $T/log; exit 1; }
$T/testfind
rm -rf $T
