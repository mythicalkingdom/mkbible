unit mkbibsearch;
{$mode objfpc}{$H+}
{ Searching a Bible module for what the user typed, the way every reader of MKBible does it (see mkbibfind for the rules of
  words and phrases):  several words mean all of them in the verse, in any order; when no verse has them all, the verses with
  some of them; Starts / Whole (exact) / Inside / Case say what a word matches (none: the whole word and its forms); a regular expression is one expression.
  The hits come in Bible order, at most Max of them (Truncated says there were more).  With a Via module (the King James, for
  people who think in its words) the verses are found in that module and their text is the one of B. }

interface

uses MKBibAbs;

type
  TSearchOpts = record
    Scope: Integer;           { 0 the whole Bible, 1 Old Testament, 2 New Testament, 3 one book (Book) }
    Book: Integer;            { the book of scope 3 and 10, in the numbering of the module searched }
    Chap: Integer;            { the chapter of scope 10 }
    BookTo, ChapTo: Integer;  { the last book of scope 3 (a range of books), the last chapter of scope 10 (a range of chapters); 0 = just Book / Chap }
    CaseSens, Whole, Starts, Regex: Boolean;
    Inside: Boolean;       { without Whole and Starts: the letters inside other words count too (ant finds plant); else a word and its forms }
    Max: Integer;             { most hits returned }
    Topics: Boolean;          { when the words are a subject (anxiety): the verses about it first (mkbibtopics) }
    Any: Boolean;             { a verse with any of the words is a hit (not only the ones with all of them) }
    Popular: Boolean;         { the best matches first (see RankHitsBy; Bible order when off): all the hits are found, then ordered, then cut at Max }
  end;

  TSearchHit = record
    B, C, V: Integer;         { in the numbering of the module the text comes from (B) }
    Txt: String;              { the verse, without the paragraph mark }
  end;
  TSearchHits = array of TSearchHit;

  TSearchResult = record
    Hits: TSearchHits;
    Truncated: Boolean;       { there are more than Max }
    TopicName: String;        { the words are a subject: the first TopicCount hits are verses about it }
    TopicCount: Integer;
    AnyWord: Boolean;         { no verse has all the words: these have some of them }
    Fuzzy: Boolean;           { no verse has the phrase in quotes as typed: these have its words near each other, in order }
    Err: String;              { not a valid regular expression, or what is wrong with an in: place }
    BadPlace: String;         { the value of an in: that is no part of the Bible (Err says so) }
  end;

function DefaultSearchOpts: TSearchOpts;

{ in:  a search of "love in:nt" is limited to what in: names: ot, nt, law, history, wisdom, prophets, gospels, letters (and some other names
  for them), a book (john, 1 cor), books (genesis-deuteronomy), a chapter (john 3) or chapters (romans 1-8).  False when the value names
  nothing (the module B does not have it); O is changed when it does. }
function ResolveInPlace(B: AbsBibPtr; const Spec: String; var O: TSearchOpts): Boolean;
{ the scope number (0 Bible, 1 OT, 2 NT, 4 Law ... 9 Letters) a word of in: names, -1 when it is no such word }
function InScopeWord(const V: String): Integer;

{ a time limit for the scan (GetTickCount64 value, 0 = none): the scan stops there and SearchTimedOut is set (the web server) }
var
  SearchDeadline: QWord = 0;
  SearchTimedOut: Boolean = False;

{ the parts of the Bible a search can be limited to: 0 whole Bible, 1 Old Testament, 2 New Testament, 3 one book,
  4 Law (Genesis - Deuteronomy), 5 History (Joshua - Esther), 6 Wisdom (Job - Song of Solomon), 7 Prophets (Isaiah - Malachi),
  8 Gospels (Matthew - John), 9 Letters (Romans - Jude), 10 one chapter (Book, Chap) }
const
  ScopeLast = 10;
  ScopeLabels: array[0..ScopeLast] of String = ('Whole Bible', 'Old Testament', 'New Testament', 'This book', 'Law', 'History',
    'Wisdom and poetry', 'Prophets', 'Gospels', 'Letters', 'This chapter');
  ScopeWords: array[0..ScopeLast] of String = ('all', 'ot', 'nt', 'book', 'law', 'history', 'wisdom', 'prophets', 'gospels', 'letters', 'chapter');
{ the books (numbers of the 66 book order) of a scope; Cur is the book of scopes 3 and 10 }
procedure ScopeBooks(Scope, Cur, BookCount: Integer; out B1, B2: Integer);
{ 'ot', 'law' ... as a scope number (0 when unknown) }
function ScopeFromWord(const W: String): Integer;

{ a search that is a Strong's number (G26, h1254, strong:G0026, "G 26"): Num is 'G26' / 'H1254' }
function StrongsTerm(const Term: String; out Num: String): Boolean;
{ whether the verse the module is at has the Strong's number on one of its words }
function VerseHasStrongs(B: AbsBibPtr; const Num: String): Boolean;
{ a search that is really a place (John 3:16, jn 3, Ps 23): has a number, and the module reads it as a reference }
function ReferenceTerm(B: AbsBibPtr; const Term: String; out R: BibRef): Boolean;

{ the hits in the order of popularity (well known verses first, in the order of the list; then the others, shorter first, then
  in Bible order); verses that were found with some of the words only are not ordered like this }
procedure RankHits(var Hits: TSearchHits);
{ the best match first: Hits ordered for the words of Term, as a search with O.Popular does it.  Tiers: the words as typed (one word as
  typed, or the words next to each other in order), the words close together (within 5), the other verses with all of them; inside a
  tier the well known verses first (mkbibpopular), then the verses in which the words are most of the text (shorter verses and more
  of the words); then Bible order. }
procedure RankHitsBy(var Hits: TSearchHits; const Term: String; const O: TSearchOpts);

{ the verses of B that have Term }
procedure SearchBible(B: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
{ the verses of Via that have all of Term (a plain search, no regular expression), with their text taken from B }
procedure SearchBibleVia(B, Via: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);

implementation

uses SysUtils, RegExpr, mkbibfind, MKBibMkp, mkbibpopular, mkbibtopics, mkbibcache;

const
  OTBooks = 39;

function Min2(a, b: Integer): Integer;
begin
  if a < b then Result := a else Result := b;
end;

function DefaultSearchOpts: TSearchOpts;
begin
  Result.Scope := 0; Result.Book := 1; Result.Chap := 1; Result.BookTo := 0; Result.ChapTo := 0;
  Result.CaseSens := False; Result.Whole := False; Result.Starts := False; Result.Regex := False; Result.Inside := False;
  Result.Max := 50;
  Result.Popular := False;
  Result.Any := False;
  Result.Topics := False;
end;

function StrongsTerm(const Term: String; out Num: String): Boolean;
var T: String; i, N: Integer;
begin
  Result := False;
  Num := '';
  T := LowerCase(Trim(Term));
  if Copy(T, 1, 7) = 'strong:' then Delete(T, 1, 7)
  else if Copy(T, 1, 8) = 'strong''s' then Delete(T, 1, 8)
  else if Copy(T, 1, 7) = 'strongs' then Delete(T, 1, 7);
  T := Trim(T);
  if (Length(T) < 2) or not (T[1] in ['g', 'h']) then Exit;
  i := 2;
  while (i <= Length(T)) and (T[i] = ' ') do Inc(i);
  if i > Length(T) then Exit;
  N := 0;
  while i <= Length(T) do
  begin
    if not (T[i] in ['0'..'9']) then Exit;
    N := N * 10 + Ord(T[i]) - 48;
    if N > 99999 then Exit;
    Inc(i);
  end;
  if N < 1 then Exit;
  Num := UpCase(T[1]) + IntToStr(N);
  Result := True;
end;

function VerseHasStrongs(B: AbsBibPtr; const Num: String): Boolean;
var Raw, S, L: String; P, E, K, V: Integer;
begin
  Result := False;
  Raw := B^.GetRawVerse;
  if Pos(Copy(Num, 2, 10), Raw) = 0 then Exit;
  S := MkpTranslate(Raw, B^.GetMkpFormat, mfOSIS, []);
  P := 1;
  while True do
  begin
    P := Pos('lemma="', S);
    if P = 0 then Exit;
    Delete(S, 1, P + 6);
    E := Pos('"', S);
    if E = 0 then Exit;
    L := LowerCase(Copy(S, 1, E - 1)) + ' ';
    Delete(S, 1, E);
    { lemma="strong:H07225 strong:H0853" }
    while L <> '' do
    begin
      K := Pos(' ', L);
      if Copy(L, 1, 7) = 'strong:' then
      begin
        V := StrToIntDef(Copy(L, 9, K - 9), -1);
        if (L[8] = LowerCase(Num[1])) and (V = StrToIntDef(Copy(Num, 2, 10), -2)) then Exit(True);
      end;
      Delete(L, 1, K);
    end;
  end;
end;

function ReferenceTerm(B: AbsBibPtr; const Term: String; out R: BibRef): Boolean;
var i: Integer; Digit: Boolean; T: String;
begin
  Result := False;
  T := Trim(Term);
  Digit := False;
  for i := 1 to Length(T) do if T[i] in ['0'..'9'] then Digit := True;
  if (not Digit) or (Length(T) > 40) or (Pos('NEAR', T) > 0) or (Pos('*', T) > 0) then Exit;
  { a range or a list (John 3:16-18; Ps 23): the place it starts at tells that it is one }
  for i := 1 to Length(T) do
    if T[i] in ['-', ',', ';', #$E2] then begin T := Trim(Copy(T, 1, i - 1)); Break; end;
  Result := (T <> '') and B^.ParseRef(T, R);
end;

{ the paragraph mark (pilcrow) that KJV style modules put before a verse is no part of the text }
function CleanVerse(const S: String): String;
begin
  Result := S;
  if Copy(Result, 1, 2) = #$C2#$B6 then Delete(Result, 1, 2);
  Result := Trim(Result);
end;

procedure ScopeBooks(Scope, Cur, BookCount: Integer; out B1, B2: Integer);
begin
  B1 := 1;
  B2 := BookCount;
  case Scope of
    1: if B2 > OTBooks then B2 := OTBooks;
    2: B1 := OTBooks + 1;
    3, 10: begin B1 := Cur; B2 := Cur; end;
    4: B2 := 5;
    5: begin B1 := 6; B2 := 17; end;
    6: begin B1 := 18; B2 := 22; end;
    7: begin B1 := 23; B2 := 39; end;
    8: begin B1 := 40; B2 := 43; end;
    9: begin B1 := 45; B2 := 65; end;
  end;
  if B2 > BookCount then B2 := BookCount;
end;

function ScopeFromWord(const W: String): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to ScopeLast do if SameText(ScopeWords[i], W) or (W = IntToStr(i)) then Exit(i);
end;

procedure BookRange(B: AbsBibPtr; const O: TSearchOpts; out B1, B2: Integer);
begin
  ScopeBooks(O.Scope, O.Book, B^.GetBookCount, B1, B2);
  if (O.Scope = 3) and (O.BookTo > O.Book) then begin B2 := O.BookTo; if B2 > B^.GetBookCount then B2 := B^.GetBookCount; end;
end;

{ a chapter of the book(s) searched is wanted (scope 10 is one chapter, or the chapters Chap .. ChapTo) }
function ChapOk(const O: TSearchOpts; C: Integer): Boolean;
begin
  if O.Scope <> 10 then Exit(True);
  if O.ChapTo > O.Chap then Result := (C >= O.Chap) and (C <= O.ChapTo) else Result := C = O.Chap;
end;

{ Src finds the verses (B itself, or the Via module); the text of a hit is the verse of B }
procedure ScanRaw(B, Src: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
var
  Items: TFindItems;
  Multi: Boolean;
  Re: TRegExpr;
  Any: TSearchHits;
  AnyCnt: array of Integer;
  B1, B2, Bk, SB, C, V, I, K, J, Cnt, Limit: Integer;
  Osis, T, T2: String;
  H: TSearchHit;
  Ok: Boolean;
  Cache: TTextCache;

  { one verse: counts it, and keeps it when it has the words; True when the search is full }
  function Visit(Bk, C, V: Integer; const T: String; Cached: Boolean): Boolean;
  var
    Cnt: Integer;
    Ok: Boolean;
    H: TSearchHit;
    T2: String;
  begin
    Result := False;
    if T = '' then Exit;
    if not ChapOk(O, C) then Exit;
    if (SearchDeadline > 0) and (GetTickCount64 > SearchDeadline) then begin SearchTimedOut := True; Exit(True); end;
    Cnt := 0;
    if O.Regex then
    begin
      try Ok := Re.Exec(T); except Ok := False; end;
      if Ok then Cnt := 1;
    end
    else if Cached and (not RawMayMatch(T, Items, O.Whole)) then Exit
    else Cnt := FindCount(T, Items, O.CaseSens, O.Whole, O.Starts);
    if Cnt = 0 then Exit;
    H.B := Bk; H.C := C; H.V := V; H.Txt := T;
    if Cached or (Src <> B) then
    begin
      if not B^.SetRef(Bk, C, V) then Exit;
      T2 := CleanVerse(B^.GetVerseText);
      if T2 = '' then Exit;
      H.Txt := T2;
    end;
    if O.Regex or O.Any or (Cnt = Length(Items)) then
    begin
      if Length(R.Hits) >= Limit then begin R.Truncated := True; Exit(True); end;
      SetLength(R.Hits, Length(R.Hits) + 1);
      R.Hits[High(R.Hits)] := H;
    end
    else if Multi and (Length(Any) <= Limit) then
    begin
      SetLength(Any, Length(Any) + 1);
      SetLength(AnyCnt, Length(Any));
      Any[High(Any)] := H;
      AnyCnt[High(Any)] := Cnt;
    end;
  end;
begin
  SetLength(R.Hits, 0);
  R.Truncated := False; R.AnyWord := False; R.Fuzzy := False; R.Err := ''; R.BadPlace := ''; R.TopicName := ''; R.TopicCount := 0;
  if Trim(Term) = '' then Exit;
  Re := nil;
  SetLength(Any, 0);
  SetLength(AnyCnt, 0);
  Limit := O.Max;
  if Limit < 1 then Limit := 50;
  Multi := False;
  if StrongsTerm(Term, Osis) then
  begin
    { a Strong's number: the verses that have it on a word, with the plain text }
    BookRange(B, O, B1, B2);
    for Bk := B1 to B2 do
    begin
      SB := Bk;
      if Src <> B then
      begin
        T := B^.GetBookOSIS(Bk);
        SB := 0;
        for I := 1 to Src^.GetBookCount do
          if SameText(Src^.GetBookOSIS(I), T) then SB := I;
        if SB = 0 then Continue;
      end;
      for C := 1 to Src^.GetChapterCount(SB) do
        if ChapOk(O, C) then
        for V := 1 to Src^.GetVerseCount(SB, C) do
        begin
          if not Src^.SetRef(SB, C, V) then Continue;
          if not VerseHasStrongs(Src, Osis) then Continue;
          if not B^.SetRef(Bk, C, V) then Continue;
          H.Txt := CleanVerse(B^.GetVerseText);
          if H.Txt = '' then Continue;
          if Length(R.Hits) >= Limit then begin R.Truncated := True; Exit; end;
          H.B := Bk; H.C := C; H.V := V;
          SetLength(R.Hits, Length(R.Hits) + 1);
          R.Hits[High(R.Hits)] := H;
        end;
    end;
    Exit;
  end;
  if O.Regex then
  begin
    Re := TRegExpr.Create;
    try
      Re.ModifierI := not O.CaseSens;
      Re.Expression := Term;
      Re.Compile;
    except
      on E: Exception do begin R.Err := E.Message; Re.Free; Exit; end;
    end;
  end
  else
  begin
    SplitFindTerm(Term, Items);
    Multi := Length(Items) > 1;
  end;
  try
    BookRange(B, O, B1, B2);
    Cache := TextCacheFor(Src);                   { the plain text of every verse, when it can be had (fast) }
    for Bk := B1 to B2 do
    begin
      if Cache <> nil then
      begin
        SB := Cache.BookOf(B^.GetBookOSIS(Bk));
        if SB < 0 then Continue;
        for I := Cache.First[SB] to Cache.After[SB] - 1 do
          if Visit(Bk, Cache.C[I], Cache.V[I], Cache.T[I], True) then Exit;
        Continue;
      end;
      SB := Bk;
      if Src <> B then
      begin
        Osis := B^.GetBookOSIS(Bk);
        SB := 0;
        for I := 1 to Src^.GetBookCount do
          if SameText(Src^.GetBookOSIS(I), Osis) then SB := I;
        if SB = 0 then Continue;
      end;
      for C := 1 to Src^.GetChapterCount(SB) do
        if ChapOk(O, C) then
        for V := 1 to Src^.GetVerseCount(SB, C) do
        begin
          if not Src^.SetRef(SB, C, V) then Continue;
          if (not O.Regex) and (not RawMayMatch(Src^.GetRawVerse, Items, O.Whole)) then Continue;      { most verses: no plain text needed }
          if Visit(Bk, C, V, CleanVerse(Src^.GetVerseText), False) then Exit;
        end;
    end;
    { no verse has all the words: the verses with some of them, those with most of the words first }
    if Multi and (Length(R.Hits) = 0) and (Length(Any) > 0) then
    begin
      for K := Length(Items) - 1 downto 1 do
        for J := 0 to High(Any) do
          if AnyCnt[J] = K then
          begin
            if Length(R.Hits) >= Limit then begin R.Truncated := True; Break; end;
            SetLength(R.Hits, Length(R.Hits) + 1);
            R.Hits[High(R.Hits)] := Any[J];
          end;
      R.AnyWord := Length(R.Hits) > 0;
    end;
  finally
    Re.Free;
  end;
end;

procedure RankCore(var Hits: TSearchHits; const Tier, Dens: array of Integer);
var
  Key0, Key1, Key2, Idx, Tmp: array of Integer;
  N, i, W, Lo, Mid, Hi, a, b, k: Integer;
  Out: TSearchHits;

  function Before(x, y: Integer): Boolean;     { is hit x before hit y }
  begin
    if Key0[x] <> Key0[y] then Exit(Key0[x] < Key0[y]);
    if Key1[x] <> Key1[y] then Exit(Key1[x] < Key1[y]);
    if Key2[x] <> Key2[y] then Exit(Key2[x] < Key2[y]);
    Result := x < y;
  end;

begin
  N := Length(Hits);
  if N < 2 then Exit;
  SetLength(Key0, N); SetLength(Key1, N); SetLength(Key2, N); SetLength(Idx, N); SetLength(Tmp, N);
  for i := 0 to N - 1 do
  begin
    if Length(Tier) = N then Key0[i] := Tier[i] else Key0[i] := 0;
    Key1[i] := PopularRank(Hits[i].B, Hits[i].C, Hits[i].V);
    if Key1[i] = 0 then
    begin
      Key1[i] := MaxInt;
      if Length(Dens) = N then Key2[i] := -Dens[i] else Key2[i] := Length(Hits[i].Txt);
    end
    else Key2[i] := 0;
    Idx[i] := i;
  end;
  W := 1;                                          { bottom up merge sort }
  while W < N do
  begin
    Lo := 0;
    while Lo < N do
    begin
      Mid := Min2(Lo + W, N); Hi := Min2(Lo + 2 * W, N);
      a := Lo; b := Mid; k := Lo;
      while (a < Mid) and (b < Hi) do
        if Before(Idx[b], Idx[a]) then begin Tmp[k] := Idx[b]; Inc(b); Inc(k); end
        else begin Tmp[k] := Idx[a]; Inc(a); Inc(k); end;
      while a < Mid do begin Tmp[k] := Idx[a]; Inc(a); Inc(k); end;
      while b < Hi do begin Tmp[k] := Idx[b]; Inc(b); Inc(k); end;
      Lo := Lo + 2 * W;
    end;
    for i := 0 to N - 1 do Idx[i] := Tmp[i];
    W := W * 2;
  end;
  SetLength(Out, N);
  for i := 0 to N - 1 do Out[i] := Hits[Idx[i]];
  Hits := Out;
end;

procedure RankHits(var Hits: TSearchHits);
var None: array of Integer;
begin
  SetLength(None, 0);
  RankCore(Hits, None, None);
end;

{ the tier (0 best) and the density of one verse for one alternative (words and phrases, no OR) of a search }
procedure ScoreOne(const S: String; const It: TFindItems; const O: TSearchOpts; out Tier, Dens: Integer);
var
  i, n, Words: Integer;
  AllExact: Boolean;
  Phrase: String;
  Spans: TFindSpans;
begin
  n := Length(It);
  Tier := 2; Dens := 0;
  if n = 0 then Exit;
  AllExact := True;
  for i := 0 to n - 1 do
    if not Occurs(S, It[i], O.CaseSens, True, False) then begin AllExact := False; Break; end;
  if n = 1 then
  begin
    if AllExact then Tier := 0 else Tier := 1;
  end
  else
  begin
    Phrase := ExactMark;
    for i := 0 to n - 1 do begin if i > 0 then Phrase := Phrase + ' '; Phrase := Phrase + ItemText(It[i]); end;
    if AllExact and Occurs(S, Phrase, O.CaseSens, True, False) then Tier := 0
    else if NearMatch(S, It, 5, O.CaseSens, O.Whole, O.Starts) then Tier := 1
    else Tier := 2;
  end;
  Words := 1;
  for i := 1 to Length(S) do if S[i] = ' ' then Inc(Words);
  if FindMarks(S, It, O.CaseSens, O.Whole, Spans, O.Starts) then Dens := Length(Spans) * 1000 div Words;
end;

procedure RankHitsBy(var Hits: TSearchHits; const Term: String; const O: TSearchOpts);
var
  Rest: String;
  Specs, Alts, It: TFindItems;
  Tier, Dens: array of Integer;
  i, j, t, d: Integer;
  SaveNear: Integer;
  SaveEx: TFindItems;
  Ok: Boolean;
begin
  if Length(Hits) < 2 then Exit;
  if O.Regex then begin RankHits(Hits); Exit; end;
  SaveNear := NearDist; SaveEx := ExcludeItems;
  try
    if not ExtractInFilters(Term, Rest, Specs) then Rest := Term;
    if not ExpandFindTerm(Rest, Alts) then begin SetLength(Alts, 1); Alts[0] := Rest; end;
    SetLength(Tier, Length(Hits)); SetLength(Dens, Length(Hits));
    for i := 0 to High(Hits) do begin Tier[i] := 3; Dens[i] := 0; end;
    for j := 0 to High(Alts) do
    begin
      SplitFindTerm(Alts[j], It);
      for i := 0 to High(Hits) do
      begin
        ScoreOne(Hits[i].Txt, It, O, t, d);
        if (t < Tier[i]) or ((t = Tier[i]) and (d > Dens[i])) then begin Tier[i] := t; Dens[i] := d; end;
      end;
    end;
  finally
    NearDist := SaveNear; ExcludeItems := SaveEx;
  end;
  RankCore(Hits, Tier, Dens);
end;

var Items_: String;

function HasPhrase(const Term: String): Boolean;
var Items: TFindItems; i: Integer;
begin
  Result := False;
  if StrongsTerm(Term, Items_) then Exit;
  SplitFindTerm(Term, Items);
  if NearDist > 0 then Exit;                     { NEAR: its phrases are exact }
  for i := 0 to High(Items) do
    if Pos(' ', Items[i]) > 0 then Exit(True);
end;

{ ---- in: ---- }

function InScopeWord(const V: String): Integer;
begin
  Result := -1;
  if (V = 'ot') or (V = 'old testament') or (V = 'old') then Result := 1
  else if (V = 'nt') or (V = 'new testament') or (V = 'new') then Result := 2
  else if (V = 'law') or (V = 'torah') or (V = 'pentateuch') then Result := 4
  else if (V = 'history') or (V = 'historical') then Result := 5
  else if (V = 'wisdom') or (V = 'poetry') or (V = 'wisdom and poetry') then Result := 6
  else if (V = 'prophets') or (V = 'prophecy') then Result := 7
  else if (V = 'gospels') or (V = 'gospel') then Result := 8
  else if (V = 'letters') or (V = 'epistles') then Result := 9
  else if (V = 'bible') or (V = 'all') or (V = 'everywhere') then Result := 0;
end;

{ "john 3" (Book, Chap), "john" (Chap 0): False when Bible B knows no such book }
function PlaceOf(B: AbsBibPtr; const S0: String; out Book, Chap: Integer): Boolean;
var S, Name: String; i, P: Integer;
begin
  Result := False;
  Book := 0; Chap := 0;
  S := Trim(S0);
  P := Pos(':', S);
  if P > 0 then S := Trim(Copy(S, 1, P - 1));            { john 3:16 is the chapter }
  if S = '' then Exit;
  i := Length(S);
  while (i > 0) and (S[i] in ['0'..'9']) do Dec(i);
  if (i < Length(S)) and (i > 0) then
  begin
    Name := Trim(Copy(S, 1, i));
    Book := B^.FindBook(Name);
    if Book > 0 then begin Chap := StrToIntDef(Copy(S, i + 1, 9), 0); if (Chap < 1) or (Chap > B^.GetChapterCount(Book)) then Book := 0; end;
  end;
  if Book = 0 then begin Book := B^.FindBook(S); Chap := 0; end;
  Result := Book > 0;
end;

function ResolveInPlace(B: AbsBibPtr; const Spec: String; var O: TSearchOpts): Boolean;
var
  V, L, R: String;
  P, W, B1, C1, B2, C2, N: Integer;
begin
  Result := False;
  V := LowerCase(Trim(StringReplace(StringReplace(Spec, #$E2#$80#$93, '-', [rfReplaceAll]), '_', ' ', [rfReplaceAll])));
  while Pos('  ', V) > 0 do V := StringReplace(V, '  ', ' ', [rfReplaceAll]);
  if V = '' then Exit;
  W := InScopeWord(V);
  if W >= 0 then
  begin
    O.Scope := W; O.BookTo := 0; O.ChapTo := 0;
    Exit(True);
  end;
  P := Pos('-', V);
  if P > 1 then
  begin
    L := Trim(Copy(V, 1, P - 1)); R := Trim(Copy(V, P + 1, Length(V)));
  end
  else begin L := V; R := ''; end;
  if not PlaceOf(B, L, B1, C1) then Exit;
  O.Book := B1; O.BookTo := 0; O.Chap := 1; O.ChapTo := 0;
  if R = '' then
  begin
    if C1 > 0 then begin O.Scope := 10; O.Chap := C1; end else O.Scope := 3;
    Exit(True);
  end;
  N := StrToIntDef(R, 0);
  if (C1 > 0) and (N > 0) then              { romans 1-8 }
  begin
    if (N < C1) or (N > B^.GetChapterCount(B1)) then Exit;
    O.Scope := 10; O.Chap := C1; O.ChapTo := N;
    Exit(True);
  end;
  if (C1 = 0) and PlaceOf(B, R, B2, C2) and (C2 = 0) and (B2 >= B1) then       { genesis-deuteronomy }
  begin
    O.Scope := 3; O.BookTo := B2;
    Exit(True);
  end;
end;

const
  BadPlaceHelp = ' (try ot, nt, law, history, wisdom, prophets, gospels, letters, a book such as john or 1 cor, books such as genesis-deuteronomy, a chapter such as john 3, chapters such as romans 1-8)';

{ the hits of New put into Cur (Bible order, a verse once) }
procedure MergeHits(var Cur: TSearchHits; const New: TSearchHits);
var a, b2, k: Integer; Out_: TSearchHits;

  function Cmp(const X, Y: TSearchHit): Integer;
  begin
    if X.B <> Y.B then Exit(X.B - Y.B);
    if X.C <> Y.C then Exit(X.C - Y.C);
    Result := X.V - Y.V;
  end;

begin
  if Length(New) = 0 then Exit;
  Out_ := nil;
  SetLength(Out_, Length(Cur) + Length(New));
  a := 0; b2 := 0; k := 0;
  while (a < Length(Cur)) or (b2 < Length(New)) do
    if b2 >= Length(New) then begin Out_[k] := Cur[a]; Inc(a); Inc(k); end
    else if a >= Length(Cur) then begin Out_[k] := New[b2]; Inc(b2); Inc(k); end
    else if Cmp(Cur[a], New[b2]) < 0 then begin Out_[k] := Cur[a]; Inc(a); Inc(k); end
    else if Cmp(Cur[a], New[b2]) > 0 then begin Out_[k] := New[b2]; Inc(b2); Inc(k); end
    else begin Out_[k] := Cur[a]; Inc(a); Inc(b2); Inc(k); end;
  SetLength(Out_, k);
  Cur := Out_;
end;

{ the hits of every alternative of an OR / brackets search, once each, in Bible order; an alternative with in: is searched in each place it names }
procedure ScanAlts(B, Src: AbsBibPtr; const Alts: TFindItems; const P: TSearchOpts; out R: TSearchResult);
var
  i, j: Integer;
  R1: TSearchResult;
  Cur: TSearchHits;
  Rest: String;
  Specs: TFindItems;
  O2: TSearchOpts;
begin
  SetLength(Cur, 0);
  R.Truncated := False; R.AnyWord := False; R.Fuzzy := False; R.Err := ''; R.BadPlace := ''; R.TopicName := ''; R.TopicCount := 0;
  for i := 0 to High(Alts) do
  begin
    Rest := Alts[i];
    SetLength(Specs, 0);
    if ExtractInFilters(Alts[i], Rest, Specs) and (Length(Specs) > 0) then
      for j := 0 to High(Specs) do
      begin
        O2 := P;
        if not ResolveInPlace(B, Specs[j], O2) then
        begin
          R.BadPlace := Specs[j]; R.Err := 'no book or part of the Bible called "' + Specs[j] + '"' + BadPlaceHelp;
          SetLength(R.Hits, 0);
          Exit;
        end;
        ScanRaw(B, Src, Rest, O2, R1);
        if R1.AnyWord then Continue;
        if R1.Truncated then R.Truncated := True;
        MergeHits(Cur, R1.Hits);
      end
    else
    begin
      ScanRaw(B, Src, Alts[i], P, R1);
      if R1.AnyWord then Continue;                      { only some of its words: not a hit of this alternative }
      if R1.Truncated then R.Truncated := True;
      MergeHits(Cur, R1.Hits);
    end;
    if SearchTimedOut then Break;
  end;
  if (P.Max > 0) and (Length(Cur) > P.Max) then begin SetLength(Cur, P.Max); R.Truncated := True; end;
  R.Hits := Cur;
end;

procedure Scan(B, Src: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
var P, P2: TSearchOpts; Want: Integer; R2: TSearchResult; Alts, Specs: TFindItems; Rest: String;
begin
  P := O;
  Want := O.Max;
  if Want < 1 then Want := 50;
  if O.Popular then P.Max := 5000;
  { OR and brackets: each alternative is searched as always and the hits are put together }
  if (not O.Regex) and (not O.Any) and ExpandFindTerm(Term, Alts) then
  begin
    if P.Max < 1 then P.Max := 50;
    if Length(Alts) = 1 then Scan(B, Src, Alts[0], O, R)
    else
    begin
      ScanAlts(B, Src, Alts, P, R);
      if O.Popular and (Length(R.Hits) > 1) then RankHitsBy(R.Hits, Term, O);
      if O.Popular and (Length(R.Hits) > Want) then begin SetLength(R.Hits, Want); R.Truncated := True; end;
    end;
    Exit;
  end;
  { in:  one place: the search of what is left, in that place; several: the places together }
  if (not O.Regex) and ExtractInFilters(Term, Rest, Specs) then
  begin
    if Length(Specs) = 0 then begin Scan(B, Src, Rest, O, R); Exit; end;
    if Length(Specs) = 1 then
    begin
      P2 := O;
      if ResolveInPlace(B, Specs[0], P2) then Scan(B, Src, Rest, P2, R)
      else
      begin
        SetLength(R.Hits, 0);
        R.Truncated := False; R.AnyWord := False; R.Fuzzy := False; R.TopicName := ''; R.TopicCount := 0;
        R.BadPlace := Specs[0]; R.Err := 'no book or part of the Bible called "' + Specs[0] + '"' + BadPlaceHelp;
      end;
      Exit;
    end;
    SetLength(Alts, 1); Alts[0] := Term;
    if P.Max < 1 then P.Max := 50;
    ScanAlts(B, Src, Alts, P, R);
    if O.Popular and (Length(R.Hits) > 1) then RankHitsBy(R.Hits, Term, O);
    if O.Popular and (Length(R.Hits) > Want) then begin SetLength(R.Hits, Want); R.Truncated := True; end;
    Exit;
  end;
  ScanRaw(B, Src, Term, P, R);
  { a phrase in quotes that no verse has as typed: the verses that have its words close together, in order }
  if (not P.Regex) and ((Length(R.Hits) = 0) or R.AnyWord) and HasPhrase(Term) then
  begin
    FuzzyPhrases := True;
    try
      ScanRaw(B, Src, Term, P, R2);
    finally
      FuzzyPhrases := False;
    end;
    if (Length(R2.Hits) > 0) and not R2.AnyWord then begin R := R2; R.Fuzzy := True; end;
  end;
  if O.Popular and not R.AnyWord and (Length(R.Hits) > 1) then RankHitsBy(R.Hits, Term, O);
  if O.Popular and (Length(R.Hits) > Want) then begin SetLength(R.Hits, Want); R.Truncated := True; end;
end;

procedure SearchBible(B: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
var
  Name, Dummy: String;
  TV: TTopicVerses;
  TH: TSearchHits;
  Rf: BibRef;
  i, j, B1, B2, N, NT: Integer;
  Dup: Boolean;
  H: TSearchHit;
  Alts0: TFindItems;
  Rest0: String;
begin
  FindInside := O.Inside;
  Scan(B, B, Term, O, R);
  R.TopicName := ''; R.TopicCount := 0;
  if (not O.Topics) or O.Regex or O.Whole or O.Starts or O.Inside or O.CaseSens or (R.Err <> '') or IsNearTerm(Term) or ExpandFindTerm(Term, Alts0) or ExtractInFilters(Term, Rest0, Alts0) then Exit;      { exact words asked for: no subject }
  if StrongsTerm(Term, Dummy) or ReferenceTerm(B, Term, Rf) then Exit;
  if not TopicMatch(Term, False, Name, TV) then
  begin
    { no topic has all of the words: when the words found nothing together, the topic of most of them }
    if (Length(R.Hits) > 0) and not R.AnyWord then Exit;
    if not TopicMatch(Term, True, Name, TV) then Exit;
  end;
  { the verses about it that this Bible has, in the books of the scope }
  ScopeBooks(O.Scope, O.Book, B^.GetBookCount, B1, B2);
  SetLength(TH, 0);
  for i := 0 to High(TV) do
  begin
    if (TV[i].B < B1) or (TV[i].B > B2) then Continue;
    if not ChapOk(O, TV[i].C) then Continue;
    if not B^.SetRef(TV[i].B, TV[i].C, TV[i].V) then Continue;
    H.B := TV[i].B; H.C := TV[i].C; H.V := TV[i].V;
    H.Txt := CleanVerse(B^.GetVerseText);
    if H.Txt = '' then Continue;
    SetLength(TH, Length(TH) + 1);
    TH[High(TH)] := H;
  end;
  if Length(TH) = 0 then Exit;
  { the words of the query as a search: when only some of them are in a verse, that is not worth showing next to a topic }
  if R.AnyWord then begin SetLength(R.Hits, 0); R.AnyWord := False; R.Truncated := False; end;
  N := Length(TH);
  NT := N;
  SetLength(TH, N + Length(R.Hits));
  for i := 0 to High(R.Hits) do
  begin
    Dup := False;
    for j := 0 to N - 1 do
      if (TH[j].B = R.Hits[i].B) and (TH[j].C = R.Hits[i].C) and (TH[j].V = R.Hits[i].V) then begin Dup := True; Break; end;
    if not Dup then begin TH[N] := R.Hits[i]; Inc(N); end;
  end;
  SetLength(TH, N);
  R.TopicName := Name;
  R.TopicCount := NT;
  R.Hits := TH;
end;

procedure SearchBibleVia(B, Via: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
var P: TSearchOpts;
begin
  P := O;
  P.Regex := False;
  FindInside := O.Inside;
  Scan(B, Via, Term, P, R);
  if R.AnyWord then begin SetLength(R.Hits, 0); R.AnyWord := False; R.Truncated := False; end;   { only verses with all the words }
end;

end.
