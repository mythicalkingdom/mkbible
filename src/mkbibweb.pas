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

uses SysUtils, Classes, MKBibAbs;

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
    PlanCache: String;         { plan_cache: a folder for the days of the even-days plan (made once per module); '' = that plan is not offered }
    StrongsUrl: String;        { link for a Strong's number, %s is the number; '' = no link }
    GreekDict, HebrewDict: String;       { names of the Strong's dictionaries (strongs_greek, strongs_hebrew) }
    GreekConf, HebrewConf: String;       { their conf files, '' when not installed }
    Offline: String;           { offline: the modules that may be downloaded to read without a connection (see mkbiboffline), '' = none }
    Xrefs, XrefsConf: String;  { xrefs: the module with the cross references (TSK), and its conf file }
  end;

  TWebReply = record
    Status: Integer;
    ContentType: String;
    Body: String;
  end;

function LoadWebConfig(const FileName: String; out C: TWebConfig; out Err: String): Boolean;
function CheckWebConfig(const C: TWebConfig; Report: TStrings): Boolean;
{ makes the plan cache files of every served module (mkbible-web --build-plans) }
function BuildPlanCaches(const C: TWebConfig; Report: TStrings): Boolean;
{ for mkbiboffline: a string as JSON, words separated by blanks, the served module of a name (-1: none), it opened (nil: it cannot be), the file of the even-days plan P }
function JsonStr(const S: String): String;
function SplitWords(const S: String): TStringArray;
function FindServed(const C: TWebConfig; const Name: String): Integer;
function OpenServed(const C: TWebConfig; Idx: Integer): AbsBibPtr;
function PlanCacheFile(const C: TWebConfig; Idx, P: Integer): String;
procedure ParseQuery(const Q: String; Params: TStrings);
procedure HandleRequest(const C: TWebConfig; Params: TStrings; const Endpoint: String; out R: TWebReply);

implementation

uses Math, RegExpr, MKBibMod, MKBibAny, MKBibMkp, MKBibDic, MKDicAny, mkbiblepass, mkbibfind, mkbibsearch, mkbibvotd, mkbibplans, mkbibxref;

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
  C.PlanCache := '';
  C.StrongsUrl := '';
  C.GreekDict := ''; C.HebrewDict := ''; C.GreekConf := ''; C.HebrewConf := '';
  C.Xrefs := ''; C.XrefsConf := '';
  C.Offline := '';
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
      else if K = 'plan_cache' then C.PlanCache := V
      else if K = 'strongs_url' then C.StrongsUrl := V
      else if K = 'strongs_greek' then C.GreekDict := V
      else if K = 'strongs_hebrew' then C.HebrewDict := V
      else if K = 'xrefs' then C.Xrefs := V
      else if K = 'offline' then C.Offline := V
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
    if (C.XrefsConf = '') and (C.Xrefs <> '') then C.XrefsConf := FindConf(C.Paths[i], C.Xrefs);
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
var i: Integer; B: AbsBibPtr; Ok: Boolean; W: TStringArray;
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
  if C.Xrefs <> '' then
    if C.XrefsConf = '' then begin Report.Add('MISSING  cross references ' + C.Xrefs); Result := False; end
    else Report.Add('ok       cross references: ' + C.Xrefs);
  W := SplitWords(C.Offline);
  for i := 0 to High(W) do
    if FindServed(C, W[i]) < 0 then begin Report.Add('MISSING  offline: ' + W[i] + ' is not a module that is served'); Result := False; end
    else Report.Add('ok       may be downloaded: ' + W[i]);
  if C.PlanCache <> '' then
    if not DirectoryExists(C.PlanCache) then begin Report.Add('MISSING  plan_cache folder ' + C.PlanCache); Result := False; end
    else Report.Add('ok       plan_cache ' + C.PlanCache + ' (mkbible-web --build-plans fills it)');
  Report.Add('default module: ' + C.Default);
end;

{ the cache file of a plan for a module: letters and digits of the module's name only }
function PlanCacheFile(const C: TWebConfig; Idx, P: Integer): String;
var I: Integer; N: String;
begin
  N := '';
  for I := 1 to Length(C.Mods[Idx].Name) do
    if C.Mods[Idx].Name[I] in ['A'..'Z', 'a'..'z', '0'..'9'] then N := N + LowerCase(C.Mods[Idx].Name[I]);
  Result := IncludeTrailingPathDelimiter(C.PlanCache) + 'plan-' + N + '-' + PlanId(P) + '.txt';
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

function BuildPlanCaches(const C: TWebConfig; Report: TStrings): Boolean;
var Idx, P: Integer; B: AbsBibPtr; Days: TPlanDays;
begin
  Result := True;
  if C.PlanCache = '' then begin Report.Add('no plan_cache folder in the configuration'); Result := False; Exit; end;
  if not DirectoryExists(C.PlanCache) then begin Report.Add('MISSING  plan_cache folder ' + C.PlanCache); Result := False; Exit; end;
  for Idx := 0 to High(C.Mods) do
  begin
    if C.Mods[Idx].Conf = '' then Continue;
    B := OpenServed(C, Idx);
    if B = nil then begin Report.Add('CANNOT OPEN  ' + C.Mods[Idx].Name); Result := False; Continue; end;
    try
      for P := 0 to PlanCount - 1 do
        if PlanIsEven(P) then
        begin
          if PlanDaysCached(P, B, PlanCacheFile(C, Idx, P), False, Days) then Report.Add('ok       ' + C.Mods[Idx].Name + ' ' + PlanId(P) + ' (up to date)')
          else if PlanDaysCached(P, B, PlanCacheFile(C, Idx, P), True, Days) then Report.Add('made     ' + C.Mods[Idx].Name + ' ' + PlanId(P))
          else begin Report.Add('CANNOT WRITE  ' + PlanCacheFile(C, Idx, P)); Result := False; end;
        end;
    finally
      B^.CloseBible;
      FreeBibObj(B);
    end;
  end;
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
  HitDeadline: QWord;
  HitTimedOut: Boolean;

{ the plain text with the hits marked, as HTML }
function MarkedHtml(const Txt: String; Re: TRegExpr; const Items: TFindItems; CaseSens: Boolean): String;
var Pos0, Len0, Last, k: Integer; Marks: TFindSpans;
begin
  Result := '';
  Last := 1;
  if Re <> nil then
  begin
    if Re.Exec(Txt) then
      repeat
        Pos0 := Re.MatchPos[0]; Len0 := Re.MatchLen[0];
        if Len0 = 0 then Break;
        Result := Result + HtmlEsc(Copy(Txt, Last, Pos0 - Last)) + '<mark class="mkb-mark">' + HtmlEsc(Copy(Txt, Pos0, Len0)) + '</mark>';
        Last := Pos0 + Len0;
      until not Re.ExecNext;
  end
  else if (Length(Items) > 0) and FindMarks(Txt, Items, CaseSens, False, Marks) then
    for k := 0 to High(Marks) do
      if Marks[k].P >= Last then
      begin
        Result := Result + HtmlEsc(Copy(Txt, Last, Marks[k].P - Last)) + '<mark class="mkb-mark">' + HtmlEsc(Copy(Txt, Marks[k].P, Marks[k].L)) + '</mark>';
        Last := Marks[k].P + Marks[k].L;
      end;
  Result := Result + HtmlEsc(Copy(Txt, Last, MaxInt));
end;

type
  THit = record Book, Chapter, Verse: Integer; end;

{ /search?q=love+one+another&v=kjv[&mode=all|any|regex][&scope=ot|nt|all][&book=john[&chapter=3]][&limit=25][&offset=0][&format=json|html|text] }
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
  Re1: TRegExpr;
  FindItems: TFindItems;
  SR: TSearchResult;
  O: TSearchOpts;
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
  { the expressions: a regular expression is one expression, otherwise mkbibfind reads the words ("exact", -left out, lov*, NEAR) }
  Words := nil;
  Re1 := nil;
  FindItems := nil;
  if Mode = 'regex' then
  begin
    Re1 := TRegExpr.Create;
    Re1.ModifierI := not (Params.Values['case'] = '1');
    try
      Re1.Expression := Q;
      Re1.Compile;
    except
      FreeAndNil(Re1);
      Fail(R, 400, 'not a valid regular expression');
      Exit;
    end;
  end
  else
  begin
    SplitFindTerm(Q, FindItems);
    if (Length(FindItems) < 1) or (Length(FindItems) + Length(ExcludeItems) > 12) then begin Fail(R, 400, 'give one to eight words or "quoted phrases"'); Exit; end;
  end;
  try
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
      { the search (mkbibsearch, as in the apps): count every hit, keep the references of the window asked for }
      O := DefaultSearchOpts;
      O.Max := 40000;
      O.Regex := Mode = 'regex';
      O.Any := Mode = 'any';
      O.CaseSens := Params.Values['case'] = '1';
      O.Whole := Params.Values['words'] = '1';
      O.Starts := (Params.Values['starts'] = '1') and not O.Whole;
      O.Inside := (Params.Values['inside'] = '1') and not O.Whole and not O.Starts;
      O.Popular := (Params.Values['order'] <> 'bible') and (Params.Values['popular'] <> '0');     { the best matches first, unless order=bible }
      O.Topics := Params.Values['topic'] = '1';
      if (Book > 0) and (StrToIntDef(Params.Values['chapter'], 0) > 0) then begin O.Scope := 10; O.Book := Book; O.Chap := StrToIntDef(Params.Values['chapter'], 0); end
      else if Book > 0 then begin O.Scope := 3; O.Book := Book; end
      else if Scope = 'ot' then O.Scope := 1
      else if Scope = 'nt' then O.Scope := 2
      else O.Scope := 0;
      SearchTimedOut := False;
      SearchDeadline := GetTickCount64 + QWord(C.SearchSecs) * 1000;
      try
        SearchBible(B, Q, O, SR);
      finally
        SearchDeadline := 0;
      end;
      HitTimedOut := SearchTimedOut;
      if SR.BadPlace <> '' then begin Fail(R, 400, SR.Err); Exit; end;
      if SR.Err <> '' then begin Fail(R, 400, 'not a valid regular expression'); Exit; end;
      Total := Length(SR.Hits);
      SetLength(Hits, 0);
      for i := Offset to (Total - 1) * Ord(Total <= Offset + Limit) + (Offset + Limit - 1) * Ord(Total > Offset + Limit) do
      begin
        SetLength(Hits, Length(Hits) + 1);
        Hits[High(Hits)].Book := SR.Hits[i].B;
        Hits[High(Hits)].Chapter := SR.Hits[i].C;
        Hits[High(Hits)].Verse := SR.Hits[i].V;
      end;
      FuzzyPhrases := SR.Fuzzy;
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
               ',"text":' + JsonStr(Plain) + ',"html":' + JsonStr(MarkedHtml(Plain, Re1, FindItems, O.CaseSens)) + '}';
        end
        else if Fmt = 'html' then
          S := S + '<p class="mkb-hit"><span class="mkb-hit-ref" data-ref="' + HtmlEsc(Ranges[0].Lbl) + '">' + HtmlEsc(Ranges[0].Lbl) +
               '</span> ' + MarkedHtml(Plain, Re1, FindItems, O.CaseSens) + '</p>' + #10
        else
          S := S + Ranges[0].Lbl + ' ' + Plain + #10;
      end;
      Alt := LowerCase(BoolToStr(Complete, True));
      if Fmt = 'json' then
        Reply(R, 200, 'application/json; charset=utf-8',
          '{"module":' + JsonStr(C.Mods[Idx].Name) + ',"query":' + JsonStr(Q) + ',"mode":' + JsonStr(Mode) + ',"scope":' + JsonStr(Sc) +
          ',"total":' + IntToStr(Total) + ',"offset":' + IntToStr(Offset) + ',"limit":' + IntToStr(Limit) + ',"complete":' + Alt + ',"fuzzy":' + LowerCase(BoolToStr(SR.Fuzzy, True)) + ',"topic":' + JsonStr(SR.TopicName) +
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
    Re1.Free;
  end;
end;


{ the date of a request: date=2026-12-24, else today (of the server) }
function RequestDate(Params: TStrings; out D: TDateTime): Boolean;
var S: String; Y, M, Dd: Word;
begin
  S := Trim(Params.Values['date']);
  if S = '' then begin D := Date; Exit(True); end;
  Result := (Length(S) = 10) and (S[5] = '-') and (S[8] = '-') and
    TryEncodeDate(StrToIntDef(Copy(S, 1, 4), 0), StrToIntDef(Copy(S, 6, 2), 0), StrToIntDef(Copy(S, 9, 2), 0), D);
  if Result then begin DecodeDate(D, Y, M, Dd); Result := (Y >= 1900) and (Y <= 2200); end;
end;

{ /votd?v=kjv[&date=2026-12-24][&format=json|html|text] : a well known verse, a different one each day (the same as the apps show) }
procedure DoVotd(const C: TWebConfig; Params: TStrings; out R: TWebReply);
var
  Idx: Integer;
  B: AbsBibPtr;
  D: TDateTime;
  Heading, Txt, Fmt, S: String;
  Bk, Ch, V: Integer;
begin
  Idx := ModuleIndex(C, Params);
  if Idx < 0 then begin Fail(R, 404, 'unknown module'); Exit; end;
  if not RequestDate(Params, D) then begin Fail(R, 400, 'date is YYYY-MM-DD'); Exit; end;
  Fmt := LowerCase(Params.Values['format']);
  if Fmt = '' then Fmt := 'json';
  if (Fmt <> 'json') and (Fmt <> 'html') and (Fmt <> 'text') then begin Fail(R, 400, 'format is json, html or text'); Exit; end;
  B := OpenServed(C, Idx);
  if B = nil then begin Fail(R, 500, 'cannot open module'); Exit; end;
  try
    if not VotdText(B, D, Heading, Txt, Bk, Ch, V) then begin Fail(R, 404, 'this module does not have the verse of the day'); Exit; end;
    if Fmt = 'json' then
      Reply(R, 200, 'application/json; charset=utf-8', '{"module":' + JsonStr(C.Mods[Idx].Name) + ',"date":' + JsonStr(FormatDateTime('yyyy-mm-dd', D)) +
        ',"ref":' + JsonStr(Heading) + ',"book":' + JsonStr(B^.GetBookName(Bk)) + ',"chapter":' + IntToStr(Ch) + ',"verse":' + IntToStr(V) +
        ',"text":' + JsonStr(Txt) + ',"copyright":' + JsonStr(B^.GetCopyright) + '}' + #10)
    else if Fmt = 'html' then
      Reply(R, 200, 'text/html; charset=utf-8', '<div class="mkb-votd" data-module="' + HtmlEsc(C.Mods[Idx].Name) + '" data-ref="' + HtmlEsc(Heading) + '">' +
        '<span class="mkb-votd-ref">' + HtmlEsc(Heading) + '</span> <span class="mkb-votd-text">' + HtmlEsc(Txt) + '</span></div>' + #10)
    else
    begin
      S := Heading + #10 + Txt + #10;
      Reply(R, 200, 'text/plain; charset=utf-8', S);
    end;
  finally
    B^.CloseBible;
    FreeBibObj(B);
  end;
end;

{ /plans : the reading plans offered; /plan?id=gospels30&day=3[&v=kjv] : what to read on a day of a plan.  The plan that cuts days by
  verses reads the whole Bible to find the places to stop (seconds), so it is made once per module and kept in the plan_cache folder
  (mkbible-web --build-plans, or the first request); without that folder it is not offered here. }
procedure DoPlans(const C: TWebConfig; out R: TWebReply);
var I, N: Integer; S: String;
begin
  S := '{"plans":[';
  N := 0;
  for I := 0 to PlanCount - 1 do
  begin
    if PlanIsEven(I) and (C.PlanCache = '') then Continue;
    if N > 0 then S := S + ',';
    Inc(N);
    S := S + '{"id":' + JsonStr(PlanId(I)) + ',"name":' + JsonStr(PlanName(I)) + ',"description":' + JsonStr(PlanText(I)) +
         ',"days":' + IntToStr(PlanLength(I)) + '}';
  end;
  Reply(R, 200, 'application/json; charset=utf-8', S + ']}' + #10);
end;

procedure DoPlanDay(const C: TWebConfig; Params: TStrings; out R: TWebReply);
var
  Idx, I, P, Day, J, K, V1, V2: Integer;
  B: AbsBibPtr;
  Days: TPlanDays;
  Id, Fmt, S, Lbl, Refs: String;
  Ch: TChap;
begin
  Idx := ModuleIndex(C, Params);
  if Idx < 0 then begin Fail(R, 404, 'unknown module'); Exit; end;
  Id := LowerCase(Params.Values['id']);
  P := -1;
  for I := 0 to PlanCount - 1 do if (PlanId(I) = Id) and (not PlanIsEven(I) or (C.PlanCache <> '')) then P := I;
  if P < 0 then begin Fail(R, 404, 'unknown plan (see /plans)'); Exit; end;
  Day := StrToIntDef(Params.Values['day'], 0);
  if (Day < 1) or (Day > PlanLength(P)) then begin Fail(R, 400, 'day is 1 to ' + IntToStr(PlanLength(P))); Exit; end;
  Fmt := LowerCase(Params.Values['format']);
  if Fmt = '' then Fmt := 'json';
  if (Fmt <> 'json') and (Fmt <> 'text') then begin Fail(R, 400, 'format is json or text'); Exit; end;
  B := OpenServed(C, Idx);
  if B = nil then begin Fail(R, 500, 'cannot open module'); Exit; end;
  try
    if PlanIsEven(P) then
    begin
      if not PlanDaysCached(P, B, PlanCacheFile(C, Idx, P), True, Days) and (Length(Days) = 0) then
      begin Fail(R, 500, 'cannot make the plan'); Exit; end;
      { built but not written: the folder cannot be written, and every request would take seconds }
      if not FileExists(PlanCacheFile(C, Idx, P)) then
      begin Fail(R, 503, 'plan cache not ready: run mkbible-web --build-plans as a user that can write the plan_cache folder'); Exit; end;
    end
    else BuildPlan(P, B, Days);
    Lbl := DayLabel(B, Days[Day - 1]);
    if Fmt = 'text' then begin Reply(R, 200, 'text/plain; charset=utf-8', 'Day ' + IntToStr(Day) + ' of ' + IntToStr(PlanLength(P)) + ': ' + Lbl + #10); Exit; end;
    Refs := '';
    for J := 0 to High(Days[Day - 1]) do
    begin
      Ch := Days[Day - 1][J];
      if J > 0 then Refs := Refs + ',';
      Refs := Refs + '{"book":' + JsonStr(B^.GetBookName(Ch.B)) + ',"chapter":' + IntToStr(Ch.C);
      V1 := Ch.V1; V2 := Ch.V2;
      if V1 > 0 then Refs := Refs + ',"verse_from":' + IntToStr(V1) + ',"verse_to":' + IntToStr(V2);
      Refs := Refs + '}';
    end;
    K := 0;
    S := '{"plan":' + JsonStr(PlanId(P)) + ',"name":' + JsonStr(PlanName(P)) + ',"day":' + IntToStr(Day) + ',"days":' + IntToStr(PlanLength(P)) +
         ',"module":' + JsonStr(C.Mods[Idx].Name) + ',"label":' + JsonStr(Lbl) + ',"readings":[' + Refs + ']}';
    Reply(R, 200, 'application/json; charset=utf-8', S + #10);
  finally
    B^.CloseBible;
    FreeBibObj(B);
  end;
end;

{ /compare?ref=John+3:16[&v=kjv,asv,...][&format=json|text] : the same verse(s) in several versions (all that are served when v is left out) }
procedure DoCompare(const C: TWebConfig; Params: TStrings; out R: TWebReply);
var
  Names: TStringArray;
  I, J, K, Idx, NMods, Cnt: Integer;
  B: AbsBibPtr;
  Ranges: TRanges;
  Res: TRefResults;
  Err, Fmt, Ref, S, T, Lbl: String;
  Trunc: Boolean;
  Used: array of Integer;
begin
  Ref := Params.Values['ref'];
  if Ref = '' then Ref := Params.Values['q'];
  if Trim(Ref) = '' then begin Fail(R, 400, 'no reference: use ref=John+3:16'); Exit; end;
  if Length(Ref) > 300 then begin Fail(R, 414, 'reference too long'); Exit; end;
  Fmt := LowerCase(Params.Values['format']);
  if Fmt = '' then Fmt := 'json';
  if (Fmt <> 'json') and (Fmt <> 'text') then begin Fail(R, 400, 'format is json or text'); Exit; end;
  SetLength(Used, 0);
  if Trim(Params.Values['v']) = '' then
    for I := 0 to High(C.Mods) do begin SetLength(Used, Length(Used) + 1); Used[High(Used)] := I; end
  else
  begin
    Names := SplitWords(StringReplace(Params.Values['v'], ',', ' ', [rfReplaceAll]));
    for I := 0 to High(Names) do
    begin
      Idx := FindServed(C, Names[I]);
      if Idx < 0 then begin Fail(R, 404, 'unknown module ' + Names[I]); Exit; end;
      SetLength(Used, Length(Used) + 1); Used[High(Used)] := Idx;
    end;
  end;
  if Length(Used) > 12 then SetLength(Used, 12);
  S := '';
  T := '';
  NMods := 0;
  Lbl := '';
  for K := 0 to High(Used) do
  begin
    Idx := Used[K];
    B := OpenServed(C, Idx);
    if B = nil then Continue;
    try
      if not ParseRefs(B, Ref, 1, Ranges, Err) then
      begin
        if K = 0 then begin Fail(R, 400, Err); Exit; end;
        Continue;
      end;
      CollectVerses(B, Ranges, C.MaxVerses, Res, Trunc);
      if (Length(Res) = 0) or (Length(Res[0].Verses) = 0) then Continue;
      Cnt := 0;
      if Lbl = '' then Lbl := Res[0].Lbl;
      if NMods > 0 then S := S + ',';
      S := S + '{"module":' + JsonStr(C.Mods[Idx].Name) + ',"ref":' + JsonStr(Res[0].Lbl) + ',"verses":[';
      T := T + C.Mods[Idx].Name + #10;
      for J := 0 to High(Res[0].Verses) do
      begin
        if J > 0 then S := S + ',';
        S := S + '{"chapter":' + IntToStr(Res[0].Verses[J].Chapter) + ',"verse":' + IntToStr(Res[0].Verses[J].Verse) +
             ',"text":' + JsonStr(PlainOf(Res[0].Verses[J].Runs)) + '}';
        T := T + '  ' + IntToStr(Res[0].Verses[J].Verse) + ' ' + PlainOf(Res[0].Verses[J].Runs) + #10;
        Inc(Cnt);
      end;
      S := S + ']}';
      Inc(NMods);
    finally
      B^.CloseBible;
      FreeBibObj(B);
    end;
  end;
  if NMods = 0 then begin Fail(R, 404, 'none of the versions has that passage'); Exit; end;
  if Fmt = 'json' then Reply(R, 200, 'application/json; charset=utf-8', '{"ref":' + JsonStr(Lbl) + ',"versions":[' + S + ']}' + #10)
  else Reply(R, 200, 'text/plain; charset=utf-8', Lbl + #10 + T);
end;

{ /xrefs?ref=John+3:16[&v=kjv] : the cross references of a verse (the module named with xrefs in the configuration, the Treasury of
  Scripture Knowledge), in groups, each under the words of the verse it is about.  &group=2[&offset=0&limit=10] : only that group, with
  the text of the places in the version v (the first three verses of a longer passage).  Places the version does not have are left out. }
procedure DoXrefs(const C: TWebConfig; Params: TStrings; out R: TWebReply);
const MaxShown = 3;
var
  Idx, I, J, K, N, G, Off, Lim, Bk, Total: Integer;
  B, Com: AbsBibPtr;
  Ranges, Places: TRanges;
  Res: TRefResults;
  Groups: TXGroups;
  Err, Ref, S, Gs, T, Lbl, Source: String;
  Trunc: Boolean;
  X: TXRef;
  Books: TStringList;

  { the places of a group as ranges of B }
  procedure PlacesOf(const A: TXRefs; out Out_: TRanges);
  var M, Cnt, NV: Integer;
  begin
    SetLength(Out_, Length(A));
    Cnt := 0;
    for M := 0 to High(A) do
    begin
      X := A[M];
      Bk := Books.IndexOf(X.Osis) + 1;
      if (Bk = 0) or (X.Chapter < 1) or (X.Chapter > B^.GetChapterCount(Bk)) then Continue;
      NV := B^.GetVerseCount(Bk, X.Chapter);
      if X.V1 > NV then Continue;
      Out_[Cnt].Book := Bk; Out_[Cnt].C1 := X.Chapter; Out_[Cnt].C2 := X.Chapter;
      if X.V2 >= 999 then begin Out_[Cnt].V1 := 0; Out_[Cnt].V2 := 0; end
      else begin Out_[Cnt].V1 := X.V1; Out_[Cnt].V2 := Min(X.V2, NV); end;
      Out_[Cnt].Lbl := DisplayLabel(B, Out_[Cnt]);
      Inc(Cnt);
    end;
    SetLength(Out_, Cnt);
  end;

  function PlaceJson(const P: TRange): String;
  begin
    Result := '{"ref":' + JsonStr(P.Lbl) + ',"osis":' + JsonStr(Books[P.Book - 1]) + ',"chapter":' + IntToStr(P.C1);
    if P.V1 > 0 then Result := Result + ',"verse_from":' + IntToStr(P.V1) + ',"verse_to":' + IntToStr(P.V2);
  end;

begin
  if C.XrefsConf = '' then begin Fail(R, 404, 'no cross references are configured'); Exit; end;
  Idx := ModuleIndex(C, Params);
  if Idx < 0 then begin Fail(R, 404, 'unknown module'); Exit; end;
  Ref := Params.Values['ref'];
  if Trim(Ref) = '' then begin Fail(R, 400, 'no reference: use ref=John+3:16'); Exit; end;
  if Length(Ref) > 300 then begin Fail(R, 414, 'reference too long'); Exit; end;
  G := 0;
  if Params.Values['group'] <> '' then
  begin
    G := StrToIntDef(Params.Values['group'], 0);
    if G < 1 then begin Fail(R, 400, 'group is a number from 1'); Exit; end;
  end;
  Off := Max(0, StrToIntDef(Params.Values['offset'], 0));
  Lim := Min(25, Max(1, StrToIntDef(Params.Values['limit'], 10)));
  B := OpenServed(C, Idx);
  if B = nil then begin Fail(R, 500, 'cannot open module'); Exit; end;
  Com := nil;
  Books := TStringList.Create;
  try
    if not ParseRefs(B, Ref, 1, Ranges, Err) then begin Fail(R, 400, Err); Exit; end;
    if (Length(Ranges) <> 1) or (Ranges[0].V1 = 0) or (Ranges[0].C1 <> Ranges[0].C2) or (Ranges[0].V1 <> Ranges[0].V2) then
    begin Fail(R, 400, 'one verse: use ref=John+3:16'); Exit; end;
    Lbl := DisplayLabel(B, Ranges[0]);
    for I := 1 to B^.GetBookCount do Books.Add(B^.GetBookOSIS(I));
    Com := NewBibObj(C.XrefsConf);
    if Com^.OpenBible <> bibOk then begin FreeBibObj(Com); Com := nil; Fail(R, 500, 'cannot open the cross references'); Exit; end;
    Source := Com^.GetDescription;
    XrefsOfVerse(Com, Books[Ranges[0].Book - 1], Ranges[0].C1, Ranges[0].V1, Groups);
    Gs := '';
    N := 0;                                { groups with a place in this version: what group= counts }
    Total := 0;
    for I := 0 to High(Groups) do
    begin
      PlacesOf(Groups[I].Refs, Places);
      if Length(Places) = 0 then Continue;
      Inc(N);
      Inc(Total, Length(Places));
      if (G > 0) and (N <> G) then Continue;
      if Gs <> '' then Gs := Gs + ',';
      Gs := Gs + '{"group":' + IntToStr(N) + ',"phrase":' + JsonStr(Groups[I].Phrase) + ',"count":' + IntToStr(Length(Places));
      if G > 0 then
      begin
        Places := Copy(Places, Off, Lim);
        Ranges := Copy(Places, 0, Length(Places));
        for J := 0 to High(Ranges) do
          if Ranges[J].V1 = 0 then begin Ranges[J].V1 := 1; Ranges[J].V2 := Min(MaxShown, B^.GetVerseCount(Ranges[J].Book, Ranges[J].C1)); end
          else Ranges[J].V2 := Min(Ranges[J].V2, Ranges[J].V1 + MaxShown - 1);
        SetLength(Res, 0);
        if Length(Ranges) > 0 then CollectVerses(B, Ranges, C.MaxVerses, Res, Trunc);
        Gs := Gs + ',"offset":' + IntToStr(Off);
      end;
      S := '';
      for J := 0 to High(Places) do
      begin
        if J > 0 then S := S + ',';
        S := S + PlaceJson(Places[J]);
        if G > 0 then
        begin
          T := '';
          if J <= High(Res) then
            for K := 0 to High(Res[J].Verses) do
            begin
              if T <> '' then T := T + ' ';
              T := T + PlainOf(Res[J].Verses[K].Runs);
            end;
          S := S + ',"text":' + JsonStr(T);
          { more: the passage goes on after the text }
          if (Places[J].V1 <> Ranges[J].V1) or (Places[J].V2 > Ranges[J].V2) then S := S + ',"more":true';
        end;
        S := S + '}';
      end;
      Gs := Gs + ',"refs":[' + S + ']}';
    end;
    if (G > 0) and (Gs = '') then begin Fail(R, 404, 'no such group'); Exit; end;
    Reply(R, 200, 'application/json; charset=utf-8', '{"ref":' + JsonStr(Lbl) + ',"module":' + JsonStr(C.Mods[Idx].Name) + ',"source":' + JsonStr(Source) +
          ',"total":' + IntToStr(Total) + ',"groups":[' + Gs + ']}' + #10);
  finally
    if Com <> nil then begin Com^.CloseBible; FreeBibObj(Com); end;
    Books.Free;
    B^.CloseBible;
    FreeBibObj(B);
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
  else if E = 'votd' then DoVotd(C, Params, R)
  else if E = 'plans' then DoPlans(C, R)
  else if E = 'plan' then DoPlanDay(C, Params, R)
  else if E = 'compare' then DoCompare(C, Params, R)
  else if E = 'xrefs' then DoXrefs(C, Params, R)
  else Fail(R, 404, 'unknown endpoint ' + E);
end;

end.
