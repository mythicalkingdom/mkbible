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

  For syncing between devices (see mkbibsync) every verse also has a time of last change, and a verse that was removed leaves a
  record, so that the removal reaches the other devices.  Both are on lines of their own, which older versions skip:

      M <TAB> osis <TAB> chapter <TAB> verse <TAB> time of the last change (milliseconds)
      D <TAB> osis <TAB> chapter <TAB> verse <TAB> time of the removal

  Merging takes, for each verse, the version that was changed last (a removal counts as a change).  A verse removed with 'here only'
  is remembered on this device alone (X lines of the file on this device, never exported): what the other devices have of it is
  ignored until one of them changes it again.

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
  AidColorLabel: array[1..AidColors] of String = ('Yellow', 'Green', 'Blue', 'Pink', 'Orange');

type
  TAid = record
    Osis: String;
    Chapter, Verse: Integer;
    Bookmark: Int64;
    Color: Integer;
    NoteText: String;
    NoteCreated, NoteModified: Int64;
    Modified: Int64;            { time of the last change, 0 = not known }
    Tags: String;               { 'prayer, hope': separated by commas, no two alike (capitals do not count) }
  end;

var
  Aids: array of TAid;

type
  TAidMark = record
    Osis: String;
    Chapter, Verse: Integer;
    At: Int64;
  end;
  TAidMarks = array of TAidMark;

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
procedure AidRemoveAt(Index: Integer; Everywhere: Boolean = True);      { everywhere: the removal reaches the other devices; else only this one }
function AidsMergeSync(const Text: String): Integer;      { merges the file of another device; returns how many verses changed here }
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

var
  Tombs, Hush: TAidMarks;               { removed verses (shared) and verses removed 'here only' (this device) }

function MarkFind(const M: TAidMarks; const Osis: String; Chapter, Verse: Integer): Integer;
var i: Integer;
begin
  Result := -1;
  for i := 0 to High(M) do
    if (M[i].Chapter = Chapter) and (M[i].Verse = Verse) and (M[i].Osis = Osis) then begin Result := i; Exit; end;
end;

function MarkAt(const M: TAidMarks; const Osis: String; Chapter, Verse: Integer): Int64;
var i: Integer;
begin
  i := MarkFind(M, Osis, Chapter, Verse);
  if i >= 0 then Result := M[i].At else Result := 0;
end;

procedure MarkSet(var M: TAidMarks; const Osis: String; Chapter, Verse: Integer; At: Int64);
var i: Integer;
begin
  i := MarkFind(M, Osis, Chapter, Verse);
  if i < 0 then
    begin
    SetLength(M, Length(M) + 1);
    i := High(M);
    M[i].Osis := Osis; M[i].Chapter := Chapter; M[i].Verse := Verse;
    end;
  M[i].At := At;
end;

procedure MarkDel(var M: TAidMarks; const Osis: String; Chapter, Verse: Integer);
var i, j: Integer;
begin
  i := MarkFind(M, Osis, Chapter, Verse);
  if i < 0 then Exit;
  for j := i to High(M) - 1 do M[j] := M[j + 1];
  SetLength(M, Length(M) - 1);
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
    Aids[Result].NoteCreated := 0; Aids[Result].NoteModified := 0; Aids[Result].Tags := ''; Aids[Result].Modified := 0;
    end;
end;

procedure AidRemoveAt(Index: Integer; Everywhere: Boolean);
var
  i: Integer;
  A: TAid;
begin
  if (Index < 0) or (Index > High(Aids)) then Exit;
  A := Aids[Index];
  for i := Index to High(Aids) - 1 do Aids[i] := Aids[i + 1];
  SetLength(Aids, Length(Aids) - 1);
  if Everywhere then begin MarkSet(Tombs, A.Osis, A.Chapter, A.Verse, NowMs); MarkDel(Hush, A.Osis, A.Chapter, A.Verse); end
  else MarkSet(Hush, A.Osis, A.Chapter, A.Verse, NowMs);
  SaveAids;
end;

{ something was changed on verse I: it is the newest version of the verse now }
procedure Settle(I: Integer);
begin
  Aids[I].Modified := NowMs;
  MarkDel(Tombs, Aids[I].Osis, Aids[I].Chapter, Aids[I].Verse);
  MarkDel(Hush, Aids[I].Osis, Aids[I].Chapter, Aids[I].Verse);
  if IsEmpty(Aids[I]) then AidRemoveAt(I, True) else SaveAids;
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
  for i := 0 to High(Aids) do
    if Aids[i].Modified > 0 then
      Result := Result + 'M' + #9 + Aids[i].Osis + #9 + IntToStr(Aids[i].Chapter) + #9 + IntToStr(Aids[i].Verse) + #9 + IntToStr(Aids[i].Modified) + #10;
  for i := 0 to High(Tombs) do
    Result := Result + 'D' + #9 + Tombs[i].Osis + #9 + IntToStr(Tombs[i].Chapter) + #9 + IntToStr(Tombs[i].Verse) + #9 + IntToStr(Tombs[i].At) + #10;
end;

{ the version of a verse that a record stands for: the time it was last changed; a file without times (an old export) gets the
  time of its newest bookmark or note }
function VersionOf(const A: TAid): Int64;
begin
  Result := A.Modified;
  if Result = 0 then Result := A.Bookmark;
  if A.NoteModified > Result then Result := A.NoteModified;
  if Result = 0 then Result := 1;
end;

{ merge the lines of Text into Aids (without saving); returns how many verse lines were read, Changed how many verses are different now }
function Merge(const Text: String; out Changed: Integer): Integer;
var
  L, F: TStringList;
  R: array of TAid;
  RHas: array of Boolean;
  RT: TAidMarks;
  i, K, J, N, Cut: Integer;
  Ch, V, Col: Integer;
  Bm, NC, NM, Tr, Tl, Sup: Int64;
  Note, Line: String;

  function RFind(const O: String; C, Vs: Integer): Integer;
  var q: Integer;
  begin
    Result := -1;
    for q := 0 to High(R) do if (R[q].Chapter = C) and (R[q].Verse = Vs) and (R[q].Osis = O) then begin Result := q; Exit; end;
  end;

  function RTouch(const O: String; C, Vs: Integer): Integer;
  begin
    Result := RFind(O, C, Vs);
    if Result >= 0 then Exit;
    SetLength(R, Length(R) + 1); SetLength(RHas, Length(R));
    Result := High(R);
    R[Result].Osis := O; R[Result].Chapter := C; R[Result].Verse := Vs;
    R[Result].Bookmark := 0; R[Result].Color := 0; R[Result].NoteText := ''; R[Result].NoteCreated := 0;
    R[Result].NoteModified := 0; R[Result].Modified := 0; R[Result].Tags := '';
    RHas[Result] := False;
  end;

begin
  Result := 0;
  Changed := 0;
  SetLength(R, 0); SetLength(RHas, 0); SetLength(RT, 0);
  L := TStringList.Create;
  F := TStringList.Create;
  try
    L.Text := Text;
    F.Delimiter := #9;
    F.StrictDelimiter := True;
    { first read the whole file }
    for i := 0 to L.Count - 1 do
      begin
      Line := L[i];
      if (Length(Line) < 2) or (Line[2] <> #9) or not (Line[1] in ['A', 'T', 'M', 'D']) then Continue;
      F.DelimitedText := Line;
      if F.Count < 5 then Continue;
      Ch := StrToIntDef(F[2], -1); V := StrToIntDef(F[3], -1);
      if (Ch < 0) or (V < 0) or (Trim(F[1]) = '') then Continue;
      case Line[1] of
        'T': begin K := RTouch(F[1], Ch, V); R[K].Tags := CleanTags(Unesc(F[4])); end;
        'M': begin K := RTouch(F[1], Ch, V); R[K].Modified := StrToInt64Def(F[4], 0); RHas[K] := R[K].Modified > 0; end;
        'D': MarkSet(RT, F[1], Ch, V, StrToInt64Def(F[4], 0));
        'A':
          begin
          if F.Count < 9 then Continue;
          Bm := StrToInt64Def(F[4], 0);
          Col := StrToIntDef(F[5], 0);
          if (Col < 0) or (Col > AidColors) then Col := 0;
          NC := StrToInt64Def(F[6], 0); NM := StrToInt64Def(F[7], 0);
          Note := F[8];
          for J := 9 to F.Count - 1 do Note := Note + #9 + F[J];
          K := RTouch(F[1], Ch, V);
          R[K].Bookmark := Bm; R[K].Color := Col; R[K].NoteCreated := NC; R[K].NoteModified := NM; R[K].NoteText := Unesc(Note);
          Inc(Result);
          end;
      end;
      end;
    { then the verses, one at a time }
    for J := 0 to High(R) do
      begin
      K := AidsFind(R[J].Osis, R[J].Chapter, R[J].Verse);
      if not RHas[J] then
        begin
        { a file without times (an old export): what is in it is added to what is here }
        K := Touch(R[J].Osis, R[J].Chapter, R[J].Verse);
        if R[J].Bookmark > Aids[K].Bookmark then Aids[K].Bookmark := R[J].Bookmark;
        if Aids[K].Color = 0 then Aids[K].Color := R[J].Color;
        if (R[J].NoteText <> '') and (R[J].NoteModified >= Aids[K].NoteModified) then
          begin
          Aids[K].NoteText := R[J].NoteText;
          if (Aids[K].NoteCreated = 0) or (R[J].NoteCreated < Aids[K].NoteCreated) then Aids[K].NoteCreated := R[J].NoteCreated;
          Aids[K].NoteModified := R[J].NoteModified;
          end;
        if R[J].Tags <> '' then Aids[K].Tags := CleanTags(Aids[K].Tags + ',' + R[J].Tags);
        if VersionOf(R[J]) > Aids[K].Modified then Aids[K].Modified := VersionOf(R[J]);
        MarkDel(Tombs, R[J].Osis, R[J].Chapter, R[J].Verse);
        Inc(Changed);
        Continue;
        end;
      Tr := R[J].Modified;
      if K >= 0 then Tl := VersionOf(Aids[K]) else Tl := MarkAt(Tombs, R[J].Osis, R[J].Chapter, R[J].Verse);
      Sup := MarkAt(Hush, R[J].Osis, R[J].Chapter, R[J].Verse);
      if Sup > 0 then
        begin
        if Tr > Sup then MarkDel(Hush, R[J].Osis, R[J].Chapter, R[J].Verse) else Continue;      { removed here only: ignored until changed over there }
        end;
      if Tr > Tl then
        begin
        if K < 0 then K := Touch(R[J].Osis, R[J].Chapter, R[J].Verse);
        Aids[K] := R[J];
        MarkDel(Tombs, R[J].Osis, R[J].Chapter, R[J].Verse);
        Inc(Changed);
        end;
      end;
    { the removals of the other device }
    for J := 0 to High(RT) do
      begin
      K := AidsFind(RT[J].Osis, RT[J].Chapter, RT[J].Verse);
      if K >= 0 then Tl := VersionOf(Aids[K]) else Tl := MarkAt(Tombs, RT[J].Osis, RT[J].Chapter, RT[J].Verse);
      if RT[J].At > Tl then
        begin
        if K >= 0 then
          begin
          for N := K to High(Aids) - 1 do Aids[N] := Aids[N + 1];
          SetLength(Aids, Length(Aids) - 1);
          Inc(Changed);
          end;
        MarkSet(Tombs, RT[J].Osis, RT[J].Chapter, RT[J].Verse, RT[J].At);
        end;
      end;
  finally
    F.Free;
    L.Free;
  end;
  { drop anything that ended up empty, and removals older than a year }
  K := 0;
  for i := 0 to High(Aids) do
    if not IsEmpty(Aids[i]) then begin Aids[K] := Aids[i]; Inc(K); end;
  SetLength(Aids, K);
  Cut := 0;
  Tl := NowMs - Int64(365) * 86400 * 1000;
  for i := 0 to High(Tombs) do
    if Tombs[i].At >= Tl then begin Tombs[Cut] := Tombs[i]; Inc(Cut); end;
  SetLength(Tombs, Cut);
end;

function AidsImportText(const Text: String): Integer;
var Changed: Integer;
begin
  if Copy(Text, 1, 12) <> 'mkbible-aids' then begin Result := -1; Exit; end;
  Result := Merge(Text, Changed);
  SaveAids;
end;

function AidsMergeSync(const Text: String): Integer;
var Read: Integer;
begin
  Result := 0;
  if Copy(Text, 1, 12) <> 'mkbible-aids' then Exit;
  Read := Merge(Text, Result);
  if Read < 0 then Exit;
  if Result > 0 then SaveAids;
end;

procedure SaveAids;
var
  Tmp: String;
  Fs: TFileStream;
  S: String;
  i: Integer;
begin
  ForceDirectories(ExtractFileDir(AidsFileName));
  S := AidsExportText;
  for i := 0 to High(Hush) do      { only on this device }
    S := S + 'X' + #9 + Hush[i].Osis + #9 + IntToStr(Hush[i].Chapter) + #9 + IntToStr(Hush[i].Verse) + #9 + IntToStr(Hush[i].At) + #10;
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
end;

procedure AidsLoad;
var
  L, F: TStringList;
  i, Dummy: Integer;
begin
  SetLength(Aids, 0); SetLength(Tombs, 0); SetLength(Hush, 0);
  if not FileExists(AidsFileName) then Exit;
  L := TStringList.Create;
  F := TStringList.Create;
  try
    try
      L.LoadFromFile(AidsFileName);
      Merge(L.Text, Dummy);
      F.Delimiter := #9;
      F.StrictDelimiter := True;
      for i := 0 to L.Count - 1 do
        if Copy(L[i], 1, 2) = 'X' + #9 then
          begin
          F.DelimitedText := L[i];
          if F.Count >= 5 then MarkSet(Hush, F[1], StrToIntDef(F[2], 0), StrToIntDef(F[3], 0), StrToInt64Def(F[4], 0));
          end;
    except
    end;
  finally
    F.Free;
    L.Free;
  end;
end;

end.
