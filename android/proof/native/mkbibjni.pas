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
  SysUtils, RegExpr, jni, MKBibMod, MKBibAbs, MKBibAny, MKBibMkp, MKBibDic, MKDicAny, mkbibfind, mkbibfuzzy;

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
  Out, Pat, Q: String;
  N, Pass: Integer;
  Items: TFindItems;
begin
  Out := '';
  N := 0;
  Pat := JStr(Env, Txt);
  try
    B := Bib(H);
    if Scope >= 100 then
    begin
      B^.SetRef(Scope - 100, 1, 1);
      B^.SetSearchScope(bsBook);
    end
    else case Scope of
      1: B^.SetSearchScope(bsOT);
      2: B^.SetSearchScope(bsNT);
    else B^.SetSearchScope(bsAll);
    end;
    BibMatchHook := nil;
    if (Flags and 14) <> 0 then
    begin
      // regular expression, or the text as whole words
      if SearchRe = nil then SearchRe := TRegExpr.Create;
      if (Flags and 4) <> 0 then Q := Pat else Q := QuoteRegExprMetaChars(Pat);
      if (Flags and 2) <> 0 then Q := '\b' + Q + '\b'
      else if (Flags and 8) <> 0 then Q := '\b' + Q;
      SearchRe.ModifierI := (Flags and 1) = 0;
      SearchRe.Expression := Q;
      SearchRe.Compile;
      BibMatchHook := @ReHook;
    end;
    SplitFindTerm(Pat, Items);
    if ((Flags and 4) = 0) and (Length(Items) > 1) then
    begin
      // several words: all of them in the verse; if no verse has them all, the verses with any of them
      // (the answer then starts with a line "~": some of the words)
      BibMatchHook := @FindHook;
      for Pass := 0 to 1 do
      begin
        SetFindQuery(Items, (Flags and 1) <> 0, (Flags and 2) <> 0, Pass = 1, (Flags and 8) <> 0);
        Out := '';
        N := 0;
        B^.SearchFirst(Items[0], (Flags and 1) <> 0);
        while B^.SearchFound and (N < Max) do
        begin
          Out := Out + IntToStr(B^.GetBook) + #9 + IntToStr(B^.GetChapter) + #9 + IntToStr(B^.GetVerse) + #9 +
            Clean(B^.GetVerseText) + #10;
          Inc(N);
          B^.SearchNext;
        end;
        if N > 0 then
        begin
          if Pass = 1 then Out := '~' + #10 + Out;
          Break;
        end;
      end;
      BibMatchHook := nil;
    end
    else
    begin
      B^.SearchFirst(Pat, (Flags and 1) <> 0);
      while B^.SearchFound and (N < Max) do
      begin
        Out := Out + IntToStr(B^.GetBook) + #9 + IntToStr(B^.GetChapter) + #9 + IntToStr(B^.GetVerse) + #9 +
          Clean(B^.GetVerseText) + #10;
        Inc(N);
        B^.SearchNext;
      end;
    end;
  except
    on E: Exception do Out := '!' + Clean(E.Message) + #10;
  end;
  BibMatchHook := nil;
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
  Open name 'Java_com_mythicalkingdom_mkbible_Native_open',
  Close name 'Java_com_mythicalkingdom_mkbible_Native_close',
  Info name 'Java_com_mythicalkingdom_mkbible_Native_info',
  Books name 'Java_com_mythicalkingdom_mkbible_Native_books',
  Chapter name 'Java_com_mythicalkingdom_mkbible_Native_chapter',
  Search name 'Java_com_mythicalkingdom_mkbible_Native_search',
  Suggest name 'Java_com_mythicalkingdom_mkbible_Native_suggest',
  Find name 'Java_com_mythicalkingdom_mkbible_Native_find',
  VerseText name 'Java_com_mythicalkingdom_mkbible_Native_verseText';

end.
