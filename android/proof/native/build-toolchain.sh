#!/bin/sh
# Builds the Free Pascal cross compilers for Android (aarch64 for phones, x86_64 for emulators) from the Free Pascal source, into
# native/toolchain/.  Nothing binary is downloaded.  It needs, on Debian or Ubuntu:
#
#     apt-get install fp-compiler make binutils-aarch64-linux-gnu binutils-x86-64-linux-gnu gcc libc6-dev git
#
#   - the Free Pascal source of version 3.2.2: FPC_SOURCE names a checkout of the git tag release_3_2_2
#     (https://gitlab.com/freepascal.org/fpc/source.git; F-Droid's build supplies it as a srclib).  Without FPC_SOURCE this script
#     clones the tag itself, which needs a network.
#   - the Android NDK (any recent one: only its C libraries are used, from NDK_ROOT; the app is built with r22b).
# The assembler and linker are Debian's GNU binutils for the matching CPU (they make the same ELF files for Android).
# native/build.sh uses native/toolchain automatically when it exists.  It takes a while: the compiler and the RTL for two targets.
set -e
cd "$(dirname "$0")"
FPCV=3.2.2
PREFIX=$(pwd)/toolchain
rm -rf toolchain
mkdir -p toolchain
if [ -n "$FPC_SOURCE" ]; then
  [ -f "$FPC_SOURCE/Makefile" ] || { echo "$FPC_SOURCE is not a Free Pascal source tree"; exit 1; }
  cp -r "$FPC_SOURCE" toolchain/src
else
  git clone -q --depth 1 --branch release_3_2_2 https://gitlab.com/freepascal.org/fpc/source.git toolchain/src
fi
[ "$(fpc -iV)" = "$FPCV" ] || echo "note: the compiler used to build is $(fpc -iV), the source is $FPCV"
cd toolchain/src
mkdir -p "$PREFIX/bin"
for t in aarch64:aarch64-linux-gnu:a64 x86_64:x86_64-linux-gnu:x64; do
  cpu=${t%%:*}; rest=${t#*:}; pre=${rest%%:*}-; ab=${rest##*:}
  command -v ${pre}as >/dev/null || { echo "${pre}as not found: install binutils-$(echo ${pre%-} | sed 's/_/-/g')"; exit 1; }
  O="OS_TARGET=android CPU_TARGET=$cpu BINUTILSPREFIX=$pre NOGDB=1"
  # the compiler for this target (a cross compiler, ppcross<cpu>, when the CPU differs from this machine's), without the compiler that would run on Android
  make -j${JOBS:-4} compiler_cycle $O NoNativeBinaries=1
  PPX=
  for c in ppcross$ab ppc$ab; do [ -z "$PPX" ] && [ -x compiler/$c ] && PPX=$(pwd)/compiler/$c; done
  [ -n "$PPX" ] || { echo "no compiler was built for $cpu"; exit 1; }
  cp "$PPX" "$PREFIX/bin/ppc-android-$cpu"
  PPX="$PREFIX/bin/ppc-android-$cpu"
  make -j${JOBS:-4} rtl $O PP=$PPX
  # the units of the packages the app uses and more (a few seconds each)
  make -j${JOBS:-4} packages $O PP=$PPX
  # install the units: toolchain/lib/fpc/<version>/units/<cpu>-android/<package> (rtl and each package that was built)
  U="$PREFIX/lib/fpc/$FPCV/units/$cpu-android"
  mkdir -p "$U/rtl"
  cp rtl/units/$cpu-android/* "$U/rtl/"
  for d in packages/*/units/$cpu-android; do
    [ -d "$d" ] || continue
    p=$(basename "$(dirname "$(dirname "$d")")")
    mkdir -p "$U/$p"
    cp "$d"/* "$U/$p/"
  done
  rm -f compiler/ppcross$ab compiler/ppc$ab
done
echo "built:"; ls "$PREFIX/bin" "$PREFIX/lib/fpc/$FPCV/units"
