unit mkbibaids;
{$mode objfpc}{$H+}
{ mkbibaids - reading aids: a bookmark, a highlight colour and a note for a verse.  A verse is named by the book's OSIS id (Gen,
  John, 1John), the chapter and the verse, so a note made in one module shows in every module.  Kept in one text file next to the
  configuration (~/.config/mkbible/readingaids.txt, %APPDATA%\mkbible on Windows).  The file format is shared with the Android app,
  so an exported file can be imported by either:

      mkbible-aids 1
      A <TAB> osis <TAB> chapter <TAB> verse <TAB> bookmark <TAB> colour <TAB> noteCreated <TAB> noteModified <TAB> note text

  one A line per verse; times are milliseconds since 1970 (0 = none); colour 0 is none, 1..5 yellow, green, blue, pink, orange;
  in the note text \\ is a backslash, \t a tab and \n a line break.

  The tags of a verse (a few words of the reader's own, like prayer or anxiety, to sort the verses by) are kept on lines of their own,
  which older versions skip:

      T <TAB> osis <TAB> chapter <TAB> verse <TAB> tag, tag, tag }

interface

uses SysUtils, Classes;

type
  TTagNames = array of String;
  TTagCounts = array of Integer;

const
  AidColors = 5;

type
  TAid = record
    Osis: String;
    Chapter, Verse: Integer;
    Bookmark: Int64;
    Color: Integer;
    NoteText: String;
    NoteCreated, NoteModified: Int64;
    Tags: String;               { 'prayer, hope': separated by commas, no two alike (capitals do not count) }
  end;

var
  Aids: array of TAid;

function AidsFileName: String;
procedure AidsLoad;
function AidsFind(const Osis: String; Chapter, Verse: Integer): Integer;       { index into Aids, -1 = none }
function AidIsBookmarked(const Osis: String; Chapter, Verse: Integer): Boolean;
function AidColor(const Osis: String; Chapter, Verse: Integer): Integer;
function AidNote(const Osis: String; Chapter, Verse: Integer): String;
procedure AidToggleBookmark(const Osis: String; Chapter, Verse: Integer);
procedure AidSetColor(const Osis: String; Chapter, Verse, Color: Integer);
procedure AidSetNote(const Osis: String; Chapter, Verse: Integer; const Text: String);    { '' deletes the note }
procedure AidSetTags(const Osis: String; Chapter, Verse: Integer; const Text: String);    { any separators; '' takes the tags away }
function AidTags(const Osis: String; Chapter, Verse: Integer): String;
function AidHasTag(const A: TAid; const Tag: String): Boolean;
{ every tag in use, with the number of verses that have it, most used first }
procedure AidTagList(out Names: TTagNames; out Counts: TTagCounts);
procedure AidRemoveAt(Index: Integer);
function AidsExportText: String;
function AidsImportText(const Text: String): Integer;      { merges, returns the number of verses read; -1 when it is not an aids file }

implementation

uses
  DateUtils, mkbiblecfg;

function AidsFileName: String;
begin
  Result := IncludeTrailingPathDelimiter(ConfigDir) + 'readingaids.txt';
end;

function NowMs: Int64;
begin
  Result := Int64(DateTimeToUnix(Now, False)) * 1000;
end;

function Esc(const S: String): String;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(S) do
    case S[i] of
      '\': Result := Result + '\\';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #13: ;
      else Result := Result + S[i];
    end;
end;

function Unesc(const S: String): String;
var
  i: Integer;
begin
  Result := '';
  i := 1;
  while i <= Length(S) do
    begin
    if (S[i] = '\') and (i < Length(S)) then
      begin
      case S[i + 1] of
        't': Result := Result + #9;
        'n': Result := Result + #10;
        else Result := Result + S[i + 1];
      end;
      Inc(i, 2);
      end
    else begin Result := Result + S[i]; Inc(i); end;
    end;
end;

function AidsFind(const Osis: String; Chapter, Verse: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(Aids) do
    if (Aids[i].Chapter = Chapter) and (Aids[i].Verse = Verse) and (Aids[i].Osis = Osis) then begin Result := i; Exit; end;
end;

function IsEmpty(const A: TAid): Boolean;
begin
  Result := (A.Bookmark = 0) and (A.Color = 0) and (A.NoteText = '') and (A.Tags = '');
end;

procedure SaveAids; forward;

function Touch(const Osis: String; Chapter, Verse: Integer): Integer;
begin
  Result := AidsFind(Osis, Chapter, Verse);
  if Result < 0 then
    begin
    SetLength(Aids, Length(Aids) + 1);
    Result := High(Aids);
    Aids[Result].Osis := Osis; Aids[Result].Chapter := Chapter; Aids[Result].Verse := Verse;
    Aids[Result].Bookmark := 0; Aids[Result].Color := 0; Aids[Result].NoteText := '';
    Aids[Result].NoteCreated := 0; Aids[Result].NoteModified := 0; Aids[Result].Tags := '';
    end;
end;

procedure AidRemoveAt(Index: Integer);
var
  i: Integer;
begin
  if (Index < 0) or (Index > High(Aids)) then Exit;
  for i := Index to High(Aids) - 1 do Aids[i] := Aids[i + 1];
  SetLength(Aids, Length(Aids) - 1);
  SaveAids;
end;

procedure Settle(I: Integer);
begin
  if IsEmpty(Aids[I]) then AidRemoveAt(I) else SaveAids;
end;

function AidIsBookmarked(const Osis: String; Chapter, Verse: Integer): Boolean;
var I: Integer;
begin
  I := AidsFind(Osis, Chapter, Verse);
  Result := (I >= 0) and (Aids[I].Bookmark > 0);
end;

function AidColor(const Osis: String; Chapter, Verse: Integer): Integer;
var I: Integer;
begin
  I := AidsFind(Osis, Chapter, Verse);
  if I >= 0 then Result := Aids[I].Color else Result := 0;
end;

function AidNote(const Osis: String; Chapter, Verse: Integer): String;
var I: Integer;
begin
  I := AidsFind(Osis, Chapter, Verse);
  if I >= 0 then Result := Aids[I].NoteText else Result := '';
end;

procedure AidToggleBookmark(const Osis: String; Chapter, Verse: Integer);
var I: Integer;
begin
  I := Touch(Osis, Chapter, Verse);
  if Aids[I].Bookmark > 0 then Aids[I].Bookmark := 0 else Aids[I].Bookmark := NowMs;
  Settle(I);
end;

procedure AidSetColor(const Osis: String; Chapter, Verse, Color: Integer);
var I: Integer;
begin
  if (Color < 0) or (Color > AidColors) then Color := 0;
  I := Touch(Osis, Chapter, Verse);
  Aids[I].Color := Color;
  Settle(I);
end;

procedure AidSetNote(const Osis: String; Chapter, Verse: Integer; const Text: String);
var
  I: Integer;
  T: String;
begin
  T := Trim(Text);
  I := Touch(Osis, Chapter, Verse);
  if T = '' then begin Aids[I].NoteText := ''; Aids[I].NoteCreated := 0; Aids[I].NoteModified := 0; end
  else
    begin
    if Aids[I].NoteText = '' then Aids[I].NoteCreated := NowMs;
    Aids[I].NoteText := T;
    Aids[I].NoteModified := NowMs;
    end;
  Settle(I);
end;

{ 'Prayer;  hope,prayer' -> 'Prayer, hope' }
function CleanTags(const S: String): String;
var
  L: TStringList;
  i, j: Integer;
  T: String;
  Dup: Boolean;
begin
  Result := '';
  L := TStringList.Create;
  try
    T := StringReplace(StringReplace(StringReplace(S, ';', ',', [rfReplaceAll]), #9, ' ', [rfReplaceAll]), '#', '', [rfReplaceAll]);
    T := StringReplace(T, '"', '', [rfReplaceAll]);
    L.Delimiter := ',';
    L.StrictDelimiter := True;
    L.DelimitedText := '"' + StringReplace(T, ',', '","', [rfReplaceAll]) + '"';
    for i := 0 to L.Count - 1 do
      begin
      T := Trim(L[i]);
      if T = '' then Continue;
      Dup := False;
      for j := 0 to i - 1 do if SameText(Trim(L[j]), T) then Dup := True;
      if Dup then Continue;
      if Result <> '' then Result := Result + ', ';
      Result := Result + T;
      end;
  finally
    L.Free;
  end;
end;

procedure AidSetTags(const Osis: String; Chapter, Verse: Integer; const Text: String);
var I: Integer;
begin
  I := Touch(Osis, Chapter, Verse);
  Aids[I].Tags := CleanTags(Text);
  Settle(I);
end;

function AidTags(const Osis: String; Chapter, Verse: Integer): String;
var I: Integer;
begin
  I := AidsFind(Osis, Chapter, Verse);
  if I >= 0 then Result := Aids[I].Tags else Result := '';
end;

function AidHasTag(const A: TAid; const Tag: String): Boolean;
begin
  Result := Pos(', ' + LowerCase(Tag) + ',', ', ' + LowerCase(A.Tags) + ',') > 0;
end;

procedure AidTagList(out Names: TTagNames; out Counts: TTagCounts);
var
  i, j, K: Integer;
  L: TStringList;
  T: String;
  Tmp: Integer;
  TmpS: String;
begin
  SetLength(Names, 0); SetLength(Counts, 0);
  L := TStringList.Create;
  try
    for i := 0 to High(Aids) do
      begin
      L.Delimiter := ',';
      L.StrictDelimiter := True;
      L.DelimitedText := '"' + StringReplace(Aids[i].Tags, ',', '","', [rfReplaceAll]) + '"';
      for j := 0 to L.Count - 1 do
        begin
        T := Trim(L[j]);
        if T = '' then Continue;
        for K := 0 to High(Names) do if SameText(Names[K], T) then Break;
        if (K <= High(Names)) and SameText(Names[K], T) then Inc(Counts[K])
        else begin SetLength(Names, Length(Names) + 1); SetLength(Counts, Length(Counts) + 1); Names[High(Names)] := T; Counts[High(Counts)] := 1; end;
        end;
      end;
  finally
    L.Free;
  end;
  for i := 1 to High(Names) do
    begin
    j := i;
    while (j > 0) and (Counts[j] > Counts[j - 1]) do
      begin
      Tmp := Counts[j]; Counts[j] := Counts[j - 1]; Counts[j - 1] := Tmp;
      TmpS := Names[j]; Names[j] := Names[j - 1]; Names[j - 1] := TmpS;
      Dec(j);
      end;
    end;
end;

function AidsExportText: String;
var
  i: Integer;
begin
  Result := 'mkbible-aids 1' + #10;
  for i := 0 to High(Aids) do
    Result := Result + 'A' + #9 + Aids[i].Osis + #9 + IntToStr(Aids[i].Chapter) + #9 + IntToStr(Aids[i].Verse) + #9 +
      IntToStr(Aids[i].Bookmark) + #9 + IntToStr(Aids[i].Color) + #9 + IntToStr(Aids[i].NoteCreated) + #9 +
      IntToStr(Aids[i].NoteModified) + #9 + Esc(Aids[i].NoteText) + #10;
  for i := 0 to High(Aids) do
    if Aids[i].Tags <> '' then
      Result := Result + 'T' + #9 + Aids[i].Osis + #9 + IntToStr(Aids[i].Chapter) + #9 + IntToStr(Aids[i].Verse) + #9 + Esc(Aids[i].Tags) + #10;
end;

{ merge the A lines of Text into Aids (without saving); returns how many lines were read }
function Merge(const Text: String): Integer;
var
  L, F: TStringList;
  i, K, J: Integer;
  Ch, V, Col: Integer;
  Bm, NC, NM: Int64;
  Note, Line: String;
begin
  Result := 0;
  L := TStringList.Create;
  F := TStringList.Create;
  try
    L.Text := Text;
    for i := 0 to L.Count - 1 do
      begin
      Line := L[i];
      if Copy(Line, 1, 2) = 'T' + #9 then
        begin
        F.Clear;
        F.Delimiter := #9;
        F.StrictDelimiter := True;
        F.DelimitedText := Line;
        if F.Count < 5 then Continue;
        Ch := StrToIntDef(F[2], -1); V := StrToIntDef(F[3], -1);
        if (Ch < 0) or (V < 0) or (Trim(F[1]) = '') then Continue;
        K := Touch(F[1], Ch, V);
        Aids[K].Tags := CleanTags(Aids[K].Tags + ',' + Unesc(F[4]));      { tags of both sides are kept }
        Continue;
        end;
      if Copy(Line, 1, 2) <> 'A' + #9 then Continue;
      F.Clear;
      F.Delimiter := #9;
      F.StrictDelimiter := True;
      F.DelimitedText := Line;
      if F.Count < 9 then Continue;
      Ch := StrToIntDef(F[2], -1); V := StrToIntDef(F[3], -1);
      if (Ch < 0) or (V < 0) or (Trim(F[1]) = '') then Continue;
      Bm := StrToInt64Def(F[4], 0);
      Col := StrToIntDef(F[5], 0);
      if (Col < 0) or (Col > AidColors) then Col := 0;
      NC := StrToInt64Def(F[6], 0); NM := StrToInt64Def(F[7], 0);
      Note := F[8];
      for J := 9 to F.Count - 1 do Note := Note + #9 + F[J];
      Note := Unesc(Note);
      K := Touch(F[1], Ch, V);
      if Bm > Aids[K].Bookmark then Aids[K].Bookmark := Bm;
      if Aids[K].Color = 0 then Aids[K].Color := Col;
      if (Note <> '') and (NM >= Aids[K].NoteModified) then
        begin
        Aids[K].NoteText := Note;
        if (Aids[K].NoteCreated = 0) or (NC < Aids[K].NoteCreated) then Aids[K].NoteCreated := NC;
        Aids[K].NoteModified := NM;
        end;
      Inc(Result);
      end;
  finally
    F.Free;
    L.Free;
  end;
  { drop anything that ended up empty }
  K := 0;
  for i := 0 to High(Aids) do
    if not IsEmpty(Aids[i]) then begin Aids[K] := Aids[i]; Inc(K); end;
  SetLength(Aids, K);
end;

function AidsImportText(const Text: String): Integer;
begin
  if Copy(Text, 1, 12) <> 'mkbible-aids' then begin Result := -1; Exit; end;
  Result := Merge(Text);
  SaveAids;
end;

procedure SaveAids;
var
  F: TStringStream;
  Tmp: String;
  Fs: TFileStream;
  S: String;
begin
  ForceDirectories(ExtractFileDir(AidsFileName));
  S := AidsExportText;
  Tmp := AidsFileName + '.tmp';
  try
    Fs := TFileStream.Create(Tmp, fmCreate);
    try
      if S <> '' then Fs.WriteBuffer(S[1], Length(S));
    finally
      Fs.Free;
    end;
    if FileExists(AidsFileName) then DeleteFile(AidsFileName);
    RenameFile(Tmp, AidsFileName);
  except
  end;
  F := nil;
end;

procedure AidsLoad;
var
  L: TStringList;
begin
  SetLength(Aids, 0);
  if not FileExists(AidsFileName) then Exit;
  L := TStringList.Create;
  try
    try
      L.LoadFromFile(AidsFileName);
      Merge(L.Text);
    except
    end;
  finally
    L.Free;
  end;
end;

end.
