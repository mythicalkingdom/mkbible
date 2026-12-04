# Windows installer

An [Inno Setup](https://jrsoftware.org/isinfo.php) 6 installer for the 64 bit Windows build: the graphical reader
`mkbible.exe`, an optional set of command line tools (`bibconv`, `dictconv`, `bibimp`, `bibdump`, `bibmk`, `bibepub`)
with an optional PATH entry, a Start menu entry (and a desktop shortcut if asked) and an uninstaller.  It installs for
the current user by default (no administrator needed); the first wizard page lets the user choose all users instead.
Settings and downloaded modules (`%APPDATA%\mkbible`, `%APPDATA%\Sword`) are left alone when uninstalling.

## Building it

1. A 64 bit Free Pascal / Lazarus on the PATH (`fpc -iTP` must print `x86_64`) with BGRABitmap and BGRAControls, as for
   `build.bat gui` (see `gui\README.md`).
2. Inno Setup 6: `winget install JRSoftware.InnoSetup`.
3. Nothing else: the module downloader uses Windows' own HTTPS, so no OpenSSL DLLs are carried. (A `sqlite3.dll` can
   be added in `installer\redist`, see its README; it is optional.)
4. Run `installer\build-installer.bat`.  It reads the version from `src\mkbibversion.pas`, builds the programs with
   `build.bat gui`, and compiles `mkbible.iss` into `installer\Output\mkbible-<version>-setup.exe`.

The installer is unsigned, so Windows SmartScreen may warn on first run ("More info", "Run anyway").

## Building it on Linux (cross compiler and wine)

`make installer` (or `tools/cross-win64.sh installer`) cross-compiles `build/mkbible.exe` and the command line tools with a Free
Pascal cross compiler (fpcupdeluxe) and runs Inno Setup under wine, giving `installer/Output/mkbible-<version>-setup.exe` in about
ten seconds.  `make win` builds only the programs.  The text reader `mkbiblet` is Unix only and is not part of the Windows build.
See the headers of `tools/cross-win64.sh` and `tools/lazbuild-win64.sh` for what they need (the cross compiler, mingw-w64
binutils, Lazarus sources, the BGRA packages, wine with Inno Setup); the first run builds the Windows units into
`~/.local/share/fpc-win64`, shared by all projects (the same set-up as mkedit and mklist).  The programs built this way start
under wine, so a Windows-only problem can often be reproduced and fixed without a Windows machine.

## Building it on GitHub

`.github/workflows/windows.yml` builds the installer on a Windows runner (Lazarus from `setup-lazarus`, BGRABitmap and BGRAControls
at pinned commits, Inno Setup from Chocolatey), on a push to master that touches the sources, the GUI or the installer, and from
the Actions tab (*Run workflow*).  It is a check that the Windows build still works with the real Windows compiler; the installer is
kept as a build artifact for 14 days.  Releases are made with `tools/release.sh` (below), not by the workflow.

## Releasing

Change `MkVersion` in `src/mkbibversion.pas` and `versionName` / `versionCode` in `android/proof/app/build.gradle.kts` (the same
version for both), build the Android APKs by hand (`android/proof/build.sh release`, copied to `build/android/mkbible-<version>-<cpu>.apk`),
commit and push, then `tools/release.sh -n` (build only) or `tools/release.sh`: it builds the `.deb` and the installer, tags
`v<version>`, pushes the tag and creates the GitHub release with the `.deb`, the installer and the APKs attached.  The tag is also
what F-Droid builds (see `fdroid/README.md`).

## Testing it

Run it on a machine with none of the build tools, for example in Windows Sandbox: install, start mkbible, open
*Settings, Download modules* (this is the part that needs internet access), install a small module, then uninstall and check that the
install folder and the PATH entry are gone.
