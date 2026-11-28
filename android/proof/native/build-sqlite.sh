#!/bin/sh
# Build libsqlite3.so for Android (arm64-v8a and x86_64) from SQLite's public domain amalgamation.
# The MySword and theWord readers load "libsqlite3.so" at run time; Android does not let apps use its own copy.
#   build-sqlite.sh        (downloads the source into native/sqlite/ if it is not there yet)
set -e
cd "$(dirname "$0")"
VER=3540100
YEAR=2026
SHA256=0a9c8e34352dad46006aa82836d5383bff9dc6bc9ce5a60553c05aa30e6ad1f9
NDK=${NDK_ROOT:-$HOME/Android/Sdk/ndk/22.1.7171670}
BIN=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
mkdir -p sqlite
if [ ! -f sqlite/sqlite-amalgamation-$VER/sqlite3.c ]; then
  curl -fsSL -o sqlite/amalg.zip https://www.sqlite.org/$YEAR/sqlite-amalgamation-$VER.zip
  echo "$SHA256  sqlite/amalg.zip" | sha256sum -c - >/dev/null || { echo "SQLite download does not match its checksum"; exit 1; }
  unzip -qo sqlite/amalg.zip -d sqlite
fi
for t in aarch64:arm64-v8a x86_64:x86_64; do
  cpu=${t%%:*}; abi=${t##*:}
  mkdir -p ../app/src/main/jniLibs/$abi
  $BIN/$cpu-linux-android24-clang -O2 -shared -fPIC -DSQLITE_THREADSAFE=1 -DSQLITE_OMIT_LOAD_EXTENSION \
    -o ../app/src/main/jniLibs/$abi/libsqlite3.so sqlite/sqlite-amalgamation-$VER/sqlite3.c
  $BIN/llvm-strip --strip-unneeded ../app/src/main/jniLibs/$abi/libsqlite3.so
done
ls -l ../app/src/main/jniLibs/*/libsqlite3.so
