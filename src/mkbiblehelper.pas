program mkbiblehelper;
{$mode objfpc}{$H+}
{ The helper of MKBible for the word processor mkwrite (and any program that speaks the same protocol, docs/HELPERS.md in the
  mkwrite repository).  mkbiblehelper describe;  mkbiblehelper run insert-verse  (the request on stdin, the answer on stdout).
  This is the version without a window: the reference comes from the request (its "selection") or from the options below.
    --module NAME  --ref "Matthew 6:33"  --numbers auto|yes|no  --layout one|verse  --refpos after|before
    --modules      list the modules found (for scripts)  }

uses SysUtils, Classes, mkbibhelp;

function ReadStdin: String;
var S: TStringStream; Buf: array[0..4095] of Byte; N: LongInt; H: THandle;
begin
  Result := '';
  S := TStringStream.Create('');
  try
    H := StdInputHandle;
    repeat
      N := FileRead(H, Buf, SizeOf(Buf));
      if N > 0 then S.Write(Buf, N);
    until N <= 0;
    Result := S.DataString;
  finally
    S.Free;
  end;
end;

function Opt(const Name: String): String;
var i: Integer;
begin
  Result := '';
  for i := 2 to ParamCount - 1 do if ParamStr(i) = Name then Result := ParamStr(i + 1);
end;

function Flag(const Name: String): Boolean;
var i: Integer;
begin
  Result := False;
  for i := 1 to ParamCount do if ParamStr(i) = Name then Result := True;
end;

var
  Over: THelperOver;
  Answer: String;
  Mods: THelpMods;
  i, Code: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = 'describe') then
  begin
    Write(DescribeJson);
    Halt(0);
  end;
  if Flag('--modules') then
  begin
    Mods := ListModules;
    for i := 0 to High(Mods) do WriteLn(Mods[i].Name, #9, Mods[i].Disp);
    Halt(0);
  end;
  if (ParamCount >= 2) and (ParamStr(1) = 'run') and (ParamStr(2) = ActionInsert) then
  begin
    Over.Module := Opt('--module'); Over.Ref := Opt('--ref'); Over.Numbers := Opt('--numbers');
    Over.Layout := Opt('--layout'); Over.RefPos := Opt('--refpos');
    Code := RunInsert(ReadStdin, Over, nil, Answer);
    Write(Answer);
    Halt(Code);
  end;
  WriteLn(StdErr, 'usage: mkbiblehelper describe | run insert-verse [--module N] [--ref R] ...   (see docs/HELPERS.md of mkwrite)');
  Halt(2);
end.
