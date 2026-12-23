unit mkbiblescan;
{$mode objfpc}{$H+}
{ mkbiblescan - finds the Bible modules in a module path (a folder): Sword modules (mods.d/*.conf), USFM / USX
  folders, and single files of the other formats.  Shared by the text mode reader and the GUI. }

interface

uses Classes;

type
  TModEntry = record
    Disp, Spec: String;
  end;
  TModEntries = array of TModEntry;

procedure AddModEntry(var Arr: TModEntries; const Disp, Spec: String);

{ The second Bible a search looks in when the open one has no verse with the words (people think in the words of the King James:
  "charity", "thee").  The setting 'search.fallback' is the module's name (the conf file's name without .conf, lower case: kjv);
  it is kjv until the user changes it, and 'none' turns it off. }
function ModuleBaseName(const Spec: String): String;
function SearchFallbackName: String;                      { '' = no fallback }
procedure SaveSearchFallback(const Name: String);         { '' = no fallback }
function FindSearchFallback(const Arr: TModEntries): Integer;   { the index of that module in Arr, -1 if there is none }
{ the last searches, newest first (setting 'search.recent', one line, tab separated) }
procedure RecentSearches(Into: TStrings);
procedure AddRecentSearch(const Term: String);
procedure ClearRecentSearches;
procedure ScanDir(const Dir: String; var Arr: TModEntries);
function FindDictByFeature(const Paths: array of String; const Feature: String): String;   { the first Sword .conf in the module paths with "Feature=<Feature>" (GreekDef, HebrewDef), '' = none }
procedure ScanDictDir(const Dir: String; var Arr: TModEntries);   { the dictionaries in a module path: Sword zLD / RawLD, MySword .dct.mybible, theWord .dct.twm }

{ The order of the Open Module list: the modules the user pinned (config lines 'fav = <spec>', in the order they
  were pinned), then the most recently opened ones (lines 'recent = <spec>', newest first, at most MaxRecent),
  then everything else alphabetically. }
const
  MaxRecent = 5;
procedure OrderModules(var Arr: TModEntries; out NFav, NRecent: Integer);
procedure NoteRecent(const Spec: String);
function IsFavorite(const Spec: String): Boolean;
function ToggleFavorite(const Spec: String): Boolean;   { True when the module is now pinned }

{ Looking at and removing installed modules.  Spec is what ScanDir / ScanDictDir gave: a Sword .conf, a file, or a folder. }
function ModuleSize(const Spec: String): Int64;                 { bytes on disk }
function ModuleWhere(const Spec: String): String;               { what removing it deletes, for the confirmation }
function RemoveModule(const Spec: String; const Paths: array of String; out Err: String): Boolean;
  { deletes the module (a Sword module: its .conf and its data folder).  A folder that is itself one of the module Paths is refused }

implementation

uses
  SysUtils, MKBibMod, MKBibAbs, MKBibAny, MKBibDic, MKDicAny, mkbiblecfg;

function ModuleBaseName(const Spec: String): String;
begin
  Result := LowerCase(ChangeFileExt(ExtractFileName(ExcludeTrailingPathDelimiter(Spec)), ''));
end;

function SearchFallbackName: String;
begin
  Result := LowerCase(Trim(GetSetting('search.fallback', 'kjv')));
  if Result = 'none' then Result := '';
end;

procedure SaveSearchFallback(const Name: String);
begin
  if Name = '' then PutSetting('search.fallback', 'none') else PutSetting('search.fallback', LowerCase(Name));
end;

procedure RecentSearches(Into: TStrings);
var L: TStringList;
begin
  Into.Clear;
  L := TStringList.Create;
  try
    L.Delimiter := #9; L.StrictDelimiter := True;
    L.DelimitedText := GetSetting('search.recent', '');
    Into.AddStrings(L);
  finally
    L.Free;
  end;
end;

procedure AddRecentSearch(const Term: String);
var L: TStringList; T: String; i: Integer;
begin
  T := Trim(Term);
  if (T = '') or (Pos(#9, T) > 0) or (Length(T) > 100) then Exit;
  L := TStringList.Create;
  try
    RecentSearches(L);
    for i := L.Count - 1 downto 0 do if SameText(L[i], T) then L.Delete(i);
    L.Insert(0, T);
    while L.Count > 12 do L.Delete(L.Count - 1);
    L.Delimiter := #9; L.StrictDelimiter := True; L.QuoteChar := #0;
    PutSetting('search.recent', L.DelimitedText);
  finally
    L.Free;
  end;
end;

procedure ClearRecentSearches;
begin
  PutSetting('search.recent', '');
end;

function FindSearchFallback(const Arr: TModEntries): Integer;
var
  N: String;
  i: Integer;
begin
  Result := -1;
  N := SearchFallbackName;
  if N = '' then Exit;
  for i := 0 to High(Arr) do
    if ModuleBaseName(Arr[i].Spec) = N then Exit(i);
  if N = 'kjv' then
    for i := 0 to High(Arr) do
      if Copy(UpperCase(Arr[i].Disp), 1, 3) = 'KJV' then Exit(i);
end;

procedure AddModEntry(var Arr: TModEntries; const Disp, Spec: String);
begin
  SetLength(Arr, Length(Arr) + 1);
  Arr[High(Arr)].Disp := Disp;
  Arr[High(Arr)].Spec := Spec;
end;

const
  SkipExts = '.jpg.jpeg.png.gif.bmp.css.ini.cfg.ico.ttf.ttc.otf.woff.html.htm.exe.dll.so' +
             '.log.md.json.pdf.doc.docx.db.sqlite.idx3.bak.tmp';

procedure ScanDir(const Dir: String; var Arr: TModEntries);
var
  D, Ext: String;
  SR: TSearchRec;
  Cand: array of String;
  HasBookDat, HasUsfm, HasUsx: Boolean;
  i: Integer;
  B: AbsBibPtr;
  Desc: String;

  procedure AddCand(const S: String);
  begin
    SetLength(Cand, Length(Cand) + 1);
    Cand[High(Cand)] := S;
  end;

  { a sub folder that is itself a USFM / USX Bible (the downloader unpacks each translation into its own folder) }
  function SubIsScripture(const Sub: String): Boolean;
  var SR2: TSearchRec; E2: String;
  begin
    Result := False;
    if FindFirst(IncludeTrailingPathDelimiter(Sub) + '*', faAnyFile, SR2) = 0 then
      begin
      repeat
        E2 := LowerCase(ExtractFileExt(SR2.Name));
        if ((SR2.Attr and faDirectory) = 0) and ((E2 = '.usfm') or (E2 = '.sfm') or (E2 = '.usx')) then Result := True;
      until Result or (FindNext(SR2) <> 0);
      FindClose(SR2);
      end;
  end;

begin
  D := IncludeTrailingPathDelimiter(Dir);
  SetLength(Cand, 0);
  if DirectoryExists(D + 'mods.d') then
    begin
    if FindFirst(D + 'mods.d/*.conf', faAnyFile, SR) = 0 then
      begin
      repeat AddCand(D + 'mods.d/' + SR.Name); until FindNext(SR) <> 0;
      FindClose(SR);
      end;
    end
  else
    begin
    HasBookDat := False;
    HasUsfm := False;
    HasUsx := False;
    if FindFirst(D + '*', faAnyFile, SR) = 0 then
      begin
      repeat
        if ((SR.Attr and faDirectory) = 0) and (LowerCase(SR.Name) = 'book.dat') then HasBookDat := True;
        Ext := LowerCase(ExtractFileExt(SR.Name));
        if ((SR.Attr and faDirectory) = 0) and ((Ext = '.usfm') or (Ext = '.sfm')) then HasUsfm := True;
        if ((SR.Attr and faDirectory) = 0) and (Ext = '.usx') then HasUsx := True;
      until FindNext(SR) <> 0;
      FindClose(SR);
      end;
    if HasBookDat or HasUsfm or HasUsx then AddCand(ExcludeTrailingPathDelimiter(Dir))
    else if FindFirst(D + '*', faAnyFile, SR) = 0 then
      begin
      repeat
        if ((SR.Attr and faDirectory) <> 0) and (SR.Name <> '.') and (SR.Name <> '..') then
          begin
          if SubIsScripture(D + SR.Name) then AddCand(D + SR.Name);
          end
        else if (SR.Attr and faDirectory) = 0 then
          begin
          Ext := LowerCase(ExtractFileExt(SR.Name));
          { a .zip is only tried when it looks like a USFM or USX Bible (any other zip would be unpacked for nothing) }
          if (Ext = '.zip') then
            begin
            if (Pos('usfm', LowerCase(SR.Name)) > 0) or (Pos('usx', LowerCase(SR.Name)) > 0) then AddCand(D + SR.Name);
            end
          else if (Ext <> '') and (Pos(Ext, SkipExts) = 0) then AddCand(D + SR.Name);
          end;
      until FindNext(SR) <> 0;
      FindClose(SR);
      end;
    end;
  for i := 0 to High(Cand) do
    begin
    B := NewBibObj(Cand[i]);
    if B^.OpenBible = bibOk then
      begin
      Desc := B^.GetDescription;
      if Desc = '' then Desc := B^.GetName;
      if Desc = '' then Desc := ExtractFileName(Cand[i]);
      B^.CloseBible;
      if B^.IsCommentary then Desc := Desc + ' (commentary)';
      AddModEntry(Arr, Desc, Cand[i]);
      end;
    FreeBibObj(B);
    end;
end;



function FindDictByFeature(const Paths: array of String; const Feature: String): String;
var
  i: Integer;
  SR: TSearchRec;
  L: TStringList;
  D: String;
begin
  Result := '';
  L := TStringList.Create;
  try
    for i := 0 to High(Paths) do
      begin
      D := IncludeTrailingPathDelimiter(Paths[i]) + 'mods.d' + PathDelim;
      if FindFirst(D + '*.conf', faAnyFile, SR) = 0 then
        begin
        repeat
          L.LoadFromFile(D + SR.Name);
          if Pos('feature=' + LowerCase(Feature), LowerCase(StringReplace(L.Text, ' ', '', [rfReplaceAll]))) > 0 then
            begin
            Result := D + SR.Name;
            FindClose(SR);
            Exit;
            end;
        until FindNext(SR) <> 0;
        FindClose(SR);
        end;
      end;
  finally
    L.Free;
  end;
end;

procedure ScanDictDir(const Dir: String; var Arr: TModEntries);
var
  D, Low: String;
  SR: TSearchRec;
  Cand: array of String;
  i: Integer;
  Dc: AbsDictPtr;
  Desc: String;
begin
  D := IncludeTrailingPathDelimiter(Dir);
  SetLength(Cand, 0);
  if DirectoryExists(D + 'mods.d') then
    begin
    if FindFirst(D + 'mods.d/*.conf', faAnyFile, SR) = 0 then
      begin
      repeat
        SetLength(Cand, Length(Cand) + 1);
        Cand[High(Cand)] := D + 'mods.d/' + SR.Name;
      until FindNext(SR) <> 0;
      FindClose(SR);
      end;
    end
  else if FindFirst(D + '*', faAnyFile, SR) = 0 then
    begin
    repeat
      Low := LowerCase(SR.Name);
      if ((SR.Attr and faDirectory) = 0) and
         ((Pos('.dct.mybible', Low) > 0) or (Copy(Low, Length(Low) - 7, 8) = '.dct.twm')) then
        begin
        SetLength(Cand, Length(Cand) + 1);
        Cand[High(Cand)] := D + SR.Name;
        end;
    until FindNext(SR) <> 0;
    FindClose(SR);
    end;
  for i := 0 to High(Cand) do
    begin
    Dc := NewDictObj(Cand[i]);
    if Dc^.OpenBible = bibOk then
      begin
      Desc := Dc^.GetDescription;
      if Desc = '' then Desc := Dc^.GetName;
      if Desc = '' then Desc := ExtractFileName(Cand[i]);
      Dc^.CloseBible;
      AddModEntry(Arr, Desc, Cand[i]);
      end;
    FreeDictObj(Dc);
    end;
end;

{ ---- removing modules ---- }

function IsConf(const Spec: String): Boolean;
begin
  Result := LowerCase(ExtractFileExt(Spec)) = '.conf';
end;

{ the data folder of a Sword module (DataPath of its conf), '' when it is not a folder inside the module root }
function SwordDataDir(const Conf: String): String;
var
  L: TStringList;
  i: Integer;
  DP, Root, Dir: String;
begin
  Result := '';
  L := TStringList.Create;
  try
    L.LoadFromFile(Conf);
    DP := '';
    for i := 0 to L.Count - 1 do
      if Copy(L[i], 1, 9) = 'DataPath=' then begin DP := Trim(Copy(L[i], 10, MaxInt)); Break; end;
  finally
    L.Free;
  end;
  if DP = '' then Exit;
  Root := IncludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(ExtractFilePath(Conf))));
  if Copy(DP, 1, 2) = './' then DP := Copy(DP, 3, MaxInt);
  Dir := ExpandFileName(Root + DP);
  if not DirectoryExists(Dir) then Dir := ExtractFileDir(ExcludeTrailingPathDelimiter(Dir));     { RawLD: DataPath names a file prefix }
  Dir := ExcludeTrailingPathDelimiter(Dir);
  if (Pos(ExpandFileName(Root + 'modules') + PathDelim, Dir + PathDelim) = 1) and DirectoryExists(Dir) then Result := Dir;
end;

function TreeSize(const Dir: String): Int64;
var
  SR: TSearchRec;
  D: String;
begin
  Result := 0;
  D := IncludeTrailingPathDelimiter(Dir);
  if FindFirst(D + '*', faAnyFile, SR) = 0 then
    begin
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then Continue;
      if (SR.Attr and faDirectory) <> 0 then Result := Result + TreeSize(D + SR.Name)
      else Result := Result + SR.Size;
    until FindNext(SR) <> 0;
    FindClose(SR);
    end;
end;

function DeleteTree(const Dir: String): Boolean;
var
  SR: TSearchRec;
  D: String;
begin
  Result := True;
  D := IncludeTrailingPathDelimiter(Dir);
  if FindFirst(D + '*', faAnyFile, SR) = 0 then
    begin
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then Continue;
      if (SR.Attr and faDirectory) <> 0 then begin if not DeleteTree(D + SR.Name) then Result := False; end
      else if not DeleteFile(D + SR.Name) then Result := False;
    until FindNext(SR) <> 0;
    FindClose(SR);
    end;
  if Result then Result := RemoveDir(ExcludeTrailingPathDelimiter(Dir));
end;

function FileLen(const F: String): Int64;
var
  SR: TSearchRec;
begin
  Result := 0;
  if FindFirst(F, faAnyFile, SR) = 0 then begin Result := SR.Size; FindClose(SR); end;
end;

function ModuleSize(const Spec: String): Int64;
var
  Dd: String;
begin
  Result := 0;
  if IsConf(Spec) then
    begin
    if FileExists(Spec) then Result := Result + FileLen(Spec);
    Dd := SwordDataDir(Spec);
    if Dd <> '' then Result := Result + TreeSize(Dd);
    end
  else if DirectoryExists(Spec) then Result := TreeSize(Spec)
  else if FileExists(Spec) then Result := FileLen(Spec);
end;

function ModuleWhere(const Spec: String): String;
var
  Dd: String;
begin
  if IsConf(Spec) then
    begin
    Result := Spec;
    Dd := SwordDataDir(Spec);
    if Dd <> '' then Result := Result + LineEnding + Dd;
    end
  else Result := Spec;
end;

function RemoveModule(const Spec: String; const Paths: array of String; out Err: String): Boolean;
var
  Dd: String;
  i: Integer;
begin
  Result := False;
  Err := '';
  if IsConf(Spec) then
    begin
    Dd := SwordDataDir(Spec);
    if Dd <> '' then
      if not DeleteTree(Dd) then begin Err := 'Could not delete ' + Dd; Exit; end;
    if not DeleteFile(Spec) then begin Err := 'Could not delete ' + Spec; Exit; end;
    end
  else if DirectoryExists(Spec) then
    begin
    for i := 0 to High(Paths) do
      if ExcludeTrailingPathDelimiter(ExpandFileName(Paths[i])) = ExcludeTrailingPathDelimiter(ExpandFileName(Spec)) then
        begin Err := 'This module is the module folder itself, ' + Spec + '. Remove its files by hand if you want it gone.'; Exit; end;
    if not DeleteTree(Spec) then begin Err := 'Could not delete ' + Spec; Exit; end;
    end
  else if FileExists(Spec) then
    begin
    if not DeleteFile(Spec) then begin Err := 'Could not delete ' + Spec; Exit; end;
    end
  else begin Err := 'That module is no longer there.'; Exit; end;
  if IsFavorite(Spec) then ToggleFavorite(Spec);
  Result := True;
end;

function IndexOfSpec(const A: TStringArray; const Spec: String): Integer;
var i: Integer;
begin
  Result := -1;
  for i := 0 to High(A) do if A[i] = Spec then begin Result := i; Exit; end;
end;

procedure OrderModules(var Arr: TModEntries; out NFav, NRecent: Integer);
var
  Fav, Rec: TStringArray;
  Res: TModEntries;
  Used: array of Boolean;
  Rest: TStringList;
  i, j: Integer;
begin
  Fav := LoadList('fav');
  Rec := LoadList('recent');
  SetLength(Used, Length(Arr));
  SetLength(Res, 0);
  NFav := 0; NRecent := 0;
  for j := 0 to High(Fav) do
    for i := 0 to High(Arr) do
      if (not Used[i]) and (Arr[i].Spec = Fav[j]) then
        begin AddModEntry(Res, Arr[i].Disp, Arr[i].Spec); Used[i] := True; Inc(NFav); Break; end;
  for j := 0 to High(Rec) do
    for i := 0 to High(Arr) do
      if (not Used[i]) and (Arr[i].Spec = Rec[j]) then
        begin AddModEntry(Res, Arr[i].Disp, Arr[i].Spec); Used[i] := True; Inc(NRecent); Break; end;
  Rest := TStringList.Create;
  try
    Rest.Sorted := True;
    Rest.Duplicates := dupAccept;
    for i := 0 to High(Arr) do
      if not Used[i] then Rest.AddObject(LowerCase(Arr[i].Disp) + #1 + Format('%.6d', [i]), TObject(PtrInt(i)));
    for j := 0 to Rest.Count - 1 do
      begin
      i := PtrInt(Rest.Objects[j]);
      AddModEntry(Res, Arr[i].Disp, Arr[i].Spec);
      end;
  finally
    Rest.Free;
  end;
  Arr := Res;
end;

procedure NoteRecent(const Spec: String);
var
  Rec, New: TStringArray;
  i: Integer;
begin
  if Spec = '' then Exit;
  Rec := LoadList('recent');
  SetLength(New, 1);
  New[0] := Spec;
  for i := 0 to High(Rec) do
    if (Rec[i] <> Spec) and (Length(New) < MaxRecent) then
      begin
      SetLength(New, Length(New) + 1);
      New[High(New)] := Rec[i];
      end;
  SaveList('recent', New);
end;

function IsFavorite(const Spec: String): Boolean;
begin
  Result := IndexOfSpec(LoadList('fav'), Spec) >= 0;
end;

function ToggleFavorite(const Spec: String): Boolean;
var
  Fav, New: TStringArray;
  i: Integer;
begin
  Fav := LoadList('fav');
  if IndexOfSpec(Fav, Spec) >= 0 then
    begin
    SetLength(New, 0);
    for i := 0 to High(Fav) do
      if Fav[i] <> Spec then
        begin SetLength(New, Length(New) + 1); New[High(New)] := Fav[i]; end;
    SaveList('fav', New);
    Result := False;
    end
  else
    begin
    SetLength(Fav, Length(Fav) + 1);
    Fav[High(Fav)] := Spec;
    SaveList('fav', Fav);
    Result := True;
    end;
end;

end.
