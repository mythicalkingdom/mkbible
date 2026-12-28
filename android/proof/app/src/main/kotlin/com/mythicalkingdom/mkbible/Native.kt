package com.mythicalkingdom.mkbible

/** The Pascal Bible core (libmkbibjni.so).  See android/proof/native/mkbibjni.pas for what each call returns. */
object Native {
    init { System.loadLibrary("mkbibjni") }
    external fun open(conf: String): Long
    external fun close(h: Long)
    external fun info(h: Long): String
    external fun books(h: Long): String
    external fun chapter(h: Long, book: Int, chap: Int, dedupe: Boolean): String
    external fun search(h: Long, text: String, scope: Int, flags: Int, max: Int): String
    external fun suggest(h: Long, text: String): String
    external fun forms(text: String): String
    external fun topic(h: Long, text: String, scope: Int, loose: Boolean): String
    external fun popularRank(book: Int, chap: Int, verse: Int): Int
    external fun find(h: Long, ref: String): String
    external fun dictOpen(conf: String): Long
    external fun dictClose(h: Long)
    external fun dictEntry(h: Long, key: String): String
    external fun dictOrth(h: Long, key: String): String
    external fun studyWord(h: Long, num: String): String
    external fun handout(h: Long, data: String, title: String, source: String, withText: Boolean, pdf: Boolean, letter: Boolean, outPath: String): String   // '' or '!' and the error
    external fun xrefs(h: Long, osis: String, chap: Int, verse: Int): String     // the cross references of a verse in the Treasury (TSK): G words / R osis chapter v1 v2
    external fun popularRef(i: Int): String          // the i-th popular verse ('Ps.23.1-6'); -1: how many there are
    external fun dictCount(h: Long): Int
    external fun dictKeyAt(h: Long, i: Int): String
    external fun dictTextAt(h: Long, i: Int): String
    external fun dictSeek(h: Long, prefix: String): Int
    external fun dictSearch(h: Long, text: String, scope: Int, max: Int): String
    external fun verseText(h: Long, book: Int, chap: Int, verse: Int): String
}
