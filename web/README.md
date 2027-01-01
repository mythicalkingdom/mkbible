# mkbible-web

Bible passages for web pages, built on the same module code as the readers. It is a small CGI program, so there is
no daemon to keep running, no port to open and no certificate for it to handle: Apache (or nginx with fcgiwrap) runs it
for each request and the web server does the TLS.

* `mkbible-web` - the CGI program
* `mkbible-modules` - installs the Sword modules it serves, in text mode (no GUI needed on a server)
* `mkbible.js` and `mkbible.css` - verses on hover for any page, with reference detection
* `reader.html` - a small example Bible reader (versions, books, chapters, previous and next, verse selection, search) in one file; the place is in the address after the `#`, for example `reader.html#John/3/16-18/KJV`
* `mobile.html` - a full Bible reader for e-readers (Kindle, Kobo, Boox), phones and tablets in one file: large buttons, whole-page turns on e-ink, search, reading plans, bookmarks and highlights, Strong's entries, notes, cross references, versions compared; `mobile.html#John/3/16/KJV`
* `offline/` - for `mobile.html`: Bibles kept on a phone or tablet and read without a connection (see the [web guide](../docs/web-guide.md#reading-without-a-connection))

This file is the reference. For a guided tour with screenshots see the [web guide](../docs/web-guide.md).

## Set up

New to this? `getting-started.html` (next to this file; in the Debian package under `/usr/share/doc/mkbible-web/`) is the same steps with explanations and a troubleshooting list, and `demo.html` is a working page with a check that turns green when your installation answers.

1. Build and install (`make && sudo make install`), or copy `mkbible-web` and `mkbible-modules`.
2. Install the modules into a folder of the server's own, and look at what is free to use:

       mkbible-modules available --lang en --open
       mkbible-modules --root /var/lib/mkbible/mods install ASV KJV WEB

   `--open` lists the modules whose conf says they are freely distributable (public domain, GPL, Creative Commons).
   Check each module's licence yourself (`mkbible-modules info NAME`) before you publish it.
3. Copy `mkbible-web.conf.example` to `/etc/mkbible-web.conf` and edit it. Only the modules named on `module =`
   lines can be reached from the web, whatever else is installed.
4. Check it: `mkbible-web --conf /etc/mkbible-web.conf --check`
5. Apache:

       ScriptAlias /cgi-bin/ /usr/lib/cgi-bin/
       # then:  sudo a2enmod cgi  (or cgid) and copy mkbible-web to /usr/lib/cgi-bin/

   The program is then at `/cgi-bin/mkbible-web`. Try it:

       curl 'https://example.org/cgi-bin/mkbible-web?ref=John+3:16-18&v=KJV&format=text'

## Requests

Everything is a GET. The same request always gives the same answer, and the answers carry `Cache-Control`.

| request | answer |
|---|---|
| `?ref=John+3:16-18&v=KJV` | the passage as JSON (`format=json`, the default): plain `text` and styled `runs` for each verse |
| `...&format=html` | the passage as HTML with `mkb-` classes (below) |
| `...&format=text` | plain text, a line per verse |
| `/search?q=love+one+another&v=KJV` | the verses that contain all the words (see Search, below; `book=john&chapter=3` limits it to a chapter) |
| `/modules` | the modules that may be served, with description, language and copyright |
| `/strongs?n=G3107,H8064` | the Strong's dictionary entries (JSON, or `&format=html`); needs `strongs_greek` / `strongs_hebrew` in the configuration |
| `/xrefs?ref=John+3:16&v=KJV` | the cross references of one verse (JSON), in groups, each under the words of the verse it is about (`groups` with `phrase`, `count`, `refs`); `&group=2` gives one group with the text of its places (the first three verses of a longer one, then `more` is true), `offset` and `limit` (10, at most 25) a part of it; needs `xrefs = TSK` in the configuration |
| `/votd?v=KJV` | the verse of the day (`date=2026-12-24` for another day; `format=json` (default), `html` or `text`): one of the best known verses, a different one each day, the same as in the MKBible apps |
| `/plans` and `/plan?id=gospels30&day=3&v=KJV` | the reading plans offered, and what to read on a day of one (`label` and `readings`, with book, chapter and verses to pass back as `ref`); the plan with days cut by verses (`bible365even`) is there when `plan_cache` is set in the configuration |
| `/compare?ref=John+3:16&v=KJV,ASV` | the same passage in several versions (every served version when `v` is left out, at most 12); `format=json` or `text` |
| `/books?v=KJV` | the books of a module with chapter and verse counts |
| `/get_chapter.html?version=ASV&book=lev&chapter=6` | the answer of the old Node `bible-server`, for pages written for it |

`ref` takes what people write: `John 3:16`, `1 Cor 13`, `Rom 8:28-30`, `Gen 1:1-2:3`, `Jude 5`, `Ps 23.1-6`,
`Matt 5:3,5-7`, `First John 4:8`, several of them separated by `;`. `v` is the module name or one of the aliases
you gave it in the configuration (`version` and `module` also work); without it the `default` is used.
For HTML, `numbers=0`, `notes=0`, `strongs=0`, `headings=0` and `woj=0` (words of Jesus not marked) leave those out, and `lines=verse` starts every verse on a new line instead of running them together in paragraphs.

Every reference in a JSON answer also carries `book`, and `prev` and `next`: the chapter before its first and after its last chapter (`""` at the ends of the Bible), spelled so that they can be passed straight back as `ref`. In HTML they are `data-prev` and `data-next` on the `mkb-ref` element, for "previous / next chapter" links.

Limits (in the configuration) keep a request cheap: `max_verses` per answer (a longer answer is cut short and says
`"truncated": true`), `max_refs` per request, and a request line is at most 2000 bytes.

### Search

`/search?q=love+one+another&v=KJV` answers with the verses that contain **all** the words, ignoring case. The words are searched as in the MKBible apps (and like Google): a word is found as a whole word and in its other forms (`loving` finds love, loved, loveth; `ant` finds ant and ants, not plant or servant); a word or phrase in `"quotes"` is exactly that, whole words only; `-word` leaves verses with that word out; `*` is any letters (`lov*`, `l*ve`) or, between spaces in a quoted phrase, any one word (`"the * of God"`); `faith NEAR/3 works` finds the words at most three words apart (`NEAR` alone: five); `love OR charity` and brackets, as in `(love OR charity) neighbour` or `(faith OR hope) NEAR/4 love`, find verses with either alternative (`OR` in capitals; `AND` is the same as a space; `in:` limits a search to a place, like `site:` in Google (`love in:nt`, `faith in:james`, `grace in:"romans 1-8"`, `peace in:gospels`, `in:genesis-deuteronomy`; `scope:` is the same; several `in:` are added together; an unknown place is a 400 with the list of what is understood); a search with `mode=any` or `mode=regex` does not use them); a quoted phrase that no verse has exactly also finds verses with its words in order, a little different (the answer says `"fuzzy": true`). Add `words=1` for whole words only, as before version 0.4.22.

| parameter | |
|---|---|
| `q` | words, `"quoted phrases"` (up to eight), `-left out`, `lov*`, `NEAR` (see above) |
| `mode` | `all` (default), `any` (at least one of the words) or `regex` (`q` is a regular expression; only when `search_regex = 1`) |
| `words`, `starts`, `inside`, `case` | `words=1` exactly the word typed (no other forms), `starts=1` words that begin with the typed word, `inside=1` the letters may be inside other words too (`ant` finds plant), `case=1` match the case; none of the first three: the whole word and its forms |
| `order`, `topic` | the best matches come first (the words as typed, then close together, then the rest; the well known and the shorter verses first inside each); `order=bible` gives Bible order (`popular=0` does too); `topic=1` for a subject like `anxiety` puts the verses about it first (`topic` in the answer) |
| `scope`, `book`, `booknr` | `scope=ot` or `nt`; or `book=john` for one book, or `booknr=43` (1 Genesis ... 66 Revelation, the same in every module); default the whole Bible |
| `limit`, `offset` | a page of hits: `limit` (default 25, at most `max_results`) and where to start; `total` in the answer is the number of all hits |
| `format` | `json` (default; each hit has `ref`, `book`, `bookNr`, `chapter`, `verse`, `text` and `html` with the hits in `<mark class="mkb-mark">`), `html` (`<p class="mkb-hit">` per verse in a `mkb-results` element) or `text` |

A search reads a whole Bible, which takes up to a few seconds of processor time, so it is the one request worth
protecting: `search_secs` (default 5) ends a search that takes too long (the answer then says `"complete": false`),
`search = 0` turns it off, and a rate limit in the web server is wise on a public site, for example in Apache
`mod_ratelimit`/`mod_evasive`, or in nginx `limit_req_zone` for `/cgi-bin/mkbible-web`. Identical requests are cached
by browsers and proxies for the `cache` time.

### The HTML

    <div class="mkb-passage" data-module="KJV" data-ref="John 3:16-17">
    <div class="mkb-ref" data-ref="John 3:16-17">
    <p class="mkb-p"><sup class="mkb-vn">16</sup> For God so loved ... <i class="mkb-add">that</i> ...</p>
    </div></div>

`mkb-vn` verse numbers, `mkb-add` the words a translation added (italics), `mkb-woj` words of Jesus, `mkb-head` headings,
`mkb-note` footnote marks (the note is the `title`), `mkb-strong` words with a Strong's number (`data-strong`, and a
link when `strongs_url` is set). `mkbible.css` has defaults; style them as you like. All text is escaped.

What a reader gets when copying text is also a matter of CSS. As shipped, footnote marks are not copied (`.mkb-note { user-select: none }`) and verse numbers are; put the same rule on `.mkb-vn` to leave the numbers out too, or remove it from `.mkb-note` to copy the marks.

## Hover verses

    <link rel="stylesheet" href="/mkbible.css">
    <script src="/mkbible.js" data-server="/cgi-bin/mkbible-web" data-version="KJV" data-detect="1" defer></script>

With `data-detect="1"` the script finds references in the page text (`John 3:16`, `Rom 8:28-30 (ASV)`: a module in
parentheses after the reference is used for that reference) and makes them hoverable. For a page about one book, `data-book="1 Timothy"` also finds references that leave the book out (`1:3-7`, `3:16`), and with `data-chapter="1"` as well, verse references like `v3`, `vv. 9,10` or `verse 12` (the book and chapter of the page). Times like `10:30 am` are ignored.

Headings are scanned too; add `data-skip-headings="1"` to leave them alone, or `data-skip="..."` (a CSS selector) to choose exactly what is skipped. Or mark your own:
`<span data-ref="John 3:16" data-version="ASV">...</span>`. It works on hover, focus and touch; `Escape` closes it.

Add `data-strongs="1"` and hovering (or tapping) a word that carries a Strong's number shows its dictionary entry from your own server, no outside site involved: install the dictionaries (`mkbible-modules install StrongsGreek StrongsHebrew`) and name them in the configuration. Leave out `strongs_url` unless you want the words to be links as well.

Add `data-xrefs="1"` and a cross-reference mark (`†`, the `mkb-xref` class) opens a small popup when hovered, tapped, clicked or focused, listing the note's references as **real links** (middle-click or ctrl-click opens one in another tab). A reference without a book name, as in "Isaiah 57:15; 66:2", belongs to the book before it. Where the links lead is yours to say: `data-link="/bible/?ref=%r&v=%v"` (`%r` the reference, `%v` the version), or for a site with its own addresses a function `window.mkbLink = function (p, ref, version) { return "/bible/" + ...; }` where `p` is `{ book: 1..66, chapter: 3, verses: "16-18" }`. The same links are used for references found by `data-detect`, which are otherwise not links at all.

## Safety

* The module name from a request is only compared with the configured list; it is never used as a path.
* A request can only read verses: nothing is written, no other file is opened, no command is run.
* Serve only modules you are allowed to publish. Many modern translations (NKJV, ESV, NASB, CSB ...) limit how much
  may be quoted and published; leave them out of the configuration.
* Let the web server limit the rate of requests from one address (Apache `mod_evasive`, `mod_security`, nginx
  `limit_req`, or a CDN in front). The cache headers let a cache answer most of them.
