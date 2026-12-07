unit mkbibweb;
{$mode objfpc}{$H+}
{ The engine of mkbible-web: Bible passages for web pages.

  A configuration (which modules may be served, limits), a reference parser that accepts what people type
  ("John 3:16-18; Rom 8", "1 Cor 13", "Jude 5", "Ps 23.1-6"), and renderers that turn the verses of a
  module into JSON (plain text plus styled runs), HTML (stable mkb- class names) or plain text.  The
  CGI program (mkbibleweb.pas) is a thin shell around HandleRequest.

  Only modules listed in the configuration are ever opened, whatever else is installed.  The module name
  comes from the request and is matched against that list, never used as a path. }

interface

uses SysUtils, Classes;

type
  TWebMod = record
    Name: String;              { the module's name, as its conf file }
    Aliases: TStringArray;     { other names the request may use }
    Conf: String;              { path of the conf file, '' when it is not installed }
  end;

  TWebConfig = record
    Paths: TStringArray;       { module roots (each has mods.d and modules) }
    Mods: array of TWebMod;    { the modules that may be served }
    Default: String;           { module used when a request names none }
    MaxVerses: Integer;        { most verses in one answer }
    MaxRefs: Integer;          { most references in one request }
    Cors: String;              { Access-Control-Allow-Origin, '' = none }
    CacheSecs: Integer;        { Cache-Control max-age }
    MaxResults: Integer;       { most hits in one /search answer }
    SearchOn: Boolean;         { search = 1: the /search request is answered }
    SearchRegex: Boolean;      { search_regex = 1: mode=regex is allowed (a regular expression can be slow) }
    SearchSecs: Integer;       { search_secs: a search stops after this long and says so }
    StrongsUrl: String;        { link for a Strong's number, %s is the number; '' = no link }
    GreekDict, HebrewDict: String;       { names of the Strong's dictionaries (strongs_greek, strongs_hebrew) }
    GreekConf, HebrewConf: String;       { their conf files, '' when not installed }
  end;

  TWebReply = record
    Status: Integer;
    ContentType: String;
    Body: String;
  end;

function LoadWebConfig(const FileName: String; out C: TWebConfig; out Err: String): Boolean;
function CheckWebConfig(const C: TWebConfig; Report: TStrings): Boolean;
procedure ParseQuery(const Q: String; Params: TStrings);
procedure HandleRequest(const C: TWebConfig; Params: TStrings; const Endpoint: String; out R: TWebReply);

implementation

uses RegExpr, MKBibMod, MKBibAbs, MKBibAny, MKBibMkp, MKBibDic, MKDicAny;

{ ================================================================ text helpers }

function JsonStr(const S: String): String;
var i: Integer; Ch: Char;
begin
  Result := '"';
  for i := 1 to Length(S) do
  begin
    Ch := S[i];
    case Ch of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
      #12: Result := Result + '\f';
      #0..#7, #11, #14..#31: Result := Result + '\u00' + IntToHex(Ord(Ch), 2);
    else Result := Result + Ch;
    end;
  end;
  Result := Result + '"';
end;

function HtmlEsc(const S: String): String;
var i: Integer;
begin
  Result := '';
  for i := 1 to Length(S) do
    case S[i] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': Result := Result + '&quot;';
    else Result := Result + S[i];
    end;
end;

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

function Flag(Params: TStrings; const Name: String; Def: Boolean): Boolean;
var V: String;
begin
  V := LowerCase(Params.Values[Name]);
  if V = '' then Result := Def
  else Result := not ((V = '0') or (V = 'no') or (V = 'false') or (V = 'off'));
end;

procedure ParseQuery(const Q: String; Params: TStrings);
var
  i: Integer;
  Key, Val, Cur: String;
  InVal: Boolean;

  procedure Push;
  begin
    if Key <> '' then Params.Add(LowerCase(Key) + '=' + Val);
    Key := ''; Val := '';
  end;

begin
  Key := ''; Val := ''; InVal := False;
  i := 1;
  while i <= Length(Q) do
  begin
    case Q[i] of
      '&':
        begin Push; InVal := False; end;
      '=':
        if InVal then Val := Val + '=' else InVal := True;
      '+':
        if InVal then Val := Val + ' ' else Key := Key + ' ';
      '%':
        begin
          if (i + 2 <= Length(Q)) and (StrToIntDef('$' + Copy(Q, i + 1, 2), -1) >= 0) then
          begin
            Cur := Chr(StrToInt('$' + Copy(Q, i + 1, 2)));
            Inc(i, 2);
          end
          else Cur := '%';
          if InVal then Val := Val + Cur else Key := Key + Cur;
        end;
    else
      if InVal then Val := Val + Q[i] else Key := Key + Q[i];
    end;
    Inc(i);
  end;
  Push;
end;

{ ================================================================ configuration }

function SplitWords(const S: String): TStringArray;
var L: TStringList; i: Integer;
begin
  L := TStringList.Create;
  try
    L.Delimiter := ' ';
    L.StrictDelimiter := True;
    L.DelimitedText := Trim(StringReplace(S, #9, ' ', [rfReplaceAll]));
    SetLength(Result, 0);
    for i := 0 to L.Count - 1 do
      if L[i] <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := L[i];
      end;
  finally
    L.Free;
  end;
end;

{ the conf file of a module in a module root, found by name without regard to case; '' if there is none }
function FindConf(const Root, Name: String): String;
var SR: TSearchRec; Dir: String;
begin
  Result := '';
  Dir := IncludeTrailingPathDelimiter(Root) + 'mods.d' + PathDelim;
  if FindFirst(Dir + '*.conf', faAnyFile, SR) = 0 then
  begin
    repeat
      if LowerCase(ChangeFileExt(SR.Name, '')) = LowerCase(Name) then Result := Dir + SR.Name;
    until (Result <> '') or (FindNext(SR) <> 0);
    FindClose(SR);
  end;
end;

function LoadWebConfig(const FileName: String; out C: TWebConfig; out Err: String): Boolean;
var
  L: TStringList;
  i, P, N: Integer;
  Line, K, V: String;
  W: TStringArray;
  Home: String;

  procedure AddPath(const S: String);
  begin
    SetLength(C.Paths, Length(C.Paths) + 1);
    C.Paths[High(C.Paths)] := S;
  end;

begin
  Result := False;
  Err := '';
  SetLength(C.Paths, 0);
  SetLength(C.Mods, 0);
  C.Default := '';
  C.MaxVerses := 200;
  C.MaxRefs := 10;
  C.Cors := '*';
  C.CacheSecs := 86400;
  C.MaxResults := 50;
  C.SearchOn := True;
  C.SearchRegex := False;
  C.SearchSecs := 5;
  C.StrongsUrl := '';
  C.GreekDict := ''; C.HebrewDict := ''; C.GreekConf := ''; C.HebrewConf := '';
  L := TStringList.Create;
  try
    try
      L.LoadFromFile(FileName);
    except
      Err := 'cannot read ' + FileName;
      Exit;
    end;
    for i := 0 to L.Count - 1 do
    begin
      Line := Trim(L[i]);
      if (Line = '') or (Line[1] = '#') or (Line[1] = ';') then Continue;
      P := Pos('=', Line);
      if P = 0 then begin Err := 'line ' + IntToStr(i + 1) + ': expected key = value'; Exit; end;
      K := LowerCase(Trim(Copy(Line, 1, P - 1)));
      V := Trim(Copy(Line, P + 1, MaxInt));
      if K = 'path' then AddPath(V)
      else if K = 'module' then
      begin
        W := SplitWords(V);
        if Length(W) = 0 then begin Err := 'line ' + IntToStr(i + 1) + ': module needs a name'; Exit; end;
        N := Length(C.Mods);
        SetLength(C.Mods, N + 1);
        C.Mods[N].Name := W[0];
        C.Mods[N].Conf := '';
        SetLength(C.Mods[N].Aliases, Length(W) - 1);
        for P := 1 to High(W) do C.Mods[N].Aliases[P - 1] := W[P];
      end
      else if K = 'default' then C.Default := V
      else if K = 'max_verses' then C.MaxVerses := StrToIntDef(V, C.MaxVerses)
      else if K = 'max_refs' then C.MaxRefs := StrToIntDef(V, C.MaxRefs)
      else if K = 'cors' then C.Cors := V
      else if K = 'cache' then C.CacheSecs := StrToIntDef(V, C.CacheSecs)
      else if K = 'max_results' then C.MaxResults := StrToIntDef(V, C.MaxResults)
      else if K = 'search' then C.SearchOn := Pos(LowerCase(V), '1 yes true on') > 0
      else if K = 'search_regex' then C.SearchRegex := Pos(LowerCase(V), '1 yes true on') > 0
      else if K = 'search_secs' then C.SearchSecs := StrToIntDef(V, C.SearchSecs)
      else if K = 'strongs_url' then C.StrongsUrl := V
      else if K = 'strongs_greek' then C.GreekDict := V
      else if K = 'strongs_hebrew' then C.HebrewDict := V
      else begin Err := 'line ' + IntToStr(i + 1) + ': unknown setting ' + K; Exit; end;
    end;
  finally
    L.Free;
  end;
  if Length(C.Paths) = 0 then
  begin
    Home := GetEnvironmentVariable('HOME');
    if Home <> '' then AddPath(IncludeTrailingPathDelimiter(Home) + '.sword');
    AddPath('/usr/share/sword');
  end;
  for N := 0 to High(C.Mods) do
    for i := 0 to High(C.Paths) do
      if C.Mods[N].Conf = '' then C.Mods[N].Conf := FindConf(C.Paths[i], C.Mods[N].Name);
  for i := 0 to High(C.Paths) do
  begin
    if (C.GreekConf = '') and (C.GreekDict <> '') then C.GreekConf := FindConf(C.Paths[i], C.GreekDict);
    if (C.HebrewConf = '') and (C.HebrewDict <> '') then C.HebrewConf := FindConf(C.Paths[i], C.HebrewDict);
  end;
  if Length(C.Mods) = 0 then begin Err := 'no module lines: nothing to serve'; Exit; end;
  if C.Default = '' then C.Default := C.Mods[0].Name;
  if C.MaxVerses < 1 then C.MaxVerses := 1;
  if C.MaxRefs < 1 then C.MaxRefs := 1;
  if C.MaxResults < 1 then C.MaxResults := 1;
  if C.SearchSecs < 1 then C.SearchSecs := 1;
  Result := True;
end;

function CheckWebConfig(const C: TWebConfig; Report: TStrings): Boolean;
var i: Integer; B: AbsBibPtr; Ok: Boolean;
begin
  Result := True;
  for i := 0 to High(C.Mods) do
    if C.Mods[i].Conf = '' then
    begin
      Report.Add('MISSING  ' + C.Mods[i].Name + ': no conf file in any path');
      Result := False;
    end
    else
    begin
      B := NewBibObj(C.Mods[i].Conf);
      Ok := B^.OpenBible = bibOk;
      if Ok then
      begin
        Report.Add('ok       ' + C.Mods[i].Name + '  ' + B^.GetDescription + '  [' + B^.GetCopyright + ']');
        B^.CloseBible;
      end
      else
      begin
        Report.Add('CANNOT OPEN  ' + C.Mods[i].Name + ' (' + C.Mods[i].Conf + ')');
        Result := False;
      end;
      FreeBibObj(B);
    end;
  if C.GreekDict <> '' then
    if C.GreekConf = '' then begin Report.Add('MISSING  Strong''s Greek dictionary ' + C.GreekDict); Result := False; end
    else Report.Add('ok       Strong''s Greek: ' + C.GreekDict);
  if C.HebrewDict <> '' then
    if C.HebrewConf = '' then begin Report.Add('MISSING  Strong''s Hebrew dictionary ' + C.HebrewDict); Result := False; end
    else Report.Add('ok       Strong''s Hebrew: ' + C.HebrewDict);
  Report.Add('default module: ' + C.Default);
end;

{ index of the served module a request name means, -1 if none (an unknown or not installed module) }
function FindServed(const C: TWebConfig; const Name: String): Integer;
var i, j: Integer; N: String;
begin
  Result := -1;
  N := LowerCase(Trim(Name));
  if N = '' then Exit;
  for i := 0 to High(C.Mods) do
  begin
    if C.Mods[i].Conf = '' then Continue;
    if LowerCase(C.Mods[i].Name) = N then begin Result := i; Exit; end;
    for j := 0 to High(C.Mods[i].Aliases) do
      if LowerCase(C.Mods[i].Aliases[j]) = N then begin Result := i; Exit; end;
  end;
end;

{ ================================================================ references }

type
  TRange = record
    Book, C1, V1, C2, V2: Integer;     { V1 = 0: from the start of C1;  V2 = 0: to the end of C2 }
    Lbl: String;
  end;
  TRanges = array of TRange;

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

function RangeLabel(B: AbsBibPtr; const R: TRange): String;
var N: String;
begin
  N := B^.GetBookName(R.Book);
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

{ the chapter before the first and the one after the last chapter of a range, '' at the ends of the Bible }
procedure NavLabels(B: AbsBibPtr; const R: TRange; out Prev, Next: String);
var Bk, Ch: Integer;
begin
  Prev := ''; Next := '';
  Bk := R.Book; Ch := R.C1 - 1;
  if Ch < 1 then
  begin
    Dec(Bk);
    if Bk >= 1 then Ch := B^.GetChapterCount(Bk);
  end;
  if (Bk >= 1) and (Ch >= 1) then Prev := B^.GetBookName(Bk) + ' ' + IntToStr(Ch);
  Bk := R.Book; Ch := R.C2 + 1;
  if Ch > B^.GetChapterCount(Bk) then begin Inc(Bk); Ch := 1; end;
  if Bk <= B^.GetBookCount then Next := B^.GetBookName(Bk) + ' ' + IntToStr(Ch);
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

type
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

{ ================================================================ renderers }

function RunsJson(const A: TRuns): String;
var i: Integer; S: String;
begin
  Result := '[';
  for i := 0 to High(A) do
  begin
    if i > 0 then Result := Result + ',';
    case A[i].Kind of
      rkText:
        begin
          S := '{"t":' + JsonStr(A[i].Txt);
          if A[i].Ital then S := S + ',"i":1';
          if A[i].Bold then S := S + ',"b":1';
          if A[i].Jesus then S := S + ',"j":1';
          if A[i].Strong <> '' then S := S + ',"s":' + JsonStr(A[i].Strong);
          Result := Result + S + '}';
        end;
      rkPara: Result := Result + '{"p":1}';
      rkLine: Result := Result + '{"l":1}';
      rkNote: Result := Result + '{"note":' + JsonStr(A[i].Txt) + ',"x":' + IntToStr(Ord(A[i].XNote)) + '}';
      rkHead: Result := Result + '{"h":' + JsonStr(A[i].Txt) + ',"level":' + IntToStr(A[i].Level) + '}';
    end;
  end;
  Result := Result + ']';
end;

type
  THtmlOpts = record
    Numbers, Notes, Strongs, Headings, Woj, VerseLines: Boolean;
    StrongsUrl: String;
  end;

function StrongLink(const O: THtmlOpts; const Nums, Inner: String): String;
var W: TStringArray; Href: String;
begin
  Href := '';
  if O.StrongsUrl <> '' then
  begin
    W := SplitWords(Nums);
    if Length(W) > 0 then Href := ' href="' + HtmlEsc(StringReplace(O.StrongsUrl, '%s', W[0], [])) + '"';
  end;
  { a link only when there is somewhere to go; otherwise a span, which a page's link styles do not touch }
  if Href = '' then Result := '<span class="mkb-strong" data-strong="' + HtmlEsc(Nums) + '">' + Inner + '</span>'
  else Result := '<a class="mkb-strong" data-strong="' + HtmlEsc(Nums) + '"' + Href + '>' + Inner + '</a>';
end;


{ the verses as HTML: paragraphs of verses with numbers, headings between them; every tag is closed inside the run that opened it }
function VersesHtml(const V: TVerses; const O: THtmlOpts): String;
var
  i, j: Integer;
  T, Num: String;
  R: TRun;
  POpen, HasText, NumPending, WojOpen: Boolean;

  procedure CloseWoj;
  begin
    if WojOpen then begin Result := Result + '</span>'; WojOpen := False; end;
  end;

  procedure OpenP;
  begin
    if not POpen then begin Result := Result + '<p class="mkb-p">'; POpen := True; HasText := False; end;
  end;

  procedure CloseP;
  begin
    CloseWoj;
    if POpen then begin Result := Result + '</p>' + #10; POpen := False; end;
  end;

  procedure PutNumber;
  begin
    if not NumPending then Exit;
    NumPending := False;
    if not O.Numbers then Exit;
    CloseWoj;
    if HasText then Result := Result + ' ';
    Result := Result + '<sup class="mkb-vn">' + Num + '</sup> ';
  end;

begin
  Result := '';
  POpen := False; HasText := False; WojOpen := False;
  for i := 0 to High(V) do
  begin
    if (V[i].Verse = 1) and (i > 0) then Num := IntToStr(V[i].Chapter) + ':1' else Num := IntToStr(V[i].Verse);
    NumPending := True;
    if O.VerseLines then CloseP;
    for j := 0 to High(V[i].Runs) do
    begin
      R := V[i].Runs[j];
      case R.Kind of
        rkHead:
          if O.Headings then
          begin
            CloseP;
            Result := Result + '<h4 class="mkb-head">' + HtmlEsc(R.Txt) + '</h4>' + #10;
          end;
        rkPara: CloseP;
        rkLine: if POpen then Result := Result + '<br>';
        rkNote:
          if O.Notes then
          begin
            OpenP;
            PutNumber;
            if R.XNote then Result := Result + '<sup class="mkb-note mkb-xref" title="' + HtmlEsc(R.Txt) + '">&#8224;</sup>'
            else Result := Result + '<sup class="mkb-note" title="' + HtmlEsc(R.Txt) + '">*</sup>';
          end;
        rkText:
          begin
            OpenP;
            PutNumber;
            T := HtmlEsc(R.Txt);
            if R.Ital then T := '<i class="mkb-add">' + T + '</i>';
            if R.Bold then T := '<b>' + T + '</b>';
            if R.Jesus and not O.Woj then R.Jesus := False;
            if R.Jesus and not WojOpen then begin Result := Result + '<span class="mkb-woj">'; WojOpen := True; end
            else if (not R.Jesus) and WojOpen then CloseWoj;
            if (R.Strong <> '') and O.Strongs then T := StrongLink(O, R.Strong, T);
            Result := Result + T;
            HasText := True;
          end;
      end;
    end;
    if NumPending and (Length(V[i].Runs) = 0) then ;     { a verse with no text shows nothing }
  end;
  CloseP;
end;

{ ================================================================ the verses of a reference }

type
  TRefResult = record
    Lbl: String;
    Verses: TVerses;
  end;
  TRefResults = array of TRefResult;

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

{ ================================================================ requests }

procedure Reply(out R: TWebReply; Status: Integer; const CT, Body: String);
begin
  R.Status := Status;
  R.ContentType := CT;
  R.Body := Body;
end;

procedure Fail(out R: TWebReply; Status: Integer; const Msg: String);
begin
  Reply(R, Status, 'application/json; charset=utf-8', '{"error":' + JsonStr(Msg) + '}' + #10);
end;

function OpenServed(const C: TWebConfig; Idx: Integer): AbsBibPtr;
var B: AbsBibPtr;
begin
  Result := nil;
  B := NewBibObj(C.Mods[Idx].Conf);
  if B^.OpenBible = bibOk then Result := B
  else FreeBibObj(B);
end;

function ModuleIndex(const C: TWebConfig; Params: TStrings): Integer;
var N: String;
begin
  N := Params.Values['v'];
  if N = '' then N := Params.Values['version'];
  if N = '' then N := Params.Values['module'];
  if N = '' then N := C.Default;
  Result := FindServed(C, N);
end;

procedure DoModules(const C: TWebConfig; out R: TWebReply);
var i, j: Integer; B: AbsBibPtr; S, A: String;
begin
  S := '{"default":' + JsonStr(C.Default) + ',"modules":[';
  for i := 0 to High(C.Mods) do
  begin
    if C.Mods[i].Conf = '' then Continue;
    B := OpenServed(C, i);
    if B = nil then Continue;
    A := '';
    for j := 0 to High(C.Mods[i].Aliases) do
    begin
      if j > 0 then A := A + ',';
      A := A + JsonStr(C.Mods[i].Aliases[j]);
    end;
    if S[Length(S)] <> '[' then S := S + ',';
    S := S + '{"name":' + JsonStr(C.Mods[i].Name) + ',"aliases":[' + A + '],"description":' + JsonStr(B^.GetDescription) +
         ',"lang":' + JsonStr(B^.GetLang) + ',"version":' + JsonStr(B^.GetVersion) +
         ',"copyright":' + JsonStr(B^.GetCopyright) + '}';
    B^.CloseBible;
    FreeBibObj(B);
  end;
  Reply(R, 200, 'application/json; charset=utf-8', S + ']}' + #10);
end;

procedure DoBooks(const C: TWebConfig; Params: TStrings; out R: TWebReply);
var Idx, bk, cc: Integer; B: AbsBibPtr; S, Vs: String;
begin
  Idx := ModuleIndex(C, Params);
  if Idx < 0 then begin Fail(R, 404, 'unknown module'); Exit; end;
  B := OpenServed(C, Idx);
  if B = nil then begin Fail(R, 500, 'cannot open module'); Exit; end;
  S := '{"module":' + JsonStr(C.Mods[Idx].Name) + ',"books":[';
  for bk := 1 to B^.GetBookCount do
  begin
    Vs := '';
    for cc := 1 to B^.GetChapterCount(bk) do
    begin
      if cc > 1 then Vs := Vs + ',';
      Vs := Vs + IntToStr(B^.GetVerseCount(bk, cc));
    end;
    if bk > 1 then S := S + ',';
    S := S + '{"id":' + JsonStr(B^.GetBookOSIS(bk)) + ',"name":' + JsonStr(B^.GetBookName(bk)) + ',"abbr":' +
         JsonStr(B^.GetBookAbbrev(bk)) + ',"chapters":' + IntToStr(B^.GetChapterCount(bk)) + ',"verses":[' + Vs + ']}';
  end;
  B^.CloseBible;
  FreeBibObj(B);
  Reply(R, 200, 'application/json; charset=utf-8', S + ']}' + #10);
end;

procedure DoPassage(const C: TWebConfig; Params: TStrings; out R: TWebReply);
var
  Idx, i, j, Book, Ch: Integer;
  B: AbsBibPtr;
  Ranges: TRanges;
  Res: TRefResults;
  Err, Fmt, Ref, S, Labels, Prv, Nxt: String;
  Trunc: Boolean;
  O: THtmlOpts;
begin
  Idx := ModuleIndex(C, Params);
  if Idx < 0 then begin Fail(R, 404, 'unknown module'); Exit; end;
  Ref := Params.Values['ref'];
  if Ref = '' then Ref := Params.Values['q'];
  if (Trim(Ref) = '') and (Params.Values['book'] = '') then begin Fail(R, 400, 'no reference: use ref=John+3:16 or book=john&chapter=3'); Exit; end;
  if Length(Ref) > 300 then begin Fail(R, 414, 'reference too long'); Exit; end;
  Fmt := LowerCase(Params.Values['format']);
  if Fmt = '' then Fmt := 'json';
  if (Fmt <> 'json') and (Fmt <> 'html') and (Fmt <> 'text') then begin Fail(R, 400, 'format is json, html or text'); Exit; end;
  B := OpenServed(C, Idx);
  if B = nil then begin Fail(R, 500, 'cannot open module'); Exit; end;
  try
    if Trim(Ref) = '' then
    begin
      { book=lev&chapter=6: a whole chapter (a ref "Jude 1" would mean verse 1 of a one chapter book) }
      Book := B^.FindBook(Ordinal(Params.Values['book']));
      Ch := StrToIntDef(Params.Values['chapter'], 0);
      if Book = 0 then begin Fail(R, 400, 'unknown book'); Exit; end;
      if (Ch < 1) or (Ch > B^.GetChapterCount(Book)) then begin Fail(R, 400, 'no such chapter'); Exit; end;
      SetLength(Ranges, 1);
      Ranges[0].Book := Book; Ranges[0].C1 := Ch; Ranges[0].V1 := 0; Ranges[0].C2 := Ch; Ranges[0].V2 := 0;
      Ranges[0].Lbl := B^.GetBookName(Book) + ' ' + IntToStr(Ch);
    end
    else if not ParseRefs(B, Ref, C.MaxRefs, Ranges, Err) then begin Fail(R, 400, Err); Exit; end;
    CollectVerses(B, Ranges, C.MaxVerses, Res, Trunc);
    O.Numbers := Flag(Params, 'numbers', True);
    O.Notes := Flag(Params, 'notes', True);
    O.Strongs := Flag(Params, 'strongs', True);
    O.Headings := Flag(Params, 'headings', True);
    O.Woj := Flag(Params, 'woj', True);
    O.VerseLines := LowerCase(Params.Values['lines']) = 'verse';
    O.StrongsUrl := C.StrongsUrl;
    Labels := '';
    for i := 0 to High(Res) do
    begin
      if i > 0 then Labels := Labels + '; ';
      Labels := Labels + Res[i].Lbl;
    end;
    if Fmt = 'json' then
    begin
      S := '{"module":' + JsonStr(C.Mods[Idx].Name) + ',"description":' + JsonStr(B^.GetDescription) +
           ',"copyright":' + JsonStr(B^.GetCopyright) + ',"truncated":' + LowerCase(BoolToStr(Trunc, True)) + ',"refs":[';
      for i := 0 to High(Res) do
      begin
        if i > 0 then S := S + ',';
        NavLabels(B, Ranges[i], Prv, Nxt);
        S := S + '{"ref":' + JsonStr(Res[i].Lbl) + ',"book":' + JsonStr(B^.GetBookName(Ranges[i].Book)) +
             ',"prev":' + JsonStr(Prv) + ',"next":' + JsonStr(Nxt) + ',"verses":[';
        for j := 0 to High(Res[i].Verses) do
        begin
          if j > 0 then S := S + ',';
          S := S + '{"chapter":' + IntToStr(Res[i].Verses[j].Chapter) + ',"verse":' + IntToStr(Res[i].Verses[j].Verse) +
               ',"text":' + JsonStr(PlainOf(Res[i].Verses[j].Runs)) + ',"runs":' + RunsJson(Res[i].Verses[j].Runs) + '}';
        end;
        S := S + ']}';
      end;
      Reply(R, 200, 'application/json; charset=utf-8', S + ']}' + #10);
    end
    else if Fmt = 'html' then
    begin
      S := '<div class="mkb-passage" data-module="' + HtmlEsc(C.Mods[Idx].Name) + '" data-ref="' + HtmlEsc(Labels) + '"';
      if Trunc then S := S + ' data-truncated="1"';
      S := S + '>' + #10;
      for i := 0 to High(Res) do
      begin
        NavLabels(B, Ranges[i], Prv, Nxt);
        S := S + '<div class="mkb-ref" data-ref="' + HtmlEsc(Res[i].Lbl) + '" data-prev="' + HtmlEsc(Prv) + '" data-next="' + HtmlEsc(Nxt) + '">' + #10 + VersesHtml(Res[i].Verses, O) + '</div>' + #10;
      end;
      Reply(R, 200, 'text/html; charset=utf-8', S + '</div>' + #10);
    end
    else
    begin
      S := '';
      for i := 0 to High(Res) do
      begin
        if i > 0 then S := S + #10;
        S := S + Res[i].Lbl + #10;
        for j := 0 to High(Res[i].Verses) do
          S := S + IntToStr(Res[i].Verses[j].Verse) + ' ' + PlainOf(Res[i].Verses[j].Runs) + #10;
      end;
      Reply(R, 200, 'text/plain; charset=utf-8', S);
    end;
  finally
    B^.CloseBible;
    FreeBibObj(B);
  end;
end;

{ the answer of the old Node bible-server: /get_chapter.html?version=ASV&book=lev&chapter=6 }
procedure DoGetChapter(const C: TWebConfig; Params: TStrings; out R: TWebReply);
var
  Idx, Book, Ch, v, N: Integer;
  B: AbsBibPtr;
  Ranges: TRanges;
  Res: TRefResults;
  Err, S: String;
  Trunc: Boolean;
begin
  Idx := ModuleIndex(C, Params);
  if Idx < 0 then begin Fail(R, 404, 'unknown module'); Exit; end;
  B := OpenServed(C, Idx);
  if B = nil then begin Fail(R, 500, 'cannot open module'); Exit; end;
  try
    Book := B^.FindBook(Params.Values['book']);
    Ch := StrToIntDef(Params.Values['chapter'], 0);
    if Book = 0 then begin Fail(R, 400, 'unknown book'); Exit; end;
    if (Ch < 1) or (Ch > B^.GetChapterCount(Book)) then begin Fail(R, 400, 'no such chapter'); Exit; end;
    SetLength(Ranges, 1);       { the whole chapter (a ref "Jude 1" would mean verse 1 of a one chapter book) }
    Ranges[0].Book := Book; Ranges[0].C1 := Ch; Ranges[0].V1 := 0; Ranges[0].C2 := Ch; Ranges[0].V2 := 0;
    Ranges[0].Lbl := B^.GetBookName(Book) + ' ' + IntToStr(Ch);
    CollectVerses(B, Ranges, C.MaxVerses, Res, Trunc);
    S := '[';
    N := 0;
    if Length(Res) > 0 then
      for v := 0 to High(Res[0].Verses) do
      begin
        if N > 0 then S := S + ',';
        Inc(N);
        S := S + '{"moduleCode":' + JsonStr(C.Mods[Idx].Name) + ',"bibleBookShortTitle":' + JsonStr(B^.GetBookOSIS(Book)) +
             ',"chapter":' + IntToStr(Ch) + ',"verseNr":' + IntToStr(Res[0].Verses[v].Verse) +
             ',"absoluteVerseNr":' + IntToStr(Res[0].Verses[v].Verse) +
             ',"content":' + JsonStr(HtmlEsc(PlainOf(Res[0].Verses[v].Runs))) + '}';
      end;
    Reply(R, 200, 'application/json; charset=utf-8', S + ']' + #10);
  finally
    B^.CloseBible;
    FreeBibObj(B);
  end;
end;

{ /strongs?n=G3107,H8064 : the entries of the Strong's dictionaries named in the configuration }
procedure DoStrongs(const C: TWebConfig; Params: TStrings; out R: TWebReply);
var
  Nums: TStringList;
  i, j, Idx, K: Integer;
  Dc: AbsDictPtr;
  Conf, Num, Fmt, S, H, Raw: String;
  Runs: TRuns;
  V: TVerses;
  O: THtmlOpts;
  Ok: Boolean;
begin
  if (C.GreekConf = '') and (C.HebrewConf = '') then begin Fail(R, 404, 'no Strong''s dictionary is configured'); Exit; end;
  Fmt := LowerCase(Params.Values['format']);
  if Fmt = '' then Fmt := 'json';
  if (Fmt <> 'json') and (Fmt <> 'html') then begin Fail(R, 400, 'format is json or html'); Exit; end;
  Nums := TStringList.Create;
  try
    Nums.Delimiter := ',';
    Nums.StrictDelimiter := True;
    Nums.DelimitedText := StringReplace(Trim(Params.Values['n']), ' ', ',', [rfReplaceAll]);
    for i := Nums.Count - 1 downto 0 do if Trim(Nums[i]) = '' then Nums.Delete(i);
    if Nums.Count = 0 then begin Fail(R, 400, 'no number: use n=G3107'); Exit; end;
    if Nums.Count > 6 then begin Fail(R, 400, 'at most 6 numbers'); Exit; end;
    O.Numbers := False; O.Notes := False; O.Strongs := False; O.Headings := True; O.Woj := False;
    O.VerseLines := False; O.StrongsUrl := '';
    S := '';
    H := '';
    for i := 0 to Nums.Count - 1 do
    begin
      Num := UpperCase(Trim(Nums[i]));
      { G or H and 1 to 5 digits, nothing else: the number is used as a lookup key only }
      Ok := (Length(Num) in [2..6]) and (Num[1] in ['G', 'H']);
      for j := 2 to Length(Num) do if not (Num[j] in ['0'..'9']) then Ok := False;
      if not Ok then begin Fail(R, 400, 'not a Strong''s number: ' + Nums[i]); Exit; end;
      if Num[1] = 'G' then Conf := C.GreekConf else Conf := C.HebrewConf;
      Raw := '';
      SetLength(Runs, 0);
      if Conf <> '' then
      begin
        Dc := NewDictObj(Conf);
        if Dc^.OpenBible = bibOk then
        begin
          Idx := Dc^.FindKey(Num);
          if Idx > 0 then
          begin
            Raw := Dc^.GetEntryAt(Idx);
            EventsToRuns(MkpToEvents(Raw, Dc^.GetMkpFormat), Runs);
            TidyRuns(Runs);
          end;
          Dc^.CloseBible;
        end;
        FreeDictObj(Dc);
      end;
      if i > 0 then S := S + ',';
      S := S + '{"number":' + JsonStr(Num) + ',"found":' + LowerCase(BoolToStr(Length(Runs) > 0, True)) +
           ',"text":' + JsonStr(PlainOf(Runs)) + ',"runs":' + RunsJson(Runs) + '}';
      SetLength(V, 1);
      V[0].Chapter := 0; V[0].Verse := 0; V[0].Runs := Runs;
      if Length(Runs) > 0 then
        H := H + '<div class="mkb-strongs-entry" data-strong="' + HtmlEsc(Num) + '">' + #10 + VersesHtml(V, O) + '</div>' + #10
      else
        H := H + '<div class="mkb-strongs-entry" data-strong="' + HtmlEsc(Num) + '"><p class="mkb-p">No entry for ' + HtmlEsc(Num) + '.</p></div>' + #10;
    end;
    if Fmt = 'html' then Reply(R, 200, 'text/html; charset=utf-8', H)
    else Reply(R, 200, 'application/json; charset=utf-8', '{"strongs":[' + S + ']}' + #10);
  finally
    Nums.Free;
  end;
end;

{ ================================================================ search }

var
  HitRes: array of TRegExpr;     { one expression per word or phrase (or one in all, for a regular expression) }
  HitAny: Boolean;               { any of them is enough }
  HitDeadline: QWord;
  HitTimedOut: Boolean;

function HitHook(const T: ShortString): Boolean;
var i: Integer;
begin
  if GetTickCount64 > HitDeadline then
  begin
    HitTimedOut := True;
    Result := True;              { ends the scan; the caller does not count this verse }
    Exit;
  end;
  if HitAny then
  begin
    Result := False;
    for i := 0 to High(HitRes) do
      if HitRes[i].Exec(T) then begin Result := True; Exit; end;
  end
  else
  begin
    Result := True;
    for i := 0 to High(HitRes) do
      if not HitRes[i].Exec(T) then begin Result := False; Exit; end;
  end;
end;

{ one word or phrase of the query as a regular expression: whole words, "lov*" ends in any letters }
function WordRegex(const W: String): String;
var Parts: TStringArray; i: Integer; Star: Boolean;
begin
  Star := (Length(W) > 1) and (W[Length(W)] = '*');
  if Star then Parts := SplitWords(Copy(W, 1, Length(W) - 1)) else Parts := SplitWords(W);
  Result := '';
  for i := 0 to High(Parts) do
  begin
    if i > 0 then Result := Result + '\s+';
    Result := Result + QuoteRegExprMetaChars(Parts[i]);
  end;
  if Star then Result := '\b' + Result + '\w*' else Result := '\b' + Result + '\b';
end;

{ the query as words and "quoted phrases" }
function QueryWords(const Q: String; out Words: TStringArray): Boolean;
var i, N: Integer; Cur: String; InQ: Boolean;
  procedure Push;
  begin
    Cur := Trim(Cur);
    if Cur <> '' then
    begin
      SetLength(Words, Length(Words) + 1);
      Words[High(Words)] := Cur;
    end;
    Cur := '';
  end;
begin
  SetLength(Words, 0);
  Cur := '';
  InQ := False;
  for i := 1 to Length(Q) do
    if Q[i] = '"' then begin Push; InQ := not InQ; end
    else if (Q[i] <= ' ') and not InQ then Push
    else Cur := Cur + Q[i];
  Push;
  N := Length(Words);
  Result := (N >= 1) and (N <= 8);
end;

{ the plain text with the hits marked, as HTML }
function MarkedHtml(const Txt: String; Re: TRegExpr): String;
var Pos0, Len0, Last: Integer;
begin
  Result := '';
  Last := 1;
  if (Re <> nil) and Re.Exec(Txt) then
    repeat
      Pos0 := Re.MatchPos[0]; Len0 := Re.MatchLen[0];
      if Len0 = 0 then Break;
      Result := Result + HtmlEsc(Copy(Txt, Last, Pos0 - Last)) + '<mark class="mkb-mark">' + HtmlEsc(Copy(Txt, Pos0, Len0)) + '</mark>';
      Last := Pos0 + Len0;
    until not Re.ExecNext;
  Result := Result + HtmlEsc(Copy(Txt, Last, MaxInt));
end;

type
  THit = record Book, Chapter, Verse: Integer; end;

{ /search?q=love+one+another&v=kjv[&mode=all|any|regex][&scope=ot|nt|all][&book=john][&limit=25][&offset=0][&format=json|html|text] }
procedure DoSearch(const C: TWebConfig; Params: TStrings; out R: TWebReply);
var
  Idx, i, j, Limit, Offset, Total, Book: Integer;
  B: AbsBibPtr;
  Q, Mode, Scope, Fmt, S, Sc, Alt, Plain: String;
  Words: TStringArray;
  Hits: array of THit;
  Ranges: TRanges;
  Res: TRefResults;
  Trunc, Complete: Boolean;
  Hi: TRegExpr;
begin
  if not C.SearchOn then begin Fail(R, 404, 'search is not enabled on this server'); Exit; end;
  Idx := ModuleIndex(C, Params);
  if Idx < 0 then begin Fail(R, 404, 'unknown module'); Exit; end;
  Q := Trim(Params.Values['q']);
  if Q = '' then Q := Trim(Params.Values['search']);
  if Q = '' then begin Fail(R, 400, 'no query: use q=love+one+another'); Exit; end;
  if Length(Q) > 100 then begin Fail(R, 414, 'query too long'); Exit; end;
  Mode := LowerCase(Params.Values['mode']);
  if Mode = '' then Mode := 'all';
  if (Mode <> 'all') and (Mode <> 'any') and (Mode <> 'regex') then begin Fail(R, 400, 'mode is all, any or regex'); Exit; end;
  if (Mode = 'regex') and not C.SearchRegex then begin Fail(R, 403, 'regular expressions are not enabled on this server'); Exit; end;
  Fmt := LowerCase(Params.Values['format']);
  if Fmt = '' then Fmt := 'json';
  if (Fmt <> 'json') and (Fmt <> 'html') and (Fmt <> 'text') then begin Fail(R, 400, 'format is json, html or text'); Exit; end;
  Limit := StrToIntDef(Params.Values['limit'], 25);
  if Limit < 1 then Limit := 1;
  if Limit > C.MaxResults then Limit := C.MaxResults;
  Offset := StrToIntDef(Params.Values['offset'], 0);
  if Offset < 0 then Offset := 0;
  Scope := LowerCase(Params.Values['scope']);
  if (Scope <> '') and (Scope <> 'all') and (Scope <> 'ot') and (Scope <> 'nt') then begin Fail(R, 400, 'scope is all, ot or nt (or give book=)'); Exit; end;
  { the expressions }
  SetLength(HitRes, 0);
  HitAny := Mode = 'any';
  if Mode = 'regex' then
  begin
    SetLength(HitRes, 1);
    HitRes[0] := TRegExpr.Create;
    HitRes[0].ModifierI := True;
    try
      HitRes[0].Expression := Q;
      HitRes[0].Compile;
    except
      FreeAndNil(HitRes[0]); SetLength(HitRes, 0);
      Fail(R, 400, 'not a valid regular expression');
      Exit;
    end;
    Alt := Q;
  end
  else
  begin
    if not QueryWords(Q, Words) then begin Fail(R, 400, 'give one to eight words or "quoted phrases"'); Exit; end;
    Alt := '';
    SetLength(HitRes, Length(Words));
    for i := 0 to High(Words) do
    begin
      HitRes[i] := TRegExpr.Create;
      HitRes[i].ModifierI := True;
      HitRes[i].Expression := WordRegex(Words[i]);
      HitRes[i].Compile;
      if i > 0 then Alt := Alt + '|';
      Alt := Alt + '(?:' + WordRegex(Words[i]) + ')';
    end;
  end;
  Hi := TRegExpr.Create;
  Hi.ModifierI := True;
  try
    try
      Hi.Expression := Alt;
      Hi.Compile;
    except
      FreeAndNil(Hi);
    end;
    B := OpenServed(C, Idx);
    if B = nil then begin Fail(R, 500, 'cannot open module'); Exit; end;
    try
      Book := 0;
      if Params.Values['booknr'] <> '' then
      begin
        { the number of the book (1 Genesis ... 66 Revelation): the same in every module, whatever it calls the book }
        Book := StrToIntDef(Params.Values['booknr'], 0);
        if (Book < 1) or (Book > B^.GetBookCount) then begin Fail(R, 400, 'unknown book number'); Exit; end;
      end
      else if Params.Values['book'] <> '' then
      begin
        Book := B^.FindBook(Ordinal(Params.Values['book']));
        if Book = 0 then begin Fail(R, 400, 'unknown book'); Exit; end;
      end;
      if Book > 0 then begin B^.SetRef(Book, 1, 1); B^.SetSearchScope(bsBook); Sc := B^.GetBookName(Book); end
      else if Scope = 'ot' then begin B^.SetSearchScope(bsOT); Sc := 'ot'; end
      else if Scope = 'nt' then begin B^.SetSearchScope(bsNT); Sc := 'nt'; end
      else begin B^.SetSearchScope(bsAll); Sc := 'all'; end;
      { scan: count every hit, keep the references of the window asked for }
      HitTimedOut := False;
      HitDeadline := GetTickCount64 + QWord(C.SearchSecs) * 1000;
      BibMatchHook := @HitHook;
      Total := 0;
      SetLength(Hits, 0);
      try
        B^.SearchFirst(Q, False);
        while B^.SearchFound and not HitTimedOut do
        begin
          if (Total >= Offset) and (Total < Offset + Limit) then
          begin
            SetLength(Hits, Length(Hits) + 1);
            Hits[High(Hits)].Book := B^.GetBook;
            Hits[High(Hits)].Chapter := B^.GetChapter;
            Hits[High(Hits)].Verse := B^.GetVerse;
          end;
          Inc(Total);
          B^.SearchNext;
        end;
      finally
        BibMatchHook := nil;
      end;
      Complete := not HitTimedOut;
      { the text of each hit }
      SetLength(Ranges, 1);
      S := '';
      Alt := '';
      for i := 0 to High(Hits) do
      begin
        Ranges[0].Book := Hits[i].Book; Ranges[0].C1 := Hits[i].Chapter; Ranges[0].V1 := Hits[i].Verse;
        Ranges[0].C2 := Hits[i].Chapter; Ranges[0].V2 := Hits[i].Verse;
        Ranges[0].Lbl := RangeLabel(B, Ranges[0]);
        CollectVerses(B, Ranges, 1, Res, Trunc);
        if (Length(Res) = 0) or (Length(Res[0].Verses) = 0) then Plain := '' else Plain := PlainOf(Res[0].Verses[0].Runs);
        if Fmt = 'json' then
        begin
          if i > 0 then S := S + ',';
          S := S + '{"ref":' + JsonStr(Ranges[0].Lbl) + ',"book":' + JsonStr(B^.GetBookName(Hits[i].Book)) + ',"bookNr":' + IntToStr(Hits[i].Book) +
               ',"chapter":' + IntToStr(Hits[i].Chapter) + ',"verse":' + IntToStr(Hits[i].Verse) +
               ',"text":' + JsonStr(Plain) + ',"html":' + JsonStr(MarkedHtml(Plain, Hi)) + '}';
        end
        else if Fmt = 'html' then
          S := S + '<p class="mkb-hit"><span class="mkb-hit-ref" data-ref="' + HtmlEsc(Ranges[0].Lbl) + '">' + HtmlEsc(Ranges[0].Lbl) +
               '</span> ' + MarkedHtml(Plain, Hi) + '</p>' + #10
        else
          S := S + Ranges[0].Lbl + ' ' + Plain + #10;
      end;
      Alt := LowerCase(BoolToStr(Complete, True));
      if Fmt = 'json' then
        Reply(R, 200, 'application/json; charset=utf-8',
          '{"module":' + JsonStr(C.Mods[Idx].Name) + ',"query":' + JsonStr(Q) + ',"mode":' + JsonStr(Mode) + ',"scope":' + JsonStr(Sc) +
          ',"total":' + IntToStr(Total) + ',"offset":' + IntToStr(Offset) + ',"limit":' + IntToStr(Limit) + ',"complete":' + Alt +
          ',"results":[' + S + ']}' + #10)
      else if Fmt = 'html' then
        Reply(R, 200, 'text/html; charset=utf-8',
          '<div class="mkb-results" data-module="' + HtmlEsc(C.Mods[Idx].Name) + '" data-query="' + HtmlEsc(Q) + '" data-total="' + IntToStr(Total) +
          '" data-offset="' + IntToStr(Offset) + '" data-limit="' + IntToStr(Limit) + '" data-complete="' + Alt + '">' + #10 + S + '</div>' + #10)
      else
        Reply(R, 200, 'text/plain; charset=utf-8', S);
      if (not Complete) and (Fmt = 'text') then R.Body := R.Body + '(the search ran out of time: more hits may exist)' + #10;
    finally
      B^.CloseBible;
      FreeBibObj(B);
    end;
  finally
    Hi.Free;
    for j := 0 to High(HitRes) do HitRes[j].Free;
    SetLength(HitRes, 0);
  end;
end;

procedure HandleRequest(const C: TWebConfig; Params: TStrings; const Endpoint: String; out R: TWebReply);
var E: String;
begin
  E := LowerCase(Endpoint);
  if (Length(E) > 5) and (Copy(E, Length(E) - 4, 5) = '.html') then E := Copy(E, 1, Length(E) - 5);
  if (E = '') or (E = 'passage') or (E = 'mkbible-web') or (E = 'mkbible') then DoPassage(C, Params, R)
  else if E = 'modules' then DoModules(C, R)
  else if E = 'books' then DoBooks(C, Params, R)
  else if E = 'get_chapter' then DoGetChapter(C, Params, R)
  else if E = 'strongs' then DoStrongs(C, Params, R)
  else if E = 'search' then DoSearch(C, Params, R)
  else Fail(R, 404, 'unknown endpoint ' + E);
end;

end.
