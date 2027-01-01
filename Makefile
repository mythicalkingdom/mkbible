# mkbible - Bible module tools, a GUI reader and a text mode reader, mkbiblet (Free Pascal)
#   make              build everything into ./build (runs build.sh)
#   make install      install the programs (also mkbible-web, the CGI program, and mkbible-modules, the module installer) and documents (and the GUI reader, mkbible, if `make gui` built it)   (PREFIX=/usr/local, DESTDIR for packaging)
#   make uninstall    remove them again
#   make gui          build the GUI reader (needs Lazarus, BGRABitmap and BGRAControls, see gui/README.md)
#   make deb          build the Debian packages mkbible, mkbible-web and (if `make gui` built it) mkbible-gui, in build/ (tools/mkdeb.sh)
#   make arm64        cross-compile the programs for 64 bit ARM Linux and build the arm64 packages mkbible and mkbible-web (tools/cross-arm64.sh)
#   make check        run the regression suite (needs Sword and sample files, see tools/regress.sh)
#   make win          cross-compile mkbible.exe and the command line tools for 64 bit Windows on Linux (tools/cross-win64.sh)
#   make installer    that, and the Inno Setup installer under wine: installer/Output/mkbible-<version>-setup.exe
#   make clean
PREFIX  ?= /usr/local
BINDIR  ?= $(PREFIX)/bin
DOCDIR  ?= $(PREFIX)/share/doc/mkbible

# the programs people use; the rest in build/ (bibtest, dicttest, comrt, ...) are test and inspection tools
PROGRAMS = mkbiblet bibconv dictconv bibimp bibdump bibmk bibepub

deb: build/mkbiblet
	tools/mkdeb.sh

arm64:
	tools/cross-arm64.sh
	tools/mkdeb.sh arm64

gui:
	mkdir -p build/gui-units
	lazbuild --ws=gtk2 gui/mkbible.lpi
	mkdir -p build/helper-units
	lazbuild --ws=gtk2 gui/mkbiblehelper.lpi

.PHONY: deb arm64 gui all install uninstall check win installer clean

all:
	./build.sh

build/mkbiblet:
	./build.sh

install: build/mkbiblet
	install -d $(DESTDIR)$(BINDIR) $(DESTDIR)$(DOCDIR)
	for p in $(PROGRAMS); do install -m 755 build/$$p $(DESTDIR)$(BINDIR)/$$p; done
	install -m 755 build/mkbibleweb $(DESTDIR)$(BINDIR)/mkbible-web
	install -m 755 build/mkbiblemodules $(DESTDIR)$(BINDIR)/mkbible-modules
	install -d $(DESTDIR)$(DOCDIR)/web
	install -m 644 web/mkbible.js web/mkbible.css web/mkbible-web.conf.example web/README.md web/getting-started.html web/demo.html web/reader.html web/mobile.html $(DESTDIR)$(DOCDIR)/web/
	install -d $(DESTDIR)$(DOCDIR)/web/offline
	install -m 644 web/offline/* $(DESTDIR)$(DOCDIR)/web/offline/
	@if [ -f build/mkbwasm.wasm ]; then install -m 644 build/mkbwasm.wasm $(DESTDIR)$(DOCDIR)/web/offline/; else echo 'reading without a connection is not complete: run tools/build-wasm.sh first (or take mkbwasm.wasm from the package mkbible-web)'; fi
	@if [ -x build/mkbible ]; then install -m 755 build/mkbible $(DESTDIR)$(BINDIR)/mkbible; echo installed mkbible; \
	[ -x build/mkbiblehelper ] && install -m 755 build/mkbiblehelper $(DESTDIR)$(BINDIR)/mkbiblehelper; \
	install -d $(DESTDIR)$(PREFIX)/share/applications; install -m 644 tools/mkbible.desktop $(DESTDIR)$(PREFIX)/share/applications/mkbible.desktop; \
	install -d $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps; install -m 644 icons/mkbible.svg $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps/mkbible.svg; \
	for n in 16 32 48 64 128 256; do install -d $(DESTDIR)$(PREFIX)/share/icons/hicolor/$${n}x$${n}/apps; install -m 644 icons/mkbible-$$n.png $(DESTDIR)$(PREFIX)/share/icons/hicolor/$${n}x$${n}/apps/mkbible.png; done; \
	else echo 'mkbible (the GUI reader) not installed (not built: run make gui first, it needs Lazarus)'; fi
	install -m 644 README.md LICENSE $(DESTDIR)$(DOCDIR)/

uninstall:
	for p in $(PROGRAMS) mkbible mkbiblehelper mkbibleg mkbiblegui mkbible-web mkbible-modules; do rm -f $(DESTDIR)$(BINDIR)/$$p; done
	rm -f $(DESTDIR)$(PREFIX)/share/applications/mkbible.desktop $(DESTDIR)$(PREFIX)/share/applications/mkbibleg.desktop $(DESTDIR)$(PREFIX)/share/applications/mkbiblegui.desktop $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps/mkbible.svg
	for n in 16 32 48 64 128 256; do rm -f $(DESTDIR)$(PREFIX)/share/icons/hicolor/$${n}x$${n}/apps/mkbible.png; done
	rm -rf $(DESTDIR)$(DOCDIR)

check: build/mkbiblet
	tools/regress.sh
	tools/test-find.sh
	tools/test-core.sh
	tools/test-rank.sh --min-top3 85

# Windows, cross-compiled on Linux (see tools/cross-win64.sh): the programs (win) and the installer built under wine (installer)
win:
	tools/cross-win64.sh

installer:
	tools/cross-win64.sh installer

clean:
	rm -rf build
