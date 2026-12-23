unit mkbibfuzzy;
{$mode objfpc}{$H+}
{ "Did you mean": when a search finds nothing (or only some of its words), the words of the module that are close to what was
  typed: a few letters off, or spelled differently but sounding alike (Nebuchadnezer, Melchisedec, Phillipians).
  The words of a module are collected once: run a search of the whole module with VocabHook as BibMatchHook (it always answers
  False, so the search itself finds nothing) after VocabBegin, then keep the TVocab. }

interface

uses Classes;

type
  TSuggestions = array of String;

  TVocab = class
  private
    Words: TStringList;                 { lower case words, sorted; Objects = how often the word occurs }
  public
    constructor Create;
    destructor Destroy; override;
    procedure AddText(const Raw: AnsiString);
    function Count: Integer;
    { True when some word of the module has Item inside it (the way a search matches) }
    function Known(const Item: String): Boolean;
    { up to Max words that are close to W, the best first (lower case) }
    procedure Candidates(const W: String; Max: Integer; out Found: TSuggestions);
    { up to three other searches for Term in which the words the module does not have are replaced by close ones;
      empty when every word is known or nothing is close }
    procedure Suggest(const Term: String; out Queries: TSuggestions);
  end;

{ the letters of a word as a rough sound: equal keys mean "sounds alike" }
function SoundKey(const W: String): String;
{ the number of edits (insert, delete, change, swap two neighbours) from A to B }
function EditDistance(const A, B: String): Integer;

{ for BibMatchHook while collecting: VocabBegin(V) first }
procedure VocabBegin(V: TVocab);
function VocabHook(const T: AnsiString): Boolean;

implementation

uses SysUtils, Math, mkbibfind;

function IsWordByte(C: Char): Boolean;
begin
  Result := (C in ['a'..'z', 'A'..'Z']) or (C >= #128);
end;

function Lower(const S: String): String;
var i: Integer;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if Result[i] in ['A'..'Z'] then Result[i] := Chr(Ord(Result[i]) + 32);
end;

function EditDistance(const A, B: String): Integer;
var
  D: array of array of Integer;
  i, j, c: Integer;
begin
  SetLength(D, Length(A) + 1, Length(B) + 1);
  for i := 0 to Length(A) do D[i][0] := i;
  for j := 0 to Length(B) do D[0][j] := j;
  for i := 1 to Length(A) do
    for j := 1 to Length(B) do
    begin
      if A[i] = B[j] then c := 0 else c := 1;
      D[i][j] := D[i - 1][j] + 1;
      if D[i][j - 1] + 1 < D[i][j] then D[i][j] := D[i][j - 1] + 1;
      if D[i - 1][j - 1] + c < D[i][j] then D[i][j] := D[i - 1][j - 1] + c;
      if (i > 1) and (j > 1) and (A[i] = B[j - 1]) and (A[i - 1] = B[j]) and (D[i - 2][j - 2] + 1 < D[i][j]) then
        D[i][j] := D[i - 2][j - 2] + 1;
    end;
  Result := D[Length(A)][Length(B)];
end;

function SoundKey(const W: String): String;
var
  S, R: String;
  i: Integer;
  C, Nx: Char;

  procedure Put(Ch: Char);
  begin
    if (R = '') or (R[Length(R)] <> Ch) then R := R + Ch;
  end;

begin
  S := Lower(W);
  { a few spellings at the start }
  if Copy(S, 1, 2) = 'kn' then Delete(S, 1, 1)
  else if Copy(S, 1, 2) = 'wr' then Delete(S, 1, 1)
  else if Copy(S, 1, 2) = 'ph' then S := 'f' + Copy(S, 3, MaxInt);
  R := '';
  i := 1;
  while i <= Length(S) do
  begin
    C := S[i];
    if i < Length(S) then Nx := S[i + 1] else Nx := #0;
    case C of
      'a', 'e', 'i', 'o', 'u', 'y':
        if i = 1 then Put('a');                       { vowels count only at the start }
      'p': if Nx = 'h' then begin Put('f'); Inc(i); end else Put('p');
      'c':
        if Nx = 'h' then begin Put('k'); Inc(i); end
        else if Nx = 'k' then begin Put('k'); Inc(i); end
        else if Nx in ['e', 'i', 'y'] then Put('s')
        else Put('k');
      'q', 'k': Put('k');
      's':
        if Nx = 'h' then begin Put('x'); Inc(i); end else Put('s');
      't': if Nx = 'h' then begin Put('t'); Inc(i); end else Put('t');
      'z': Put('s');
      'v': Put('f');
      'g':
        if Nx in ['e', 'i', 'y'] then Put('j') else Put('g');
      'd': if (Nx = 'g') and (i + 2 <= Length(S)) and (S[i + 2] in ['e', 'i', 'y']) then begin Put('j'); Inc(i); end else Put('d');
      'h': if i = 1 then Put('h');                    { h is silent inside a word: Jehovah, Rehoboam }
      'w': if (Nx in ['a', 'e', 'i', 'o', 'u']) then Put('w');
      'x': begin Put('k'); Put('s'); end;
    else
      if C in ['a'..'z'] then Put(C);
    end;
    Inc(i);
  end;
  Result := R;
end;

constructor TVocab.Create;
begin
  inherited Create;
  Words := TStringList.Create;
  Words.Sorted := True;
  Words.Duplicates := dupIgnore;
  Words.CaseSensitive := True;
end;

destructor TVocab.Destroy;
begin
  Words.Free;
  inherited Destroy;
end;

function TVocab.Count: Integer;
begin
  Result := Words.Count;
end;

procedure TVocab.AddText(const Raw: AnsiString);
var
  i, n, st, ix: Integer;
  W: String;

  procedure Take;
  begin
    if Length(W) >= 3 then
    begin
      W := Lower(W);
      if Words.Find(W, ix) then Words.Objects[ix] := TObject(PtrInt(Words.Objects[ix]) + 1)
      else Words.AddObject(W, TObject(PtrInt(1)));
    end;
    W := '';
  end;

begin
  n := Length(Raw);
  i := 1;
  W := '';
  while i <= n do
  begin
    if Raw[i] = '<' then
    begin
      Take;
      st := i;
      while (i <= n) and (Raw[i] <> '>') do Inc(i);
      if i > n then i := st + 1;                    { a lone < : go on after it }
    end
    else if Raw[i] = '&' then
    begin
      Take;
      st := i;
      while (i <= n) and (i - st < 10) and (Raw[i] <> ';') do Inc(i);
      if (i > n) or (Raw[i] <> ';') then i := st;
    end
    else if IsWordByte(Raw[i]) then W := W + Raw[i]
    else Take;
    Inc(i);
  end;
  Take;
end;

function TVocab.Known(const Item: String): Boolean;
var
  L: String;
  i: Integer;
begin
  L := Lower(Trim(Item));
  Result := L = '';
  if Result then Exit;
  if Words.Find(L, i) then Exit(True);
  for i := 0 to Words.Count - 1 do
    if Pos(L, Words[i]) > 0 then Exit(True);
end;

procedure TVocab.Candidates(const W: String; Max: Integer; out Found: TSuggestions);
type
  TCand = record Score, Freq: Integer; Word: String; end;
var
  L, Key, X: String;
  C: array of TCand;
  i, j, d, n, sc: Integer;
  Same: Boolean;
  T: TCand;
begin
  SetLength(Found, 0);
  L := Lower(Trim(W));
  if Length(L) < 3 then Exit;
  Key := SoundKey(L);
  SetLength(C, 0);
  for i := 0 to Words.Count - 1 do
  begin
    X := Words[i];
    if Abs(Length(X) - Length(L)) > 3 then Continue;
    if X = L then Continue;
    d := EditDistance(L, X);
    Same := (Length(Key) >= 3) and (SoundKey(X) = Key);
    { one edit is always close; two for a longer word or one that sounds the same; three for a long word or the same sound }
    if (d <= 1) or ((d = 2) and ((Length(L) >= 7) or Same)) or ((d = 3) and (Same or (Length(L) >= 11))) then
    begin
      sc := d * 10;
      if not Same then sc := sc + 4;
      if X[1] <> L[1] then sc := sc + 3;           { people rarely get the first letter wrong }
      SetLength(C, Length(C) + 1);
      C[High(C)].Score := sc;
      C[High(C)].Freq := PtrInt(Words.Objects[i]);
      C[High(C)].Word := X;
    end;
  end;
  for i := 1 to High(C) do                        { insertion sort: best score first, then the commoner word }
  begin
    T := C[i];
    j := i - 1;
    while (j >= 0) and ((C[j].Score > T.Score) or ((C[j].Score = T.Score) and (C[j].Freq < T.Freq))) do
    begin
      C[j + 1] := C[j];
      Dec(j);
    end;
    C[j + 1] := T;
  end;
  n := Length(C);
  if n > Max then n := Max;
  SetLength(Found, n);
  for i := 0 to n - 1 do Found[i] := C[i].Word;
end;

procedure TVocab.Suggest(const Term: String; out Queries: TSuggestions);
var
  Items: TFindItems;
  Cand: array of TSuggestions;
  Unknown, Dup: Boolean;
  i, k, nq: Integer;
  Q, Piece, R: String;
begin
  SetLength(Queries, 0);
  SplitFindTerm(Term, Items);
  for i := 0 to High(Items) do Items[i] := ItemText(Items[i]);
  if (Length(Items) = 0) or (Words.Count = 0) then Exit;
  SetLength(Cand, Length(Items));
  Unknown := False;
  for i := 0 to High(Items) do
  begin
    SetLength(Cand[i], 0);
    if (Pos(' ', Trim(Items[i])) > 0) or Known(Items[i]) then Continue;   { phrases are left alone }
    Candidates(Items[i], 3, Cand[i]);
    if Length(Cand[i]) > 0 then Unknown := True;
  end;
  if not Unknown then Exit;
  nq := 0;
  for k := 0 to 2 do
  begin
    Q := '';
    for i := 0 to High(Items) do
    begin
      Piece := Items[i];
      if Length(Cand[i]) > 0 then
      begin
        R := Cand[i][Min(k, High(Cand[i]))];
        if (Piece <> '') and (Piece[1] in ['A'..'Z']) then R[1] := UpCase(R[1]);
        Piece := R;
      end
      else if (Length(Items) > 1) and (Pos(' ', Piece) > 0) then Piece := '"' + Piece + '"';
      if Q <> '' then Q := Q + ' ';
      Q := Q + Piece;
    end;
    Dup := False;
    for i := 0 to nq - 1 do if Queries[i] = Q then Dup := True;
    if not Dup then
    begin
      SetLength(Queries, nq + 1);
      Queries[nq] := Q;
      Inc(nq);
    end;
  end;
end;

var
  Collecting: TVocab;

procedure VocabBegin(V: TVocab);
begin
  Collecting := V;
end;

function VocabHook(const T: AnsiString): Boolean;
begin
  if Collecting <> nil then Collecting.AddText(T);
  Result := False;
end;

end.
