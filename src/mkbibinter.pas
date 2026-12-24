unit mkbibinter;
{$mode objfpc}{$H+}
{ The original word of a Strong's entry, for the interlinear display: the <orth> of the entry (Greek or Hebrew letters) and the
  transliteration (<orth type="trans">). }

interface

{ Raw is the entry as the Sword dictionary stores it (TEI: <orth>αγαπη</orth> <orth type="trans">agapē</orth>) }
procedure StrongsOrth(const Raw: String; out Lemma, Trans: String);

implementation

uses SysUtils;

function Clean(const S: String): String;
var i: Integer; InTag: Boolean;
begin
  Result := '';
  InTag := False;
  for i := 1 to Length(S) do
    if S[i] = '<' then InTag := True
    else if S[i] = '>' then InTag := False
    else if not InTag then Result := Result + S[i];
  Result := Trim(StringReplace(StringReplace(StringReplace(Result, '&amp;', '&', [rfReplaceAll]), '&lt;', '<', [rfReplaceAll]), '&gt;', '>', [rfReplaceAll]));
end;

procedure StrongsOrth(const Raw: String; out Lemma, Trans: String);
var
  P, E, F: Integer;
  Tag, Txt, Low: String;
begin
  Lemma := ''; Trans := '';
  Low := LowerCase(Raw);
  P := 1;
  while P <= Length(Raw) do
  begin
    P := Pos('<orth', Low, P);
    if P = 0 then Break;
    E := Pos('>', Raw, P);
    if E = 0 then Break;
    Tag := Copy(Low, P, E - P + 1);
    F := Pos('</orth>', Low, E);
    if F = 0 then Break;
    Txt := Clean(Copy(Raw, E + 1, F - E - 1));
    if Pos('type="trans"', Tag) > 0 then begin if Trans = '' then Trans := Txt; end
    else if Pos('type=', Tag) = 0 then begin if Lemma = '' then Lemma := Txt; end;
    P := F + 7;
  end;
end;

end.
