#!/bin/sh
# Build everything for a release on this machine and publish it on GitHub:
#   tools/release.sh -n    dry run: build the .deb and the Windows installer and check the Android APKs, publish nothing
#   tools/release.sh --ci-windows   the Windows installer is built and attached by GitHub (.github/workflows/release-windows.yml,
#                          started by the tag this script pushes): it is not built or attached here
#   tools/release.sh       the same, then tag v<VERSION>, push the tag and create the GitHub release with the files
# VERSION is MkVersion in src/mkbibversion.pas (also the Android versionName: they are kept the same).  Run it from a clean
# master that has been pushed.  Needs what `make deb`, `make installer` (cross compiler and wine, see installer/README.md) and
# the `gh` command (logged in) need.  The Android APKs are built by hand (android/proof/build.sh release) and copied to
# build/android/mkbible-<VERSION>-<cpu>.apk; they are attached when they are there.
set -e
cd "$(dirname "$0")/.."
DRY=no
CIWIN=no
for a in "$@"; do
  [ "$a" = "-n" ] && DRY=yes
  [ "$a" = "--ci-windows" ] && CIWIN=yes
done
VERSION=$(sed -n "s/^ *MkVersion = '\(.*\)';/\1/p" src/mkbibversion.pas | head -1)
[ -n "$VERSION" ] || { echo "no MkVersion in src/mkbibversion.pas"; exit 1; }
AV=$(sed -n 's/^ *versionName = "\(.*\)"/\1/p' android/proof/app/build.gradle.kts | head -1)
[ "$AV" = "$VERSION" ] || { echo "the Android versionName is $AV, the desktop version $VERSION: keep them the same"; exit 1; }
TAG=v$VERSION
ARCH=$(dpkg --print-architecture)
DEBS="build/mkbible_${VERSION}_${ARCH}.deb build/mkbible-web_${VERSION}_${ARCH}.deb build/mkbible-gui_${VERSION}_${ARCH}.deb build/mkbible_${VERSION}_arm64.deb build/mkbible-web_${VERSION}_arm64.deb"
SETUP=installer/Output/mkbible-${VERSION}-setup.exe
APKS=$(ls build/android/mkbible-${VERSION}-*.apk 2>/dev/null || true)

if [ "$DRY" = no ]; then
  command -v gh > /dev/null || { echo "the gh command is needed"; exit 1; }
  [ "$(git rev-parse --abbrev-ref HEAD)" = master ] || { echo "not on master"; exit 1; }
  [ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "uncommitted changes: commit them first"; exit 1; }
  git fetch -q origin master --tags
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/master)" ] || { echo "master is not the same as origin/master: push (or pull) first"; exit 1; }
  if git rev-parse -q --verify "refs/tags/$TAG" > /dev/null; then echo "tag $TAG exists (F-Droid or an earlier run used it): bump the version"; exit 1; fi
fi

echo "== version $VERSION ($TAG)"
make > /dev/null
tools/build-wasm.sh > /dev/null          # build/mkbwasm.wasm, in the packages of mkbible-web
make gui > /dev/null
make deb > /dev/null
make arm64 > /dev/null
[ "$CIWIN" = yes ] || make installer > /dev/null
for d in $DEBS; do [ -f "$d" ] || { echo "missing $d"; exit 1; }; done
if [ "$CIWIN" = yes ]; then SETUP=; echo "Windows installer: built and attached by GitHub Actions after the tag is pushed"; else [ -f "$SETUP" ] || { echo "missing $SETUP"; exit 1; }; fi
ls -l $DEBS $SETUP
if [ -n "$APKS" ]; then ls -l $APKS; else echo "note: no Android APKs for $VERSION in build/android (build them first to attach them)"; fi

if [ "$DRY" = yes ]; then echo "dry run: nothing published"; exit 0; fi
git tag -a "$TAG" -m "mkbible $VERSION"
git push origin "$TAG"
# the "Which file do I need?" table (tools/release-notes.md) goes first, then GitHub's generated changelog
NOTES=$(mktemp)
sed "s/@VERSION@/$VERSION/g" tools/release-notes.md > "$NOTES"
gh release create "$TAG" $DEBS $SETUP $APKS --title "mkbible $VERSION" --notes-file "$NOTES" --generate-notes
rm -f "$NOTES"
echo "published $TAG"
