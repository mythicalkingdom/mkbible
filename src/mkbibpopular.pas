unit mkbibpopular;
{$mode objfpc}{$H+}
{ The verses people look for most (data/popular-verses.txt), to put them first in search results.  The list is references only
  (no text), written as OSIS ids in the standard order of the 66 books, so it fits every Bible module whatever its wording. }

interface

{ 1 = the best known verse, larger = less known; 0 = not in the list }
function PopularRank(Book, Chap, Verse: Integer): Integer;
{ how many references the list has }
function PopularCount: Integer;
{ the I-th reference (0 based) as an OSIS id: 'John.3.16', 'Ps.23.1-6' }
function PopularRefAt(I: Integer): String;

implementation

uses SysUtils;

const
{$I mkbibpopular.inc}
  BookIds: array[1..66] of String = ('Gen', 'Exod', 'Lev', 'Num', 'Deut', 'Josh', 'Judg', 'Ruth', '1Sam', '2Sam', '1Kgs', '2Kgs',
    '1Chr', '2Chr', 'Ezra', 'Neh', 'Esth', 'Job', 'Ps', 'Prov', 'Eccl', 'Song', 'Isa', 'Jer', 'Lam', 'Ezek', 'Dan', 'Hos', 'Joel',
    'Amos', 'Obad', 'Jonah', 'Mic', 'Nah', 'Hab', 'Zeph', 'Hag', 'Zech', 'Mal', 'Matt', 'Mark', 'Luke', 'John', 'Acts', 'Rom',
    '1Cor', '2Cor', 'Gal', 'Eph', 'Phil', 'Col', '1Thess', '2Thess', '1Tim', '2Tim', 'Titus', 'Phlm', 'Heb', 'Jas', '1Pet', '2Pet',
    '1John', '2John', '3John', 'Jude', 'Rev');

type
  TEntry = record
    Book, Chap, V1, V2, Rank: Integer;
  end;

var
  Entries: array of TEntry;
  Loaded: Boolean = False;

function BookNumber(const Id: String): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 1 to 66 do if SameText(BookIds[i], Id) then Exit(i);
end;

procedure Load;
var
  S, Tok: String;
  P, Q, N, B, C, V1, V2: Integer;
  Parts: array[0..2] of String;
begin
  Loaded := True;
  S := PopularText;
  N := 0;
  while S <> '' do
  begin
    P := Pos(' ', S);
    if P = 0 then begin Tok := S; S := ''; end else begin Tok := Copy(S, 1, P - 1); Delete(S, 1, P); end;
    if Tok = '' then Continue;
    { John.3.16  or  Ps.23.1-6 }
    P := Pos('.', Tok); Parts[0] := Copy(Tok, 1, P - 1); Delete(Tok, 1, P);
    P := Pos('.', Tok); Parts[1] := Copy(Tok, 1, P - 1); Delete(Tok, 1, P);
    Parts[2] := Tok;
    B := BookNumber(Parts[0]);
    C := StrToIntDef(Parts[1], 0);
    Q := Pos('-', Parts[2]);
    if Q > 0 then
    begin
      V1 := StrToIntDef(Copy(Parts[2], 1, Q - 1), 0);
      V2 := StrToIntDef(Copy(Parts[2], Q + 1, 10), 0);
    end
    else begin V1 := StrToIntDef(Parts[2], 0); V2 := V1; end;
    if (B = 0) or (C = 0) or (V1 = 0) then Continue;
    Inc(N);
    SetLength(Entries, N);
    Entries[N - 1].Book := B; Entries[N - 1].Chap := C; Entries[N - 1].V1 := V1; Entries[N - 1].V2 := V2; Entries[N - 1].Rank := N;
  end;
end;

function PopularRank(Book, Chap, Verse: Integer): Integer;
var i: Integer;
begin
  if not Loaded then Load;
  Result := 0;
  for i := 0 to High(Entries) do
    if (Entries[i].Book = Book) and (Entries[i].Chap = Chap) and (Verse >= Entries[i].V1) and (Verse <= Entries[i].V2) then Exit(Entries[i].Rank);
end;

function PopularCount: Integer;
begin
  if not Loaded then Load;
  Result := Length(Entries);
end;

function PopularRefAt(I: Integer): String;
begin
  if not Loaded then Load;
  Result := '';
  if (I < 0) or (I > High(Entries)) then Exit;
  Result := BookIds[Entries[I].Book] + '.' + IntToStr(Entries[I].Chap) + '.' + IntToStr(Entries[I].V1);
  if Entries[I].V2 > Entries[I].V1 then Result := Result + '-' + IntToStr(Entries[I].V2);
end;

end.
