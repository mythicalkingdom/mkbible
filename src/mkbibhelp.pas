unit mkbibhelp;
{$mode objfpc}{$H+}
{ The helper for word processors: what the program mkbiblehelper answers (protocol 1 of mkwrite, docs/HELPERS.md there).

  describe        which actions it offers
  run insert-verse   a Bible reference in, paragraphs of styled text out, as one JSON answer on stdout

  This unit has no window: the choice of verses is made by a Picker procedure that the program supplies (a dialog); without
  one the reference comes from the request, so the whole thing can be tested from a script.

  The helper never changes anything of mkbible: it reads mkbible.cfg (the module folders, pinned and recent modules) and the
  modules, and keeps its own few settings in a file of its own (mkbiblehelper.cfg in its own folder). }

interface

uses SysUtils, Classes, MKBibAbs, mkbiblepass, mkbibfuzzy;

const
  HelperName = 'MKBible Helper';          { stored in every document that uses it: never change it }
  ActionInsert = 'insert-verse';
  ActionStrongs = 'insert-strongs';
  ActionFind = 'search-verse';
  MaxFindHits = 50;                       { the most the picker lists: refine the search past that }

type
  THelperOpts = record
    Numbers: String;     { auto (verse numbers when there are several verses), yes, no }
    Layout: String;      { one (one paragraph for the quote), verse (a paragraph for every verse) }
    RefPos: String;      { after, before: where the reference stands }
  end;

  THelpMod = record
    Name: String;        { the stable name: the conf file's name, KJV }
    Spec: String;        { what NewBibObj opens }
    Disp: String;        { the line of the module list }
  end;
  THelpMods = array of THelpMod;

  { what the picker is given and returns }
  TPick = record
    Module: String;
    RefText: String;
    Opts: THelperOpts;
    Edit: Boolean;       { the user is changing text this helper inserted }
  end;
  TPicker = function(const Mods: THelpMods; var P: TPick): Boolean;     { False = cancelled }

  { overrides from the command line (tests, scripts) }
  THelperOver = record
    Module, Ref, Numbers, Layout, RefPos: String;
    Query, Pick, Scope: String;   { search: the words, which hits to take (1,3 or all), all / ot / nt }
    Starts, Words, Inside, CaseOn, BibleOrder, All: Boolean;
    Max: Integer;
    Number, Parts: String;        { Strong's: the number (G26) and the parts: any of pron, origin, usage, or none }
  end;

  { the Strong's action }
  TStrongsOpts = record
    Pron, Origin, Usage: Boolean;     { the pronunciation line, "from G25;", the KJV usage after the meaning }
  end;
  TStrongsEntry = record
    Key: String;                      { G26 }
    Dict: String;                     { the module's description }
    Head, Trans, Pron, Origin, Meaning, Usage: String;
  end;
  TStrongsPick = record
    Number: String;
    Opts: TStrongsOpts;
    Edit: Boolean;
  end;
  TStrongsPicker = function(var P: TStrongsPick): Boolean;     { False = cancelled }

{ ---- finding verses by their words ---- }
type
  THelpVerse = record B, C, V: Integer; end;
  THelpVerses = array of THelpVerse;

  THelpHit = record
    B, C, V: Integer;
    Ref, Txt: String;               { 'Matthew 5:3' and the verse }
    Popular: Boolean;               { one of the well known verses (data/popular-verses.txt) }
    Topic: Boolean;                 { one of the verses about the subject searched for }
    Bibles: String;                 { search of all Bibles: the module names (space separated) that have the words in this verse }
  end;
  THelpFind = record
    Hits: array of THelpHit;
    Truncated: Boolean;             { more than were listed }
    AnyWord: Boolean;               { no verse has all the words: these have some of them }
    TopicName: String;              { the words are a subject (Anxiety): the first verses are about it }
    Fuzzy: Boolean;                 { the phrase in quotes is not in any verse as typed: these have its words near each other }
    IsRef: Boolean;                 { the words were a place (John 3:16): its verses are listed }
    ViaFallback: Boolean;           { nothing in the module itself: the verses of the fallback Bible (the King James) }
    FallbackName: String;
    ModLabel: String;               { the module as the user knows it: NKJV }
    Suggestions: TSuggestions;      { "did you mean" }
    Err: String;
  end;

  { what the search window is given and returns }
  TFindPick = record
    Module, RefText, Query: String;
    Scope: Integer;                 { 0 the whole Bible, 1 Old Testament, 2 New Testament, 4 Law ... (mkbibsearch) }
    CaseSens, Whole, Starts, Inside, Popular, All: Boolean;      { Inside: the letters inside other words count; Whole: exactly the word; none: whole words and their forms. Popular: the well known verses first; All: look in every installed Bible }
    Opts: THelperOpts;
    Edit: Boolean;
  end;
  TFindPicker = function(const Mods: THelpMods; var P: TFindPick): Boolean;      { False = cancelled }

function DescribeJson: String;

function ModulePaths: TStringArray;
function ListModules: THelpMods;
function FindModule(const Mods: THelpMods; const Name: String): Integer;
function ModuleNotice(const Name: String; B: AbsBibPtr): String;       { one short line for mkwrite's status bar }
function ModuleTerms(B: AbsBibPtr): String;                            { the copyright / terms line, for the picker }
function ModuleAboutText(B: AbsBibPtr): String;                        { the whole About text, plain }

function MkbibleSetting(const Key, Def: String): String;               { a setting of mkbible, read only (dark mode ...) }

{ the plain text of a reference for the picker: Lbl is the label of all the ranges, Txt at most MaxVerses verses (with
  verse numbers when there are several); False with the reason in Err }
function Preview(const Mods: THelpMods; const ModName, RefText: String; MaxVerses: Integer;
  out Lbl, Txt, Err: String): Boolean;

function DefaultOpts: THelperOpts;
function LoadHelperSetting(const Key, Def: String): String;
procedure SaveHelperSetting(const Key, Value: String);

{ the verses of a module that have the words (the fallback Bible and spelling suggestions when it has none); False when
  the search cannot be done (R.Err says why) }
function FindVerses(const Mods: THelpMods; const ModName, Term: String; Scope: Integer; CaseSens, Whole, Starts, Popular: Boolean;
  Max: Integer; out R: THelpFind; All: Boolean = False; Inside: Boolean = False): Boolean;
{ the verses a reference such as "Matthew 5:3-6; Psalm 23:1" stands for (at most 300) }
function VersesOfRef(const Mods: THelpMods; const ModName, RefText: String; out V: THelpVerses): Boolean;
{ "Matthew 5:3-6; Psalm 23:1" from verses in Bible order (neighbours become a range) }
function RefTextOf(const V: THelpVerses): String;
{ the answer to "run search-verse" }
function RunFind(const Request: String; const Over: THelperOver; Picker: TFindPicker; out Answer: String): Integer;
{ "mkbiblehelper search": the hits as one JSON answer, for any program }
function SearchAnswer(const Term, ModName: String; const Over: THelperOver): String;

{ the answer to "run insert-verse"; the exit code of the program (0 even for a cancel) }
function RunInsert(const Request: String; const Over: THelperOver; Picker: TPicker; out Answer: String): Integer;

{ Strong's: the entry of a number like G26 or h1254 from the Greek / Hebrew dictionary mkbible uses (read only) }
function LookupStrongs(const Num: String; out E: TStrongsEntry; out Err: String): Boolean;
function StrongsOptsDefault: TStrongsOpts;
function StrongsOptsFromParts(const Parts: String; const Def: TStrongsOpts): TStrongsOpts;
function RunStrongs(const Request: String; const Over: THelperOver; Picker: TStrongsPicker; out Answer: String): Integer;
{ the text of the entry as it will be inserted, for the preview }
function StrongsPlain(const E: TStrongsEntry; const O: TStrongsOpts): String;

function ErrorAnswer(const Msg: String): String;
function CancelAnswer: String;

implementation

uses StrUtils, fpjson, jsonparser, MKBibMod, MKBibAny, MKBibDic, MKDicAny, mkbiblescan, mkbibtext, mkbibsearch, mkbibpopular;

{ ---------------------------------------------------------------- answers }

function JsonOf(O: TJSONData): String;
begin
  Result := O.AsJSON;
  O.Free;
end;

function ErrorAnswer(const Msg: String): String;
var O: TJSONObject;
begin
  O := TJSONObject.Create;
  O.Add('ok', False);
  O.Add('error', Msg);
  Result := JsonOf(O);
end;

function CancelAnswer: String;
var O: TJSONObject;
begin
  O := TJSONObject.Create;
  O.Add('ok', False);
  O.Add('cancelled', True);
  Result := JsonOf(O);
end;

function DescribeJson: String;
var O, A: TJSONObject; L: TJSONArray;
begin
  O := TJSONObject.Create;
  O.Add('protocol', 1);
  O.Add('name', HelperName);
  L := TJSONArray.Create;
  A := TJSONObject.Create;
  A.Add('id', ActionInsert);
  A.Add('label', 'Bible Verse...');
  A.Add('edit', True);
  L.Add(A);
  A := TJSONObject.Create;
  A.Add('id', ActionFind);
  A.Add('label', 'Find Bible Verse...');
  A.Add('edit', True);
  L.Add(A);
  A := TJSONObject.Create;
  A.Add('id', ActionStrongs);
  A.Add('label', 'Strong''s Definition...');
  A.Add('edit', True);
  L.Add(A);
  O.Add('actions', L);
  Result := JsonOf(O);
end;

{ ---------------------------------------------------------------- files: mkbible's (read only) and our own }

function HomeDir: String;
begin
{$IFDEF WINDOWS}
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('APPDATA'));
{$ELSE}
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME'));
{$ENDIF}
end;

function MkbibleConfig: String;
begin
{$IFDEF WINDOWS}
  Result := HomeDir + 'mkbible\mkbible.cfg';
{$ELSE}
  Result := HomeDir + '.config/mkbible/mkbible.cfg';
{$ENDIF}
end;

function HelperDir: String;
begin
{$IFDEF WINDOWS}
  Result := HomeDir + 'mkbiblehelper';
{$ELSE}
  Result := HomeDir + '.config/mkbiblehelper';
{$ENDIF}
end;

function HelperConfig: String;
begin
  Result := IncludeTrailingPathDelimiter(HelperDir) + 'mkbiblehelper.cfg';
end;

function KeyVal(const Line: String; out K, V: String): Boolean;
var P: Integer;
begin
  K := ''; V := '';
  P := Pos('=', Line);
  Result := (P > 0) and (Trim(Line)[1] <> '#');
  if not Result then Exit;
  K := Trim(Copy(Line, 1, P - 1));
  V := Trim(Copy(Line, P + 1, MaxInt));
end;

{ the values of every "Key = value" line of mkbible.cfg, in order; nothing is written, not even a missing folder }
function ReadList(const FileName, Key: String): TStringArray;
var L: TStringList; i: Integer; K, V: String;
begin
  SetLength(Result, 0);
  if not FileExists(FileName) then Exit;
  L := TStringList.Create;
  try
    try L.LoadFromFile(FileName); except Exit; end;
    for i := 0 to L.Count - 1 do
      if (Trim(L[i]) <> '') and KeyVal(L[i], K, V) and (LowerCase(K) = LowerCase(Key)) and (V <> '') then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := V;
      end;
  finally
    L.Free;
  end;
end;

function LoadHelperSetting(const Key, Def: String): String;
var A: TStringArray;
begin
  A := ReadList(HelperConfig, Key);
  if Length(A) > 0 then Result := A[High(A)] else Result := Def;
end;

procedure SaveHelperSetting(const Key, Value: String);
var L: TStringList; i: Integer; K, V: String; Done: Boolean;
begin
  L := TStringList.Create;
  try
    if FileExists(HelperConfig) then try L.LoadFromFile(HelperConfig); except end;
    Done := False;
    for i := 0 to L.Count - 1 do
      if (Trim(L[i]) <> '') and KeyVal(L[i], K, V) and (LowerCase(K) = LowerCase(Key)) then
      begin L[i] := Key + ' = ' + Value; Done := True; Break; end;
    if not Done then L.Add(Key + ' = ' + Value);
    if not DirectoryExists(HelperDir) then ForceDirectories(HelperDir);
    try L.SaveToFile(HelperConfig); except end;
  finally
    L.Free;
  end;
end;

function MkbibleSetting(const Key, Def: String): String;
var A: TStringArray;
begin
  A := ReadList(MkbibleConfig, Key);
  if Length(A) > 0 then Result := A[High(A)] else Result := Def;
end;

function Preview(const Mods: THelpMods; const ModName, RefText: String; MaxVerses: Integer;
  out Lbl, Txt, Err: String): Boolean;
var
  Mi, i, j: Integer;
  B: AbsBibPtr;
  Ranges: TRanges;
  Res: TRefResults;
  Trunc, Many: Boolean;
begin
  Result := False;
  Lbl := ''; Txt := ''; Err := '';
  Mi := FindModule(Mods, ModName);
  if Mi < 0 then begin Err := 'Choose a module.'; Exit; end;
  if Trim(RefText) = '' then begin Err := 'Type a reference, for example John 3:16 or Ps 23.'; Exit; end;
  B := NewBibObj(Mods[Mi].Spec);
  try
    if B^.OpenBible <> bibOk then begin Err := 'The module cannot be opened.'; Exit; end;
    try
      if not ParseRefs(B, RefText, 20, Ranges, Err) then Exit;
      for i := 0 to High(Ranges) do Ranges[i].Lbl := DisplayLabel(B, Ranges[i]);
      CollectVerses(B, Ranges, MaxVerses, Res, Trunc);
      Many := False;
      for i := 0 to High(Res) do
      begin
        if Lbl <> '' then Lbl := Lbl + '; ';
        Lbl := Lbl + Res[i].Lbl;
        if Txt <> '' then Txt := Txt + LineEnding + LineEnding;
        for j := 0 to High(Res[i].Verses) do
        begin
          if Length(Res[i].Verses) > 1 then Txt := Txt + IntToStr(Res[i].Verses[j].Verse) + ' ';
          Txt := Txt + PlainOf(Res[i].Verses[j].Runs) + LineEnding;
        end;
        if Length(Res[i].Verses) > 0 then Many := True;
      end;
      if Trunc then Txt := Txt + LineEnding + '... (more than ' + IntToStr(MaxVerses) + ' verses; the preview stops here)';
      if not Many then begin Err := 'No text found for ' + Lbl + ' in this module.'; Exit; end;
      Result := True;
    finally
      B^.CloseBible;
    end;
  finally
    FreeBibObj(B);
  end;
end;

function DefaultOpts: THelperOpts;
begin
  Result.Numbers := LoadHelperSetting('numbers', 'auto');
  Result.Layout := LoadHelperSetting('layout', 'one');
  Result.RefPos := LoadHelperSetting('refpos', 'after');
  if (Result.Numbers <> 'yes') and (Result.Numbers <> 'no') then Result.Numbers := 'auto';
  if Result.Layout <> 'verse' then Result.Layout := 'one';
  if Result.RefPos <> 'before' then Result.RefPos := 'after';
end;

{ ---------------------------------------------------------------- modules }

{ the module folders of mkbible; when it has none yet (never started), the places it would use }
function ModulePaths: TStringArray;
var N: Integer;
  procedure Add(const S: String);
  begin
    if DirectoryExists(S) then begin SetLength(Result, Length(Result) + 1); Result[High(Result)] := S; end;
  end;
begin
  Result := ReadList(MkbibleConfig, 'path');
  if Length(Result) > 0 then Exit;
  N := 0;
{$IFDEF WINDOWS}
  Add(HomeDir + 'Sword');
  Add(HomeDir + 'mkbible\modules');
{$ELSE}
  Add(HomeDir + '.sword');
  Add(HomeDir + '.local/share/mkbible/modules');
  Add('/usr/share/sword');
{$ENDIF}
  if N = 0 then ;
end;

function ModuleNameOf(const Spec: String): String;
begin
  Result := ExtractFileName(ExcludeTrailingPathDelimiter(Spec));
  if LowerCase(ExtractFileExt(Result)) = '.conf' then Result := ChangeFileExt(Result, '');
end;

function ListModules: THelpMods;
var
  Arr: TModEntries;
  Fav, Rec: TStringArray;
  Paths: TStringArray;
  Used: array of Boolean;
  Rest: TStringList;
  i, j: Integer;

  procedure Put(Idx: Integer);
  begin
    Used[Idx] := True;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].Spec := Arr[Idx].Spec;
    Result[High(Result)].Disp := Arr[Idx].Disp;
    Result[High(Result)].Name := ModuleNameOf(Arr[Idx].Spec);
  end;

begin
  SetLength(Result, 0);
  SetLength(Arr, 0);
  Paths := ModulePaths;
  for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
  SetLength(Used, Length(Arr));
  { the same order as mkbible's list: pinned, the last used, then by name }
  Fav := ReadList(MkbibleConfig, 'fav');
  Rec := ReadList(MkbibleConfig, 'recent');
  for j := 0 to High(Fav) do
    for i := 0 to High(Arr) do
      if (not Used[i]) and (Arr[i].Spec = Fav[j]) then begin Put(i); Break; end;
  for j := 0 to High(Rec) do
    for i := 0 to High(Arr) do
      if (not Used[i]) and (Arr[i].Spec = Rec[j]) then begin Put(i); Break; end;
  Rest := TStringList.Create;
  try
    Rest.Sorted := True;
    Rest.Duplicates := dupAccept;
    for i := 0 to High(Arr) do
      if not Used[i] then Rest.AddObject(LowerCase(Arr[i].Disp) + #1 + Format('%.6d', [i]), TObject(PtrInt(i)));
    for j := 0 to Rest.Count - 1 do Put(PtrInt(Rest.Objects[j]));
  finally
    Rest.Free;
  end;
end;

function FindModule(const Mods: THelpMods; const Name: String): Integer;
var i: Integer;
begin
  Result := -1;
  for i := 0 to High(Mods) do
    if LowerCase(Mods[i].Name) = LowerCase(Trim(Name)) then begin Result := i; Exit; end;
end;

function ModuleAboutText(B: AbsBibPtr): String;
begin
  Result := PlainAbout(B^.GetAbout);
end;

function ModuleTerms(B: AbsBibPtr): String;
begin
  Result := Trim(B^.GetCopyright);
  if Result = '' then Result := 'The module gives no copyright information.';
end;

function ModuleNotice(const Name: String; B: AbsBibPtr): String;
begin
  { one line for the status bar; the terms themselves are in the picker }
  if Pos('public domain', LowerCase(B^.GetCopyright)) > 0 then Result := Name + ': public domain.'
  else Result := Name + ': check the terms before you publish this text.';
end;

{ ---------------------------------------------------------------- the abbreviation shown after the reference }

function Abbrev(const Name: String): String;
var i: Integer; Letters: Boolean;
begin
  Result := LoadHelperSetting('abbr.' + LowerCase(Name), '');
  if Result <> '' then Exit;
  Letters := True;
  for i := 1 to Length(Name) do if not (Name[i] in ['A'..'Z', 'a'..'z']) then Letters := False;
  if Letters and (Length(Name) <= 6) then Result := UpperCase(Name) else Result := Name;
end;

{ ---------------------------------------------------------------- the stored source of an insertion }

function RangesToJson(const R: TRanges): TJSONArray;
var i: Integer; O: TJSONObject;
begin
  Result := TJSONArray.Create;
  for i := 0 to High(R) do
  begin
    O := TJSONObject.Create;
    O.Add('book', R[i].Book);
    O.Add('chapter', R[i].C1);
    O.Add('verse', R[i].V1);          { 0 = from the start of the chapter }
    O.Add('endChapter', R[i].C2);
    O.Add('endVerse', R[i].V2);       { 0 = to the end of the chapter }
    Result.Add(O);
  end;
end;

function RangesFromJson(A: TJSONArray; B: AbsBibPtr; out R: TRanges): Boolean;
var i: Integer; O: TJSONObject;
begin
  SetLength(R, 0);
  Result := False;
  if A = nil then Exit;
  for i := 0 to A.Count - 1 do
  begin
    if A[i].JSONType <> jtObject then Exit;
    O := TJSONObject(A[i]);
    SetLength(R, Length(R) + 1);
    R[High(R)].Book := O.Get('book', 0);
    R[High(R)].C1 := O.Get('chapter', 0);
    R[High(R)].V1 := O.Get('verse', 0);
    R[High(R)].C2 := O.Get('endChapter', R[High(R)].C1);
    R[High(R)].V2 := O.Get('endVerse', 0);
    if (R[High(R)].Book < 1) or (R[High(R)].Book > B^.GetBookCount) or (R[High(R)].C1 < 1) or
       (R[High(R)].C2 < R[High(R)].C1) or (R[High(R)].C2 > B^.GetChapterCount(R[High(R)].Book)) then Exit;
    R[High(R)].Lbl := DisplayLabel(B, R[High(R)]);
  end;
  Result := Length(R) > 0;
end;

{ ---------------------------------------------------------------- paragraphs }

function RunJson(const Txt, Style: String; Ital, Bold: Boolean): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('text', Txt);
  if Style <> '' then Result.Add('style', Style);
  if Ital then Result.Add('italic', True);
  if Bold then Result.Add('bold', True);
end;

{ the paragraphs of one range: a quote, with the reference as a run of its own at the end (or the start) }
procedure RangeParagraphs(const V: TVerses; const Lbl, Abbr: String; const O: THelperOpts; Paras: TJSONArray);
var
  List: TList;                     { the paragraphs (TJSONArray of runs) of this range }
  Cur: TJSONArray;
  LastRun: TJSONObject;
  LastI, LastB, Gap: Boolean;
  LastS: String;
  LastCh: Char;
  i, j, Shown: Integer;
  Num: Boolean;
  P: TJSONObject;
  Ar: TJSONArray;

  { text with its italics or bold: joins the run before when the look is the same; no blank at the start of a paragraph
    or after a blank }
  procedure Emit(const T: String; Ital, Bold: Boolean; const Sty: String = '');
  var X: String;
  begin
    X := T;
    if Cur = nil then begin Cur := TJSONArray.Create; LastRun := nil; LastCh := ' '; end;
    if LastCh = ' ' then X := TrimLeft(X);
    if X = '' then Exit;
    if (LastRun <> nil) and (LastI = Ital) and (LastB = Bold) and (LastS = Sty) then LastRun.Strings['text'] := LastRun.Strings['text'] + X
    else
    begin
      LastRun := RunJson(X, Sty, Ital, Bold);
      Cur.Add(LastRun);
      LastI := Ital; LastB := Bold; LastS := Sty;
    end;
    LastCh := X[Length(X)];
  end;

  procedure EndPara;
  begin
    if Cur = nil then Exit;
    if LastRun <> nil then LastRun.Strings['text'] := TrimRight(LastRun.Strings['text']);
    if Cur.Count = 0 then Cur.Free else List.Add(Cur);
    Cur := nil; LastRun := nil;
  end;

begin
  Shown := 0;
  for i := 0 to High(V) do if Length(V[i].Runs) > 0 then Inc(Shown);
  Num := (O.Numbers = 'yes') or ((O.Numbers = 'auto') and (Shown > 1));
  List := TList.Create;
  Cur := nil; LastRun := nil; LastCh := ' '; Gap := False;
  try
    for i := 0 to High(V) do
    begin
      if Length(V[i].Runs) = 0 then Continue;
      if (O.Layout = 'verse') then EndPara
      else if Cur <> nil then Emit(' ', False, False);
      if Num then
      begin
        { the number is a run of its own with the character style Verse Number, a plain blank after it }
        Emit(IntToStr(V[i].Verse), False, False, 'Verse Number');
        Emit(' ', False, False);
      end;
      for j := 0 to High(V[i].Runs) do
        case V[i].Runs[j].Kind of
          rkText:
            begin
              if Gap and (LastCh <> ' ') and (V[i].Runs[j].Txt <> '') and not (V[i].Runs[j].Txt[1] in [' ', ',', '.', ';', ':', '!', '?', ')', ']']) then
                Emit(' ', False, False);
              Gap := False;
              Emit(V[i].Runs[j].Txt, V[i].Runs[j].Ital, V[i].Runs[j].Bold);
            end;
          rkNote: Gap := True;                          { footnotes are left out; the words around must not run together }
          { the module's own paragraph marks (the pilcrow of NKJV, KJV ...) do not break the quote: a paragraph is the whole
            passage (layout one) or one verse (layout verse), and a verse number always stays with its text }
          rkPara: begin Emit(' ', False, False); Gap := False; end;
          rkLine: Emit(' ', False, False);              { a poetry line: a space, the protocol has no line break }
        end;
    end;
    EndPara;
    if List.Count = 0 then Exit;
    { the reference, a run of its own }
    if O.RefPos = 'before' then
    begin
      Ar := TJSONArray(List[0]);
      Ar.Insert(0, RunJson(' ', '', False, False));
      Ar.Insert(0, RunJson(Lbl + ' ' + Abbr, 'Bible Reference', False, False));
    end
    else
    begin
      Ar := TJSONArray(List[List.Count - 1]);
      Ar.Add(RunJson(' ', '', False, False));
      Ar.Add(RunJson(Lbl + ' ' + Abbr, 'Bible Reference', False, False));
    end;
    for i := 0 to List.Count - 1 do
    begin
      P := TJSONObject.Create;
      P.Add('style', 'Bible Quote');
      P.Add('runs', TJSONArray(List[i]));
      Paras.Add(P);
    end;
  finally
    List.Free;
  end;
end;

{ ---------------------------------------------------------------- the action }

function OptsToJson(const O: THelperOpts): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('numbers', O.Numbers);
  Result.Add('layout', O.Layout);
  Result.Add('refpos', O.RefPos);
end;

function RunInsert(const Request: String; const Over: THelperOver; Picker: TPicker; out Answer: String): Integer;
var
  Req, Data, Opt, Out: TJSONObject;
  Parsed: TJSONData;
  Pick: TPick;
  Mods: THelpMods;
  Mi: Integer;
  B: AbsBibPtr;
  Ranges: TRanges;
  Res: TRefResults;
  Trunc, FromData: Boolean;
  Err, Mode, Sel, RefLabels: String;
  Paras: TJSONArray;
  i, Total: Integer;
begin
  Result := 0;
  Parsed := nil;
  Req := nil;
  Data := nil;
  B := nil;
  try
    { the request }
    if Trim(Request) <> '' then
      try Parsed := GetJSON(Request); except Parsed := nil; end;
    if (Parsed <> nil) and (Parsed.JSONType = jtObject) then Req := TJSONObject(Parsed);
    Mode := 'new'; Sel := '';
    if Req <> nil then
    begin
      Mode := Req.Get('mode', 'new');
      Sel := Trim(Req.Get('selection', ''));
      if Req.Find('data') <> nil then if Req.Find('data').JSONType = jtObject then Data := TJSONObject(Req.Find('data'));
    end;
    Mods := ListModules;
    if Length(Mods) = 0 then
    begin
      Answer := ErrorAnswer('No Bible modules found. Open MKBible and use Settings, Download modules... first.');
      Exit;
    end;

    { what to start from: the stored choice when editing, else the selection, the last choice, the command line }
    Pick.Opts := DefaultOpts;
    Pick.Edit := (Mode = 'edit') and (Data <> nil);
    Pick.Module := LoadHelperSetting('module', '');
    Pick.RefText := Sel;
    FromData := False;
    if Pick.Edit then
    begin
      Pick.Module := Data.Get('module', Pick.Module);
      Pick.RefText := Data.Get('ref', Pick.RefText);
      Opt := nil;
      if (Data.Find('options') <> nil) and (Data.Find('options').JSONType = jtObject) then Opt := TJSONObject(Data.Find('options'));
      if Opt <> nil then
      begin
        Pick.Opts.Numbers := Opt.Get('numbers', Pick.Opts.Numbers);
        Pick.Opts.Layout := Opt.Get('layout', Pick.Opts.Layout);
        Pick.Opts.RefPos := Opt.Get('refpos', Pick.Opts.RefPos);
      end;
      FromData := Data.Find('ranges') <> nil;
    end;
    if Over.Module <> '' then Pick.Module := Over.Module;
    if Over.Ref <> '' then begin Pick.RefText := Over.Ref; FromData := False; end;
    if Over.Numbers <> '' then Pick.Opts.Numbers := Over.Numbers;
    if Over.Layout <> '' then Pick.Opts.Layout := Over.Layout;
    if Over.RefPos <> '' then Pick.Opts.RefPos := Over.RefPos;
    if (Over.Module <> '') and (FindModule(Mods, Over.Module) < 0) then
    begin
      Answer := ErrorAnswer('The module ' + Over.Module + ' is not installed on this computer.');
      Exit;
    end;
    if FindModule(Mods, Pick.Module) < 0 then
    begin
      if Pick.Edit and (Pick.Module <> '') and (not Assigned(Picker)) then
      begin
        Answer := ErrorAnswer('The module ' + Pick.Module + ' is not installed on this computer.');
        Exit;
      end;
      if Pick.Module = '' then Pick.Module := Mods[0].Name
      else if not Pick.Edit then Pick.Module := Mods[0].Name;
    end;

    { the choice }
    if Assigned(Picker) then
    begin
      if not Picker(Mods, Pick) then begin Answer := CancelAnswer; Exit; end;
      FromData := False;
    end
    else if (Pick.RefText = '') and not FromData then
    begin
      Answer := ErrorAnswer('No reference. Select one in the document first (for example Matthew 6:33).');
      Exit;
    end;

    Mi := FindModule(Mods, Pick.Module);
    if Mi < 0 then begin Answer := ErrorAnswer('The module ' + Pick.Module + ' is not installed on this computer.'); Exit; end;
    B := NewBibObj(Mods[Mi].Spec);
    if B^.OpenBible <> bibOk then
    begin
      FreeBibObj(B);
      B := nil;
      Answer := ErrorAnswer('The module ' + Pick.Module + ' cannot be opened.');
      Exit;
    end;
    if FromData then
    begin
      if not RangesFromJson(TJSONArray(Data.Find('ranges')), B, Ranges) then
      begin Answer := ErrorAnswer('The stored reference cannot be read in ' + Pick.Module + '.'); Exit; end;
    end
    else if not ParseRefs(B, Pick.RefText, 20, Ranges, Err) then
    begin
      Answer := ErrorAnswer(Err);
      Exit;
    end;
    for i := 0 to High(Ranges) do Ranges[i].Lbl := DisplayLabel(B, Ranges[i]);
    CollectVerses(B, Ranges, 300, Res, Trunc);
    Total := 0;
    for i := 0 to High(Res) do Total := Total + Length(Res[i].Verses);
    if Total = 0 then
    begin
      Answer := ErrorAnswer('No text found for ' + Ranges[0].Lbl + ' in ' + Pick.Module + '.');
      Exit;
    end;
    if Trunc then
    begin
      Answer := ErrorAnswer('That is too much text (more than 300 verses). Choose a shorter passage.');
      Exit;
    end;

    { the answer }
    Paras := TJSONArray.Create;
    RefLabels := '';
    for i := 0 to High(Res) do
    begin
      RangeParagraphs(Res[i].Verses, Res[i].Lbl, Abbrev(Mods[Mi].Name), Pick.Opts, Paras);
      if RefLabels <> '' then RefLabels := RefLabels + '; ';
      RefLabels := RefLabels + Res[i].Lbl;
    end;
    Out := TJSONObject.Create;
    Out.Add('ok', True);
    Out.Add('notice', ModuleNotice(Abbrev(Mods[Mi].Name), B));
    Data := TJSONObject.Create;
    Data.Add('v', 1);
    Data.Add('module', Mods[Mi].Name);
    Data.Add('ref', RefLabels);
    Data.Add('ranges', RangesToJson(Ranges));
    Data.Add('options', OptsToJson(Pick.Opts));
    Out.Add('data', Data);
    Out.Add('paragraphs', Paras);
    Answer := Out.AsJSON;
    Out.Free;
    Data := nil;
    if Assigned(Picker) then
    begin
      SaveHelperSetting('module', Mods[Mi].Name);
      SaveHelperSetting('numbers', Pick.Opts.Numbers);
      SaveHelperSetting('layout', Pick.Opts.Layout);
      SaveHelperSetting('refpos', Pick.Opts.RefPos);
    end;
  finally
    if B <> nil then begin B^.CloseBible; FreeBibObj(B); end;
    Parsed.Free;
  end;
end;

{ ---------------------------------------------------------------- finding verses }

var
  VocabOwner: String = '';
  VocabWords: TVocab = nil;

{ the words of a module, collected the first time (for "did you mean") and kept while the same module is searched }
function VocabOf(const ModName: String; B: AbsBibPtr): TVocab;
var Bk, C, V: Integer;
begin
  if (VocabWords <> nil) and (VocabOwner = ModName) then Exit(VocabWords);
  FreeAndNil(VocabWords);
  VocabWords := TVocab.Create;
  VocabOwner := ModName;
  for Bk := 1 to B^.GetBookCount do
    for C := 1 to B^.GetChapterCount(Bk) do
      for V := 1 to B^.GetVerseCount(Bk, C) do
        if B^.SetRef(Bk, C, V) then VocabWords.AddText(B^.GetVerseText);
  Result := VocabWords;
end;

{ the words in every installed Bible: the verses once each (text of module Mi), the module names that have them, those found in
  most Bibles first (the well known verses first inside that when Popular) }
procedure SearchAllBibles(const Mods: THelpMods; Mi: Integer; B: AbsBibPtr; const Term: String; const O: TSearchOpts; Popular: Boolean;
  Max: Integer; var R: THelpFind);
var
  Keys: TStringList;
  Seen: TStringList;
  Via: AbsBibPtr;
  SR: TSearchResult;
  TH: array of THelpHit;
  L: TSearchHits;
  i, j, k, Cnt, MaxCnt, Idx, NMods, Mx: Integer;
  Key, Nm: String;
begin
  Keys := TStringList.Create;
  Seen := TStringList.Create;
  Keys.Sorted := True; Keys.Duplicates := dupIgnore;
  try
    NMods := 0;
    SetLength(TH, 0);
    for i := 0 to High(Mods) do
    begin
      Nm := UpperCase(Mods[i].Name);
      if Seen.IndexOf(Nm) >= 0 then Continue;
      Seen.Add(Nm);
      if i = Mi then Via := B else Via := NewBibObj(Mods[i].Spec);
      try
        if i <> Mi then if Via^.OpenBible <> bibOk then Continue;
        try
          if Via^.IsCommentary or (Via^.GetBookCount < 39) then Continue;
          Inc(NMods);
          SearchBibleVia(B, Via, Term, O, SR);
          for j := 0 to High(SR.Hits) do
          begin
            Key := Format('%.3d%.3d%.3d', [SR.Hits[j].B, SR.Hits[j].C, SR.Hits[j].V]);
            if Keys.Find(Key, Idx) then
              TH[PtrInt(Keys.Objects[Idx])].Bibles := TH[PtrInt(Keys.Objects[Idx])].Bibles + ' ' + Nm
            else
            begin
              SetLength(TH, Length(TH) + 1);
              TH[High(TH)].B := SR.Hits[j].B; TH[High(TH)].C := SR.Hits[j].C; TH[High(TH)].V := SR.Hits[j].V;
              TH[High(TH)].Txt := SR.Hits[j].Txt; TH[High(TH)].Bibles := Nm;
              Keys.AddObject(Key, TObject(PtrInt(High(TH))));
            end;
          end;
        finally
          if i <> Mi then Via^.CloseBible;
        end;
      finally
        if i <> Mi then FreeBibObj(Via);
      end;
    end;
    if (NMods < 2) or (Length(TH) = 0) then Exit;
    MaxCnt := 0;
    for i := 0 to High(TH) do
    begin
      Cnt := 1;
      for j := 1 to Length(TH[i].Bibles) do if TH[i].Bibles[j] = ' ' then Inc(Cnt);
      if Cnt > MaxCnt then MaxCnt := Cnt;
    end;
    SetLength(R.Hits, 0);
    Mx := Max;
    for k := MaxCnt downto 1 do
    begin
      SetLength(L, 0);
      for i := 0 to High(TH) do
      begin
        Cnt := 1;
        for j := 1 to Length(TH[i].Bibles) do if TH[i].Bibles[j] = ' ' then Inc(Cnt);
        if Cnt <> k then Continue;
        SetLength(L, Length(L) + 1);
        L[High(L)].B := TH[i].B; L[High(L)].C := TH[i].C; L[High(L)].V := TH[i].V; L[High(L)].Txt := '';
      end;
      if Popular and (Length(L) > 1) then RankHits(L);
      for i := 0 to High(L) do
        if Keys.Find(Format('%.3d%.3d%.3d', [L[i].B, L[i].C, L[i].V]), Idx) then
        begin
          if Length(R.Hits) >= Mx then begin R.Truncated := True; Break; end;
          SetLength(R.Hits, Length(R.Hits) + 1);
          R.Hits[High(R.Hits)] := TH[PtrInt(Keys.Objects[Idx])];
        end;
      if Length(R.Hits) >= Mx then Break;
    end;
    for i := 0 to High(R.Hits) do
    begin
      R.Hits[i].Popular := PopularRank(R.Hits[i].B, R.Hits[i].C, R.Hits[i].V) > 0;
      R.Hits[i].Ref := DisplayBookName(R.Hits[i].B) + ' ' + IntToStr(R.Hits[i].C) + ':' + IntToStr(R.Hits[i].V);
    end;
  finally
    Keys.Free;
    Seen.Free;
  end;
end;

function FindVerses(const Mods: THelpMods; const ModName, Term: String; Scope: Integer; CaseSens, Whole, Starts, Popular: Boolean;
  Max: Integer; out R: THelpFind; All: Boolean = False; Inside: Boolean = False): Boolean;
var
  Mi, Fi, i, N: Integer;
  B, Via: AbsBibPtr;
  O: TSearchOpts;
  SR, SV: TSearchResult;
  FbName: String;
  RefRec: BibRef;
  TopHits: TSearchHits;
  Dup: Boolean;
  Fi2: Integer;
  Ranges: TRanges;
  Res: TRefResults;
  Trunc: Boolean;
begin
  Result := False;
  SetLength(R.Hits, 0);
  SetLength(R.Suggestions, 0);
  R.Truncated := False; R.AnyWord := False; R.ViaFallback := False; R.IsRef := False; R.Fuzzy := False; R.TopicName := ''; R.FallbackName := ''; R.Err := ''; R.ModLabel := ModName;
  Mi := FindModule(Mods, ModName);
  if Mi < 0 then begin R.Err := 'Choose a module.'; Exit; end;
  R.ModLabel := Abbrev(Mods[Mi].Name);
  if Trim(Term) = '' then begin R.Err := 'Type some words to look for.'; Exit; end;
  B := NewBibObj(Mods[Mi].Spec);
  try
    if B^.OpenBible <> bibOk then begin R.Err := 'The module cannot be opened.'; Exit; end;
    try
      if ReferenceTerm(B, Term, RefRec) and not StrongsTerm(Term, FbName) then
      begin
        { a place, not words }
        if ParseRefs(B, Term, 10, Ranges, FbName) then
        begin
          CollectVerses(B, Ranges, Max, Res, Trunc);
          for i := 0 to High(Res) do
            for Fi := 0 to High(Res[i].Verses) do
            begin
              if not B^.SetRef(Ranges[i].Book, Res[i].Verses[Fi].Chapter, Res[i].Verses[Fi].Verse) then Continue;
              SetLength(R.Hits, Length(R.Hits) + 1);
              N := High(R.Hits);
              R.Hits[N].B := Ranges[i].Book; R.Hits[N].C := Res[i].Verses[Fi].Chapter; R.Hits[N].V := Res[i].Verses[Fi].Verse;
              R.Hits[N].Txt := Trim(B^.GetVerseText);
              R.Hits[N].Ref := DisplayBookName(R.Hits[N].B) + ' ' + IntToStr(R.Hits[N].C) + ':' + IntToStr(R.Hits[N].V);
            end;
          R.Truncated := Trunc;
          R.IsRef := Length(R.Hits) > 0;
          if R.IsRef then begin Result := True; Exit; end;
        end;
      end;
      O := DefaultSearchOpts;
      O.Scope := Scope; O.CaseSens := CaseSens; O.Whole := Whole; O.Starts := Starts; O.Inside := Inside; O.Popular := Popular; O.Topics := True;
      O.Max := Max;
      if All and not StrongsTerm(Term, FbName) then
      begin
        O.Topics := False; O.Max := 3000; O.Popular := False;
        SearchAllBibles(Mods, Mi, B, Term, O, Popular, Max, R);
        if Length(R.Hits) > 0 then begin Result := True; Exit; end;
        O.Topics := True; O.Max := Max; O.Popular := Popular;
      end;
      SearchBible(B, Term, O, SR);
      if SR.Err <> '' then begin R.Err := SR.Err; Exit; end;
      if (Length(SR.Hits) - SR.TopicCount = 0) or SR.AnyWord then
      begin
        { the words people think in: the King James, or the Bible chosen in mkbible's Settings }
        FbName := LowerCase(Trim(MkbibleSetting('search.fallback', 'kjv')));
        Fi := -1;
        if FbName <> 'none' then
          for i := 0 to High(Mods) do if LowerCase(Mods[i].Name) = FbName then Fi := i;
        if (Fi >= 0) and (Fi <> Mi) then
        begin
          Via := NewBibObj(Mods[Fi].Spec);
          try
            if Via^.OpenBible = bibOk then
            begin
              try
                SearchBibleVia(B, Via, Term, O, SV);
                if Length(SV.Hits) > 0 then
                begin
                  { the verses about a subject stay first, the fallback's verses come after them }
                  if SR.TopicCount > 0 then
                  begin
                    SetLength(TopHits, SR.TopicCount);
                    for N := 0 to SR.TopicCount - 1 do TopHits[N] := SR.Hits[N];
                    for N := 0 to High(SV.Hits) do
                    begin
                      Dup := False;
                      for Fi2 := 0 to High(TopHits) do
                        if (TopHits[Fi2].B = SV.Hits[N].B) and (TopHits[Fi2].C = SV.Hits[N].C) and (TopHits[Fi2].V = SV.Hits[N].V) then Dup := True;
                      if not Dup then begin SetLength(TopHits, Length(TopHits) + 1); TopHits[High(TopHits)] := SV.Hits[N]; end;
                    end;
                    SV.Hits := TopHits;
                    SV.TopicName := SR.TopicName; SV.TopicCount := SR.TopicCount;
                  end;
                  SR := SV;
                  R.ViaFallback := True;
                  R.FallbackName := Abbrev(Mods[Fi].Name);
                end;
              finally
                Via^.CloseBible;
              end;
            end;
          finally
            FreeBibObj(Via);
          end;
        end;
        if (not R.ViaFallback) and (not O.Regex) and (SR.TopicCount = 0) then
          VocabOf(Mods[Mi].Name, B).Suggest(Term, R.Suggestions);
      end;
      R.Truncated := SR.Truncated;
      R.AnyWord := SR.AnyWord;
      R.TopicName := SR.TopicName;
      R.Fuzzy := SR.Fuzzy;
      SetLength(R.Hits, Length(SR.Hits));
      for i := 0 to High(SR.Hits) do
      begin
        R.Hits[i].B := SR.Hits[i].B; R.Hits[i].C := SR.Hits[i].C; R.Hits[i].V := SR.Hits[i].V;
        R.Hits[i].Txt := SR.Hits[i].Txt;
        R.Hits[i].Topic := i < SR.TopicCount;
        R.Hits[i].Popular := PopularRank(SR.Hits[i].B, SR.Hits[i].C, SR.Hits[i].V) > 0;
        R.Hits[i].Ref := DisplayBookName(SR.Hits[i].B) + ' ' + IntToStr(SR.Hits[i].C) + ':' + IntToStr(SR.Hits[i].V);
      end;
      Result := True;
    finally
      B^.CloseBible;
    end;
  finally
    FreeBibObj(B);
  end;
end;

function VersesOfRef(const Mods: THelpMods; const ModName, RefText: String; out V: THelpVerses): Boolean;
var
  Mi, i, j: Integer;
  B: AbsBibPtr;
  Ranges: TRanges;
  Res: TRefResults;
  Trunc: Boolean;
  Err: String;
begin
  Result := False;
  SetLength(V, 0);
  Mi := FindModule(Mods, ModName);
  if (Mi < 0) or (Trim(RefText) = '') then Exit;
  B := NewBibObj(Mods[Mi].Spec);
  try
    if B^.OpenBible <> bibOk then Exit;
    try
      if not ParseRefs(B, RefText, 20, Ranges, Err) then Exit;
      CollectVerses(B, Ranges, 300, Res, Trunc);
      for i := 0 to High(Res) do
        for j := 0 to High(Res[i].Verses) do
        begin
          SetLength(V, Length(V) + 1);
          V[High(V)].B := Ranges[i].Book; V[High(V)].C := Res[i].Verses[j].Chapter; V[High(V)].V := Res[i].Verses[j].Verse;
        end;
      Result := Length(V) > 0;
    finally
      B^.CloseBible;
    end;
  finally
    FreeBibObj(B);
  end;
end;

function RefTextOf(const V: THelpVerses): String;
var
  i, First: Integer;

  procedure Flush(From, Upto: Integer);
  var S: String;
  begin
    S := DisplayBookName(V[From].B) + ' ' + IntToStr(V[From].C) + ':' + IntToStr(V[From].V);
    if Upto > From then S := S + '-' + IntToStr(V[Upto].V);
    if Result <> '' then Result := Result + '; ';
    Result := Result + S;
  end;

begin
  Result := '';
  First := 0;
  for i := 1 to Length(V) do
    if (i = Length(V)) or (V[i].B <> V[i - 1].B) or (V[i].C <> V[i - 1].C) or (V[i].V <> V[i - 1].V + 1) then
    begin
      Flush(First, i - 1);
      First := i;
    end;
end;

function ScopeNumber(const S: String): Integer;
begin
  Result := ScopeFromWord(LowerCase(S));
  if (Result = 3) or (Result = 10) then Result := 0;    { "this book" and "this chapter" have no meaning outside a reader }
end;

function RunFind(const Request: String; const Over: THelperOver; Picker: TFindPicker; out Answer: String): Integer;
var
  Req, Data, Opt, Srch, Out, Dt, S2: TJSONObject;
  Parsed, Ans: TJSONData;
  Pick: TFindPick;
  Mods: THelpMods;
  Mi, i, N: Integer;
  R: THelpFind;
  Ov: THelperOver;
  Mode, Sel, Err, Tok, Lst: String;
  Chosen: THelpVerses;
  Idx: TStringList;
begin
  Result := 0;
  Parsed := nil; Req := nil; Data := nil; Ans := nil;
  try
    if Trim(Request) <> '' then
      try Parsed := GetJSON(Request); except Parsed := nil; end;
    if (Parsed <> nil) and (Parsed.JSONType = jtObject) then Req := TJSONObject(Parsed);
    Mode := 'new'; Sel := '';
    if Req <> nil then
    begin
      Mode := Req.Get('mode', 'new');
      Sel := Trim(Req.Get('selection', ''));
      if Req.Find('data') <> nil then if Req.Find('data').JSONType = jtObject then Data := TJSONObject(Req.Find('data'));
    end;
    Mods := ListModules;
    if Length(Mods) = 0 then
    begin
      Answer := ErrorAnswer('No Bible modules found. Open MKBible and use Settings, Download modules... first.');
      Exit;
    end;

    { what to start from: the stored choice when editing, else the selection and the last search }
    Pick.Opts := DefaultOpts;
    Pick.Edit := (Mode = 'edit') and (Data <> nil);
    Pick.Module := LoadHelperSetting('module', '');
    Pick.Query := Sel;
    Pick.RefText := '';
    Pick.Scope := ScopeNumber(LoadHelperSetting('find.scope', 'all'));
    Pick.CaseSens := LoadHelperSetting('find.case', 'no') = 'yes';
    Pick.Whole := LoadHelperSetting('find.words', 'no') = 'yes';
    Pick.Starts := LoadHelperSetting('find.starts', 'no') = 'yes';
    Pick.Inside := LoadHelperSetting('find.inside', 'no') = 'yes';
    Pick.Popular := LoadHelperSetting('find.popular', 'yes') = 'yes';
    Pick.All := LoadHelperSetting('find.all', 'no') = 'yes';
    if Pick.Edit then
    begin
      Pick.Module := Data.Get('module', Pick.Module);
      Pick.RefText := Data.Get('ref', '');
      if (Data.Find('options') <> nil) and (Data.Find('options').JSONType = jtObject) then
      begin
        Opt := TJSONObject(Data.Find('options'));
        Pick.Opts.Numbers := Opt.Get('numbers', Pick.Opts.Numbers);
        Pick.Opts.Layout := Opt.Get('layout', Pick.Opts.Layout);
        Pick.Opts.RefPos := Opt.Get('refpos', Pick.Opts.RefPos);
      end;
      if (Data.Find('search') <> nil) and (Data.Find('search').JSONType = jtObject) then
      begin
        Srch := TJSONObject(Data.Find('search'));
        Pick.Query := Srch.Get('query', '');
        Pick.Scope := Srch.Get('scope', 0);
        Pick.CaseSens := Srch.Get('case', False);
        Pick.Whole := Srch.Get('words', False);
        Pick.Starts := Srch.Get('starts', False);
        Pick.Inside := Srch.Get('inside', False);
        Pick.Popular := Srch.Get('popular', True);
        Pick.All := Srch.Get('all', False);
      end;
    end;
    if Over.Module <> '' then Pick.Module := Over.Module;
    if Over.Query <> '' then Pick.Query := Over.Query;
    if Over.Scope <> '' then Pick.Scope := ScopeNumber(Over.Scope);
    if Over.Starts then Pick.Starts := True;
    if Over.Inside then Pick.Inside := True;
    if Over.BibleOrder then Pick.Popular := False;
    if Over.All then Pick.All := True;
    if Over.Words then Pick.Whole := True;
    if Over.CaseOn then Pick.CaseSens := True;
    if Over.Numbers <> '' then Pick.Opts.Numbers := Over.Numbers;
    if Over.Layout <> '' then Pick.Opts.Layout := Over.Layout;
    if Over.RefPos <> '' then Pick.Opts.RefPos := Over.RefPos;
    if (Over.Module <> '') and (FindModule(Mods, Over.Module) < 0) then
    begin
      Answer := ErrorAnswer('The module ' + Over.Module + ' is not installed on this computer.');
      Exit;
    end;
    if FindModule(Mods, Pick.Module) < 0 then
    begin
      if Pick.Edit and (Pick.Module <> '') and (not Assigned(Picker)) then
      begin
        Answer := ErrorAnswer('The module ' + Pick.Module + ' is not installed on this computer.');
        Exit;
      end;
      Pick.Module := Mods[0].Name;
    end;

    { the choice }
    if Assigned(Picker) then
    begin
      if not Picker(Mods, Pick) then begin Answer := CancelAnswer; Exit; end;
    end
    else if Pick.Edit and (Over.Query = '') then
      { a script that changes a stored search: the stored verses stay }
    else
    begin
      if Trim(Pick.Query) = '' then
      begin
        Answer := ErrorAnswer('No words to look for. Select some words in the document first (for example charity).');
        Exit;
      end;
      if not FindVerses(Mods, Pick.Module, Pick.Query, Pick.Scope, Pick.CaseSens, Pick.Whole, Pick.Starts, Pick.Popular, MaxFindHits, R, Pick.All, Pick.Inside) then
      begin
        Answer := ErrorAnswer(R.Err);
        Exit;
      end;
      if Length(R.Hits) = 0 then
      begin
        Answer := ErrorAnswer('No verse has these words.');
        Exit;
      end;
      { which of the hits (the numbers in the order of the list, or all) }
      Lst := LowerCase(Trim(Over.Pick));
      if Lst = '' then Lst := '1';
      Idx := TStringList.Create;
      try
        if Lst = 'all' then
          for i := 1 to Length(R.Hits) do Idx.Add(IntToStr(i))
        else
        begin
          Idx.Delimiter := ','; Idx.StrictDelimiter := True; Idx.DelimitedText := Lst;
        end;
        N := 0;
        SetLength(Chosen, 0);
        for i := 0 to Idx.Count - 1 do
        begin
          Tok := Trim(Idx[i]);
          if (StrToIntDef(Tok, 0) < 1) or (StrToIntDef(Tok, 0) > Length(R.Hits)) then
          begin
            Answer := ErrorAnswer('There is no hit number ' + Tok + ' (the search found ' + IntToStr(Length(R.Hits)) + ').');
            Exit;
          end;
          SetLength(Chosen, N + 1);
          Chosen[N].B := R.Hits[StrToInt(Tok) - 1].B; Chosen[N].C := R.Hits[StrToInt(Tok) - 1].C; Chosen[N].V := R.Hits[StrToInt(Tok) - 1].V;
          Inc(N);
        end;
      finally
        Idx.Free;
      end;
      Pick.RefText := RefTextOf(Chosen);
    end;

    { the insert action does the rest: the quote of the chosen verses }
    Ov := Over;
    Ov.Module := Pick.Module;
    Ov.Ref := Pick.RefText;
    Ov.Numbers := Pick.Opts.Numbers;
    Ov.Layout := Pick.Opts.Layout;
    Ov.RefPos := Pick.Opts.RefPos;
    Result := RunInsert('{"mode":"new"}', Ov, nil, Answer);
    Ans := GetJSON(Answer);
    if (Ans.JSONType = jtObject) and TJSONObject(Ans).Get('ok', False) then
    begin
      { what was searched for, so that Change starts from it }
      Out := TJSONObject(Ans);
      Dt := TJSONObject(Out.Find('data'));
      S2 := TJSONObject.Create;
      S2.Add('query', Pick.Query);
      S2.Add('scope', Pick.Scope);
      S2.Add('starts', Pick.Starts);
      S2.Add('inside', Pick.Inside);
      S2.Add('popular', Pick.Popular);
      S2.Add('all', Pick.All);
      S2.Add('words', Pick.Whole);
      S2.Add('case', Pick.CaseSens);
      Dt.Add('search', S2);
      Answer := Out.AsJSON;
      if Assigned(Picker) then
      begin
        SaveHelperSetting('module', Pick.Module);
        SaveHelperSetting('numbers', Pick.Opts.Numbers);
        SaveHelperSetting('layout', Pick.Opts.Layout);
        SaveHelperSetting('refpos', Pick.Opts.RefPos);
        SaveHelperSetting('find.scope', ScopeWords[Pick.Scope]);
        SaveHelperSetting('find.case', IfThen(Pick.CaseSens, 'yes', 'no'));
        SaveHelperSetting('find.words', IfThen(Pick.Whole, 'yes', 'no'));
        SaveHelperSetting('find.starts', IfThen(Pick.Starts, 'yes', 'no'));
        SaveHelperSetting('find.inside', IfThen(Pick.Inside, 'yes', 'no'));
        SaveHelperSetting('find.popular', IfThen(Pick.Popular, 'yes', 'no'));
        SaveHelperSetting('find.all', IfThen(Pick.All, 'yes', 'no'));
      end;
    end;
  finally
    Ans.Free;
    Parsed.Free;
  end;
end;

function SearchAnswer(const Term, ModName: String; const Over: THelperOver): String;
var
  Mods: THelpMods;
  R: THelpFind;
  O, H: TJSONObject;
  L, BA: TJSONArray;
  Name: String;
  i, j, Max: Integer;
begin
  Mods := ListModules;
  Name := ModName;
  if Name = '' then Name := LoadHelperSetting('module', '');
  if (Length(Mods) > 0) and (FindModule(Mods, Name) < 0) then
  begin
    if ModName <> '' then begin Result := ErrorAnswer('The module ' + ModName + ' is not installed on this computer.'); Exit; end;
    Name := Mods[0].Name;
  end;
  Max := Over.Max;
  if Max < 1 then Max := MaxFindHits;
  if Max > 300 then Max := 300;
  if not FindVerses(Mods, Name, Term, ScopeNumber(Over.Scope), Over.CaseOn, Over.Words, Over.Starts, not Over.BibleOrder, Max, R, Over.All, Over.Inside) then
  begin
    Result := ErrorAnswer(R.Err);
    Exit;
  end;
  O := TJSONObject.Create;
  O.Add('ok', True);
  O.Add('module', Name);
  O.Add('query', Term);
  O.Add('count', Length(R.Hits));
  O.Add('truncated', R.Truncated);
  O.Add('anyWord', R.AnyWord);
  O.Add('fuzzy', R.Fuzzy);
  if R.TopicName <> '' then O.Add('topic', R.TopicName) else O.Add('topic', TJSONNull.Create);
  if R.ViaFallback then O.Add('fallback', R.FallbackName) else O.Add('fallback', TJSONNull.Create);
  L := TJSONArray.Create;
  for i := 0 to High(R.Suggestions) do L.Add(R.Suggestions[i]);
  O.Add('suggestions', L);
  L := TJSONArray.Create;
  for i := 0 to High(R.Hits) do
  begin
    H := TJSONObject.Create;
    H.Add('ref', R.Hits[i].Ref);
    H.Add('book', R.Hits[i].B);
    H.Add('chapter', R.Hits[i].C);
    H.Add('verse', R.Hits[i].V);
    H.Add('text', R.Hits[i].Txt);
    H.Add('popular', R.Hits[i].Popular);
    BA := TJSONArray.Create;
    for j := 1 to WordCount(R.Hits[i].Bibles, [' ']) do BA.Add(ExtractWord(j, R.Hits[i].Bibles, [' ']));
    H.Add('bibles', BA);
    H.Add('topic', R.Hits[i].Topic);
    L.Add(H);
  end;
  O.Add('hits', L);
  Result := JsonOf(O);
end;

{ ---------------------------------------------------------------- Strong's }

{ the text between <Tag ...> and </Tag> of the first such element (with an attribute test "type=Want" when Want <> ''); '' if none }
function TagText(const Raw, Tag, Want: String; Typed: Boolean): String;
var
  Low, Open: String;
  P, Q, E: Integer;
  Head: String;
begin
  Result := '';
  Low := LowerCase(Raw);
  Open := '<' + LowerCase(Tag);
  P := 1;
  while True do
  begin
    P := PosEx(Open, Low, P);
    if P = 0 then Exit;
    Q := PosEx('>', Low, P);
    if Q = 0 then Exit;
    Head := Copy(Low, P, Q - P);
    if (Length(Head) > Length(Open)) and not (Head[Length(Open) + 1] in [' ', '>', '/']) then begin P := Q; Continue; end;
    if Typed = (Pos('type="' + Want + '"', Head) > 0) then
    begin
      E := PosEx('</' + LowerCase(Tag) + '>', Low, Q);
      if E = 0 then Exit;
      Result := Copy(Raw, Q + 1, E - Q - 1);
      Exit;
    end;
    P := Q;
  end;
end;

{ markup removed, breaks and runs of blanks become one blank }
function Flat(const S: String): String;
var
  i: Integer;
  T: String;
  InTag: Boolean;
begin
  T := StringReplace(S, '<lb/>', ' ', [rfReplaceAll, rfIgnoreCase]);
  T := StringReplace(T, '<br/>', ' ', [rfReplaceAll, rfIgnoreCase]);
  Result := '';
  InTag := False;
  for i := 1 to Length(T) do
    if T[i] = '<' then InTag := True
    else if T[i] = '>' then InTag := False
    else if not InTag then Result := Result + T[i];
  Result := StringReplace(Result, #13, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #9, ' ', [rfReplaceAll]);
  while Pos('  ', Result) > 0 do Result := StringReplace(Result, '  ', ' ', [rfReplaceAll]);
  Result := Trim(Result);
end;

function StrongsOptsDefault: TStrongsOpts;
begin
  Result.Pron := LoadHelperSetting('strongs.pron', 'yes') <> 'no';
  Result.Origin := LoadHelperSetting('strongs.origin', 'yes') <> 'no';
  Result.Usage := LoadHelperSetting('strongs.usage', 'yes') <> 'no';
end;

function StrongsOptsFromParts(const Parts: String; const Def: TStrongsOpts): TStrongsOpts;
var P: String;
begin
  Result := Def;
  if Parts = '' then Exit;
  P := ',' + LowerCase(StringReplace(Parts, ' ', '', [rfReplaceAll])) + ',';
  Result.Pron := Pos(',pron,', P) > 0;
  Result.Origin := Pos(',origin,', P) > 0;
  Result.Usage := Pos(',usage,', P) > 0;
end;

{ G26, g0026, H1254 -> G26, H1254; '' when it is not a Strong's number }
function NormalizeNumber(const S: String): String;
var T: String; i, N: Integer;
begin
  Result := '';
  T := Trim(S);
  if (Length(T) < 2) or not (UpCase(T[1]) in ['G', 'H']) then Exit;
  for i := 2 to Length(T) do if not (T[i] in ['0'..'9']) then Exit;
  N := StrToIntDef(Copy(T, 2, MaxInt), 0);
  if N < 1 then Exit;
  Result := UpCase(T[1]) + IntToStr(N);
end;

function StrongsDictSpec(Greek: Boolean): String;
var Key, Feat: String;
begin
  if Greek then begin Key := 'gui.strongs.greek'; Feat := 'GreekDef'; end
  else begin Key := 'gui.strongs.hebrew'; Feat := 'HebrewDef'; end;
  Result := MkbibleSetting(Key, '');
  if (Result = '') or not FileExists(Result) then Result := FindDictByFeature(ModulePaths, Feat);
end;

function LookupStrongs(const Num: String; out E: TStrongsEntry; out Err: String): Boolean;
var
  Key, Spec, Raw, Def, Orig, Mean: String;
  D: AbsDictPtr;
  Idx, P: Integer;
begin
  Result := False;
  Err := '';
  Finalize(E);
  FillChar(E, SizeOf(E), 0);
  Key := NormalizeNumber(Num);
  if Key = '' then begin Err := 'Type a Strong''s number: G26 for Greek or H1254 for Hebrew.'; Exit; end;
  Spec := StrongsDictSpec(Key[1] = 'G');
  if Spec = '' then
  begin
    if Key[1] = 'G' then Err := 'No Strong''s Greek dictionary found.' else Err := 'No Strong''s Hebrew dictionary found.';
    Err := Err + ' Add the folder with the Sword StrongsGreek / StrongsHebrew modules in MKBible (Settings, Module folders).';
    Exit;
  end;
  D := NewDictObj(Spec);
  try
    if D^.OpenBible <> bibOk then begin Err := 'The Strong''s dictionary cannot be opened.'; Exit; end;
    try
      Idx := D^.FindKey(Key);
      if Idx = 0 then begin Err := 'No entry for ' + Key + ' in this dictionary.'; Exit; end;
      Raw := D^.GetEntryAt(Idx);
      E.Key := Key;
      E.Dict := Trim(D^.GetDescription);
      if E.Dict = '' then E.Dict := Trim(D^.GetName);
      if Pos('<', Raw) > 0 then
      begin
        E.Head := Flat(TagText(Raw, 'orth', '', False));
        E.Trans := Flat(TagText(Raw, 'orth', 'trans', True));
        E.Pron := Flat(TagText(Raw, 'pron', '', False));
        Def := TagText(Raw, 'def', '', False);
        if Def = '' then Def := Raw;
        Orig := TagText(Def, 'orig', '', False);
        if Orig <> '' then
        begin
          E.Origin := Flat(Orig);
          P := Pos('</orig>', LowerCase(Def));
          Def := Copy(Def, P + 7, MaxInt);
        end;
        Mean := Flat(Def);
      end
      else Mean := Flat(D^.GetEntryTextAt(Idx));        { another format: the whole text is the meaning }
      { "meaning:--usage" (Greek) or "meaning: - usage" (Hebrew) }
      P := Pos(':--', Mean);
      if P > 0 then begin E.Usage := Trim(Copy(Mean, P + 3, MaxInt)); Mean := Trim(Copy(Mean, 1, P - 1)); end
      else
      begin
        P := Pos(': - ', Mean);
        if P > 0 then begin E.Usage := Trim(Copy(Mean, P + 4, MaxInt)); Mean := Trim(Copy(Mean, 1, P - 1)); end;
      end;
      E.Meaning := Mean;
      if (E.Meaning = '') and (E.Usage = '') and (E.Head = '') then begin Err := 'The entry for ' + Key + ' is empty.'; Exit; end;
      Result := True;
    finally
      D^.CloseBible;
    end;
  finally
    FreeDictObj(D);
  end;
end;

function StrongsParagraph(const E: TStrongsEntry; const O: TStrongsOpts): TJSONObject;
var Runs: TJSONArray; Tail: String;

  procedure Add(const T, Style: String);
  var R: TJSONObject;
  begin
    if T = '' then Exit;
    R := TJSONObject.Create;
    R.Add('text', T);
    if Style <> '' then R.Add('style', Style);
    Runs.Add(R);
  end;

begin
  Runs := TJSONArray.Create;
  if E.Head <> '' then begin Add(E.Head, 'Headword'); Add(' ', ''); end;
  Add(E.Key, 'Strong''s Number');
  if O.Pron then
  begin
    Tail := Trim(E.Trans + ' ' + E.Pron);
    if Tail <> '' then begin Add(' ', ''); Add(Tail, 'Pronunciation'); end;
  end;
  Tail := '';
  if O.Origin and (E.Origin <> '') then Tail := E.Origin + ' ';
  Tail := Tail + E.Meaning;
  if O.Usage and (E.Usage <> '') then
  begin
    if Tail <> '' then Tail := Tail + ': ';
    Tail := Tail + E.Usage;
  end;
  if Tail <> '' then begin Add(' ', ''); Add(Tail, ''); end;
  Result := TJSONObject.Create;
  Result.Add('style', 'Dictionary Entry');
  Result.Add('runs', Runs);
end;

function StrongsPlain(const E: TStrongsEntry; const O: TStrongsOpts): String;
var P: TJSONObject; R: TJSONArray; i: Integer;
begin
  Result := '';
  P := StrongsParagraph(E, O);
  try
    R := TJSONArray(P.Find('runs'));
    for i := 0 to R.Count - 1 do Result := Result + TJSONObject(R[i]).Get('text', '');
  finally
    P.Free;
  end;
end;

function RunStrongs(const Request: String; const Over: THelperOver; Picker: TStrongsPicker; out Answer: String): Integer;
var
  Parsed: TJSONData;
  Req, Data, Opt, Out, DataOut: TJSONObject;
  Pick: TStrongsPick;
  E: TStrongsEntry;
  Mode, Sel, Err: String;
  Paras: TJSONArray;
begin
  Result := 0;
  Parsed := nil;
  Data := nil;
  try
    if Trim(Request) <> '' then
      try Parsed := GetJSON(Request); except Parsed := nil; end;
    Mode := 'new'; Sel := '';
    if (Parsed <> nil) and (Parsed.JSONType = jtObject) then
    begin
      Req := TJSONObject(Parsed);
      Mode := Req.Get('mode', 'new');
      Sel := Trim(Req.Get('selection', ''));
      if (Req.Find('data') <> nil) and (Req.Find('data').JSONType = jtObject) then Data := TJSONObject(Req.Find('data'));
    end;
    Pick.Opts := StrongsOptsDefault;
    Pick.Edit := (Mode = 'edit') and (Data <> nil);
    Pick.Number := NormalizeNumber(Sel);
    if Pick.Edit then
    begin
      Pick.Number := Data.Get('number', Pick.Number);
      if (Data.Find('options') <> nil) and (Data.Find('options').JSONType = jtObject) then
      begin
        Opt := TJSONObject(Data.Find('options'));
        Pick.Opts.Pron := Opt.Get('pron', Pick.Opts.Pron);
        Pick.Opts.Origin := Opt.Get('origin', Pick.Opts.Origin);
        Pick.Opts.Usage := Opt.Get('usage', Pick.Opts.Usage);
      end;
    end;
    if Over.Number <> '' then Pick.Number := Over.Number;
    Pick.Opts := StrongsOptsFromParts(Over.Parts, Pick.Opts);
    if Assigned(Picker) then
    begin
      if not Picker(Pick) then begin Answer := CancelAnswer; Exit; end;
    end
    else if NormalizeNumber(Pick.Number) = '' then
    begin
      Answer := ErrorAnswer('No Strong''s number. Select one in the document first (for example G26 or H1254).');
      Exit;
    end;
    if not LookupStrongs(Pick.Number, E, Err) then begin Answer := ErrorAnswer(Err); Exit; end;

    Paras := TJSONArray.Create;
    Paras.Add(StrongsParagraph(E, Pick.Opts));
    DataOut := TJSONObject.Create;
    DataOut.Add('v', 1);
    DataOut.Add('kind', 'strongs');
    DataOut.Add('number', E.Key);
    Opt := TJSONObject.Create;
    Opt.Add('pron', Pick.Opts.Pron);
    Opt.Add('origin', Pick.Opts.Origin);
    Opt.Add('usage', Pick.Opts.Usage);
    DataOut.Add('options', Opt);
    Out := TJSONObject.Create;
    Out.Add('ok', True);
    if E.Dict <> '' then Out.Add('notice', E.Key + ': ' + E.Dict);
    Out.Add('data', DataOut);
    Out.Add('paragraphs', Paras);
    Answer := Out.AsJSON;
    Out.Free;
    if Assigned(Picker) then
    begin
      SaveHelperSetting('strongs.pron', IfThen(Pick.Opts.Pron, 'yes', 'no'));
      SaveHelperSetting('strongs.origin', IfThen(Pick.Opts.Origin, 'yes', 'no'));
      SaveHelperSetting('strongs.usage', IfThen(Pick.Opts.Usage, 'yes', 'no'));
    end;
  finally
    Parsed.Free;
  end;
end;

end.
