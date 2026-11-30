#!/bin/sh
# Build libsqlite3.so for Android (arm64-v8a and x86_64) from SQLite's public domain amalgamation.
# The MySword and theWord readers load "libsqlite3.so" at run time; Android does not let apps use its own copy.
#   build-sqlite.sh        (compiles native/third_party/sqlite/sqlite3.c, which is kept in the repository: nothing is downloaded)
set -e
cd "$(dirname "$0")"
NDK=${NDK_ROOT:-$HOME/Android/Sdk/ndk/22.1.7171670}
BIN=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
SRC=third_party/sqlite/sqlite3.c
[ -f $SRC ] || { echo "$SRC is missing"; exit 1; }
for t in aarch64:arm64-v8a x86_64:x86_64; do
  cpu=${t%%:*}; abi=${t##*:}
  mkdir -p ../app/src/main/jniLibs/$abi
  $BIN/$cpu-linux-android24-clang -O2 -shared -fPIC -DSQLITE_THREADSAFE=1 -DSQLITE_OMIT_LOAD_EXTENSION \
    -o ../app/src/main/jniLibs/$abi/libsqlite3.so $SRC
  $BIN/llvm-strip --strip-unneeded ../app/src/main/jniLibs/$abi/libsqlite3.so
done
ls -l ../app/src/main/jniLibs/*/libsqlite3.so
