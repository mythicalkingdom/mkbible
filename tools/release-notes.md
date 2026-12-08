## Which file do I need?

| I want to... | Download |
|---|---|
| Read the Bible on an **Android phone or tablet** | `mkbible-@VERSION@-universal.apk` (works on every phone). `-arm64-v8a.apk` is smaller and fits nearly all current phones; `-x86_64.apk` is for emulators and Chromebooks. Open the file on the phone and allow the installation. Needs Android 7.0 or newer. |
| Read on a **Windows** PC | `mkbible-@VERSION@-setup.exe` (64-bit Windows) |
| Read on **Linux** (Debian, Ubuntu and relatives), with the graphical reader | `mkbible-gui_@VERSION@_amd64.deb` (`sudo apt install ./file.deb`) |
| Use the **command line tools** and the text mode reader `mkbiblet` on Linux, with no desktop | `mkbible_@VERSION@_amd64.deb` (Intel/AMD) or `mkbible_@VERSION@_arm64.deb` (ARM) |
| Show Bible verses on **my own web site** (a small server program, no graphical libraries) | `mkbible-web_@VERSION@_amd64.deb` (Intel/AMD) or `mkbible-web_@VERSION@_arm64.deb` (ARM, for example many VPS plans or a Raspberry Pi) |

Not sure of your server's type? Run `dpkg --print-architecture`: it prints `amd64` or `arm64`.

Descriptions and screenshots: https://bible.lilacway.com/mkbible/ . New to mkbible-web? After installing the package, start with `/usr/share/doc/mkbible-web/getting-started.html`.

Everything here is free software (GNU GPL version 3).

