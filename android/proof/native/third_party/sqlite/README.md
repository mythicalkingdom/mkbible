# SQLite

The SQLite amalgamation, unchanged, version 3.54.1 (`sqlite3.c`, `sqlite3.h`).  SQLite is in the public domain
(https://www.sqlite.org/copyright.html).  It is built into `libsqlite3.so` by `native/build-sqlite.sh`, because the MySword
and theWord readers load SQLite at run time and Android does not let an app use the system's copy.

Source: https://www.sqlite.org/2026/sqlite-amalgamation-3540100.zip
SHA-256 of that zip: 0a9c8e34352dad46006aa82836d5383bff9dc6bc9ce5a60553c05aa30e6ad1f9

The two files are kept in the repository so that the app builds without downloading anything (as F-Droid requires).
To update, replace both files with those of a newer amalgamation and change the version above.
