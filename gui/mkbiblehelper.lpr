program mkbiblehelper;
{$mode objfpc}{$H+}
{$IFDEF WINDOWS}{$APPTYPE GUI}{$ENDIF}
{ The helper of MKBible for the word processor mkwrite (protocol 1, docs/HELPERS.md in the mkwrite repository):
    mkbiblehelper describe
    mkbiblehelper run insert-verse      the request on stdin, the answer on stdout; a window asks for the verses
    mkbiblehelper run search-verse      a window to find verses by their words, then the same answer as insert-verse
    mkbiblehelper run insert-strongs    the same for a Strong's definition (G26, H1254)
    mkbiblehelper search "words" [--module NAME] [--scope all|ot|nt] [--inside] [--starts] [--words] [--case] [--bible-order] [--max N]   the hits as JSON (well known verses first unless --bible-order)
  For scripts and tests:  --no-window  and then  --module NAME --ref "Matthew 6:33" [--numbers auto|yes|no]
  [--layout one|verse] [--refpos after|before]; for Strong's  --no-window --number G26 [--parts pron,origin,usage|none];  --modules lists the Bibles found. }
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, SysUtils, Classes, mkbibhelp, uPicker;

function ReadStdin: String;
var S: TStringStream; Buf: array[0..4095] of Byte; N: LongInt;
begin
  S := TStringStream.Create('');
  try
    repeat
      N := FileRead(StdInputHandle, Buf, SizeOf(Buf));
      if N > 0 then S.Write(Buf, N);
    until N <= 0;
    Result := S.DataString;
  finally
    S.Free;
  end;
end;

{ the answer on stdout: a window program on Windows has no console, so write to the handle itself }
procedure PutOut(const S: String);
var H: THandle; Done, N: LongInt;
begin
  H := StdOutputHandle;
  Done := 0;
  while Done < Length(S) do
  begin
    N := FileWrite(H, S[Done + 1], Length(S) - Done);
    if N <= 0 then Break;
    Inc(Done, N);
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
  Picker: TPicker;
  SPicker: TStrongsPicker;
  FPicker: TFindPicker;

  procedure FindOptions;
  begin
    Over.Module := Opt('--module'); Over.Query := Opt('--query'); Over.Pick := Opt('--pick'); Over.Scope := Opt('--scope');
    Over.Numbers := Opt('--numbers'); Over.Layout := Opt('--layout'); Over.RefPos := Opt('--refpos');
    Over.Starts := Flag('--starts'); Over.Inside := Flag('--inside'); Over.Words := Flag('--words'); Over.CaseOn := Flag('--case'); Over.BibleOrder := Flag('--bible-order'); Over.All := Flag('--all');
    Over.Max := StrToIntDef(Opt('--max'), 0);
  end;

begin
  if (ParamCount >= 1) and (ParamStr(1) = 'describe') then
  begin
    PutOut(DescribeJson);
    Halt(0);
  end;
  if Flag('--modules') then
  begin
    Mods := ListModules;
    for i := 0 to High(Mods) do PutOut(Mods[i].Name + #9 + Mods[i].Disp + LineEnding);
    Halt(0);
  end;
  if (ParamCount >= 2) and (ParamStr(1) = 'run') and (ParamStr(2) = ActionInsert) then
  begin
    Over.Module := Opt('--module'); Over.Ref := Opt('--ref'); Over.Numbers := Opt('--numbers');
    Over.Layout := Opt('--layout'); Over.RefPos := Opt('--refpos');
    Picker := nil;
    if not Flag('--no-window') then
    begin
      Application.Scaled := False;
      Application.Initialize;
      Picker := @PickVerse;
    end;
    Code := RunInsert(ReadStdin, Over, Picker, Answer);
    PutOut(Answer);
    Halt(Code);
  end;
  if (ParamCount >= 2) and (ParamStr(1) = 'run') and (ParamStr(2) = ActionFind) then
  begin
    FindOptions;
    FPicker := nil;
    if not Flag('--no-window') then
    begin
      Application.Scaled := False;
      Application.Initialize;
      FPicker := @PickFind;
    end;
    Code := RunFind(ReadStdin, Over, FPicker, Answer);
    PutOut(Answer);
    Halt(Code);
  end;
  if (ParamCount >= 2) and (ParamStr(1) = 'search') then
  begin
    FindOptions;
    PutOut(SearchAnswer(ParamStr(2), Over.Module, Over));
    Halt(0);
  end;
  if (ParamCount >= 2) and (ParamStr(1) = 'run') and (ParamStr(2) = ActionStrongs) then
  begin
    Over.Number := Opt('--number'); Over.Parts := Opt('--parts');
    SPicker := nil;
    if not Flag('--no-window') then
    begin
      Application.Scaled := False;
      Application.Initialize;
      SPicker := @PickStrongs;
    end;
    Code := RunStrongs(ReadStdin, Over, SPicker, Answer);
    PutOut(Answer);
    Halt(Code);
  end;
  PutOut('usage: mkbiblehelper describe | run insert-verse | run search-verse | run insert-strongs [--no-window ...] | search WORDS' + LineEnding);
  Halt(2);
end.
