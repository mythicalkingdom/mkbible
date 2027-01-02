# MKBible Web: the guide

MKBible Web puts Bible text on your own website. A visitor points at *John 3:16* in one of your pages and the verse appears; or your site
has a complete reader with search. Everything is served by **your server** from Bible modules you choose: no outside service, no tracking, no
account, nothing for visitors to install.

It is a small CGI program (`mkbible-web`), so there is no daemon to keep running and no port to open; Apache (or nginx with fcgiwrap) starts it for each
request and does the HTTPS. This guide is for the person who runs the site. The terse reference (every parameter) is
[web/README.md](../web/README.md).

**Contents**

1. [What you get](#1-what-you-get)
2. [Quick start](#2-quick-start)
3. [Check that it works: the demo page](#3-check-that-it-works-the-demo-page)
4. [Verses on hover in your own pages](#4-verses-on-hover-in-your-own-pages)
5. [A reader page](#5-a-reader-page)
6. [Search](#6-search)
7. [The requests (the API)](#7-the-requests-the-api)
8. [Verse of the day, reading plans, compare](#8-verse-of-the-day-reading-plans-compare)
9. [Strong's numbers and cross references](#9-strongs-numbers-and-cross-references)
10. [Configuration](#10-configuration)
11. [Limits and safety](#11-limits-and-safety)
12. [Troubleshooting](#12-troubleshooting)

---

## 1. What you get

| You want | Use | Needs |
|---|---|---|
| References in your text (*John 3:16*) show the verse when pointed at or tapped | `mkbible.js` + `mkbible.css` | two lines in the page |
| A whole Bible reading page with versions, books, chapters and search | `reader.html` | copy one file |
| A full reader for Kindles and other e-readers, phones and tablets | `mobile.html` | copy one file |
| The same, with Bibles to download and read without a connection | `mobile.html` and the folder `offline` | copy them, name the Bibles, run one command |
| A verse of the day box, a reading plan, a verse compared in several versions | the requests `/votd`, `/plans`, `/compare` | one `fetch` or a link |
| Your own program fetches passages or searches | the JSON requests | nothing but HTTP |

![The example reader](images/web-reader.png)

## 2. Quick start

Details and explanations are in `web/getting-started.html` (it is installed in `/usr/share/doc/mkbible-web/` by the Debian package).

1. **Install** the Debian package `mkbible-web` (it also has `mkbible-modules`), or build with `make && sudo make install`.
2. **Download the Bibles** you may publish into a folder of the server's own:

       mkbible-modules available --lang en --open
       sudo mkbible-modules --root /var/lib/mkbible/mods install ASV KJV WEB

   `--open` lists the modules whose conf says they are freely distributable. Check each licence (`mkbible-modules info NAME`) yourself.
3. **Configure:** copy `mkbible-web.conf.example` to `/etc/mkbible-web.conf` and name the folder and the modules (section 10).
4. **Check:** `mkbible-web --conf /etc/mkbible-web.conf --check` says what is wrong, if anything.
5. **Let Apache run it:** `ScriptAlias /cgi-bin/ /usr/lib/cgi-bin/`, `sudo a2enmod cgi`, and the program in `/usr/lib/cgi-bin/`.
6. **Try:** `curl 'https://example.org/cgi-bin/mkbible-web?ref=John+3:16-18&v=KJV&format=text'`

## 3. Check that it works: the demo page

Put `demo.html`, `mkbible.js` and `mkbible.css` somewhere on the site and open the page. The first box turns **green** when the installation
answers and lists the modules it found. The page also lets you try a passage and a search.

![The demo page](images/web-demo.png)

## 4. Verses on hover in your own pages

Two lines in any page are enough:

    <link rel="stylesheet" href="/mkbible.css">
    <script src="/mkbible.js" data-server="/cgi-bin/mkbible-web" data-version="KJV" data-detect="1" defer></script>

With `data-detect="1"` the script **finds references in the page text** (*John 3:16*, *Rom 8:28-30 (ASV)*, where a version in parentheses is used for that
reference) and makes them hoverable. Nothing in your HTML needs to change. It works on hover, keyboard focus and touch; **Esc** closes the pop-up.

![A verse on hover](images/web-popup.png)

Options, all as `data-` attributes on the script tag:

| Attribute | Effect |
|---|---|
| `data-version="KJV"` | the version for references that name none |
| `data-detect="1"` | find references automatically (off: only the ones you mark yourself) |
| `data-book="1 Timothy"` | a page about one book: also finds `1:3-7` and `3:16`; with `data-chapter="1"` also `v3`, `vv. 9,10`, `verse 12` |
| `data-skip="..."` | a CSS selector of what to leave alone (`data-skip-headings="1"` skips headings) |
| `data-strongs="1"` | words with a Strong's number show their dictionary entry (section 9) |
| `data-xrefs="1"` | cross reference marks (†) open a list of links (section 9) |
| `data-link="/bible/?ref=%r&v=%v"` | where the pop-up's references lead (`%r` reference, `%v` version); or a `window.mkbLink` function for your own addresses |

To mark one yourself, in any wording:

    <span data-ref="Genesis 1:1-3" data-version="ASV">the creation</span>

Times such as *10:30 am* are not taken for references.

## 5. A reader page

`reader.html` is a complete, single-file Bible reader: choose a version, book and chapter, step with the previous and next links, click verse numbers to
pick a verse or a range, search. **The place is in the address**, so you can link to it: `reader.html#John/3/16-18/KJV` (book, chapter, verses, version).

Copy it, change the heading and the style and link to it from your menu. It is plain HTML and JavaScript that uses only the requests of section 7, so it is also a
starting point for a reader that looks like your site.

### For e-readers, phones and tablets

`mobile.html` is a full reader in one file, made for small and e-ink screens. Copy it into a folder of its own, for example as `bible/index.html` under your web root, and link to that folder:

    sudo mkdir -p /var/www/html/bible
    sudo cp /usr/share/doc/mkbible-web/mobile.html /var/www/html/bible/index.html

It looks at the browser and chooses between two styles: on an e-reader large buttons, black on white and whole-page turns (a tap on the left or right edge), on a phone or tablet a scrolling page with a dark background if wanted. It has search, the reading plans of section 8, bookmarks and five highlights, Strong's entries and translation notes, and a verse compared in every version.

![On a phone: reading, searching, cross references on a dark background](images/web-mobile.png)

![On an e-reader: black on white, whole pages](images/web-mobile-eink.png)

It offers every version your configuration serves. To choose, or to set the first version, edit the settings between `settings:begin` and `settings:end` near the top of the file; each is explained there. Keep a note of them: a newer `mobile.html` replaces the file.

With `xrefs = TSK` in the configuration (section 10) the menu of a verse (tap its number) also has **Cross references**: the places are grouped by the words of the verse they are about, each with its text, and after a tap on one a bar at the top leads back to where you were. Without that setting the row is not shown.

If your site has another Bible page, `otherPage` in the settings adds a row under **Aa** that opens the same chapter there.

Good to know:

* It needs JavaScript, but only old JavaScript, so that older e-readers can run it.
* It is in English and knows the 66 books of the Protestant Bible; other books of a version are not shown.
* The place, settings, plan, bookmarks and highlights are kept in the visitor's browser, in cookies too because some e-readers forget everything else. The cookies are for the folder the page is in, which is why a folder of its own is best: then they are not sent with the requests for text.
* The bookmarks can be copied to another browser as a line of text, but not to the desktop and Android programs.
* The reading plans come from your server. Set `plan_cache` (section 8) before people start the even-days plan: without it the page cuts the days by plain arithmetic, and a plan that was started that way stays that way.

### Reading without a connection

On phones, tablets and computers the same page can keep Bibles on the device: people choose them under **Aa**, **Read without a connection**, and can put the page on the home screen as an app. Reading, search, plans, Strong's entries and cross references then work without a connection. It is the web program itself, running in the browser, with the module files of your server.

![Choosing Bibles to keep on the device](images/web-mobile-offline.png)

You need https (browsers allow this only there) and the reader in a folder of its own, as `index.html`.

1. Copy the folder `offline` next to the page:

        sudo cp -r /usr/share/doc/mkbible-web/offline /var/www/html/bible/

2. Turn it on in the settings at the top of `index.html`: `, offline: true`
3. Name the Bibles in `/etc/mkbible-web.conf`. **Only these can be downloaded; name only texts that may be copied freely**, such as those in the public domain:

        offline = KJV ASV

4. Make the files. This takes a few seconds for each Bible:

        sudo mkbible-web --conf /etc/mkbible-web.conf --build-offline /var/www/html/bible

Run step 4 again whenever you change the page, a module or the `offline` line, and after an update of mkbible-web (copy the folder `offline` again first). Only what changed is made again. It also gives the whole a new version number, which is how the devices learn that there is something new; without it they stay with the page they have.

Good to know:

* **Nobody gets this without asking.** Nothing is loaded or kept until somebody opens that screen and downloads a Bible, and with the last Bible they remove everything goes, except the bookmarks and settings. Browsers that cannot do it, such as those of most Kindles, do not show the row; for them nothing changes.
* A Bible is 3 to 6 MB to download. Strong's entries and cross references (about 5 MB together, when your server has them) come along with the first.
* Bibles that are not on the device still come from your server.
* On an iPhone or iPad the page has to be added to the Home Screen first and the Bibles downloaded there: an app on the Home Screen keeps its own Bibles and bookmarks, apart from Safari. The screen explains this.
* It is made to work from iOS 12 on; a trial of it ran on an iPad Air 2 with iOS 15 and on Android. Only Sword modules that are not locked can be offered.
* A device may clear what pages keep when it is short of space; the Bible then has to be downloaded again.
* **To switch it off everywhere**, copy `offline/sw-off.js` over `sw.js` in the folder of the reader and take `offline: true` out of the settings. Deleting the files is not enough: the devices would keep what they have.

## 6. Search

![Search in the reader](images/web-reader-search.png)

`/search?q=...&v=KJV` finds the verses that contain **all** the words. Words are searched the way the apps do:

| `q` | finds |
|---|---|
| `love one another` | verses with all three words, each as a whole word or in another form (*loving* finds *love*, *loved*, *loveth*; *ant* finds *ants*, not *plant*) |
| `"one another"` | that exact phrase, whole words |
| `faith -works` | leaves out verses with *works* |
| `lov*`, `l*ve` | `*` is any letters; between spaces in a quoted phrase, any one word (`"the * of God"`) |
| `faith NEAR/3 works` | at most three words apart (`NEAR` alone: five) |
| `love OR charity`, `(faith OR hope) love` | `OR` in capitals and brackets: verses with either word; each alternative is searched as written (so `-word`, quotes and `NEAR` work inside); `AND` means the same as a space |
| `anxiety` with `topic=1` | verses about a subject first |

Scopes: write them in the search text like `site:` in Google: `love in:nt`, `faith in:james`, `grace in:"romans 1-8"`, `peace in:gospels` (`ot`, `nt`, `law`, `history`, `wisdom`, `prophets`, `gospels`, `letters`, a book, books such as `genesis-deuteronomy`, a chapter or chapters; `scope:` is the same; an unknown place is answered with a 400 and what is understood). The example reader's place menu writes this into the search box. The parameters `scope=ot|nt`, `book=john`, `booknr=43`, and `chapter=3` with `book=` still work. Pages with `limit` and `offset`; `total` is the number of
all hits. Output as `json` (default; each hit has `html` with the words in `<mark>`), `html` or `text`.

A search reads a whole Bible, so it is the one request worth protecting (section 11).

## 7. The requests (the API)

All requests are `GET` to the program, `/cgi-bin/mkbible-web` below. Add `format=json` (default), `html` or `text`.

| Request | Answers |
|---|---|
| `?ref=John+3:16-18&v=KJV` | a passage; several references separated by `;` (up to `max_refs`) |
| `/modules` | the versions served |
| `/search?q=...` | search (section 6) |
| `/strongs?n=G26` | a Strong's entry (when configured) |
| `/votd` | the verse of the day (section 8) |
| `/plans`, `/plan?id=...&day=...` | the reading plans and one day of one (section 8) |
| `/compare?ref=John+3:16&v=KJV,ASV,WEBU` | one passage in up to 12 versions |

Every reference in a JSON answer also carries `book`, `prev` and `next` (the chapter before and after, spelled so that you can pass them straight back as
`ref`): that is all a "previous / next chapter" link needs. The HTML has `mkb-` classes (`mkb-vn` verse numbers, `mkb-add` added words, `mkb-woj` words of Jesus,
`mkb-head` headings, `mkb-note` footnote marks) that `mkbible.css` styles and you can restyle. All text is escaped.

Example, from a page of your own:

    fetch('/cgi-bin/mkbible-web?ref=Ps+23&v=KJV&format=html')
      .then(r => r.text()).then(h => document.getElementById('psalm').innerHTML = h);

## 8. Verse of the day, reading plans, compare

**Verse of the day:** `/votd` gives one of the best known verses, a different one each day, the same one the desktop and Android apps show. Options: `v=` the
version, `date=2026-12-24` for another day, `format=html|text|json`.

    <div id="votd"></div>
    <script>fetch('/cgi-bin/mkbible-web/votd?v=KJV&format=html').then(r => r.text()).then(h => votd.innerHTML = h)</script>

**Reading plans:** `/plans` lists them (`bible365`, `bible365even`, `mixed365`, `bible730`, `nt90`, `gospels30`, `psalms30`, `proverbs31`). `/plan?id=bible365&day=5&v=KJV` gives day 5's readings, with the text. Link a "read today's chapters"
page to it; you compute the day number from the date you started.

`bible365even` (the whole Bible in days of about the same number of verses, each ending at a chapter, a heading or a paragraph) takes a few seconds to work out, so it is made once for each version and kept in a folder. Add `plan_cache = /var/cache/mkbible-web` to the configuration, create the folder so that the web server's user can write it (`mkdir -p` and `chown`), and run `mkbible-web --conf /etc/mkbible-web.conf --build-plans` after installing or replacing a version. Without `plan_cache` that plan is not offered. A version that is replaced is noticed (its version, description and chapter sizes are kept with the days) and the days are made again.

**Compare:** `/compare?ref=John+3:16&v=KJV,ASV,WEBU` returns the passage in each version, for a "see it in other translations" link.

## 9. Strong's numbers and cross references

Install the dictionaries (`mkbible-modules --root /var/lib/mkbible/mods install StrongsGreek StrongsHebrew`), name them in the configuration
(`strongs_greek`, `strongs_hebrew`) and add `data-strongs="1"`: hovering a word that carries a Strong's number (in a module like the KJV with Strong's numbers) shows its entry, from your own server.
Add `data-xrefs="1"` and the cross reference marks (†) open a small list of **real links** (middle-click or ctrl-click opens one in a new tab).

## 10. Configuration

`/etc/mkbible-web.conf` (a copy of `mkbible-web.conf.example`, which has a comment on every line). The important ones:

    path = /var/lib/mkbible/mods        # where the modules are (several path lines are searched in order)
    module = ASV                         # the modules that may be served: ONLY these are reachable
    module = KJV
    module = engwebu2025eb WEBU          # a second name a request may use
    default = KJV                        # the version when a request names none
    max_verses = 200                     # longest answer
    max_refs = 10                        # references in one request
    max_results = 50                     # most hits in one search answer
    search_secs = 5                      # a search stops after this long
    search = 1                           # 0 turns search off
    plan_cache = /var/cache/mkbible-web  # a writable folder: offers the even-days plan (see section 8)
    cors = *                             # which other sites' pages may call this; empty = only your own
    cache = 86400                        # seconds browsers and proxies may keep an answer
    strongs_greek = StrongsGreek         # for /strongs and data-strongs
    strongs_hebrew = StrongsHebrew
    xrefs = TSK                          # cross references, for /xrefs and mobile.html (see below)
    offline = KJV ASV                    # may be downloaded to read without a connection (section 5)

`xrefs` needs the module TSK, the Treasury of Scripture Knowledge (public domain, about 3 MB). Install it before you add the line:

    sudo mkbible-modules --root /var/lib/mkbible/mods install TSK

Other places the configuration is looked for: next to the program as `mkbible-web.conf`, or where the `MKBIBLE_WEB_CONF` variable points.

## 11. Limits and safety

* **Only the modules named on `module =` lines can be reached**, whatever else is installed in the folder. A module name in a request is only compared with that list; it is never
  used as a path.
* A request can only **read verses**: nothing is written, no other file is opened, no command is run.
* **Publish only what you may.** Most modern translations (NKJV, ESV, NASB, CSB ...) limit how much may be quoted and published; leave them out of the configuration.
* **Protect search.** It takes up to a few seconds of processor time per request. `search_secs` ends a long one, `search = 0` turns it off, and a rate limit in the web server is wise on a public
  site (Apache `mod_evasive` or `mod_ratelimit`; nginx `limit_req_zone` for `/cgi-bin/mkbible-web`). Identical requests are cached by browsers and proxies for the `cache` time.
* Requests are limited in length (2000 bytes) and in size (`max_verses`, `max_refs`).

## 12. Troubleshooting

| What you see | Look at |
|---|---|
| the demo page's first box is red | `mkbible-web --conf /etc/mkbible-web.conf --check`; the web server's error log; the program must be executable and CGI enabled (`a2enmod cgi`) |
| a 500 error or the program's source as text | the `ScriptAlias` folder; the program is not marked executable |
| "module not found" | the name is not on a `module =` line, or the `path` has no `mods.d` and `modules` |
| references in the page do nothing | `data-detect="1"` is missing, or `data-server` is not the program's address, or the page is on another site and `cors` does not allow it |
| Strong's pop-ups say "not configured" | `strongs_greek` / `strongs_hebrew` lines and the installed dictionaries |
| `mobile.html` has no row **Read without a connection** | `offline: true` in its settings; the address must begin with https; the browser may be too old |
| that screen says it is not set up on the server | the folder `offline` next to the page, and `--build-offline` |
| devices keep showing an old page | run `--build-offline` after every change of the page |
| `mobile.html` shows no cross references | the `xrefs = TSK` line and the installed module (`--check` names it); a few verses have none |
| search answers `"complete": false` | the search hit `search_secs`: raise it, or narrow the search with `scope=` |
| a book name is not found | try the English name or the usual abbreviation: `1 Cor`, `Song of Songs`, `Ps` |

---

[Documentation home](README.md) · [Desktop guide](desktop-guide.md) · [Reference: web/README.md](../web/README.md)
