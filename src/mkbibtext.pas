unit mkbibtext;
{$mode objfpc}{$H+}
{ small text helpers shared by the readers and the helper }

interface

{ RTF and HTML bits of a module's About text made plain }
function PlainAbout(const S: String): String;

implementation

uses SysUtils;

function PlainAbout(const S: String): String;
var
  i: Integer;
  T: String;
  InTag: Boolean;
begin
  T := StringReplace(S, '\par ', LineEnding, [rfReplaceAll]);
  T := StringReplace(T, '\pard', '', [rfReplaceAll]);
  T := StringReplace(T, '\qc', '', [rfReplaceAll]);
  Result := '';
  InTag := False;
  for i := 1 to Length(T) do
    if T[i] = '<' then InTag := True
    else if T[i] = '>' then InTag := False
    else if not InTag then Result := Result + T[i];
  Result := Trim(Result);
end;

end.
