library mkbibjni;
{ The Pascal Bible core as an Android native library (JNI), used by the Kotlin app.  Every function is on the
  Kotlin object com.mythicalkingdom.mkbible.Native.  Results are plain strings (tab and line separated) so the Kotlin
  side stays simple; chapter text comes as styled "events", see MkpToEvents in MKBibMkp.pas.

    open(conf): Long          handle of an opened module (0 = failed)      close(h)
    info(h): String           name TAB description TAB language TAB markup
    books(h): String          per book: osis TAB name TAB abbreviation TAB chapters
    chapter(h, book, chap)    the chapter: "V TAB n" before each verse's events, "S TAB 0" starts a section
                              heading that comes before verse 1, then events as in MkpToEvents
    search(h, text, scope, flags, max)   per hit: book TAB chapter TAB verse TAB plain text
                              scope 0 all, 1 OT, 2 NT, 100+n book n; flags 1 match case, 2 whole words, 4 regular expression, 8 words that start with the text;
                              a bad regular expression gives one line "!" + the message
    suggest(h, text): String  "did you mean": other searches for text with the words the module does not have replaced by
                              close ones (a few letters off, or sounding alike), one per line, "" if there are none
    find(h, text): String     book TAB chapter TAB verse of a reference like "1 Cor 13:4", "" if none
    verseText(h, b, c, v)     plain text of one verse
    chapter(h, book, chap, dedupe)   dedupe: leave out a verse whose text is the same as the one before (commentaries)
    dictOpen(conf) / dictClose(h) / dictEntry(h, "G26")   a dictionary (Strong's lexicons): entry as plain text
    dictCount(h), dictKeyAt(h, i), dictTextAt(h, i) (i from 1), dictSeek(h, prefix): first entry starting with it or 0,
    dictSearch(h, text, scope 0 keys / 1 text / 2 both, max): per hit entry number TAB key }
{$mode objfpc}{$H+}
uses
  SysUtils, Classes, Math, RegExpr, jni, MKBibMod, MKBibAbs, MKBibAny, MKBibMkp, MKBibDic, MKDicAny, mkbibfind, mkbibfuzzy, mkbibsearch, mkbibpopular, mkbibforms, mkbibtopics, mkbibcache, mkbibinter, mkbibword, mkbibxref, mkbibexport, mkbibaids;

function JStr(Env: PJNIEnv; S: jstring): String;
var P: PChar;
begin
  Result := '';
  if S = nil then Exit;
  P := Env^^.GetStringUTFChars(Env, S, nil);
  if P <> nil then
  begin
    Result := P;
    Env^^.ReleaseStringUTFChars(Env, S, P);
  end;
end;

function Ret(Env: PJNIEnv; const S: String): jstring;
begin
  Result := Env^^.NewStringUTF(Env, PChar(S));
end;

function Bib(H: jlong): AbsBibPtr;
begin
  Result := AbsBibPtr(PtrUInt(H));
end;

function Clean(const S: String): String;
var I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in [#9, #10, #13] then Result[I] := ' ';
end;

function Open(Env: PJNIEnv; Cls: jclass; Conf: jstring): jlong; cdecl;
var B: AbsBibPtr;
begin
  Result := 0;
  try
    B := NewBibObj(JStr(Env, Conf));
    if B = nil then Exit;
    if B^.OpenBible <> bibOk then Exit;
    Result := jlong(PtrUInt(B));
  except
  end;
end;

var
  VocabH: array of jlong;
  VocabV: array of TVocab;

procedure DropVocab(H: jlong);
var I: Integer;
begin
  for I := High(VocabH) downto 0 do
    if VocabH[I] = H then
    begin
      VocabV[I].Free;
      VocabH[I] := VocabH[High(VocabH)];
      VocabV[I] := VocabV[High(VocabV)];
      SetLength(VocabH, High(VocabH));
      SetLength(VocabV, High(VocabV));
    end;
end;

procedure Close(Env: PJNIEnv; Cls: jclass; H: jlong); cdecl;
begin
  DropVocab(H);
  if H <> 0 then
    try
      Bib(H)^.CloseBible;
      Dispose(Bib(H));
    except
    end;
end;

function Info(Env: PJNIEnv; Cls: jclass; H: jlong): jstring; cdecl;
var B: AbsBibPtr;
begin
  B := Bib(H);
  Result := Ret(Env, Clean(B^.GetName) + #9 + Clean(B^.GetDescription) + #9 + Clean(B^.GetLang) + #9 +
    Clean(B^.GetCopyright));
end;

function Books(Env: PJNIEnv; Cls: jclass; H: jlong): jstring; cdecl;
var B: AbsBibPtr; I: Word; Out: String;
begin
  B := Bib(H);
  Out := '';
  for I := 1 to B^.GetBookCount do
    Out := Out + B^.GetBookOSIS(I) + #9 + B^.GetBookName(I) + #9 + B^.GetBookAbbrev(I) + #9 +
      IntToStr(B^.GetChapterCount(I)) + #10;
  Result := Ret(Env, Out);
end;

function Chapter(Env: PJNIEnv; Cls: jclass; H: jlong; Book, Chap: jint; Dedupe: jboolean): jstring; cdecl;
var
  B: AbsBibPtr;
  Out, V, Hd, Last: String;
  Fmt: MkpFormat;
begin
  Out := '';
  Last := '';
  try
    B := Bib(H);
    Fmt := B^.GetMkpFormat;
    if B^.SetRef(Book, Chap, 1) then
      while B^.SeekFound and (B^.GetBook = Book) and (B^.GetChapter = Chap) do
      begin
        if B^.GetVerse = 1 then
        begin
          Hd := B^.GetHeading;
          if Hd <> '' then Out := Out + 'S' + #9 + '0' + #10 + MkpToEvents(Hd, Fmt);
        end;
        V := B^.GetRawVerse;
        // a commentary entry that covers several verses is stored once for each: show it once
        if (Dedupe <> 0) and (V = Last) then V := '' else if V <> '' then Last := V;
        if V <> '' then
          Out := Out + 'V' + #9 + IntToStr(B^.GetVerse) + #10 + MkpToEvents(V, Fmt);
        B^.SeekNext;
      end;
  except
    on E: Exception do Out := 'E' + #9 + E.Message + #10;
  end;
  Result := Ret(Env, Out);
end;

var
  SearchRe: TRegExpr;

function ReHook(const T: AnsiString): Boolean;
begin
  Result := SearchRe.Exec(T);
end;

function Search(Env: PJNIEnv; Cls: jclass; H: jlong; Txt: jstring; Scope, Flags, Max: jint): jstring; cdecl;
var
  B: AbsBibPtr;
  Out, Pat: String;
  Bk: Integer;
  SO: TSearchOpts;
  SR: TSearchResult;
begin
  Out := '';
  Pat := JStr(Env, Txt);
  try
    B := Bib(H);
    // words (and their other forms), Strong's numbers and regular expressions, in the plain text of the Bible kept in the
    // cache (mkbibcache); with several words, if no verse has them all, the verses with any of them (the answer then starts
    // with a line "~": some of the words).  Scope: 0 Bible, 1 OT, 2 NT, 100 + book, 200 + the scope number of mkbibsearch
    SO := DefaultSearchOpts;
    SO.Max := Max;
    if Scope >= 10000 then begin SO.Scope := 10; SO.Book := (Scope - 10000) div 1000; SO.Chap := (Scope - 10000) mod 1000; end
    else if Scope >= 200 then SO.Scope := Scope - 200
    else if Scope >= 100 then begin SO.Scope := 3; SO.Book := Scope - 100; end
    else SO.Scope := Scope;
    SO.CaseSens := (Flags and 1) <> 0; SO.Whole := (Flags and 2) <> 0;
    SO.Regex := (Flags and 4) <> 0; SO.Starts := (Flags and 8) <> 0; SO.Inside := (Flags and 16) <> 0;
    SO.Popular := (Flags and 32) <> 0;               // the best matches first (RankHitsBy)
    SearchBible(B, Pat, SO, SR);
    if SR.Err <> '' then Exit(Ret(Env, '!' + Clean(SR.Err) + #10));
    if SR.AnyWord then Out := '~' + #10;
    if SR.Fuzzy then Out := '=' + #10;                    // the phrase in quotes is matched loosely
    for Bk := 0 to High(SR.Hits) do
      Out := Out + IntToStr(SR.Hits[Bk].B) + #9 + IntToStr(SR.Hits[Bk].C) + #9 + IntToStr(SR.Hits[Bk].V) + #9 + Clean(SR.Hits[Bk].Txt) + #10;
  except
    on E: Exception do Out := '!' + Clean(E.Message) + #10;
  end;
  Result := Ret(Env, Out);
end;

// 1 = the best known verse ... larger = less known, 0 = not among the well known verses
function PopularRankJ(Env: PJNIEnv; Cls: jclass; Book, Chap, Verse: jint): jint; cdecl;
begin
  Result := PopularRank(Book, Chap, Verse);
end;

// a search that is a subject (anxiety): the topic name, then "book TAB chapter TAB verse TAB text" per verse about it in the
// scope; Loose also takes the topic of most of the words.  Empty when it is not a subject.
function TopicOf(Env: PJNIEnv; Cls: jclass; H: jlong; Txt: jstring; Scope: jint; Loose: jboolean): jstring; cdecl;
var
  B: AbsBibPtr;
  TV: TTopicVerses;
  Name, Out, T, Dummy: String;
  Sc, Cur, Ch, B1, B2, I: Integer;
  Rf: BibRef;
  AltT: TFindItems;
begin
  Out := '';
  try
    B := Bib(H);
    T := JStr(Env, Txt);
    if StrongsTerm(T, Dummy) or ReferenceTerm(B, T, Rf) or IsNearTerm(T) or ExpandFindTerm(T, AltT) or ExtractInFilters(T, Dummy, AltT) then Exit(Ret(Env, ''));
    if not TopicMatch(T, False, Name, TV) then
      if (Loose = 0) or not TopicMatch(T, True, Name, TV) then Exit(Ret(Env, ''));
    Sc := Scope; Cur := 1; Ch := 0;
    if Scope >= 10000 then begin Sc := 10; Cur := (Scope - 10000) div 1000; Ch := (Scope - 10000) mod 1000; end
    else if Scope >= 200 then Sc := Scope - 200
    else if Scope >= 100 then begin Sc := 3; Cur := Scope - 100; end;
    ScopeBooks(Sc, Cur, B^.GetBookCount, B1, B2);
    for I := 0 to High(TV) do
    begin
      if (TV[I].B < B1) or (TV[I].B > B2) then Continue;
      if (Sc = 10) and (TV[I].C <> Ch) then Continue;
      if not B^.SetRef(TV[I].B, TV[I].C, TV[I].V) then Continue;
      T := Clean(B^.GetVerseText);
      if Trim(T) = '' then Continue;
      Out := Out + IntToStr(TV[I].B) + #9 + IntToStr(TV[I].C) + #9 + IntToStr(TV[I].V) + #9 + T + #10;
    end;
    if Out <> '' then Out := Name + #10 + Out;
  except
    Out := '';
  end;
  Result := Ret(Env, Out);
end;

// the other forms of the words of a search, one line per word: word TAB form TAB form ...
function FormsOfText(Env: PJNIEnv; Cls: jclass; Txt: jstring): jstring; cdecl;
var Items: TFindItems; F: TWordForms; I, J: Integer; Out: String;
begin
  Out := '';
  SplitFindTerm(JStr(Env, Txt), Items);
  for I := 0 to High(Items) do
  begin
    WordForms(Items[I], F);
    Out := Out + Items[I];
    for J := 1 to High(F) do Out := Out + #9 + F[J];
    Out := Out + #10;
  end;
  Result := Ret(Env, Out);
end;

{ the words of the whole module, collected the first time they are wanted }
function VocabOf(H: jlong): TVocab;
var I: Integer; B: AbsBibPtr;
begin
  for I := 0 to High(VocabH) do
    if VocabH[I] = H then Exit(VocabV[I]);
  Result := TVocab.Create;
  B := Bib(H);
  B^.SetSearchScope(bsAll);
  VocabBegin(Result);
  BibMatchHook := @VocabHook;
  try
    B^.SearchFirst(' ', False);
    while B^.SearchFound do B^.SearchNext;
  finally
    BibMatchHook := nil;
    VocabBegin(nil);
  end;
  SetLength(VocabH, Length(VocabH) + 1);
  SetLength(VocabV, Length(VocabV) + 1);
  VocabH[High(VocabH)] := H;
  VocabV[High(VocabV)] := Result;
end;

function Suggest(Env: PJNIEnv; Cls: jclass; H: jlong; Txt: jstring): jstring; cdecl;
var Q: TSuggestions; I: Integer; Out: String;
begin
  Out := '';
  try
    VocabOf(H).Suggest(JStr(Env, Txt), Q);
    for I := 0 to High(Q) do Out := Out + Clean(Q[I]) + #10;
  except
    Out := '';
  end;
  Result := Ret(Env, Out);
end;

function Find(Env: PJNIEnv; Cls: jclass; H: jlong; Ref: jstring): jstring; cdecl;
var B: AbsBibPtr; R: BibRef;
begin
  Result := nil;
  B := Bib(H);
  if B^.ParseRef(JStr(Env, Ref), R) then
    Result := Ret(Env, IntToStr(R.Book) + #9 + IntToStr(R.Chapter) + #9 + IntToStr(R.Verse))
  else
    Result := Ret(Env, '');
end;

function VerseText(Env: PJNIEnv; Cls: jclass; H: jlong; Book, Chap, Verse: jint): jstring; cdecl;
var B: AbsBibPtr;
begin
  B := Bib(H);
  if B^.SetRef(Book, Chap, Verse) then Result := Ret(Env, B^.GetVerseText)
  else Result := Ret(Env, '');
end;

function DictOpen(Env: PJNIEnv; Cls: jclass; Conf: jstring): jlong; cdecl;
var D: AbsDictPtr;
begin
  Result := 0;
  try
    D := NewDictObj(JStr(Env, Conf));
    if D = nil then Exit;
    if D^.OpenBible <> bibOk then begin FreeDictObj(D); Exit; end;
    Result := jlong(PtrUInt(D));
  except
  end;
end;

procedure DictClose(Env: PJNIEnv; Cls: jclass; H: jlong); cdecl;
var D: AbsDictPtr;
begin
  if H = 0 then Exit;
  D := AbsDictPtr(PtrUInt(H));
  try
    D^.CloseBible;
    FreeDictObj(D);
  except
  end;
end;

{ the entry for a key such as "G26" or "H7225" as plain text, "" if there is none }
function DictEntry(Env: PJNIEnv; Cls: jclass; H: jlong; Key: jstring): jstring; cdecl;
var D: AbsDictPtr; Idx: LongInt;
begin
  Result := Ret(Env, '');
  try
    D := AbsDictPtr(PtrUInt(H));
    Idx := D^.FindKey(JStr(Env, Key));
    if Idx > 0 then Result := Ret(Env, Trim(D^.GetEntryTextAt(Idx)));
  except
  end;
end;

{ the I-th of the popular verses as an OSIS id ('Ps.23.1-6'), or '' ; with I = -1 how many there are (for the verse of the day) }
function PopularRefJ(Env: PJNIEnv; Cls: jclass; I: jint): jstring; cdecl;
begin
  if I < 0 then Result := Ret(Env, IntToStr(PopularCount))
  else Result := Ret(Env, PopularRefAt(I));
end;

{ the use of a Strong's number in a Bible and how it is translated (see StudyText in mkbibword) }
{ the handout of the notes (mkbibexport): Data has a line for each verse, osis TAB chapter TAB verse TAB bookmark (0/1) TAB colour TAB tags TAB note
  (\\ for a backslash, \t for a tab, \n for a line break), in the order to print; the file is written to OutPath, PDF or Markdown.
  The answer is empty, or ! and what went wrong. }
function HandoutJ(Env: PJNIEnv; Cls: jclass; H: jlong; Data, Title, Source: jstring; WithText, AsPdf, Letter: jboolean; OutPath: jstring): jstring; cdecl;
var
  L: TAidList;
  Lines: TStringList;
  F: TStringArray;
  i, n: Integer;
  O: TExportOpts;
  B: AbsBibPtr;
  Path, Md: String;
  Fs: TFileStream;

  function Un(const S: String): String;
  var k: Integer;
  begin
    Result := '';
    k := 1;
    while k <= Length(S) do
    begin
      if (S[k] = '\\') and (k < Length(S)) then
      begin
        Inc(k);
        case S[k] of 't': Result := Result + #9; 'n': Result := Result + #10; else Result := Result + S[k]; end;
      end
      else Result := Result + S[k];
      Inc(k);
    end;
  end;

begin
  Result := Ret(Env, '');
  try
    B := AbsBibPtr(PtrUInt(H));
    Lines := TStringList.Create;
    try
      Lines.Text := JStr(Env, Data);
      SetLength(L, 0);
      for i := 0 to Lines.Count - 1 do
      begin
        F := Lines[i].Split([#9]);
        if Length(F) < 7 then Continue;
        n := Length(L);
        SetLength(L, n + 1);
        FillChar(L[n], SizeOf(L[n]), 0);
        L[n].Osis := F[0]; L[n].Chapter := StrToIntDef(F[1], 0); L[n].Verse := StrToIntDef(F[2], 0);
        L[n].Bookmark := StrToIntDef(F[3], 0); L[n].Color := StrToIntDef(F[4], 0);
        L[n].Tags := Un(F[5]); L[n].NoteText := Un(F[6]);
      end;
    finally
      Lines.Free;
    end;
    O := DefaultExportOpts;
    O.Title := JStr(Env, Title); O.Source := JStr(Env, Source); O.WithText := WithText <> 0; O.Letter := Letter <> 0;
    Path := JStr(Env, OutPath);
    if AsPdf <> 0 then
    begin
      if not AidListPdf(B, L, O, Path) then Result := Ret(Env, '!The file could not be written');
    end
    else
    begin
      Md := AidListMarkdown(B, L, O);
      Fs := TFileStream.Create(Path, fmCreate);
      try
        if Md <> '' then Fs.WriteBuffer(Md[1], Length(Md));
      finally
        Fs.Free;
      end;
    end;
  except
    on E: Exception do Result := Ret(Env, '!' + Clean(E.Message));
  end;
end;

{ the cross references of a verse in a Treasury of Scripture Knowledge module: G TAB words, then R TAB osis TAB chapter TAB first verse TAB last verse }
function XrefsJ(Env: PJNIEnv; Cls: jclass; H: jlong; Osis: jstring; Chap, Verse: jint): jstring; cdecl;
var G: TXGroups; i, k: Integer; Out: String;
begin
  Result := Ret(Env, '');
  try
    Out := '';
    if XrefsOfVerse(AbsBibPtr(PtrUInt(H)), JStr(Env, Osis), Chap, Verse, G) then
      for i := 0 to High(G) do
      begin
        Out := Out + 'G' + #9 + Clean(G[i].Phrase) + #10;
        for k := 0 to High(G[i].Refs) do
          Out := Out + 'R' + #9 + G[i].Refs[k].Osis + #9 + IntToStr(G[i].Refs[k].Chapter) + #9 + IntToStr(G[i].Refs[k].V1) + #9 + IntToStr(G[i].Refs[k].V2) + #10;
      end;
    Result := Ret(Env, Out);
  except
  end;
end;

function StudyWordJ(Env: PJNIEnv; Cls: jclass; H: jlong; Num: jstring): jstring; cdecl;
begin
  Result := Ret(Env, '');
  try
    Result := Ret(Env, StudyText(AbsBibPtr(PtrUInt(H)), JStr(Env, Num), 30));
  except
  end;
end;

{ the original word of an entry (Greek or Hebrew letters), a tab, its transliteration: for the interlinear display }
function DictOrth(Env: PJNIEnv; Cls: jclass; H: jlong; Key: jstring): jstring; cdecl;
var D: AbsDictPtr; Idx: LongInt; L, T: String;
begin
  Result := Ret(Env, '');
  try
    D := AbsDictPtr(PtrUInt(H));
    Idx := D^.FindKey(JStr(Env, Key));
    if Idx > 0 then
    begin
      StrongsOrth(D^.GetEntryAt(Idx), L, T);
      Result := Ret(Env, L + #9 + T);
    end;
  except
  end;
end;

function DictCount(Env: PJNIEnv; Cls: jclass; H: jlong): jint; cdecl;
begin
  Result := 0;
  try Result := AbsDictPtr(PtrUInt(H))^.GetEntryCount; except end;
end;

function DictKeyAt(Env: PJNIEnv; Cls: jclass; H: jlong; Idx: jint): jstring; cdecl;
begin
  Result := Ret(Env, '');
  try Result := Ret(Env, Clean(AbsDictPtr(PtrUInt(H))^.GetKeyAt(Idx))); except end;
end;

function DictTextAt(Env: PJNIEnv; Cls: jclass; H: jlong; Idx: jint): jstring; cdecl;
begin
  Result := Ret(Env, '');
  try Result := Ret(Env, Trim(AbsDictPtr(PtrUInt(H))^.GetEntryTextAt(Idx))); except end;
end;

{ first entry whose key starts with the text, 0 = none }
function DictSeek(Env: PJNIEnv; Cls: jclass; H: jlong; Prefix: jstring): jint; cdecl;
begin
  Result := 0;
  try Result := AbsDictPtr(PtrUInt(H))^.FindKeyPrefix(JStr(Env, Prefix)); except end;
end;

{ per hit: entry number TAB key;  scope 0 keys, 1 text, 2 both }
function DictSearch(Env: PJNIEnv; Cls: jclass; H: jlong; Txt: jstring; Scope, Max: jint): jstring; cdecl;
var
  D: AbsDictPtr;
  Out: String;
  N: Integer;
  Sc: DictScope;
begin
  Out := '';
  N := 0;
  try
    D := AbsDictPtr(PtrUInt(H));
    case Scope of
      0: Sc := dsKeys;
      1: Sc := dsText;
    else Sc := dsBoth;
    end;
    D^.SearchFirst(JStr(Env, Txt), False, Sc);
    while D^.SearchFound and (N < Max) do
    begin
      Out := Out + IntToStr(D^.GetCurIndex) + #9 + Clean(D^.GetKey) + #10;
      Inc(N);
      D^.SearchNext;
    end;
  except
  end;
  Result := Ret(Env, Out);
end;

exports
  DictCount name 'Java_com_mythicalkingdom_mkbible_Native_dictCount',
  DictKeyAt name 'Java_com_mythicalkingdom_mkbible_Native_dictKeyAt',
  DictTextAt name 'Java_com_mythicalkingdom_mkbible_Native_dictTextAt',
  DictSeek name 'Java_com_mythicalkingdom_mkbible_Native_dictSeek',
  DictSearch name 'Java_com_mythicalkingdom_mkbible_Native_dictSearch',
  DictOpen name 'Java_com_mythicalkingdom_mkbible_Native_dictOpen',
  DictClose name 'Java_com_mythicalkingdom_mkbible_Native_dictClose',
  DictEntry name 'Java_com_mythicalkingdom_mkbible_Native_dictEntry',
  DictOrth name 'Java_com_mythicalkingdom_mkbible_Native_dictOrth',
  StudyWordJ name 'Java_com_mythicalkingdom_mkbible_Native_studyWord',
  XrefsJ name 'Java_com_mythicalkingdom_mkbible_Native_xrefs',
  HandoutJ name 'Java_com_mythicalkingdom_mkbible_Native_handout',
  PopularRefJ name 'Java_com_mythicalkingdom_mkbible_Native_popularRef',
  Open name 'Java_com_mythicalkingdom_mkbible_Native_open',
  Close name 'Java_com_mythicalkingdom_mkbible_Native_close',
  Info name 'Java_com_mythicalkingdom_mkbible_Native_info',
  Books name 'Java_com_mythicalkingdom_mkbible_Native_books',
  Chapter name 'Java_com_mythicalkingdom_mkbible_Native_chapter',
  Search name 'Java_com_mythicalkingdom_mkbible_Native_search',
  Suggest name 'Java_com_mythicalkingdom_mkbible_Native_suggest',
  TopicOf name 'Java_com_mythicalkingdom_mkbible_Native_topic',
  FormsOfText name 'Java_com_mythicalkingdom_mkbible_Native_forms',
  PopularRankJ name 'Java_com_mythicalkingdom_mkbible_Native_popularRank',
  Find name 'Java_com_mythicalkingdom_mkbible_Native_find',
  VerseText name 'Java_com_mythicalkingdom_mkbible_Native_verseText';

end.
