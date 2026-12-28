#!/bin/sh
# cross-compile libmkbibjni.so for Android: build.sh a64 (phone) | x64 (emulator)
#   With native/toolchain (made by build-toolchain.sh: Free Pascal from Debian's fpc-source, Debian's binutils, the NDK's C libraries)
#   that is what is used; otherwise the fpcupdeluxe installation in your home folder (see android/README.md).
#   NDK_ROOT can name the NDK folder (default: ~/Android/Sdk/ndk/22.1.7171670).
set -e
cd "$(dirname "$0")"
T=${1:-a64}
if [ "$T" = a64 ]; then CPU=aarch64; TR=aarch64-linux-android; ABI=arm64-v8a; PRE=aarch64-linux-gnu-; else CPU=x86_64; TR=x86_64-linux-android; ABI=x86_64; PRE=x86_64-linux-gnu-; fi
NDK_ROOT=${NDK_ROOT:-$HOME/Android/Sdk/ndk/22.1.7171670}
NDK=${NDK_SYSROOT_LIB:-$NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib}
TC=$(pwd)/toolchain
FPCV=$(fpc -iV 2>/dev/null || echo 3.2.2)
if [ -z "$FPC" ] && [ -d "$TC/lib/fpc/$FPCV/units/$CPU-android" ]; then
  # the compiler made by build-toolchain.sh for this CPU, no configuration file, Debian's binutils
  FPC=$TC/bin/ppc-android-$CPU
  U=$TC/lib/fpc/$FPCV/units/$CPU-android
  LINK="-n -XP$PRE"
  PFLAG=''
else
  PFLAG=-P$CPU
  FPC=${FPC:-$HOME/fpcupdeluxe/fpc/bin/x86_64-linux/fpc}
  C=${ANDROID_CROSS_BIN:-$HOME/fpcupdeluxe/cross/bin/all-android}
  U=$HOME/fpcupdeluxe/fpc/units/$CPU-android
  LINK="-FD$C/bin"
fi
command -v "$FPC" >/dev/null 2>&1 || [ -x "$FPC" ] || { echo "FPC cross compiler not found: run native/build-toolchain.sh, or see android/README.md"; exit 1; }
mkdir -p out-$T ../app/src/main/jniLibs/$ABI
$FPC -Tandroid $PFLAG -Fu$U/rtl -Fu$U/jni -Fu$U/paszlib -Fu$U/bzip2 -Fu$U/fcl-base -Fu$U/regexpr -Fu$U/sqlite -Fu$U/rtl-objpas -Fu$U/rtl-extra -Fu$U/rtl-unicode -Fu$U/hash -Fu$U/fcl-pdf -Fu$U/fcl-image -Fu$U/pasjpeg -Fu$U/libgd -Fu$U/fcl-xml -Fu../../../src -Fi../../../src -FUout-$T -FEout-$T \
  -O2 -XX -CX -Xs $LINK -Fl$NDK/$TR/29 -Fl$NDK/$TR -vew mkbibjni.pas
cp out-$T/libmkbibjni.so ../app/src/main/jniLibs/$ABI/
