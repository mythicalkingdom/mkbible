#!/bin/sh
# Everything native for a build from nothing (what F-Droid runs): the Free Pascal cross compilers (build-toolchain.sh, see there for
# what to install and FPC_SOURCE), SQLite, and libmkbibjni.so for arm64-v8a and x86_64.  NDK_ROOT names the NDK.
set -e
cd "$(dirname "$0")"
[ -d toolchain/lib ] || ./build-toolchain.sh
./build-sqlite.sh
./build.sh a64
./build.sh x64
