unit mkbiblepass;
{$mode objfpc}{$H+}
{ Passages: what a reference like "John 3:16-18; Rom 8" means in a Bible module, and the verses of it as runs of styled
  text (italics, words of Jesus, notes, headings, paragraph breaks).  Shared by the web engine (mkbibweb) and the
  helper for word processors (mkbiblehelper): neither knows anything about the other. }

interface

uses SysUtils, Classes, MKBibMod, MKBibAbs;

type
  TRange = record
    Book, C1, V1, C2, V2: Integer;     { V1 = 0: from the start of C1;  V2 = 0: to the end of C2 }
    Lbl: String;
  end;
  TRanges = array of TRange;

  TRunKind = (rkText, rkPara, rkLine, rkNote, rkHead);
  TRun = record
    Kind: TRunKind;
    Txt: String;
    Ital, Bold, Jesus: Boolean;
    Strong: String;
    XNote: Boolean;          { rkNote: a cross reference note }
    Level: Integer;          { rkHead }
  end;
  TRuns = array of TRun;

  TVerse = record
    Chapter, Verse: Integer;
    Runs: TRuns;
  end;
  TVerses = array of TVerse;

  TRefResult = record
    Lbl: String;
    Verses: TVerses;
  end;
  TRefResults = array of TRefResult;

{ runs of blanks become one blank }
function Squeeze(const S: String): String;
{ en and em dashes become '-' }
procedure FixDashes(var S: String);
{ "First John" -> "1 John", "2nd Peter" -> "2 Peter" }
function Ordinal(const N: String): String;
{ "John 3:16-18; Rom 8" -> ranges (at most MaxRefs of them); the book names are those of the module B }
function ParseRefs(B: AbsBibPtr; const Text: String; MaxRefs: Integer; out Out: TRanges; out Err: String): Boolean;
{ "John 3:16-18", "Romans 8", "Jude" ... with the module's own book names }
function RangeLabel(B: AbsBibPtr; const R: TRange): String;
{ the same with the usual English book names ("3 John", "Revelation", "Psalm 23"), whatever the module calls them }
function DisplayLabel(B: AbsBibPtr; const R: TRange): String;
{ "Revelation" for book 66 ... '' outside 1..66 }
function DisplayBookName(Book: Integer): String;

procedure PushRun(var A: TRuns; const R: TRun);
{ the events of MkpToEvents as runs: text with its styling, notes and headings as runs of their own }
procedure EventsToRuns(const Ev: String; var A: TRuns);
{ a text run that starts with a pilcrow (the paragraph mark some modules keep in the text) becomes a paragraph break }
procedure PilcrowToPara(var A: TRuns);
{ trims the verse's text: leading blank of the first and trailing blank of the last text run }
procedure TidyRuns(var A: TRuns);
{ the text of the runs without notes, headings and markup }
function PlainOf(const A: TRuns): String;
{ fetches the verses of the ranges, up to Limit in all; Trunc is set when there were more }
procedure CollectVerses(B: AbsBibPtr; const Ranges: TRanges; Limit: Integer; out Res: TRefResults; out Trunc: Boolean);

implementation

uses MKBibMkp;

{ runs of blanks become one blank }
function Squeeze(const S: String): String;
var i: Integer; Blank: Boolean;
begin
  Result := '';
  Blank := False;
  for i := 1 to Length(S) do
    if S[i] in [' ', #9, #10, #13] then Blank := True
    else
    begin
      if Blank then Result := Result + ' ';
      Blank := False;
      Result := Result + S[i];
    end;
  if Blank then Result := Result + ' ';
end;


procedure FixDashes(var S: String);
begin
  S := StringReplace(S, #$E2#$80#$93, '-', [rfReplaceAll]);    { en dash }
  S := StringReplace(S, #$E2#$80#$94, '-', [rfReplaceAll]);    { em dash }
end;

{ "3", "3:16", "3:16-18", "3:16-4:2", "3-5", then ",18", ",20-22": the numbers after the book name }
function ParseTail(B: AbsBibPtr; Book: Integer; const Tail: String; var Out: TRanges; out Err: String): Boolean;
var
  Segs: TStringList;
  i, P, A, Bn, Cc, Dd, CurCh: Integer;
  S, Left, Right: String;
  OneCh, ChapterMode: Boolean;

  procedure Add(c1, v1, c2, v2: Integer);
  begin
    SetLength(Out, Length(Out) + 1);
    Out[High(Out)].Book := Book;
    Out[High(Out)].C1 := c1; Out[High(Out)].V1 := v1;
    Out[High(Out)].C2 := c2; Out[High(Out)].V2 := v2;
    Out[High(Out)].Lbl := '';
  end;

  function Num(const T: String): Integer;
  begin
    Result := StrToIntDef(Trim(T), -1);
  end;

  { "c:v" -> c, v ;  "v" alone -> c = -1 }
  procedure Split(const T: String; out c, v: Integer);
  var Q: Integer;
  begin
    Q := Pos(':', T);
    if Q = 0 then begin c := -1; v := Num(T); end
    else begin c := Num(Copy(T, 1, Q - 1)); v := Num(Copy(T, Q + 1, MaxInt)); end;
  end;

begin
  Result := False;
  Err := '';
  OneCh := B^.GetChapterCount(Book) = 1;
  if Trim(Tail) = '' then
  begin
    Add(1, 0, B^.GetChapterCount(Book), 0);
    Result := True;
    Exit;
  end;
  Segs := TStringList.Create;
  try
    Segs.Delimiter := ',';
    Segs.StrictDelimiter := True;
    Segs.DelimitedText := Tail;
    CurCh := -1;
    ChapterMode := False;
    for i := 0 to Segs.Count - 1 do
    begin
      S := StringReplace(Trim(Segs[i]), ' ', '', [rfReplaceAll]);
      if S = '' then Continue;
      P := Pos('-', S);
      if P = 0 then begin Left := S; Right := ''; end
      else begin Left := Copy(S, 1, P - 1); Right := Copy(S, P + 1, MaxInt); end;
      if (Left = '') or ((P > 0) and (Right = '')) then begin Err := 'cannot read "' + Tail + '"'; Exit; end;
      Split(Left, A, Bn);          { A = chapter or -1;  Bn = verse (or the chapter when A = -1) }
      if (Bn < 0) or ((A < 0) and (Pos(':', Left) > 0)) then begin Err := 'cannot read "' + Tail + '"'; Exit; end;
      if A >= 0 then
      begin
        { c:v ... }
        CurCh := A; ChapterMode := False;
        if Right = '' then Add(A, Bn, A, Bn)
        else
        begin
          Split(Right, Cc, Dd);
          if Dd < 0 then begin Err := 'cannot read "' + Tail + '"'; Exit; end;
          if Cc < 0 then Add(A, Bn, A, Dd) else Add(A, Bn, Cc, Dd);
        end;
      end
      else if (i = 0) and not OneCh then
      begin
        { a chapter, or chapters a-b }
        CurCh := Bn; ChapterMode := True;
        if Right = '' then Add(Bn, 0, Bn, 0)
        else
        begin
          Cc := Num(Right);
          if Cc < 0 then begin Err := 'cannot read "' + Tail + '"'; Exit; end;
          Add(Bn, 0, Cc, 0);
        end;
      end
      else
      begin
        { a verse (or verses) of the chapter in force; a chapter again after "3,5" }
        if OneCh then CurCh := 1;
        if CurCh < 0 then begin Err := 'cannot read "' + Tail + '"'; Exit; end;
        if ChapterMode then
        begin
          if Right = '' then Add(Bn, 0, Bn, 0) else Add(Bn, 0, Num(Right), 0);
        end
        else if Right = '' then Add(CurCh, Bn, CurCh, Bn)
        else
        begin
          Cc := Num(Right);
          if Cc < 0 then begin Err := 'cannot read "' + Tail + '"'; Exit; end;
          Add(CurCh, Bn, CurCh, Cc);
        end;
      end;
    end;
  finally
    Segs.Free;
  end;
  Result := Length(Out) > 0;
  if not Result then Err := 'cannot read "' + Tail + '"';
end;

function LabelWithName(B: AbsBibPtr; const R: TRange; const N: String): String;
begin
  if R.V1 = 0 then
  begin
    if (R.C1 = 1) and (R.C2 = B^.GetChapterCount(R.Book)) and (R.C1 <> R.C2) then Result := N
    else if R.C1 = R.C2 then Result := N + ' ' + IntToStr(R.C1)
    else Result := N + ' ' + IntToStr(R.C1) + '-' + IntToStr(R.C2);
  end
  else if (R.C1 = R.C2) and (R.V1 = R.V2) then Result := N + ' ' + IntToStr(R.C1) + ':' + IntToStr(R.V1)
  else if R.C1 = R.C2 then Result := N + ' ' + IntToStr(R.C1) + ':' + IntToStr(R.V1) + '-' + IntToStr(R.V2)
  else Result := N + ' ' + IntToStr(R.C1) + ':' + IntToStr(R.V1) + '-' + IntToStr(R.C2) + ':' + IntToStr(R.V2);
end;

function RangeLabel(B: AbsBibPtr; const R: TRange): String;
begin
  Result := LabelWithName(B, R, B^.GetBookName(R.Book));
end;

const
  DisplayNames: array[1..66] of String = (
    'Genesis', 'Exodus', 'Leviticus', 'Numbers', 'Deuteronomy', 'Joshua', 'Judges', 'Ruth', '1 Samuel', '2 Samuel',
    '1 Kings', '2 Kings', '1 Chronicles', '2 Chronicles', 'Ezra', 'Nehemiah', 'Esther', 'Job', 'Psalms', 'Proverbs',
    'Ecclesiastes', 'Song of Solomon', 'Isaiah', 'Jeremiah', 'Lamentations', 'Ezekiel', 'Daniel', 'Hosea', 'Joel', 'Amos',
    'Obadiah', 'Jonah', 'Micah', 'Nahum', 'Habakkuk', 'Zephaniah', 'Haggai', 'Zechariah', 'Malachi',
    'Matthew', 'Mark', 'Luke', 'John', 'Acts', 'Romans', '1 Corinthians', '2 Corinthians', 'Galatians', 'Ephesians',
    'Philippians', 'Colossians', '1 Thessalonians', '2 Thessalonians', '1 Timothy', '2 Timothy', 'Titus', 'Philemon',
    'Hebrews', 'James', '1 Peter', '2 Peter', '1 John', '2 John', '3 John', 'Jude', 'Revelation');

function DisplayBookName(Book: Integer): String;
begin
  if (Book >= 1) and (Book <= 66) then Result := DisplayNames[Book] else Result := '';
end;

function DisplayLabel(B: AbsBibPtr; const R: TRange): String;
var N: String;
begin
  N := DisplayBookName(R.Book);
  if N = '' then Exit(RangeLabel(B, R));
  { one psalm, or verses of one: "Psalm 23", "Psalm 23:1-4"; the whole book or several chapters: "Psalms" }
  if (R.Book = 19) and ((R.V1 > 0) or (R.C1 = R.C2)) then N := 'Psalm';
  Result := LabelWithName(B, R, N);
end;


{ "First John" -> "1 John", "2nd Peter" -> "2 Peter" }
function Ordinal(const N: String): String;
const
  Words: array[1..6] of String = ('first ', 'second ', 'third ', '1st ', '2nd ', '3rd ');
var i: Integer; L: String;
begin
  Result := N;
  L := LowerCase(N);
  for i := 1 to 6 do
    if Copy(L, 1, Length(Words[i])) = Words[i] then
    begin
      Result := IntToStr(((i - 1) mod 3) + 1) + ' ' + Copy(N, Length(Words[i]) + 1, MaxInt);
      Exit;
    end;
end;

{ "John 3:16-18; Rom 8" -> ranges }
function ParseRefs(B: AbsBibPtr; const Text: String; MaxRefs: Integer; out Out: TRanges; out Err: String): Boolean;
var
  Parts: TStringList;
  i, P, Book, N0: Integer;
  S, Name, Tail: String;
  Cnt: Integer;
begin
  Result := False;
  Err := '';
  SetLength(Out, 0);
  S := Text;
  FixDashes(S);
  { "Ps 23.1": a dot between digits is a colon }
  for i := 2 to Length(S) - 1 do
    if (S[i] = '.') and (S[i - 1] in ['0'..'9']) and (S[i + 1] in ['0'..'9']) then S[i] := ':';
  Parts := TStringList.Create;
  try
    Parts.Delimiter := ';';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := S;
    Cnt := 0;
    for i := 0 to Parts.Count - 1 do
    begin
      S := Trim(Parts[i]);
      if S = '' then Continue;
      Inc(Cnt);
      if Cnt > MaxRefs then begin Err := 'too many references (at most ' + IntToStr(MaxRefs) + ')'; Exit; end;
      P := Length(S);
      while (P > 0) and (S[P] in ['0'..'9', ':', ',', '-', ' ']) do Dec(P);
      Name := Trim(Copy(S, 1, P));
      Tail := Trim(Copy(S, P + 1, MaxInt));
      if Name = '' then begin Err := 'no book name in "' + S + '"'; Exit; end;
      Book := B^.FindBook(Ordinal(Name));
      if Book = 0 then begin Err := 'unknown book "' + Name + '"'; Exit; end;
      N0 := Length(Out);
      if not ParseTail(B, Book, Tail, Out, Err) then Exit;
      while N0 <= High(Out) do
      begin
        if (Out[N0].C1 < 1) or (Out[N0].C1 > B^.GetChapterCount(Book)) or
           (Out[N0].C2 < Out[N0].C1) or (Out[N0].C2 > B^.GetChapterCount(Book)) then
        begin
          Err := B^.GetBookName(Book) + ' has no such chapter';
          Exit;
        end;
        Out[N0].Lbl := RangeLabel(B, Out[N0]);
        Inc(N0);
      end;
    end;
  finally
    Parts.Free;
  end;
  Result := Length(Out) > 0;
  if not Result then Err := 'no reference given';
end;


{ ================================================================ verse runs }

procedure PushRun(var A: TRuns; const R: TRun);
begin
  SetLength(A, Length(A) + 1);
  A[High(A)] := R;
end;

{ the events of MkpToEvents as runs: text with its styling, notes and headings as runs of their own }
procedure EventsToRuns(const Ev: String; var A: TRuns);
var
  Lines: TStringList;
  i, P: Integer;
  Code, Arg: String;
  Ital, Bold, Jes, InNote, InHead, XNote, InXref: Boolean;
  Strong, NoteTxt, HeadTxt: String;
  HeadLevel, Last: Integer;
  R: TRun;
begin
  Ital := False; Bold := False; Jes := False; InNote := False; InHead := False; XNote := False; InXref := False;
  Strong := ''; NoteTxt := ''; HeadTxt := ''; HeadLevel := 0;
  Lines := TStringList.Create;
  try
    Lines.Text := Ev;
    for i := 0 to Lines.Count - 1 do
    begin
      P := Pos(#9, Lines[i]);
      if P = 0 then begin Code := Lines[i]; Arg := ''; end
      else begin Code := Copy(Lines[i], 1, P - 1); Arg := Copy(Lines[i], P + 1, MaxInt); end;
      if Code = 'T' then
      begin
        if InNote then begin if (not InXref) or XNote then NoteTxt := NoteTxt + Arg end
        else if InHead then HeadTxt := HeadTxt + Arg
        else if Arg <> '' then
        begin
          Last := High(A);
          if (Last >= 0) and (A[Last].Kind = rkText) and (A[Last].Ital = Ital) and (A[Last].Bold = Bold) and
             (A[Last].Jesus = Jes) and (A[Last].Strong = Strong) then
            A[Last].Txt := A[Last].Txt + Arg
          else
          begin
            R.Kind := rkText; R.Txt := Arg; R.Ital := Ital; R.Bold := Bold; R.Jesus := Jes;
            R.Strong := Strong; R.XNote := False; R.Level := 0;
            PushRun(A, R);
          end;
        end;
      end
      else if Code = 'P' then begin R.Kind := rkPara; R.Txt := ''; R.Ital := False; R.Bold := False; R.Jesus := False; R.Strong := ''; R.XNote := False; R.Level := 0; PushRun(A, R); end
      else if Code = 'L' then begin R.Kind := rkLine; R.Txt := ''; R.Ital := False; R.Bold := False; R.Jesus := False; R.Strong := ''; R.XNote := False; R.Level := 0; PushRun(A, R); end
      else if Code = 'I+' then Ital := True
      else if Code = 'I-' then Ital := False
      else if Code = 'B+' then Bold := True
      else if Code = 'B-' then Bold := False
      else if Code = 'J+' then Jes := True
      else if Code = 'J-' then Jes := False
      else if Code = 'X+' then InXref := True
      else if Code = 'X-' then InXref := False
      else if Code = 'W+' then Strong := Arg
      else if Code = 'W-' then Strong := ''
      else if Code = 'N+' then begin InNote := True; NoteTxt := ''; XNote := Arg = '1'; end
      else if Code = 'N-' then
      begin
        InNote := False;
        NoteTxt := Trim(Squeeze(NoteTxt));
        if NoteTxt <> '' then
        begin
          R.Kind := rkNote; R.Txt := NoteTxt; R.Ital := False; R.Bold := False; R.Jesus := False;
          R.Strong := ''; R.XNote := XNote; R.Level := 0;
          PushRun(A, R);
        end;
      end
      else if Code = 'H+' then begin InHead := True; HeadTxt := ''; HeadLevel := StrToIntDef(Arg, 1); end
      else if Code = 'H-' then
      begin
        InHead := False;
        HeadTxt := Trim(Squeeze(HeadTxt));
        if HeadTxt <> '' then
        begin
          R.Kind := rkHead; R.Txt := HeadTxt; R.Ital := False; R.Bold := False; R.Jesus := False;
          R.Strong := ''; R.XNote := False; R.Level := HeadLevel;
          PushRun(A, R);
        end;
      end;
    end;
  finally
    Lines.Free;
  end;
end;

{ a text run that starts with a pilcrow (the paragraph mark some modules keep in the text) becomes a paragraph break }
procedure PilcrowToPara(var A: TRuns);
var
  N: TRuns;
  i: Integer;
  R, P: TRun;
begin
  SetLength(N, 0);
  for i := 0 to High(A) do
  begin
    R := A[i];
    if (R.Kind = rkText) and (Copy(TrimLeft(R.Txt), 1, 2) = #$C2#$B6) then
    begin
      R.Txt := TrimLeft(Copy(TrimLeft(R.Txt), 3, MaxInt));
      P := R;
      P.Kind := rkPara; P.Txt := ''; P.Strong := ''; P.Ital := False; P.Bold := False; P.Jesus := False;
      PushRun(N, P);
      if R.Txt <> '' then PushRun(N, R);
    end
    else PushRun(N, R);
  end;
  A := N;
end;

{ trims the verse's text: leading blank of the first and trailing blank of the last text run }
procedure TidyRuns(var A: TRuns);
var i: Integer;
begin
  for i := 0 to High(A) do
    if A[i].Kind = rkText then begin A[i].Txt := TrimLeft(A[i].Txt); if A[i].Txt <> '' then Break; end;
  for i := High(A) downto 0 do
    if A[i].Kind = rkText then begin A[i].Txt := TrimRight(A[i].Txt); if A[i].Txt <> '' then Break; end;
end;

function PlainOf(const A: TRuns): String;
var i: Integer; Gap: Boolean; T: String;
begin
  Result := '';
  Gap := False;      { a note came between two pieces of text that touch: words must not run together }
  for i := 0 to High(A) do
    case A[i].Kind of
      rkText:
        begin
          T := A[i].Txt;
          if Gap and (Result <> '') and (Result[Length(Result)] <> ' ') and (T <> '') and
             not (T[1] in [' ', ',', '.', ';', ':', '!', '?', ')', ']']) and (Copy(T, 1, 3) <> #$E2#$80#$9D) and
             (Copy(T, 1, 3) <> #$E2#$80#$99) and (Copy(T, 1, 2) <> #$C2#$BB) then Result := Result + ' ';
          Gap := False;
          Result := Result + T;
        end;
      rkNote: Gap := True;
      rkLine, rkPara: if (Result <> '') and (Result[Length(Result)] <> ' ') then Result := Result + ' ';
    end;
  Result := Trim(Squeeze(Result));
end;


{ fetches the verses of the ranges, up to Limit in all; Trunc is set when there were more }
procedure CollectVerses(B: AbsBibPtr; const Ranges: TRanges; Limit: Integer; out Res: TRefResults; out Trunc: Boolean);
var
  r, c, v, V1, V2, N, Total: Integer;
  Raw, Hd: String;
  Item: TVerse;
  HRuns: TRuns;
  h: Integer;
begin
  SetLength(Res, 0);
  Trunc := False;
  Total := 0;
  for r := 0 to High(Ranges) do
  begin
    SetLength(Res, Length(Res) + 1);
    Res[High(Res)].Lbl := Ranges[r].Lbl;
    SetLength(Res[High(Res)].Verses, 0);
    for c := Ranges[r].C1 to Ranges[r].C2 do
    begin
      if (c = Ranges[r].C1) and (Ranges[r].V1 > 0) then V1 := Ranges[r].V1 else V1 := 1;
      N := B^.GetVerseCount(Ranges[r].Book, c);
      if (c = Ranges[r].C2) and (Ranges[r].V2 > 0) and (Ranges[r].V2 < N) then V2 := Ranges[r].V2 else V2 := N;
      for v := V1 to V2 do
      begin
        if not B^.SetRef(Ranges[r].Book, c, v) then Continue;
        if not B^.VerseExists then Continue;
        Raw := B^.GetRawVerse;
        if Raw = '' then Continue;
        if Total >= Limit then begin Trunc := True; Exit; end;
        Item.Chapter := c;
        Item.Verse := v;
        SetLength(Item.Runs, 0);
        if v = 1 then
        begin
          Hd := B^.GetHeading;
          if Hd <> '' then
          begin
            { only the headings of the chapter introduction; the rest (speaker labels ...) is not verse text }
            SetLength(HRuns, 0);
            EventsToRuns(MkpToEvents(Hd, B^.GetMkpFormat), HRuns);
            for h := 0 to High(HRuns) do
              if HRuns[h].Kind = rkHead then PushRun(Item.Runs, HRuns[h]);
          end;
        end;
        EventsToRuns(MkpToEvents(Raw, B^.GetMkpFormat), Item.Runs);
        PilcrowToPara(Item.Runs);
        TidyRuns(Item.Runs);
        SetLength(Res[High(Res)].Verses, Length(Res[High(Res)].Verses) + 1);
        Res[High(Res)].Verses[High(Res[High(Res)].Verses)] := Item;
        Inc(Total);
      end;
    end;
  end;
end;

end.
