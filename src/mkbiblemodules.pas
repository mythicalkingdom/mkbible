program mkbiblemodules;
{$mode objfpc}{$H+}
{ mkbible-modules: install and manage Sword modules from the command line (no GUI needed, made for servers).

    mkbible-modules [options] repos
    mkbible-modules [options] available [--lang en] [--open] [--kind bible|commentary|lexicon] [WORDS]
    mkbible-modules [options] installed
    mkbible-modules [options] info NAME
    mkbible-modules [options] install NAME...
    mkbible-modules [options] remove NAME...
    mkbible-modules [options] update [--apply]

  options: --root DIR     the module root (has mods.d and modules); default ~/.sword
           --repo WORDS   a repository from 'repos' (number or part of its name); default the first, CrossWire's main one
           --url URL      a Sword repository of your own (the folder holding mods.d.tar.gz and packages/)
  --open lists only modules whose conf says they are freely distributable (public domain, GPL, Creative Commons). }

uses SysUtils, Classes, mkbiblerepo, mkbiblescan;

var
  Repos: TRepoArray;
  Repo: TRepo;
  Root: String;
  Args: TStringList;

procedure Die(const Msg: String);
begin
  WriteLn(StdErr, 'mkbible-modules: ', Msg);
  Halt(1);
end;

function IsOpenLicense(const L: String): Boolean;
var S: String;
begin
  S := LowerCase(L);
  Result := (Pos('public domain', S) = 1) or (Pos('gpl', S) > 0) or (Pos('gnu ', S) = 1) or
            (Pos('creative commons', S) = 1) or (Pos('freely distributable', S) > 0) or (S = 'redistributable');
end;

function Pad(const S: String; N: Integer): String;
begin
  Result := S;
  if Length(Result) > N then Result := Copy(Result, 1, N - 1) + '~';
  while Length(Result) < N do Result := Result + ' ';
end;

procedure PickRepo(const Words: String; const Url: String);
var i: Integer; N: Integer;
begin
  GetRepos(Repos);
  if Url <> '' then
  begin
    SetLength(Repos, Length(Repos) + 1);
    Repos[High(Repos)].Name := Url;
    Repos[High(Repos)].Url := Url;
    Repos[High(Repos)].Kind := rkSword;
    Repo := Repos[High(Repos)];
    Exit;
  end;
  Repo := Repos[0];
  if Words = '' then Exit;
  N := StrToIntDef(Words, 0);
  if (N >= 1) and (N <= Length(Repos)) then begin Repo := Repos[N - 1]; Exit; end;
  for i := 0 to High(Repos) do
    if Pos(LowerCase(Words), LowerCase(Repos[i].Name)) > 0 then begin Repo := Repos[i]; Exit; end;
  Die('no repository like "' + Words + '" (see: mkbible-modules repos)');
end;

function LoadList(out Items: TRepoItems): Boolean;
var Err: String;
begin
  Result := ListRepo(Repo, Items, Err);
  if not Result then Die('cannot read ' + Repo.Name + ': ' + Err);
end;

{ a key of a conf file (first match, any case) }
function ConfKey(L: TStringList; const Key: String): String;
var i, P: Integer;
begin
  Result := '';
  for i := 0 to L.Count - 1 do
  begin
    P := Pos('=', L[i]);
    if (P > 0) and SameText(Trim(Copy(L[i], 1, P - 1)), Key) then begin Result := Trim(Copy(L[i], P + 1, MaxInt)); Exit; end;
  end;
end;

type
  TInstalled = record
    Id, Title, Lang, Version, License, Conf: String;
  end;
  TInstalledList = array of TInstalled;

procedure ScanInstalled(out A: TInstalledList);
var
  SR: TSearchRec;
  L: TStringList;
  Dir: String;
  N: Integer;
begin
  SetLength(A, 0);
  Dir := IncludeTrailingPathDelimiter(Root) + 'mods.d' + PathDelim;
  if FindFirst(Dir + '*.conf', faAnyFile, SR) <> 0 then Exit;
  L := TStringList.Create;
  try
    repeat
      try
        L.LoadFromFile(Dir + SR.Name);
      except
        Continue;
      end;
      N := Length(A);
      SetLength(A, N + 1);
      A[N].Conf := Dir + SR.Name;
      A[N].Id := ChangeFileExt(SR.Name, '');
      if (L.Count > 0) and (Pos('[', L[0]) > 0) then
        A[N].Id := Trim(StringReplace(StringReplace(Copy(L[0], Pos('[', L[0]), 99), '[', '', []), ']', '', []));
      A[N].Title := ConfKey(L, 'Description');
      A[N].Lang := ConfKey(L, 'Lang');
      A[N].Version := ConfKey(L, 'Version');
      A[N].License := ConfKey(L, 'DistributionLicense');
    until FindNext(SR) <> 0;
    FindClose(SR);
  finally
    L.Free;
  end;
end;

function FindItem(const Items: TRepoItems; const Name: String): Integer;
var i: Integer;
begin
  Result := -1;
  for i := 0 to High(Items) do
    if SameText(Items[i].Id, Name) then begin Result := i; Exit; end;
end;

function FindInstalled(const A: TInstalledList; const Name: String): Integer;
var i: Integer;
begin
  Result := -1;
  for i := 0 to High(A) do
    if SameText(A[i].Id, Name) or SameText(ChangeFileExt(ExtractFileName(A[i].Conf), ''), Name) then begin Result := i; Exit; end;
end;

function Take(const Name: String; var Value: String): Boolean;
var i: Integer;
begin
  Result := False;
  i := Args.IndexOf(Name);
  if (i >= 0) and (i < Args.Count - 1) then
  begin
    Value := Args[i + 1];
    Args.Delete(i + 1);
    Args.Delete(i);
    Result := True;
  end;
end;

function TakeFlag(const Name: String): Boolean;
var i: Integer;
begin
  i := Args.IndexOf(Name);
  Result := i >= 0;
  if Result then Args.Delete(i);
end;

procedure CmdRepos;
var i: Integer;
begin
  GetRepos(Repos);
  for i := 0 to High(Repos) do
    WriteLn(i + 1:2, '  ', Pad(Repos[i].Name, 42), Repos[i].Url);
end;

procedure CmdAvailable;
var
  Items: TRepoItems;
  Lang, Kind, Words, Hay: String;
  Open: Boolean;
  i, N: Integer;
  W: TStringList;
  Ok: Boolean;
  j: Integer;
begin
  Lang := ''; Kind := '';
  Take('--lang', Lang);
  Take('--kind', Kind);
  Open := TakeFlag('--open');
  W := TStringList.Create;
  try
    for i := 0 to Args.Count - 1 do W.Add(LowerCase(Args[i]));
    LoadList(Items);
    N := 0;
    for i := 0 to High(Items) do
    begin
      if (Lang <> '') and not SameText(Copy(Items[i].Lang, 1, Length(Lang)), Lang) then Continue;
      if (Kind <> '') and not SameText(Items[i].Kind, Kind) then Continue;
      if Open and not IsOpenLicense(Items[i].License) then Continue;
      Hay := LowerCase(Items[i].Id + ' ' + Items[i].Title + ' ' + LangDisplay(Items[i].Lang));
      Ok := True;
      for j := 0 to W.Count - 1 do if Pos(W[j], Hay) = 0 then Ok := False;
      if not Ok then Continue;
      WriteLn(Pad(Items[i].Id, 18), Pad(Items[i].Lang, 10), Pad(Items[i].Kind, 12), Pad(Items[i].Title, 52), Items[i].License);
      Inc(N);
    end;
    WriteLn(N, ' module(s) in ', Repo.Name);
  finally
    W.Free;
  end;
end;

procedure CmdInstalled;
var A: TInstalledList; i: Integer;
begin
  ScanInstalled(A);
  for i := 0 to High(A) do
    WriteLn(Pad(A[i].Id, 18), Pad(A[i].Version, 9), Pad(A[i].Lang, 6), Pad(A[i].Title, 48), A[i].License);
  WriteLn(Length(A), ' module(s) in ', Root);
end;

procedure CmdInfo;
var Items: TRepoItems; A: TInstalledList; i, k: Integer; L: TStringList;
begin
  if Args.Count < 1 then Die('info needs a module name');
  ScanInstalled(A);
  k := FindInstalled(A, Args[0]);
  if k >= 0 then
  begin
    L := TStringList.Create;
    try
      L.LoadFromFile(A[k].Conf);
      WriteLn('installed: ', A[k].Conf);
      WriteLn('name:      ', A[k].Id);
      WriteLn('title:     ', A[k].Title);
      WriteLn('language:  ', A[k].Lang);
      WriteLn('version:   ', A[k].Version);
      WriteLn('licence:   ', A[k].License);
      for i := 0 to L.Count - 1 do
        if Pos('Copyright=', L[i]) = 1 then WriteLn('copyright: ', Copy(L[i], 11, MaxInt))
        else if Pos('ShortCopyright=', L[i]) = 1 then WriteLn('copyright: ', Copy(L[i], 16, MaxInt))
        else if Pos('DistributionNotes=', L[i]) = 1 then WriteLn('notes:     ', Copy(L[i], 19, MaxInt));
    finally
      L.Free;
    end;
    Exit;
  end;
  LoadList(Items);
  i := FindItem(Items, Args[0]);
  if i < 0 then Die('no module "' + Args[0] + '" installed or in ' + Repo.Name);
  WriteLn('in repository: ', Repo.Name);
  WriteLn('name:      ', Items[i].Id);
  WriteLn('title:     ', Items[i].Title);
  WriteLn('language:  ', Items[i].Lang);
  WriteLn('version:   ', Items[i].Version);
  WriteLn('kind:      ', Items[i].Kind);
  WriteLn('licence:   ', Items[i].License);
  if Items[i].SizeKB > 0 then WriteLn('size:      ', Items[i].SizeKB, ' KB');
end;

procedure CmdInstall;
var Items: TRepoItems; i, k, Bad: Integer; Dest, Err: String;
begin
  if Args.Count < 1 then Die('install needs module names');
  LoadList(Items);
  Bad := 0;
  for i := 0 to Args.Count - 1 do
  begin
    k := FindItem(Items, Args[i]);
    if k < 0 then begin WriteLn(StdErr, Args[i], ': not in ', Repo.Name); Inc(Bad); Continue; end;
    Write(Items[k].Id, ' (', Items[k].Title, ') ... ');
    Flush(Output);
    if InstallItem(Repo, Items[k], Dest, Err) then WriteLn('installed in ', Dest)
    else begin WriteLn('FAILED: ', Err); Inc(Bad); end;
  end;
  if Bad > 0 then Halt(1);
end;

procedure CmdRemove;
var A: TInstalledList; i, k, Bad: Integer; Err: String;
begin
  if Args.Count < 1 then Die('remove needs module names');
  ScanInstalled(A);
  Bad := 0;
  for i := 0 to Args.Count - 1 do
  begin
    k := FindInstalled(A, Args[i]);
    if k < 0 then begin WriteLn(StdErr, Args[i], ': not installed in ', Root); Inc(Bad); Continue; end;
    if RemoveModule(A[k].Conf, [Root], Err) then WriteLn('removed ', A[k].Id)
    else begin WriteLn(StdErr, A[k].Id, ': ', Err); Inc(Bad); end;
  end;
  if Bad > 0 then Halt(1);
end;

procedure CmdUpdate;
var
  Items: TRepoItems; A: TInstalledList;
  i, k, N: Integer;
  Apply: Boolean;
  Dest, Err: String;
begin
  Apply := TakeFlag('--apply');
  ScanInstalled(A);
  LoadList(Items);
  N := 0;
  for i := 0 to High(A) do
  begin
    k := FindItem(Items, A[i].Id);
    if (k < 0) or (Items[k].Version = '') or (Items[k].Version = A[i].Version) then Continue;
    Inc(N);
    Write(Pad(A[i].Id, 18), A[i].Version, ' -> ', Items[k].Version);
    if Apply then
    begin
      Write('  ');
      Flush(Output);
      if InstallItem(Repo, Items[k], Dest, Err) then Write('updated') else Write('FAILED: ', Err);
    end;
    WriteLn;
  end;
  if N = 0 then WriteLn('all installed modules are up to date with ', Repo.Name)
  else if not Apply then WriteLn(N, ' update(s) available; run again with --apply to install them');
end;

var
  i: Integer;
  Cmd, RepoWords, Url: String;
begin
  Args := TStringList.Create;
  for i := 1 to ParamCount do Args.Add(ParamStr(i));
  Root := ''; RepoWords := ''; Url := '';
  Take('--root', Root);
  Take('--repo', RepoWords);
  Take('--url', Url);
  if Root <> '' then SwordRootOverride := ExpandFileName(Root);
  Root := SwordInstallDir;
  if (Args.Count = 0) or TakeFlag('--help') or TakeFlag('-h') then
  begin
    WriteLn('usage: mkbible-modules [--root DIR] [--repo N|WORDS | --url URL] repos | available [--lang xx] [--open] [--kind K] [WORDS] |');
    WriteLn('                       installed | info NAME | install NAME... | remove NAME... | update [--apply]');
    Halt(2);
  end;
  Cmd := LowerCase(Args[0]);
  Args.Delete(0);
  PickRepo(RepoWords, Url);
  if Cmd = 'repos' then CmdRepos
  else if Cmd = 'available' then CmdAvailable
  else if Cmd = 'installed' then CmdInstalled
  else if Cmd = 'info' then CmdInfo
  else if Cmd = 'install' then CmdInstall
  else if Cmd = 'remove' then CmdRemove
  else if Cmd = 'update' then CmdUpdate
  else Die('unknown command ' + Cmd);
end.
