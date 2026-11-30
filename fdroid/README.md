# F-Droid

Draft files for submitting the Android app to F-Droid.  They go into a fork of https://gitlab.com/fdroid/fdroiddata:

* `metadata/com.mythicalkingdom.mkbible.yml` -> `metadata/com.mythicalkingdom.mkbible.yml`
* `srclibs/FPC.yml` -> `srclibs/FPC.yml` (the Free Pascal source, tag `release_3_2_2`)

The store text, icon and screenshots come from `fastlane/metadata/android/en-US/` in this repository.

## How the app is built there

F-Droid builds from source in a clean Debian machine and signs the result itself.  Everything the app needs is built from source by
`android/proof/native/build-all.sh`:

1. `build-toolchain.sh`: the Free Pascal cross compilers for Android (aarch64 and x86_64) from the Free Pascal source (the `FPC` srclib),
   using Debian's `fp-compiler` and `binutils-*-linux-gnu`.  The NDK (`ndk: r22b`) supplies only its C libraries.
2. `build-sqlite.sh`: `libsqlite3.so` from the SQLite source kept in `android/proof/native/third_party/sqlite`.
3. `build.sh a64` and `build.sh x64`: `libmkbibjni.so`, the Pascal Bible library, for both CPUs.

Then Gradle builds one APK with both CPUs (`-PmkbibleSingleApk=true`).  The bundled World English Bible and the fonts are in the
repository, so nothing is downloaded while building.  The version is `versionName` / `versionCode` in
`android/proof/app/build.gradle.kts`; a release is a git tag `vX.Y.Z` (the same number as the desktop programs).

## Trying it

With `fdroidserver` installed and a checkout of fdroiddata that has these two files:

    fdroid readmeta
    fdroid lint com.mythicalkingdom.mkbible
    fdroid build -v -l com.mythicalkingdom.mkbible:12

The build part needs F-Droid's build environment (see https://f-droid.org/docs/Build_Metadata_Reference/ and the buildserver
instructions in the fdroidserver repository).  The native part alone can be tried in a Debian container:

    apt-get install fp-compiler make binutils-aarch64-linux-gnu binutils-x86-64-linux-gnu gcc libc6-dev git
    NDK_ROOT=/path/to/ndk-r22b FPC_SOURCE=/path/to/fpc-release_3_2_2 android/proof/native/build-all.sh
