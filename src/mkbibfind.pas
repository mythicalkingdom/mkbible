unit mkbibfind;
{$mode objfpc}{$H+}
{ Searching a verse for what the user typed.  Several words (Pharisee Moses) mean: all of them somewhere in the verse, in any
  order, each one matched inside words (Pharisee finds Pharisees, Moses finds Moses').  "A quoted phrase" must match exactly.
  When no verse has all the words, the verses with any of them are the fallback (see FindCount).  One word or phrase, as typed,
  is matched as it always was: as plain text anywhere in the verse.  Regular expressions are not handled here. }

interface

type
  TFindSpan = record
    P, L: Integer;              { 1 based position and length in bytes }
  end;
  TFindSpans = array of TFindSpan;
  TFindItems = array of String;

const
  MaxFindItems = 8;

{ the words and "quoted phrases" of Term; a term that is one word or one phrase comes back whole, as typed }
procedure SplitFindTerm(const Term: String; out Items: TFindItems);

{ how many of the Items occur in S }
function FindCount(const S: String; const Items: TFindItems; CaseSens, Whole: Boolean; Starts: Boolean = False): Integer;

{ A quick look at the stored text of a verse (with its markup) before it is made into plain text, which is the slow part of
  a search: False when none of the words (or their forms) can be in the verse.  True when unsure (phrases, signs, accents). }
function RawMayMatch(const Raw: String; const Items: TFindItems; Whole: Boolean): Boolean;

{ the places of every item in S (in order of position, overlaps merged); False when there is none }
function FindMarks(const S: String; const Items: TFindItems; CaseSens, Whole: Boolean; var Spans: TFindSpans; Starts: Boolean = False): Boolean;

{ for BibMatchHook of the engine: SetFindQuery first, then the hook asks FindHook for every verse }
procedure SetFindQuery(const Items: TFindItems; CaseSens, Whole, Any: Boolean; Starts: Boolean = False);
function FindHook(const T: AnsiString): Boolean;

implementation

uses SysUtils, Classes, RegExpr, mkbibforms;

procedure SplitFindTerm(const Term: String; out Items: TFindItems);
var
  i: Integer;
  Cur: String;
  InQ, Quoted: Boolean;

  procedure Push;
  begin
    Cur := Trim(Cur);
    if (Cur <> '') and (Length(Items) < MaxFindItems) then
    begin
      SetLength(Items, Length(Items) + 1);
      Items[High(Items)] := Cur;
    end;
    Cur := '';
  end;

begin
  SetLength(Items, 0);
  Cur := '';
  InQ := False;
  Quoted := False;
  for i := 1 to Length(Term) do
    if Term[i] = '"' then begin Push; InQ := not InQ; Quoted := True; end
    else if (Term[i] <= ' ') and not InQ then Push
    else Cur := Cur + Term[i];
  Push;
  { nothing to split: the term as typed (with its blanks, as plain text searches always were) }
  if (Length(Items) = 0) or ((Length(Items) = 1) and not Quoted) then
  begin
    SetLength(Items, 1);
    Items[0] := Term;
  end;
end;

{ ---- one item ---- }

var
  ReKeys: TStringList = nil;           { compiled whole word expressions, by flags and item }

function WholeRe(const Item: String; CaseSens: Boolean; Starts: Boolean = False): TRegExpr;
var Key: String; Idx: Integer;
begin
  if ReKeys = nil then begin ReKeys := TStringList.Create; ReKeys.Sorted := True; ReKeys.OwnsObjects := True; end;
  Key := IntToStr(Ord(CaseSens) + 2 * Ord(Starts)) + '|' + Item;
  Idx := ReKeys.IndexOf(Key);
  if Idx >= 0 then Exit(TRegExpr(ReKeys.Objects[Idx]));
  if ReKeys.Count > 64 then ReKeys.Clear;
  Result := TRegExpr.Create;
  Result.ModifierI := not CaseSens;
  if Starts then Result.Expression := '\b(?:' + QuoteRegExprMetaChars(Item) + ')'      { a word that begins with it }
  else Result.Expression := '\b(?:' + QuoteRegExprMetaChars(Item) + ')\b';
  Result.Compile;
  ReKeys.AddObject(Key, Result);
end;

{ adds the places of Item in S to Spans (at most 300 in all); returns whether there was any }
function ItemSpansOne(const S, Item: String; CaseSens, Whole: Boolean; var Spans: TFindSpans; Starts: Boolean = False): Boolean;
var
  Hay, Pat: String;
  P, L, N: Integer;
  Re: TRegExpr;

  procedure Add(AP, AL: Integer);
  begin
    if N >= 300 then Exit;
    SetLength(Spans, N + 1);
    Spans[N].P := AP; Spans[N].L := AL;
    Inc(N);
  end;

begin
  Result := False;
  N := Length(Spans);
  if Item = '' then Exit;
  if Whole or Starts then
  begin
    Re := WholeRe(Item, CaseSens, Starts and not Whole);
    try
      if Re.Exec(S) then
        repeat
          if Re.MatchLen[0] > 0 then begin Add(Re.MatchPos[0], Re.MatchLen[0]); Result := True; end;
        until (N >= 300) or (not Re.ExecNext);
    except
    end;
    Exit;
  end;
  if CaseSens then begin Hay := S; Pat := Item; end
  else begin Hay := LowerCase(S); Pat := LowerCase(Item); end;
  L := Length(Pat);
  P := Pos(Pat, Hay);
  while P > 0 do
  begin
    Add(P, L);
    Result := True;
    P := Pos(Pat, Hay, P + L);
    if N >= 300 then Break;
  end;
end;

function OccursOne(const S, Item: String; CaseSens, Whole: Boolean; Starts: Boolean = False): Boolean;
var Hay, Pat: String; Tmp: TFindSpans;
begin
  if Item = '' then Exit(False);
  if Whole or Starts then
  begin
    SetLength(Tmp, 0);
    Exit(ItemSpansOne(S, Item, CaseSens, Whole, Tmp, Starts));
  end;
  if CaseSens then Result := Pos(Item, S) > 0
  else
  begin
    Hay := LowerCase(S); Pat := LowerCase(Item);
    Result := Pos(Pat, Hay) > 0;
  end;
end;

{ ---- the forms of a word (mkbibforms): loving finds love, ran finds run ---- }

var
  FormKeys: array[0..15] of String;
  FormVals: array[0..15] of TWordForms;
  FormNext: Integer = 0;

{ Item and its other forms; only a single word, and not when whole words are wanted (that is exactly the word) }
function FormsOf(const Item: String; Whole: Boolean): TWordForms;
var i: Integer;
begin
  if Whole or (Pos(' ', Item) > 0) then begin SetLength(Result, 1); Result[0] := Item; Exit; end;
  for i := 0 to High(FormKeys) do
    if FormKeys[i] = Item then Exit(FormVals[i]);
  WordForms(Item, Result);
  FormKeys[FormNext] := Item;
  FormVals[FormNext] := Result;
  FormNext := (FormNext + 1) mod Length(FormKeys);
end;

function Occurs(const S, Item: String; CaseSens, Whole: Boolean; Starts: Boolean = False): Boolean;
var F: TWordForms; i: Integer;
begin
  Result := OccursOne(S, Item, CaseSens, Whole, Starts);
  if Result or Whole then Exit;
  F := FormsOf(Item, Whole);
  { a short form (ran, men) only as a whole word: it is inside too many other words }
  for i := 1 to High(F) do
    if OccursOne(S, F[i], CaseSens, Length(F[i]) < 4, Starts and (Length(F[i]) >= 4)) then Exit(True);
end;

function ItemSpans(const S, Item: String; CaseSens, Whole: Boolean; var Spans: TFindSpans; Starts: Boolean = False): Boolean;
var F: TWordForms; i: Integer;
begin
  Result := ItemSpansOne(S, Item, CaseSens, Whole, Spans, Starts);
  if Whole then Exit;
  F := FormsOf(Item, Whole);
  for i := 1 to High(F) do
    if ItemSpansOne(S, F[i], CaseSens, Length(F[i]) < 4, Spans, Starts and (Length(F[i]) >= 4)) then Result := True;
end;

function PlainWord(const W: String): Boolean;
var i: Integer;
begin
  Result := W <> '';
  for i := 1 to Length(W) do
    if not (W[i] in ['a'..'z', 'A'..'Z']) then Exit(False);
end;

function RawMayMatch(const Raw: String; const Items: TFindItems; Whole: Boolean): Boolean;
var
  Low: String;
  F: TWordForms;
  i, j: Integer;
begin
  Result := True;
  Low := LowerCase(Raw);
  for i := 0 to High(Items) do
  begin
    if not PlainWord(Items[i]) then Exit;
    F := FormsOf(Items[i], Whole);
    for j := 0 to High(F) do
      if not PlainWord(F[j]) then Exit
      else if Pos(LowerCase(F[j]), Low) > 0 then Exit;
  end;
  Result := False;
end;

function FindCount(const S: String; const Items: TFindItems; CaseSens, Whole: Boolean; Starts: Boolean = False): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to High(Items) do
    if Occurs(S, Items[i], CaseSens, Whole, Starts) then Inc(Result);
end;

function FindMarks(const S: String; const Items: TFindItems; CaseSens, Whole: Boolean; var Spans: TFindSpans; Starts: Boolean = False): Boolean;
var
  i, j, k: Integer;
  T: TFindSpan;
  Out: TFindSpans;
begin
  SetLength(Spans, 0);
  for i := 0 to High(Items) do ItemSpans(S, Items[i], CaseSens, Whole, Spans, Starts);
  { by position, overlapping places merged into one }
  for i := 1 to High(Spans) do
  begin
    T := Spans[i];
    j := i - 1;
    while (j >= 0) and (Spans[j].P > T.P) do begin Spans[j + 1] := Spans[j]; Dec(j); end;
    Spans[j + 1] := T;
  end;
  SetLength(Out, 0);
  for i := 0 to High(Spans) do
    if (Length(Out) > 0) and (Spans[i].P <= Out[High(Out)].P + Out[High(Out)].L) then
    begin
      k := Spans[i].P + Spans[i].L - Out[High(Out)].P;
      if k > Out[High(Out)].L then Out[High(Out)].L := k;
    end
    else
    begin
      SetLength(Out, Length(Out) + 1);
      Out[High(Out)] := Spans[i];
    end;
  Spans := Out;
  Result := Length(Spans) > 0;
end;

var
  QItems: TFindItems;
  QCase, QWhole, QAny, QStarts: Boolean;

procedure SetFindQuery(const Items: TFindItems; CaseSens, Whole, Any: Boolean; Starts: Boolean = False);
begin
  QStarts := Starts;
  QItems := Copy(Items);
  QCase := CaseSens; QWhole := Whole; QAny := Any;
end;

function FindHook(const T: AnsiString): Boolean;
var i: Integer;
begin
  if QAny then
  begin
    Result := False;
    for i := 0 to High(QItems) do
      if Occurs(T, QItems[i], QCase, QWhole, QStarts) then Exit(True);
  end
  else
  begin
    Result := True;
    for i := 0 to High(QItems) do
      if not Occurs(T, QItems[i], QCase, QWhole, QStarts) then Exit(False);
  end;
end;

end.
