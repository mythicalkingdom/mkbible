unit mkbibcache;
{$mode objfpc}{$H+}
{ A cache of the plain text of a Bible, for searching.  Making the plain text of a verse out of its stored markup is the slow
  part of a search (about 3 seconds for a whole Bible in some formats); reading it back from the cache takes a few hundredths.
  The cache of a module is one text file in the cache folder: a first line with the version of the format, a line with what the
  module was when it was written (its file's date and size: the cache is made again when it changes), then per book
  "#OSIS" and one line "chapter TAB verse TAB text" for every verse. }

interface

uses MKBibAbs;

type
  TTextCache = class
  public
    Osis: array of String;           { the OSIS name of every book, in the order of the module }
    First, After: array of Integer;  { the verses of book i are the lines First[i] .. After[i] - 1 }
    C, V: array of Word;
    T: array of String;
    function BookOf(const AOsis: String): Integer;       { the index of a book, -1 if the module has none }
  end;

{ where the caches are kept: a folder; '' = the default (the user's cache folder) }
procedure SetTextCacheDir(const Dir: String);
{ the cache of an open Bible made by NewBibObj; nil when there is none and it cannot be made (the caller searches the slow way) }
function TextCacheFor(B: AbsBibPtr): TTextCache;
{ for reading without a connection (mkbiboffline): the cache of the open Bible B as the program for browsers wants it, where the module is the
  conf file Spec: the name of the file (in the folder text of the cache folder) and what is in it; '' for a commentary }
procedure TextCacheForBrowser(B: AbsBibPtr; const Spec: String; out Name, Data: String);
{ makes the caches of Bibles that have none (or an old one), one after the other, in a thread of its own at low priority; Specs are
  what NewBibObj takes.  Nothing is waited for: a search that comes first makes its cache itself. }
procedure WarmTextCaches(const Specs: array of String);
{ switched off by the user (tools, tests) }
var TextCacheOn: Boolean = True;


implementation

uses SysUtils, Classes, MKBibAny, MKBibMod;

const
  Magic = 'MKTC1';
  KeepInMemory = 3;
  BrowserStamp = 'browser';        { a file in a browser has no date: there a cache goes with its module, both come from the server together }

var
  Dir_: String = '';
  Mem: array of TTextCache;
  MemKey: array of String;

function TTextCache.BookOf(const AOsis: String): Integer;
var i: Integer;
begin
  Result := -1;
  for i := 0 to High(Osis) do
    if SameText(Osis[i], AOsis) then Exit(i);
end;

procedure SetTextCacheDir(const Dir: String);
begin
  Dir_ := Dir;
end;

function CacheDir: String;
begin
  Result := Dir_;
  if Result = '' then
  begin
    Result := GetEnvironmentVariable('XDG_CACHE_HOME');
    if Result = '' then Result := GetEnvironmentVariable('LOCALAPPDATA');
    if Result = '' then
    begin
      Result := GetEnvironmentVariable('HOME');
      if Result <> '' then Result := IncludeTrailingPathDelimiter(Result) + '.cache';
    end;
    if Result = '' then Result := GetTempDir;
    Result := IncludeTrailingPathDelimiter(Result) + 'mkbible';
  end;
  Result := IncludeTrailingPathDelimiter(Result) + 'text';
end;

function Hash(const S: String): String;
var i: Integer; H: Cardinal;
begin
  H := 2166136261;
  for i := 1 to Length(S) do H := (H xor Ord(S[i])) * 16777619;
  Result := LowerCase(IntToHex(H, 8));
end;

{ what the module is now: the date and size of its file (a folder: of itself) }
function Stamp(const Path: String): String;
var SR: TSearchRec;
begin
  {$IFDEF CPUWASM32} Exit(BrowserStamp); {$ENDIF}
  Result := '';
  if FindFirst(ExcludeTrailingPathDelimiter(Path), faAnyFile, SR) = 0 then
  begin
    Result := IntToStr(SR.Time) + ':' + IntToStr(SR.Size);
    FindClose(SR);
  end;
end;

function FileOf(const Path: String): String;
var Base: String; i: Integer;
begin
  Base := ChangeFileExt(ExtractFileName(ExcludeTrailingPathDelimiter(Path)), '');
  for i := 1 to Length(Base) do
    if not (Base[i] in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then Base[i] := '_';
  Result := IncludeTrailingPathDelimiter(CacheDir) + Base + '-' + Hash(Path) + '.txt';
end;

function Parse(const Data, Want: String): TTextCache;
var
  P, E, N, Tab1, Tab2: Integer;
  Line: String;
  Cur: Integer;

  function NextLine: Boolean;
  begin
    if P > Length(Data) then Exit(False);
    E := P;
    while (E <= Length(Data)) and (Data[E] <> #10) do Inc(E);
    Line := Copy(Data, P, E - P);
    P := E + 1;
    Result := True;
  end;

begin
  Result := nil;
  P := 1;
  if (not NextLine) or (Line <> Magic) then Exit;
  if (not NextLine) or (Line <> Want) then Exit;
  Result := TTextCache.Create;
  Cur := -1;
  N := 0;
  while NextLine do
  begin
    if Line = '' then Continue;
    if Line[1] = '#' then
    begin
      if Cur >= 0 then Result.After[Cur] := N;
      Inc(Cur);
      SetLength(Result.Osis, Cur + 1); SetLength(Result.First, Cur + 1); SetLength(Result.After, Cur + 1);
      Result.Osis[Cur] := Copy(Line, 2, Length(Line));
      Result.First[Cur] := N; Result.After[Cur] := N;
      Continue;
    end;
    if Cur < 0 then begin FreeAndNil(Result); Exit; end;
    Tab1 := Pos(#9, Line);
    Tab2 := Tab1 + Pos(#9, Copy(Line, Tab1 + 1, Length(Line)));
    if (Tab1 < 2) or (Tab2 <= Tab1) then begin FreeAndNil(Result); Exit; end;
    if N >= Length(Result.T) then
    begin
      SetLength(Result.C, N + 4096); SetLength(Result.V, N + 4096); SetLength(Result.T, N + 4096);
    end;
    Result.C[N] := StrToIntDef(Copy(Line, 1, Tab1 - 1), 0);
    Result.V[N] := StrToIntDef(Copy(Line, Tab1 + 1, Tab2 - Tab1 - 1), 0);
    Result.T[N] := Copy(Line, Tab2 + 1, Length(Line));
    Inc(N);
  end;
  if Cur >= 0 then Result.After[Cur] := N;
  SetLength(Result.C, N); SetLength(Result.V, N); SetLength(Result.T, N);
  if N = 0 then FreeAndNil(Result);
end;

function ReadAll(const FileName: String): String;
var F: TFileStream;
begin
  Result := '';
  try
    F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Result, F.Size);
      if F.Size > 0 then F.ReadBuffer(Result[1], F.Size);
    finally
      F.Free;
    end;
  except
    Result := '';
  end;
end;

{ the plain text of every verse, as the lines of the cache file; nil for a commentary }
function Lines(B: AbsBibPtr; const Want: String): TStringList;
var
  Bk, Ch, Vs, i: Integer;
  Txt: String;
begin
  Result := nil;
  if B^.IsCommentary then Exit;
  Result := TStringList.Create;
  Result.Add(Magic);
  Result.Add(Want);
  for Bk := 1 to B^.GetBookCount do
  begin
    Result.Add('#' + B^.GetBookOSIS(Bk));
    for Ch := 1 to B^.GetChapterCount(Bk) do
      for Vs := 1 to B^.GetVerseCount(Bk, Ch) do
      begin
        if not B^.SetRef(Bk, Ch, Vs) then Continue;
        Txt := B^.GetVerseText;
        if Copy(Txt, 1, 2) = #$C2#$B6 then Delete(Txt, 1, 2);
        Txt := Trim(Txt);
        if Txt = '' then Continue;
        for i := 1 to Length(Txt) do if Txt[i] < ' ' then Txt[i] := ' ';
        Result.Add(IntToStr(Ch) + #9 + IntToStr(Vs) + #9 + Txt);
      end;
  end;
end;

procedure TextCacheForBrowser(B: AbsBibPtr; const Spec: String; out Name, Data: String);
var L: TStringList;
begin
  Name := ExtractFileName(FileOf(Spec));
  Data := '';
  L := Lines(B, BrowserStamp);
  if L = nil then Exit;
  L.LineBreak := #10;
  Data := L.Text;
  L.Free;
end;

procedure WriteFile(L: TStringList; const FileName: String);
var Tmp: String;
begin
  try
    ForceDirectories(ExtractFilePath(FileName));
    Tmp := FileName + '.' + IntToStr(GetProcessID) + '.tmp';
    L.SaveToFile(Tmp);
    DeleteFile(FileName);
    RenameFile(Tmp, FileName);
  except
    { no place to keep it: it is still used from memory }
  end;
end;

function Build(B: AbsBibPtr; const FileName, Want: String): TTextCache;
var L: TStringList;
begin
  Result := nil;
  L := Lines(B, Want);
  if L = nil then Exit;
  try
    WriteFile(L, FileName);
    Result := Parse(L.Text, Want);
  finally
    L.Free;
  end;
end;

type
  TWarmThread = class(TThread)
  public
    Specs: array of String;
    procedure Execute; override;
  end;

procedure TWarmThread.Execute;
var
  i: Integer;
  Want, FileName, Head: String;
  B: AbsBibPtr;
  L: TStringList;
  F: TFileStream;
begin
  for i := 0 to High(Specs) do
  begin
    if Terminated then Exit;
    try
      Want := Stamp(Specs[i]);
      if Want = '' then Continue;
      FileName := FileOf(Specs[i]);
      if FileExists(FileName) then
      begin
        SetLength(Head, Length(Magic) + Length(Want) + 2);
        F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
        try
          F.Read(Head[1], Length(Head));
        finally
          F.Free;
        end;
        if Head = Magic + #10 + Want + #10 then Continue;
      end;
      B := NewBibObj(Specs[i]);
      try
        if B^.OpenBible = bibOk then
        try
          L := Lines(B, Want);
          if L <> nil then
          try
            WriteFile(L, FileName);
          finally
            L.Free;
          end;
        finally
          B^.CloseBible;
        end;
      finally
        FreeBibObj(B);
      end;
    except
      { a module that cannot be read is left alone }
    end;
  end;
end;

procedure WarmTextCaches(const Specs: array of String);
var T: TWarmThread; i: Integer;
begin
  if (not TextCacheOn) or (Length(Specs) = 0) then Exit;
  T := TWarmThread.Create(True);
  SetLength(T.Specs, Length(Specs));
  for i := 0 to High(Specs) do T.Specs[i] := Specs[i];
  T.FreeOnTerminate := True;
  T.Priority := tpLower;
  T.Start;
end;

function TextCacheFor(B: AbsBibPtr): TTextCache;
var
  Path, FileName, Want, Data: String;
  i, j: Integer;
begin
  Result := nil;
  if (not TextCacheOn) or (B = nil) then Exit;
  Path := BibPathOf(B);
  if Path = '' then Exit;
  Want := Stamp(Path);
  if Want = '' then Exit;
  for i := 0 to High(Mem) do
    if MemKey[i] = Path + '|' + Want then Exit(Mem[i]);
  FileName := FileOf(Path);
  Data := '';
  if FileExists(FileName) then Data := ReadAll(FileName);
  if Data <> '' then Result := Parse(Data, Want);
  Data := '';
  if Result = nil then Result := Build(B, FileName, Want);
  if Result = nil then Exit;
  { the last few stay in memory; the ones before are let go (they are read again from their files) }
  if Length(Mem) >= KeepInMemory then
  begin
    Mem[0].Free;
    for j := 0 to High(Mem) - 1 do begin Mem[j] := Mem[j + 1]; MemKey[j] := MemKey[j + 1]; end;
    SetLength(Mem, Length(Mem) - 1); SetLength(MemKey, Length(Mem));
  end;
  SetLength(Mem, Length(Mem) + 1); SetLength(MemKey, Length(Mem));
  Mem[High(Mem)] := Result;
  MemKey[High(Mem)] := Path + '|' + Want;
end;

initialization
  TextCacheOn := GetEnvironmentVariable('MKBIBLE_NOCACHE') = '';
end.
