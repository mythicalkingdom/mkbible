unit mkbibsearch;
{$mode objfpc}{$H+}
{ Searching a Bible module for what the user typed, the way every reader of MKBible does it (see mkbibfind for the rules of
  words and phrases):  several words mean all of them in the verse, in any order; when no verse has them all, the verses with
  some of them; Starts / Whole / Case narrow what a word matches; a regular expression is one expression.
  The hits come in Bible order, at most Max of them (Truncated says there were more).  With a Via module (the King James, for
  people who think in its words) the verses are found in that module and their text is the one of B. }

interface

uses MKBibAbs;

type
  TSearchOpts = record
    Scope: Integer;           { 0 the whole Bible, 1 Old Testament, 2 New Testament, 3 one book (Book) }
    Book: Integer;            { the book of scope 3, in the numbering of the module searched }
    CaseSens, Whole, Starts, Regex: Boolean;
    Max: Integer;             { most hits returned }
  end;

  TSearchHit = record
    B, C, V: Integer;         { in the numbering of the module the text comes from (B) }
    Txt: String;              { the verse, without the paragraph mark }
  end;
  TSearchHits = array of TSearchHit;

  TSearchResult = record
    Hits: TSearchHits;
    Truncated: Boolean;       { there are more than Max }
    AnyWord: Boolean;         { no verse has all the words: these have some of them }
    Err: String;              { not a valid regular expression }
  end;

function DefaultSearchOpts: TSearchOpts;

{ the verses of B that have Term }
procedure SearchBible(B: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
{ the verses of Via that have all of Term (a plain search, no regular expression), with their text taken from B }
procedure SearchBibleVia(B, Via: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);

implementation

uses SysUtils, RegExpr, mkbibfind;

const
  OTBooks = 39;

function DefaultSearchOpts: TSearchOpts;
begin
  Result.Scope := 0; Result.Book := 1;
  Result.CaseSens := False; Result.Whole := False; Result.Starts := False; Result.Regex := False;
  Result.Max := 50;
end;

{ the paragraph mark (pilcrow) that KJV style modules put before a verse is no part of the text }
function CleanVerse(const S: String): String;
begin
  Result := S;
  if Copy(Result, 1, 2) = #$C2#$B6 then Delete(Result, 1, 2);
  Result := Trim(Result);
end;

procedure BookRange(B: AbsBibPtr; const O: TSearchOpts; out B1, B2: Integer);
begin
  B1 := 1;
  B2 := B^.GetBookCount;
  case O.Scope of
    1: if B2 > OTBooks then B2 := OTBooks;
    2: B1 := OTBooks + 1;
    3: begin B1 := O.Book; B2 := O.Book; end;
  end;
end;

{ Src finds the verses (B itself, or the Via module); the text of a hit is the verse of B }
procedure Scan(B, Src: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
var
  Items: TFindItems;
  Multi: Boolean;
  Re: TRegExpr;
  Any: TSearchHits;
  AnyCnt: array of Integer;
  B1, B2, Bk, SB, C, V, I, K, J, Cnt, Limit: Integer;
  Osis, T, T2: String;
  H: TSearchHit;
  Ok: Boolean;
begin
  SetLength(R.Hits, 0);
  R.Truncated := False; R.AnyWord := False; R.Err := '';
  if Trim(Term) = '' then Exit;
  Re := nil;
  SetLength(Any, 0);
  SetLength(AnyCnt, 0);
  Limit := O.Max;
  if Limit < 1 then Limit := 50;
  Multi := False;
  if O.Regex then
  begin
    Re := TRegExpr.Create;
    try
      Re.ModifierI := not O.CaseSens;
      Re.Expression := Term;
      Re.Compile;
    except
      on E: Exception do begin R.Err := E.Message; Re.Free; Exit; end;
    end;
  end
  else
  begin
    SplitFindTerm(Term, Items);
    Multi := Length(Items) > 1;
  end;
  try
    BookRange(B, O, B1, B2);
    for Bk := B1 to B2 do
    begin
      SB := Bk;
      if Src <> B then
      begin
        Osis := B^.GetBookOSIS(Bk);
        SB := 0;
        for I := 1 to Src^.GetBookCount do
          if SameText(Src^.GetBookOSIS(I), Osis) then SB := I;
        if SB = 0 then Continue;
      end;
      for C := 1 to Src^.GetChapterCount(SB) do
        for V := 1 to Src^.GetVerseCount(SB, C) do
        begin
          if not Src^.SetRef(SB, C, V) then Continue;
          T := CleanVerse(Src^.GetVerseText);
          if T = '' then Continue;
          Cnt := 0;
          if O.Regex then
          begin
            try Ok := Re.Exec(T); except Ok := False; end;
            if Ok then Cnt := 1;
          end
          else Cnt := FindCount(T, Items, O.CaseSens, O.Whole, O.Starts);
          if Cnt = 0 then Continue;
          H.B := Bk; H.C := C; H.V := V; H.Txt := T;
          if Src <> B then
          begin
            if not B^.SetRef(Bk, C, V) then Continue;
            T2 := CleanVerse(B^.GetVerseText);
            if T2 = '' then Continue;
            H.Txt := T2;
          end;
          if O.Regex or (Cnt = Length(Items)) then
          begin
            if Length(R.Hits) >= Limit then begin R.Truncated := True; Exit; end;
            SetLength(R.Hits, Length(R.Hits) + 1);
            R.Hits[High(R.Hits)] := H;
          end
          else if Multi and (Length(Any) <= Limit) then
          begin
            SetLength(Any, Length(Any) + 1);
            SetLength(AnyCnt, Length(Any));
            Any[High(Any)] := H;
            AnyCnt[High(Any)] := Cnt;
          end;
        end;
    end;
    { no verse has all the words: the verses with some of them, those with most of the words first }
    if Multi and (Length(R.Hits) = 0) and (Length(Any) > 0) then
    begin
      for K := Length(Items) - 1 downto 1 do
        for J := 0 to High(Any) do
          if AnyCnt[J] = K then
          begin
            if Length(R.Hits) >= Limit then begin R.Truncated := True; Break; end;
            SetLength(R.Hits, Length(R.Hits) + 1);
            R.Hits[High(R.Hits)] := Any[J];
          end;
      R.AnyWord := Length(R.Hits) > 0;
    end;
  finally
    Re.Free;
  end;
end;

procedure SearchBible(B: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
begin
  Scan(B, B, Term, O, R);
end;

procedure SearchBibleVia(B, Via: AbsBibPtr; const Term: String; const O: TSearchOpts; out R: TSearchResult);
var P: TSearchOpts;
begin
  P := O;
  P.Regex := False;
  Scan(B, Via, Term, P, R);
  if R.AnyWord then begin SetLength(R.Hits, 0); R.AnyWord := False; R.Truncated := False; end;   { only verses with all the words }
end;

end.
