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

uses SysUtils, Classes, MKBibAbs, mkbiblepass;

const
  HelperName = 'MKBible Helper';          { stored in every document that uses it: never change it }
  ActionInsert = 'insert-verse';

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
  end;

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

{ the answer to "run insert-verse"; the exit code of the program (0 even for a cancel) }
function RunInsert(const Request: String; const Over: THelperOver; Picker: TPicker; out Answer: String): Integer;

function ErrorAnswer(const Msg: String): String;
function CancelAnswer: String;

implementation

uses fpjson, jsonparser, MKBibMod, MKBibAny, mkbiblescan;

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

{ RTF and HTML bits of a module's About text made plain }
function PlainAbout(const S: String): String;
var i: Integer; T: String; InTag: Boolean;
begin
  T := StringReplace(S, '\par ', LineEnding, [rfReplaceAll]);
  T := StringReplace(T, '\pard', '', [rfReplaceAll]);
  T := StringReplace(T, '\qc', '', [rfReplaceAll]);
  Result := '';
  InTag := False;
  for i := 1 to Length(T) do
    if T[i] = '<' then InTag := True
    else if T[i] = '>' then InTag := False
    else if not InTag then Result := Result + T[i];
  Result := Trim(Result);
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
  LastCh: Char;
  i, j, Shown: Integer;
  Num: Boolean;
  P: TJSONObject;
  Ar: TJSONArray;

  { text with its italics or bold: joins the run before when the look is the same; no blank at the start of a paragraph
    or after a blank }
  procedure Emit(const T: String; Ital, Bold: Boolean);
  var X: String;
  begin
    X := T;
    if Cur = nil then begin Cur := TJSONArray.Create; LastRun := nil; LastCh := ' '; end;
    if LastCh = ' ' then X := TrimLeft(X);
    if X = '' then Exit;
    if (LastRun <> nil) and (LastI = Ital) and (LastB = Bold) then LastRun.Strings['text'] := LastRun.Strings['text'] + X
    else
    begin
      LastRun := RunJson(X, '', Ital, Bold);
      Cur.Add(LastRun);
      LastI := Ital; LastB := Bold;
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
      if Num then Emit('[' + IntToStr(V[i].Verse) + '] ', False, False);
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
          rkPara: begin EndPara; Gap := False; end;     { a paragraph break inside the text (the pilcrow of KJV style modules) }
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

end.
