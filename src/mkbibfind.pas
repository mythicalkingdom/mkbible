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

{ Like Google: a word or phrase in "quotes" is exactly that, whole words, ignoring case unless Case is on, with no other forms of the
  words.  SplitFindTerm marks such an item with ExactMark in front of its text (use ItemText to get the text). }
const ExactMark = #1;
const ExcludeMark = #2;
function ItemText(const Item: String): String;

{ OR and ( ): "(love OR charity) neighbour", "faith OR hope OR love", "(love OR charity) NEAR/5 (neighbour OR brother)".  OR is written in
  capitals (or is a word of the Bible; "OR" in quotes is the word); AND is allowed and means what a space means; a quoted phrase or a
  -word stays as it is.  ExpandFindTerm is True when Term has an OR or a bracket (outside quotes) and then gives the alternatives, each a
  plain term (words, phrases, -words, NEAR) that the search runs as it always did; a verse is a hit when it is a hit of any of them.
  SplitFindTerm of such a term gives all the words of all the alternatives (to mark them in a verse).  At most MaxAlts alternatives. }
const MaxAlts = 32;

{ in: limits a search to a part of the Bible, like site: in Google: "love in:nt", "faith in:james", "grace in:'romans 1-8'", "peace in:gospels"
  (scope: is the same).  ExtractInFilters takes the in: parts out of Term (outside quotes): Rest is Term without them, Specs the values
  (quotes removed, as typed: nt, james, romans 1-8); False when there is none.  What a value means is for mkbibsearch (it needs the Bible). }
function ExtractInFilters(const Term: String; out Rest: String; out Specs: TFindItems): Boolean;
{ Term with its in: parts replaced by in:Value (a Value with blanks is put in quotes; Value '' only takes them out): what the scope chips write
  into the search box.  A search with OR gets brackets round it first, so that the place is for all of it. }
function ReplaceInFilter(const Term, Value: String): String;
function ExpandFindTerm(const TermIn: String; out Alts: TFindItems): Boolean;

{ the words and "quoted phrases" of Term; a term that is one word or one phrase comes back whole, as typed }
procedure SplitFindTerm(const Term: String; out Items: TFindItems);

{ NEAR: "love NEAR neighbor" (the words at most 5 words apart, in any order), "love NEAR/10 neighbor", "a NEAR b NEAR c" (each within
  the distance of the one before it), "a phrase" NEAR word.  NEAR is written in capitals (near is a word of the Bible).
  SplitFindTerm sets NearDist to the distance (0 = not a NEAR search) and returns the words and phrases without NEAR; FindCount
  then counts all of them or none. }
var NearDist: Integer = 0;
{ True for a search that has NEAR, an exclusion (-word) or a wildcard (*): these are not a subject or a place }
function IsNearTerm(const Term: String): Boolean;

{ Exclusion: "love -brotherly" (a verse with the word after the minus is left out; -"a phrase" too).  SplitFindTerm puts the
  excluded words and phrases in ExcludeItems and returns the others; FindCount gives 0 for a verse that has one of them.
  A search of only exclusions is not one: the words are searched for as typed.
  Wildcard: * in a word stands for any letters (lov* finds love, loved, lovely; *ing; l*ve), a * between spaces in a phrase for any
  one word ("the * of God").  Matches whole words. }
var ExcludeItems: TFindItems;

{ how many of the Items occur in S }
function FindCount(const S: String; const Items: TFindItems; CaseSens, Whole: Boolean; Starts: Boolean = False): Integer;

{ Phrases in quotes are matched loosely when this is on (the search turns it on when no verse has the phrase exactly): the words
  of the phrase in the same order, with other words between them, in other forms, a word of them missing or a letter wrong
  ("the LORD is my shepherd" finds "The LORD is my shepherd", "created the heaven and the earth" finds "created the heavens and
  the earth").  At least two words that matter must be there, and three out of four of them. }
var FuzzyPhrases: Boolean = False;
{ How a word without quotes or wildcard is matched when none of Whole (exactly the word) and Starts is asked for.  False, the
  default, is as web search does it: the whole word and its other forms (love finds loves, loved, loving, loveth; ant finds ant, ants,
  not plant or servant).  True matches the letters inside other words as well (ant finds plant, servant, covenant).  A search sets it
  from its options; a program that marks the words of a hit must have it the way the search had it. }
var FindInside: Boolean = False;

{ A quick look at the stored text of a verse (with its markup) before it is made into plain text, which is the slow part of
  a search: False when none of the words (or their forms) can be in the verse.  True when unsure (phrases, signs, accents). }
function RawMayMatch(const Raw: String; const Items: TFindItems; Whole: Boolean): Boolean;

{ does the word or phrase Item occur in S (as FindCount counts one item) }
function Occurs(const S, Item0: String; CaseSens, Whole: Boolean; Starts: Boolean = False): Boolean;

{ are all the Items in S, each within Dist words of the one before it (any order); the ranking of a search uses it }
function NearMatch(const S: String; const Items: TFindItems; Dist: Integer; CaseSens, Whole, Starts: Boolean): Boolean;

{ the places of every item in S (in order of position, overlaps merged); False when there is none }
function FindMarks(const S: String; const Items: TFindItems; CaseSens, Whole: Boolean; var Spans: TFindSpans; Starts: Boolean = False): Boolean;

{ for BibMatchHook of the engine: SetFindQuery first, then the hook asks FindHook for every verse }
procedure SetFindQuery(const Items: TFindItems; CaseSens, Whole, Any: Boolean; Starts: Boolean = False);
function FindHook(const T: AnsiString): Boolean;

implementation

uses SysUtils, StrUtils, Classes, RegExpr, mkbibforms;

function ItemText(const Item: String): String;
begin
  if (Item <> '') and (Item[1] = ExactMark) then Result := Copy(Item, 2, Length(Item)) else Result := Item;
end;

function NearMark(const S: String): Boolean;
begin
  Result := (S = 'NEAR') or ((Copy(S, 1, 5) = 'NEAR/') and (StrToIntDef(Copy(S, 6, 9), 0) > 0));
end;

function IsNearTerm(const Term: String): Boolean;
var It: TFindItems; Save: Integer; SaveEx: TFindItems; i: Integer;
begin
  Save := NearDist;
  SaveEx := Copy(ExcludeItems);
  SplitFindTerm(Term, It);
  Result := (NearDist > 0) or (Length(ExcludeItems) > 0);
  for i := 0 to High(It) do
    if Pos('*', It[i]) > 0 then Result := True;
  NearDist := Save;
  ExcludeItems := SaveEx;
end;

{ ---- OR and ( ) ---- }

{ the next atom of S from P: a run without blanks or brackets (a quoted part may have them); P goes past it.  '(' and ')' are atoms of their own }
function NextAtom(const S: String; var P: Integer): String;
var InQ: Boolean;
begin
  Result := '';
  while (P <= Length(S)) and (S[P] <= ' ') do Inc(P);
  if P > Length(S) then Exit;
  if S[P] in ['(', ')'] then begin Result := S[P]; Inc(P); Exit; end;
  InQ := False;
  while P <= Length(S) do
  begin
    if S[P] = '"' then InQ := not InQ
    else if (not InQ) and ((S[P] <= ' ') or (S[P] in ['(', ')'])) then Break;
    Result := Result + S[P];
    Inc(P);
  end;
end;

function Product(const A, B: TFindItems): TFindItems;
var i, j: Integer;
begin
  SetLength(Result, 0);
  for i := 0 to High(A) do
    for j := 0 to High(B) do
    begin
      if Length(Result) >= MaxAlts then Exit;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Trim(A[i] + ' ' + B[j]);
    end;
end;

function ExpandFindTerm(const TermIn: String; out Alts: TFindItems): Boolean;
var
  P, Q: Integer;
  Term: String;
  Compound: Boolean;

  function ParseOr: TFindItems; forward;

  function ParseAnd: TFindItems;
  var A: String; G, One: TFindItems;
  begin
    SetLength(Result, 1); Result[0] := '';
    while True do
    begin
      Q := P;
      A := NextAtom(Term, Q);
      if (A = '') or (A = ')') or (A = 'OR') then Break;
      P := Q;
      if A = '(' then
      begin
        Compound := True;
        G := ParseOr;
        Q := P;
        if NextAtom(Term, Q) = ')' then P := Q;
        Result := Product(Result, G);
      end
      else if (A = 'AND') or (A = '-') then Continue
      else begin SetLength(One, 1); One[0] := A; Result := Product(Result, One); end;
    end;
  end;

  function ParseOr: TFindItems;
  var B: TFindItems; i: Integer;
  begin
    Result := ParseAnd;
    while True do
    begin
      Q := P;
      if NextAtom(Term, Q) <> 'OR' then Break;
      P := Q;
      Compound := True;
      B := ParseAnd;
      for i := 0 to High(B) do
        if Length(Result) < MaxAlts then begin SetLength(Result, Length(Result) + 1); Result[High(Result)] := B[i]; end;
    end;
  end;

var All, Out_: TFindItems; i, Depth: Integer; InQ: Boolean;
begin
  SetLength(Alts, 0);
  Result := False;
  if (Pos('OR', TermIn) = 0) and (Pos('(', TermIn) = 0) then Exit;
  { a closing bracket that was never opened is left out }
  Term := '';
  Depth := 0;
  InQ := False;
  for i := 1 to Length(TermIn) do
  begin
    if TermIn[i] = '"' then InQ := not InQ;
    if not InQ then
    begin
      if TermIn[i] = '(' then Inc(Depth)
      else if TermIn[i] = ')' then begin if Depth = 0 then Continue; Dec(Depth); end;
    end;
    Term := Term + TermIn[i];
  end;
  P := 1;
  Compound := False;
  All := ParseOr;
  if not Compound then Exit;
  Out_ := nil;
  SetLength(Out_, 0);
  for i := 0 to High(All) do
    if All[i] <> '' then begin SetLength(Out_, Length(Out_) + 1); Out_[High(Out_)] := All[i]; end;
  Alts := Out_;
  Result := Length(Alts) > 0;
end;

function IsInAtom(const A: String; out Val: String): Boolean;
var L: String;
begin
  Result := False;
  Val := '';
  L := LowerCase(Copy(A, 1, 6));
  if Copy(L, 1, 3) = 'in:' then Val := Copy(A, 4, Length(A))
  else if L = 'scope:' then Val := Copy(A, 7, Length(A))
  else Exit;
  Val := StringReplace(Val, '"', '', [rfReplaceAll]);
  Result := True;
end;

function ExtractInFilters(const Term: String; out Rest: String; out Specs: TFindItems): Boolean;
var P: Integer; A, V: String;
begin
  Rest := '';
  Result := False;
  SetLength(Specs, 0);
  if Pos(':', Term) = 0 then begin Rest := Term; Exit; end;
  P := 1;
  while True do
  begin
    A := NextAtom(Term, P);
    if A = '' then Break;
    if (A[1] <> '"') and IsInAtom(A, V) then
    begin
      Result := True;
      V := Trim(V);
      if V <> '' then begin SetLength(Specs, Length(Specs) + 1); Specs[High(Specs)] := V; end;
    end
    else begin if Rest <> '' then Rest := Rest + ' '; Rest := Rest + A; end;
  end;
end;

{ an OR outside brackets }
function TopLevelOr(const T: String): Boolean;
var P, Depth: Integer; A: String;
begin
  Result := False;
  Depth := 0;
  P := 1;
  while True do
  begin
    A := NextAtom(T, P);
    if A = '' then Break;
    if A = '(' then Inc(Depth)
    else if A = ')' then begin if Depth > 0 then Dec(Depth); end
    else if (A = 'OR') and (Depth = 0) then Exit(True);
  end;
end;

function ReplaceInFilter(const Term, Value: String): String;
var P, P0, P1: Integer; A, V: String;
begin
  Result := '';
  P := 1;
  while True do
  begin
    P0 := P;
    A := NextAtom(Term, P);
    if A = '' then Break;
    P1 := P0;
    if (A[1] <> '"') and IsInAtom(A, V) then Continue;
    Result := Result + Copy(Term, P1, P - P1);
  end;
  Result := Trim(Result);
  if Value = '' then Exit;
  if TopLevelOr(Result) then Result := '(' + Result + ')';
  if Result <> '' then Result := Result + ' ';
  if Pos(' ', Value) > 0 then Result := Result + 'in:"' + Value + '"' else Result := Result + 'in:' + Value;
end;

{ Term without its OR, AND and brackets (the words of every alternative together), or Term itself when it has none }
function FlattenTerm(const Term: String): String;
var P: Integer; A, V: String; Changed: Boolean;
begin
  Result := '';
  Changed := False;
  if (Pos('OR', Term) = 0) and (Pos('AND', Term) = 0) and (Pos('(', Term) = 0) and (Pos(')', Term) = 0) and (Pos(':', Term) = 0) then Exit(Term);
  P := 1;
  while True do
  begin
    A := NextAtom(Term, P);
    if A = '' then Break;
    if (A = 'OR') or (A = 'AND') or (A = '(') or (A = ')') or ((A[1] <> '"') and IsInAtom(A, V)) then begin Changed := True; Continue; end;
    if Result <> '' then Result := Result + ' ';
    Result := Result + A;
  end;
  if not Changed then Result := Term;
end;

procedure SplitFindTerm1(const Term: String; out Items: TFindItems); forward;

procedure SplitFindTerm(const Term: String; out Items: TFindItems);
begin
  SplitFindTerm1(FlattenTerm(Term), Items);
end;

procedure SplitFindTerm1(const Term: String; out Items: TFindItems);
var
  i: Integer;
  Cur: String;
  InQ, Quoted, Good, ExNext, InQ_open: Boolean;
  Out_: TFindItems;

  procedure Push;
  begin
    Cur := Trim(Cur);
    if (not InQ) and (Length(Cur) > 1) and (Cur[1] = '-') and not (Cur[2] in ['0'..'9', '-']) then
    begin
      Cur := Copy(Cur, 2, Length(Cur));                      { -word: left out }
      ExNext := True;
    end;
    if (Cur <> '') and (Length(Items) < MaxFindItems) then
    begin
      SetLength(Items, Length(Items) + 1);
      if InQ then Items[High(Items)] := ExactMark + Cur      { the closing quote: exactly this }
      else Items[High(Items)] := Cur;
      if ExNext then Items[High(Items)] := ExcludeMark + Items[High(Items)];
    end;
    if not (InQ_open) then ExNext := False;
    Cur := '';
  end;

begin
  SetLength(Items, 0);
  Cur := '';
  InQ := False;
  Quoted := False;
  ExNext := False;
  InQ_open := False;
  for i := 1 to Length(Term) do
    if Term[i] = '"' then
    begin
      if (not InQ) and (Cur = '-') then begin ExNext := True; Cur := ''; end;       { -"a phrase" }
      InQ_open := not InQ;                                    { the push at an opening quote keeps the mark for the closing one }
      Push;
      InQ_open := False;
      InQ := not InQ; Quoted := True;
    end
    else if (Term[i] <= ' ') and not InQ then Push
    else Cur := Cur + Term[i];
  Push;
  { the words left out: apart from the others (when there are others) }
  SetLength(ExcludeItems, 0);
  Out_ := nil;
  SetLength(Out_, 0);
  for i := 0 to High(Items) do
    if (Items[i] <> '') and (Items[i][1] = ExcludeMark) then
    begin
      SetLength(ExcludeItems, Length(ExcludeItems) + 1);
      ExcludeItems[High(ExcludeItems)] := Copy(Items[i], 2, Length(Items[i]));
    end
    else begin SetLength(Out_, Length(Out_) + 1); Out_[High(Out_)] := Items[i]; end;
  if (Length(Out_) = 0) and (Length(ExcludeItems) > 0) then
  begin
    { only exclusions: not an exclusion, the words as typed }
    SetLength(ExcludeItems, 0);
    SetLength(Items, 1);
    Items[0] := Term;
    NearDist := 0;
    Exit;
  end;
  if Length(ExcludeItems) > 0 then begin Items := Out_; Quoted := Quoted or (Length(Items) > 1); end;
  { nothing to split: the term as typed (with its blanks, as plain text searches always were) }
  if ((Length(Items) = 0) or ((Length(Items) = 1) and not Quoted)) and (Length(ExcludeItems) = 0) then
  begin
    SetLength(Items, 1);
    Items[0] := Term;
  end;
  NearDist := 0;
  { NEAR / NEAR/n between two words or phrases }
  if Length(Items) >= 3 then
  begin
    Out_ := nil;
    SetLength(Out_, 0);
    Good := True;
    for i := 0 to High(Items) do
      if (Items[i] = 'NEAR') or ((Copy(Items[i], 1, 5) = 'NEAR/') and (StrToIntDef(Copy(Items[i], 6, 9), 0) > 0)) then
      begin
        if (i = 0) or (i = High(Items)) or (NearMark(Items[i - 1])) then begin Good := False; Break; end;
        if NearDist = 0 then
          if Items[i] = 'NEAR' then NearDist := 5 else NearDist := StrToIntDef(Copy(Items[i], 6, 9), 5);
      end
      else if (i > 0) and not NearMark(Items[i - 1]) then begin Good := False; Break; end   { words without NEAR between: not a NEAR search }
      else begin SetLength(Out_, Length(Out_) + 1); Out_[High(Out_)] := Items[i]; end;
    if Good and (NearDist > 0) and (Length(Out_) >= 2) then Items := Out_
    else NearDist := 0;
  end;
end;

{ ---- one item ---- }

function IsWordByte(C: Char): Boolean;
begin
  Result := (C in ['a'..'z', 'A'..'Z', '0'..'9', '''']) or (C >= #128);
end;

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
  { \b only next to a letter or digit: a phrase typed with a comma at its end has no word edge there }
  if Starts then Result.Expression := IfThen(IsWordByte(Item[1]), '\b', '') + '(?:' + QuoteRegExprMetaChars(Item) + ')'      { a word that begins with it }
  else Result.Expression := IfThen(IsWordByte(Item[1]), '\b', '') + '(?:' + QuoteRegExprMetaChars(Item) + ')' + IfThen(IsWordByte(Item[Length(Item)]), '\b', '');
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

{ ---- a phrase matched loosely ---- }

type
  TTok = record P, L: Integer; W: String; end;
  TToks = array of TTok;

procedure Tokens(const S: String; out T: TToks);
var i, St: Integer;

  procedure Push(A, B: Integer);
  var W: String;
  begin
    W := LowerCase(Copy(S, A, B - A + 1));
    while (W <> '') and (W[1] = '''') do Delete(W, 1, 1);
    while (W <> '') and (W[Length(W)] = '''') do Delete(W, Length(W), 1);
    if W = '' then Exit;
    SetLength(T, Length(T) + 1);
    T[High(T)].P := A; T[High(T)].L := B - A + 1; T[High(T)].W := W;
  end;

begin
  SetLength(T, 0);
  St := 0;
  for i := 1 to Length(S) do
    if IsWordByte(S[i]) then begin if St = 0 then St := i; end
    else if St > 0 then begin Push(St, i - 1); St := 0; end;
  if St > 0 then Push(St, Length(S));
end;

const
  SmallWords = ' the a an and of to in is are was were be it that for with as but or not by on at from this his her my your thy thine thou thee ye you i he she they we them their us our me him unto shall will ';

var
  PrepKey: String = #1;
  PrepCW: TToks;
  PrepForms: array of TWordForms;

function SameWordLoose(const A, B: String): Boolean;
var i: Integer;
begin
  if A = B then Exit(True);
  { one letter wrong, missing or added, in a word of five letters or more (spelling from memory) }
  if (Length(A) < 5) or (Abs(Length(A) - Length(B)) > 1) then Exit(False);
  i := 1;
  while (i <= Length(A)) and (i <= Length(B)) and (A[i] = B[i]) do Inc(i);
  if Length(A) = Length(B) then Result := Copy(A, i + 1, Length(A)) = Copy(B, i + 1, Length(B))
  else if Length(A) > Length(B) then Result := Copy(A, i + 1, Length(A)) = Copy(B, i, Length(B))
  else Result := Copy(A, i, Length(A)) = Copy(B, i + 1, Length(B));
end;

{ the places of the words of Verse that are in Phrase, in its order; False when there are not enough }
function FuzzyMatch(const Verse, Phrase: String; var Spans: TFindSpans; AddSpans: Boolean): Boolean;
const
  MaxGap = 8;
var
  VT, PT, CW: TToks;
  Forms: array of TWordForms;
  i, j, k, Start, Best, Got, Last, Need, Seen: Integer;
  BestAt, Cur, Mask: array of Integer;
  F: TWordForms;

  function Hit(Kw: Integer; const Tok: String): Boolean;
  var m: Integer;
  begin
    Result := SameWordLoose(CW[Kw].W, Tok);
    if Result then Exit;
    for m := 1 to High(Forms[Kw]) do
      if Forms[Kw][m] = Tok then Exit(True);
  end;

begin
  Result := False;
  if Phrase <> PrepKey then
  begin
    { the words of the phrase that matter and their forms: made once for all the verses of a search }
    Tokens(Phrase, PT);
    SetLength(PrepCW, 0);
    for i := 0 to High(PT) do
      if Pos(' ' + PT[i].W + ' ', SmallWords) = 0 then begin SetLength(PrepCW, Length(PrepCW) + 1); PrepCW[High(PrepCW)] := PT[i]; end;
    SetLength(PrepForms, Length(PrepCW));
    for i := 0 to High(PrepCW) do
    begin
      WordForms(PrepCW[i].W, F);
      PrepForms[i] := F;
    end;
    PrepKey := Phrase;
  end;
  CW := PrepCW;
  Forms := PrepForms;
  if (Length(CW) < 2) or (Length(CW) > 30) then Exit;            { one word that matters: the plain search finds it }
  Tokens(Verse, VT);
  if Length(VT) < 2 then Exit;
  Need := (3 * Length(CW) + 3) div 4;
  if Need < 2 then Need := 2;
  { which words of the phrase each word of the verse is (one pass over the verse), and a look whether enough of them are there }
  SetLength(Mask, Length(VT));
  Seen := 0;
  for j := 0 to High(VT) do
  begin
    Mask[j] := 0;
    for k := 0 to High(CW) do
      if Hit(k, VT[j].W) then begin Mask[j] := Mask[j] or (1 shl k); Seen := Seen or (1 shl k); end;
  end;
  Got := 0;
  for k := 0 to High(CW) do if (Seen and (1 shl k)) <> 0 then Inc(Got);
  if Got < Need then Exit;
  Best := 0;
  SetLength(BestAt, Length(CW)); SetLength(Cur, Length(CW));
  { every place of the words as the start; the words after it as near and in order as can be }
  for Start := 0 to High(VT) do
  begin
    if Mask[Start] = 0 then Continue;
    for k := 0 to High(CW) do Cur[k] := -1;
    Got := 0; Last := -1;
    for k := 0 to High(CW) do
      for j := Last + 1 to High(VT) do
      begin
        if (Last >= 0) and (j - Last - 1 > MaxGap) then Break;
        if (Last < 0) and (j < Start) then Continue;
        if (Last < 0) and (j > Start + (MaxGap + 1) * (k + 1)) then Break;
        if (Mask[j] and (1 shl k)) <> 0 then begin Cur[k] := j; Last := j; Inc(Got); Break; end;
      end;
    if Got > Best then
    begin
      Best := Got;
      for k := 0 to High(CW) do BestAt[k] := Cur[k];
      if Best = Length(CW) then Break;
    end;
  end;
  Result := Best >= Need;
  if Result and AddSpans then
    for k := 0 to High(CW) do
      if BestAt[k] >= 0 then
      begin
        SetLength(Spans, Length(Spans) + 1);
        Spans[High(Spans)].P := VT[BestAt[k]].P; Spans[High(Spans)].L := VT[BestAt[k]].L;
      end;
end;

function FuzzyPhraseHit(const Verse, Phrase: String): Boolean;
var Dummy: TFindSpans;
begin
  SetLength(Dummy, 0);
  Result := FuzzyMatch(Verse, Phrase, Dummy, False);
end;

{ ---- wildcards: * in a word is any letters, a * between spaces is any one word ---- }

const
  WordClass = '[A-Za-z0-9''\x80-\xFF]';

var
  WildKeys: TStringList = nil;

function WildRe(const Item: String; CaseSens: Boolean): TRegExpr;
var
  Key, E: String;
  i, Idx: Integer;
  AtStart, AtEnd: Boolean;
begin
  if WildKeys = nil then begin WildKeys := TStringList.Create; WildKeys.Sorted := True; WildKeys.OwnsObjects := True; end;
  Key := IntToStr(Ord(CaseSens)) + '|' + Item;
  Idx := WildKeys.IndexOf(Key);
  if Idx >= 0 then Exit(TRegExpr(WildKeys.Objects[Idx]));
  if WildKeys.Count > 64 then WildKeys.Clear;
  E := '';
  for i := 1 to Length(Item) do
    if Item[i] = '*' then
    begin
      AtStart := (i = 1) or (Item[i - 1] = ' ');
      AtEnd := (i = Length(Item)) or (Item[i + 1] = ' ');
      if AtStart and AtEnd and (Pos(' ', Item) > 0) then E := E + WordClass + '+'      { a word of the phrase }
      else E := E + WordClass + '*';
    end
    else if Item[i] = ' ' then E := E + '\s+'
    else E := E + QuoteRegExprMetaChars(Item[i]);
  if (Item <> '') and (IsWordByte(Item[1]) or (Item[1] = '*')) then E := '\b' + E;
  if (Item <> '') and (IsWordByte(Item[Length(Item)]) or (Item[Length(Item)] = '*')) then E := E + '\b';
  Result := TRegExpr.Create;
  Result.ModifierI := not CaseSens;
  Result.Expression := E;
  Result.Compile;
  WildKeys.AddObject(Key, Result);
end;

function WildOccurs(const S, Item: String; CaseSens: Boolean): Boolean;
begin
  Result := False;
  try
    Result := WildRe(Item, CaseSens).Exec(S);
  except
  end;
end;

function WildSpans(const S, Item: String; CaseSens: Boolean; var Spans: TFindSpans): Boolean;
var Re: TRegExpr;
begin
  Result := False;
  try
    Re := WildRe(Item, CaseSens);
    if Re.Exec(S) then
      repeat
        if Re.MatchLen[0] > 0 then
        begin
          SetLength(Spans, Length(Spans) + 1);
          Spans[High(Spans)].P := Re.MatchPos[0]; Spans[High(Spans)].L := Re.MatchLen[0];
          Result := True;
        end;
      until (Length(Spans) >= 300) or (not Re.ExecNext);
  except
  end;
end;

function Occurs(const S, Item0: String; CaseSens, Whole: Boolean; Starts: Boolean = False): Boolean;
var F: TWordForms; i: Integer; Item: String; Word: Boolean;
begin
  if (Item0 <> '') and (Pos('*', Item0) > 0) and (Length(ItemText(Item0)) > 1) then Exit(WildOccurs(S, ItemText(Item0), CaseSens));
  if (Item0 <> '') and (Item0[1] = ExactMark) then
  begin
    { in quotes: exactly this, whole words }
    Item := Copy(Item0, 2, Length(Item0));
    Result := OccursOne(S, Item, CaseSens, True, False);
    if (not Result) and FuzzyPhrases and (Pos(' ', Item) > 0) then Result := FuzzyPhraseHit(S, Item);
    Exit;
  end;
  Item := Item0;
  Word := (not Whole) and (not Starts) and (not FindInside);       { the default: whole words, and their forms }
  Result := OccursOne(S, Item, CaseSens, Whole or Word, Starts);
  if (not Result) and FuzzyPhrases and (Pos(' ', Item) > 0) and FuzzyPhraseHit(S, Item) then Exit(True);
  if Result or Whole then Exit;
  F := FormsOf(Item, Whole);
  { a short form (ran, men) only as a whole word: it is inside too many other words }
  for i := 1 to High(F) do
    if OccursOne(S, F[i], CaseSens, Word or (Length(F[i]) < 4), Starts and (Length(F[i]) >= 4)) then Exit(True);
end;

function ItemSpans(const S, Item0: String; CaseSens, Whole: Boolean; var Spans: TFindSpans; Starts: Boolean = False): Boolean;
var F: TWordForms; i: Integer; Item: String; Word: Boolean;
begin
  if (Item0 <> '') and (Pos('*', Item0) > 0) and (Length(ItemText(Item0)) > 1) then Exit(WildSpans(S, ItemText(Item0), CaseSens, Spans));
  if (Item0 <> '') and (Item0[1] = ExactMark) then
  begin
    Item := Copy(Item0, 2, Length(Item0));
    Result := ItemSpansOne(S, Item, CaseSens, True, Spans, False);
    if (not Result) and FuzzyPhrases and (Pos(' ', Item) > 0) then Result := FuzzyMatch(S, Item, Spans, True);
    Exit;
  end;
  Item := Item0;
  Word := (not Whole) and (not Starts) and (not FindInside);
  Result := ItemSpansOne(S, Item, CaseSens, Whole or Word, Spans, Starts);
  if (not Result) and FuzzyPhrases and (Pos(' ', Item) > 0) and FuzzyMatch(S, Item, Spans, True) then Exit(True);
  if Whole then Exit;
  F := FormsOf(Item, Whole);
  for i := 1 to High(F) do
    if ItemSpansOne(S, F[i], CaseSens, Word or (Length(F[i]) < 4), Spans, Starts and (Length(F[i]) >= 4)) then Result := True;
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
    if not PlainWord(ItemText(Items[i])) then Exit;
    if (Items[i] <> '') and (Items[i][1] = ExactMark) then
    begin
      if Pos(LowerCase(ItemText(Items[i])), Low) > 0 then Exit;
      Continue;
    end;
    F := FormsOf(Items[i], Whole);
    for j := 0 to High(F) do
      if not PlainWord(F[j]) then Exit
      else if Pos(LowerCase(F[j]), Low) > 0 then Exit;
  end;
  Result := False;
end;

{ ---- NEAR: the words close together, in any order ---- }

{ the places (first word, last word) of one item among the words of the verse }
procedure NearPlaces(const S: String; const VT: TToks; const Item: String; CaseSens, Whole, Starts: Boolean; out Pl: TFindSpans);
var
  PT: TToks;
  i, j: Integer;
  Same: Boolean;
begin
  SetLength(Pl, 0);
  if Pos(' ', Item) > 0 then
  begin
    { a phrase: its words one after the other }
    Tokens(Item, PT);
    if Length(PT) = 0 then Exit;
    for i := 0 to Length(VT) - Length(PT) do
    begin
      Same := True;
      for j := 0 to High(PT) do
        if VT[i + j].W <> PT[j].W then begin Same := False; Break; end;
      if Same then
      begin
        SetLength(Pl, Length(Pl) + 1);
        Pl[High(Pl)].P := i; Pl[High(Pl)].L := i + High(PT);
      end;
    end;
  end
  else
    for i := 0 to High(VT) do
      if Occurs(Copy(S, VT[i].P, VT[i].L), Item, CaseSens, Whole, Starts) then
      begin
        SetLength(Pl, Length(Pl) + 1);
        Pl[High(Pl)].P := i; Pl[High(Pl)].L := i;
      end;
end;

{ every item is in the verse, each one within Dist words of the one before it (not on the same word) }
function NearMatch(const S: String; const Items: TFindItems; Dist: Integer; CaseSens, Whole, Starts: Boolean): Boolean;
var
  VT: TToks;
  Prev, Cur, Keep: TFindSpans;
  k, a, b, d: Integer;
begin
  Result := False;
  Tokens(S, VT);
  for k := 0 to High(Items) do
  begin
    NearPlaces(S, VT, Items[k], CaseSens, Whole, Starts, Cur);
    if Length(Cur) = 0 then Exit;
    if k > 0 then
    begin
      SetLength(Keep, 0);
      for a := 0 to High(Cur) do
        for b := 0 to High(Prev) do
        begin
          if Cur[a].P > Prev[b].L then d := Cur[a].P - Prev[b].L
          else if Prev[b].P > Cur[a].L then d := Prev[b].P - Cur[a].L
          else Continue;                                   { the same word }
          if d <= Dist then
          begin
            SetLength(Keep, Length(Keep) + 1);
            Keep[High(Keep)] := Cur[a];
            Break;
          end;
        end;
      Cur := Keep;
      if Length(Cur) = 0 then Exit;
    end;
    Prev := Cur;
  end;
  Result := True;
end;

function FindCount(const S: String; const Items: TFindItems; CaseSens, Whole: Boolean; Starts: Boolean = False): Integer;
var i: Integer;
begin
  Result := 0;
  { a word that was asked to be left out: not this verse }
  for i := 0 to High(ExcludeItems) do
    if Occurs(S, ExcludeItems[i], CaseSens, Whole, Starts) then Exit(0);
  for i := 0 to High(Items) do
    if Occurs(S, Items[i], CaseSens, Whole, Starts) then Inc(Result);
  { NEAR: all of the words, close together, or nothing }
  if (NearDist > 0) and (Length(Items) > 1) then
    if (Result < Length(Items)) or not NearMatch(S, Items, NearDist, CaseSens, Whole, Starts) then Result := 0;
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
