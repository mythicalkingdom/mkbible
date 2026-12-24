{ The verse of the day: one of the verses people know best (data/popular-verses.txt), a different one each day, the same on every device.
  The days walk through the list in steps that jump about the Bible and come round to the first verse again after the whole list. }
unit mkbibvotd;

{$mode objfpc}{$H+}

interface

uses MKBibAbs;

{ the OSIS reference ('Ps.23.1-3') for a date; Skip > 0 gives the next ones, for a Bible that lacks the first }
function VotdRef(D: TDateTime; Skip: Integer = 0): String;
{ the place in Bib: book, chapter, first and last verse; False if this Bible has no such verses }
function VotdParse(Bib: AbsBibPtr; const Ref: String; out B, C, V1, V2: Integer): Boolean;
{ the heading ('Psalm 23:1-3') and the text of the verse(s) of the day in Bib }
function VotdText(Bib: AbsBibPtr; D: TDateTime; out Heading, Text: String; out B, C, V: Integer): Boolean;

implementation

uses SysUtils, mkbibpopular;

const
  Step = 397;          { prime, so it has no factor in common with the size of the list: stepping by it visits every verse once }

function VotdRef(D: TDateTime; Skip: Integer): String;
var N: Int64;
begin
  N := Trunc(D) - Trunc(EncodeDate(2020, 1, 1)) + Skip;
  Result := PopularRefAt((N * Step) mod PopularCount);
end;

function VotdParse(Bib: AbsBibPtr; const Ref: String; out B, C, V1, V2: Integer): Boolean;
var P1, P2, P3: Integer; Osis, Rest: String; K: Integer;
begin
  Result := False;
  B := 0; C := 0; V1 := 0; V2 := 0;
  if Bib = nil then Exit;
  P1 := Pos('.', Ref);
  if P1 = 0 then Exit;
  Osis := Copy(Ref, 1, P1 - 1);
  Rest := Copy(Ref, P1 + 1, 40);
  P2 := Pos('.', Rest);
  if P2 = 0 then Exit;
  C := StrToIntDef(Copy(Rest, 1, P2 - 1), 0);
  Rest := Copy(Rest, P2 + 1, 40);
  P3 := Pos('-', Rest);
  if P3 = 0 then begin V1 := StrToIntDef(Rest, 0); V2 := V1; end
  else begin V1 := StrToIntDef(Copy(Rest, 1, P3 - 1), 0); V2 := StrToIntDef(Copy(Rest, P3 + 1, 10), 0); end;
  for K := 1 to Bib^.GetBookCount do
    if SameText(Bib^.GetBookOSIS(K), Osis) then B := K;
  if (B = 0) or (C < 1) or (V1 < 1) or (V2 < V1) then Exit;
  Result := (C <= Bib^.GetChapterCount(B)) and (V2 <= Bib^.GetVerseCount(B, C));
end;

function VotdText(Bib: AbsBibPtr; D: TDateTime; out Heading, Text: String; out B, C, V: Integer): Boolean;
var V2, I, Skip: Integer; T: String;
begin
  Heading := ''; Text := '';
  Result := False;
  for Skip := 0 to 9 do
  begin
    if not VotdParse(Bib, VotdRef(D, Skip), B, C, V, V2) then Continue;
    Text := '';
    for I := V to V2 do
    begin
      if not Bib^.SetRef(B, C, I) then Continue;
      T := Trim(Bib^.GetVerseText);
      if Copy(T, 1, 2) = #$C2#$B6 then T := Trim(Copy(T, 3, MaxInt));
      if Text <> '' then Text := Text + ' ';
      Text := Text + T;
    end;
    if Text = '' then Continue;
    Heading := Bib^.GetBookName(B) + ' ' + IntToStr(C) + ':' + IntToStr(V);
    if V2 > V then Heading := Heading + '-' + IntToStr(V2);
    Exit(True);
  end;
end;

end.
