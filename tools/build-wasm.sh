#!/bin/sh
# Builds build/mkbwasm.wasm: the web program for browsers, for reading without a connection (web/offline, src/mkbwasm.pas).
#   tools/build-wasm.sh
# It needs the development version of Free Pascal, which is fetched (the commit below) and built with the installed fpc the first time, about
# two minutes and 1 GB, and binaryen from npm; both are kept in MKB_WASM_TOOLS (default ~/.cache/mkbible-wasm). Needs: fpc 3.2.2, git, make, node, npm, python3.
set -e
cd "$(dirname "$0")/.."
FPC_COMMIT=fa547aaa2cf1734137a528099e0476b5ddf301bb
BINARYEN=134.0.0
T=${MKB_WASM_TOOLS:-$HOME/.cache/mkbible-wasm}
SRC=$T/fpc-$(echo $FPC_COMMIT | cut -c1-10)
OPT=$T/binaryen-$BINARYEN/node_modules/.bin/wasm-opt
mkdir -p "$T" build/wasm
if [ ! -f "$SRC/ready" ]; then
  echo "fetching and building Free Pascal for WebAssembly in $SRC"
  rm -rf "$SRC"; mkdir -p "$SRC"
  git -C "$SRC" init -q
  n=1; until git -C "$SRC" fetch -q --depth 1 https://gitlab.com/freepascal.org/fpc/source.git $FPC_COMMIT; do [ $n -lt 4 ] || exit 1; n=$((n + 1)); sleep 3; done
  git -C "$SRC" checkout -q FETCH_HEAD
  make -C "$SRC" -j4 all OS_TARGET=wasip1 CPU_TARGET=wasm32 BINUTILSPREFIX= OPT=-O2 PP="$(command -v fpc)" > "$T/fpc.log" 2>&1 || { tail -20 "$T/fpc.log"; exit 1; }
  touch "$SRC/ready"
fi
[ -x "$OPT" ] || npm install --silent --no-audit --no-fund --prefix "$T/binaryen-$BINARYEN" binaryen@$BINARYEN > /dev/null
U=
for d in "$SRC"/packages/*/units/wasm32-wasip1 "$SRC"/rtl/units/wasm32-wasip1; do U="$U -Fu$d"; done
rm -f build/wasm/*
# not -XX: this compiler stops with an error
"$SRC/compiler/ppcrosswasm32" -n -B -Twasip1 -O2 -CX $U -Fusrc -Fisrc -FUbuild/wasm -FEbuild/wasm -vew src/mkbwasm.pas > build/wasm/log 2>&1 || { grep -E "Error|Fatal" build/wasm/log; exit 1; }
python3 tools/wasm-lower.py build/wasm/mkbwasm build/mkbwasm.wasm "$OPT" 2> build/wasm/opt.log || { tail -5 build/wasm/opt.log; exit 1; }
ls -l build/mkbwasm.wasm
