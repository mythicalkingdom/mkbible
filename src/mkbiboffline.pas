unit mkbiboffline;
{$mode objfpc}{$H+}
{ Bibles to download to a phone or tablet, for the reader mobile.html without a connection (mkbible-web --build-offline FOLDER).
  FOLDER is the folder of the reader on the web site: index.html (a copy of mobile.html) and offline/ (a copy of web/offline). Written there:
    offline/bibles/kjv.bin   the files of the module, one after the other
    offline/bibles/kjv.txt   what the device would be slow to work out: the plain text for searching and the days of the even-days plan
    offline/packs.json       what there is: names, sizes, check sums, the place of every file
    sw.js                    from offline/sw-template.js, with the version of all this: what tells a device that there is something new
  Only the modules of the setting "offline" are given away, never another one.  The pack EXTRA has the Strong's dictionaries and the cross
  references.  What has not changed is not made again. }

interface

uses Classes, mkbibweb;

function BuildOffline(const C: TWebConfig; const Folder: String; Report: TStrings): Boolean;

implementation

uses SysUtils, MD5, crc, base64, zstream, MKBibMod, MKBibAbs, MKBibAny, mkbibplans, mkbibcache, mkbibversion;

const
  Format = '1';          { of the packs: a new one makes them all again }
  Needed: array[0..8] of String = ('offline.js', 'worker.js', 'wasi.js', 'mkbwasm.wasm', 'sw-template.js', 'manifest.json', 'icon-180.png', 'icon-192.png', 'icon-512.png');

type
  TPart = record Path, FileName: String; end;      { in the browser, on this machine }
  TParts = array of TPart;

function ReadFile(const Name: String): String;
var F: TFileStream;
begin
  F := TFileStream.Create(Name, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

{ written next to it and then renamed: a visitor never gets half a file }
procedure WriteFile(const Name, Data: String);
var F: TFileStream;
begin
  F := TFileStream.Create(Name + '.new', fmCreate);
  try
    if Data <> '' then F.WriteBuffer(Data[1], Length(Data));
  finally
    F.Free;
  end;
  {$IFDEF WINDOWS} DeleteFile(Name); {$ENDIF}
  if not RenameFile(Name + '.new', Name) then raise Exception.Create('cannot write ' + Name);
end;

function CrcOf(const S: String): String;
var L: Cardinal;
begin
  L := crc32(0, nil, 0);
  if S <> '' then L := crc32(L, @S[1], Length(S));
  Result := LowerCase(IntToHex(L, 8));
end;

function Zipped(const S: String): Integer;
var M: TMemoryStream; Z: TCompressionStream;
begin
  M := TMemoryStream.Create;
  Z := TCompressionStream.Create(clDefault, M);
  try
    if S <> '' then Z.WriteBuffer(S[1], Length(S));
  finally
    Z.Free;
    Result := M.Size;
    M.Free;
  end;
end;

function ConfValue(const Conf, Key: String): String;
var L: TStringList; i: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    L.Text := Conf;
    for i := 0 to L.Count - 1 do
      if (Result = '') and (LowerCase(Copy(L[i], 1, Length(Key) + 1)) = LowerCase(Key) + '=') then Result := Trim(Copy(L[i], Length(Key) + 2, MaxInt));
  finally
    L.Free;
  end;
end;

{ the files of the Sword module with the conf file ConfName, in the order of their names; Conf: what is in the conf file }
function PartsOf(const ConfName: String; var P: TParts; out Conf: String): Boolean;
var Root, D, Dir: String; SR: TSearchRec; L: TStringList; i: Integer;
begin
  Result := False;
  if LowerCase(ExtractFileExt(ConfName)) <> '.conf' then Exit;
  Conf := ReadFile(ConfName);
  D := ConfValue(Conf, 'DataPath');
  if (D = '') or (Pos('..', D) > 0) or (ConfValue(Conf, 'CipherKey') <> '') then Exit;
  if Copy(D, 1, 2) = './' then Delete(D, 1, 2);
  D := ExcludeTrailingPathDelimiter(D);
  Root := ExtractFilePath(ExcludeTrailingPathDelimiter(ExtractFilePath(ConfName)));
  if not DirectoryExists(Root + D) then D := ExcludeTrailingPathDelimiter(ExtractFilePath(D));      { a dictionary: the beginning of the names }
  Dir := Root + D + PathDelim;
  L := TStringList.Create;
  try
    if FindFirst(Dir + '*', faAnyFile, SR) = 0 then
    begin
      repeat
        if (SR.Attr and faDirectory) = 0 then L.Add(SR.Name);
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
    L.Sort;
    for i := 0 to L.Count - 1 do
    begin
      SetLength(P, Length(P) + 1);
      P[High(P)].Path := '/m/' + D + '/' + L[i];
      P[High(P)].FileName := Dir + L[i];
    end;
    Result := L.Count > 0;
  finally
    L.Free;
  end;
end;

{ changes when a file of the module does }
function SourceOf(const ConfName, Names: String; const P: TParts): String;
var i: Integer; SR: TSearchRec; S: String;
begin
  S := Format + Names + ReadFile(ConfName);
  for i := 0 to High(P) do
    if FindFirst(P[i].FileName, faAnyFile, SR) = 0 then begin S := S + '|' + P[i].Path + ':' + IntToStr(SR.Size) + ':' + IntToStr(SR.Time); FindClose(SR); end;
  Result := Copy(MD5Print(MD5String(S)), 1, 12);
end;

function FileJson(const Dir, Name, Data, List: String; Zip: Boolean): String;
var N: Integer;
begin
  WriteFile(Dir + Name, Data);
  if Zip then N := Zipped(Data) else N := Length(Data);
  Result := '{"url":' + JsonStr('bibles/' + Name + '?v=' + CrcOf(Data)) + ',"size":' + IntToStr(Length(Data)) + ',"load":' + IntToStr(N) + ',"crc":' + JsonStr(CrcOf(Data)) + ',"list":[' + List + ']}';
end;

procedure AddPart(var Data, List: String; const Path, Part: String);
begin
  if List <> '' then List := List + ',';
  List := List + '[' + JsonStr(Path) + ',' + IntToStr(Length(Data)) + ',' + IntToStr(Length(Part)) + ']';
  Data := Data + Part;
end;

function ConfJson(const ConfName, Conf: String): String;
begin
  Result := '[' + JsonStr('/m/mods.d/' + ExtractFileName(ConfName)) + ',' + JsonStr(EncodeStringBase64(Conf)) + ']';
end;

function BuildOffline(const C: TWebConfig; const Folder: String; Report: TStrings): Boolean;
var
  Dir, Off, Bib, Old, Packs, Conf, S, V, Lic, Code, Names, FileBase, Src, Data, List, Name, Txt, Confs, Files, Tmp: String;
  W: TStringArray;
  i, j, k, Idx: Integer;
  P: TParts;
  B: AbsBibPtr;
  Plan: TWebConfig;
  Days: TPlanDays;
  Extra: array[0..2] of String;
  Keep: TStringList;
  SR: TSearchRec;

  { the pack made before, when its module is still the same and its files are there }
  function Before(const ACode, ASrc: String): String;
  var A, E, N, L: Integer; F, Size: String; FR: TSearchRec;
  begin
    Result := '';
    A := Pos('{"code":' + JsonStr(ACode) + ',"src":' + JsonStr(ASrc) + ',', Old);
    if A = 0 then Exit;
    E := Pos('"end":1}', Copy(Old, A, MaxInt));
    if E = 0 then Exit;
    Result := Copy(Old, A, E + 7);
    N := 1;
    repeat                                                           { every file with its size }
      L := Pos('{"url":"bibles/', Copy(Result, N, MaxInt));
      if L = 0 then Break;
      N := N + L + 14;
      F := Copy(Result, N, Pos('?', Copy(Result, N, 200)) - 1);
      Size := Copy(Result, N + Pos('"size":', Copy(Result, N, 200)) + 6, 20);
      Size := Copy(Size, 1, Pos(',', Size) - 1);
      if FindFirst(Bib + F, faAnyFile, FR) <> 0 then Exit('');
      L := Ord(IntToStr(FR.Size) = Size);
      FindClose(FR);
      if L = 0 then Exit('');
      Keep.Add(F);
    until False;
  end;

  procedure Add(const Pack: String);
  begin
    if Packs <> '' then Packs := Packs + ',' + #10;
    Packs := Packs + Pack;
  end;

begin
  Result := False;
  Dir := IncludeTrailingPathDelimiter(Folder);
  Off := Dir + 'offline' + PathDelim;
  Bib := Off + 'bibles' + PathDelim;
  if not FileExists(Dir + 'index.html') then begin Report.Add('MISSING  ' + Dir + 'index.html: copy mobile.html there under this name'); Exit; end;
  for i := 0 to High(Needed) do
    if not FileExists(Off + Needed[i]) then begin Report.Add('MISSING  ' + Off + Needed[i] + ': copy the folder offline of mkbible-web to ' + Dir); Exit; end;
  W := SplitWords(StringReplace(C.Offline, ',', ' ', [rfReplaceAll]));
  if Length(W) = 0 then begin Report.Add('nothing to offer: name the modules in the configuration, for example   offline = KJV ASV'); Exit; end;
  Keep := TStringList.Create;
  Tmp := GetTempFileName(GetTempDir(False), 'mkboff');
  try
    try
      if not ForceDirectories(Bib) then raise Exception.Create('cannot make the folder ' + Bib);
      Old := '';
      if FileExists(Off + 'packs.json') then Old := ReadFile(Off + 'packs.json');
      Packs := '';
      Conf := 'path = /m' + #10;
      Plan := C;
      Plan.PlanCache := '/m/cache';
      for i := 0 to High(W) do
      begin
        Idx := FindServed(C, W[i]);
        if Idx < 0 then raise Exception.Create('offline: ' + W[i] + ' is not a module that is served');
        SetLength(P, 0);
        if not PartsOf(C.Mods[Idx].Conf, P, S) then raise Exception.Create('offline: ' + W[i] + ' is not an open Sword module');
        { the shortest of its names is its code, as in the reader }
        Code := C.Mods[Idx].Name;
        Names := JsonStr(Code);
        Conf := Conf + 'module = ' + Code;
        for j := 0 to High(C.Mods[Idx].Aliases) do
        begin
          Names := Names + ',' + JsonStr(C.Mods[Idx].Aliases[j]);
          Conf := Conf + ' ' + C.Mods[Idx].Aliases[j];
          if Length(C.Mods[Idx].Aliases[j]) < Length(Code) then Code := C.Mods[Idx].Aliases[j];
        end;
        Conf := Conf + #10;
        Src := SourceOf(C.Mods[Idx].Conf, Names, P);
        Txt := Before(Code, Src);
        if Txt <> '' then begin Add(Txt); Report.Add('ok       ' + Code + ' (up to date)'); Continue; end;
        FileBase := '';
        for j := 1 to Length(Code) do if Code[j] in ['A'..'Z', 'a'..'z', '0'..'9'] then FileBase := FileBase + LowerCase(Code[j]);
        Data := ''; List := '';
        for j := 0 to High(P) do AddPart(Data, List, P[j].Path, ReadFile(P[j].FileName));
        Files := FileJson(Bib, FileBase + '.bin', Data, List, False);
        B := OpenServed(C, Idx);
        if B = nil then raise Exception.Create('cannot open ' + W[i]);
        try
          Data := ''; List := '';
          TextCacheForBrowser(B, '/m/mods.d/' + ExtractFileName(C.Mods[Idx].Conf), Name, Txt);
          AddPart(Data, List, '/m/cache/text/' + Name, Txt);
          for k := 0 to PlanCount - 1 do
            if PlanIsEven(k) then
            begin
              DeleteFile(Tmp);
              if PlanDaysCached(k, B, Tmp, True, Days) then AddPart(Data, List, PlanCacheFile(Plan, Idx, k), ReadFile(Tmp));
            end;
          Files := Files + ',' + FileJson(Bib, FileBase + '.txt', Data, List, True);
          Lic := ConfValue(S, 'ShortCopyright');
          if Lic = '' then Lic := ConfValue(S, 'Copyright');
          Txt := ConfValue(S, 'DistributionLicense');
          if LowerCase(Lic) = LowerCase(Txt) then Lic := '';
          if (Lic <> '') and (Txt <> '') then Lic := Lic + '. ';
          Lic := Lic + Txt;
          Add('{"code":' + JsonStr(Code) + ',"src":' + JsonStr(Src) + ',"names":[' + Names + '],"name":' + JsonStr(B^.GetDescription) + ',"licence":' + JsonStr(Lic) +
              ',"confs":[' + ConfJson(C.Mods[Idx].Conf, S) + '],"files":[' + Files + '],"end":1}');
          Report.Add('made     ' + Code);
        finally
          B^.CloseBible;
          FreeBibObj(B);
        end;
        Keep.Add(FileBase + '.bin'); Keep.Add(FileBase + '.txt');
      end;
      { what goes with every Bible }
      Extra[0] := C.GreekConf; Extra[1] := C.HebrewConf; Extra[2] := C.XrefsConf;
      SetLength(P, 0);
      Confs := ''; Src := '';
      for i := 0 to 2 do
        if Extra[i] <> '' then
        begin
          if not PartsOf(Extra[i], P, S) then raise Exception.Create(Extra[i] + ' is not an open Sword module');
          if Confs <> '' then Confs := Confs + ',';
          Confs := Confs + ConfJson(Extra[i], S);
          Src := Src + SourceOf(Extra[i], '', P);
        end;
      if Confs <> '' then
      begin
        if C.GreekConf <> '' then Conf := Conf + 'strongs_greek = ' + C.GreekDict + #10;
        if C.HebrewConf <> '' then Conf := Conf + 'strongs_hebrew = ' + C.HebrewDict + #10;
        if C.XrefsConf <> '' then Conf := Conf + 'xrefs = ' + C.Xrefs + #10;
        Src := Copy(MD5Print(MD5String(Src)), 1, 12);
        Txt := Before('EXTRA', Src);
        if Txt <> '' then begin Add(Txt); Report.Add('ok       Strong''s entries and cross references (up to date)'); end
        else
        begin
          Data := ''; List := '';
          for j := 0 to High(P) do AddPart(Data, List, P[j].Path, ReadFile(P[j].FileName));
          Add('{"code":"EXTRA","src":' + JsonStr(Src) + ',"names":[],"name":' + JsonStr('Strong’s entries and cross references') + ',"licence":"For every Bible","confs":[' + Confs + '],"files":[' +
              FileJson(Bib, 'extra.bin', Data, List, False) + '],"end":1}');
          Keep.Add('extra.bin');
          Report.Add('made     Strong''s entries and cross references');
        end;
      end;
      Conf := Conf + 'max_results = ' + IntToStr(C.MaxResults) + #10 + 'search_secs = 120' + #10 + 'plan_cache = /m/cache' + #10;
      S := '"conf":' + JsonStr(Conf) + ',"packs":[' + #10 + Packs + #10 + ']}' + #10;
      { the version: everything a device keeps of the reader }
      V := S + ReadFile(Dir + 'index.html');
      for i := 0 to High(Needed) do V := V + ReadFile(Off + Needed[i]);
      V := Copy(MD5Print(MD5String(V)), 1, 10);
      WriteFile(Off + 'packs.json', '{"version":' + JsonStr(V) + ',"program":' + JsonStr(MkVersion) + ',' + S);
      WriteFile(Dir + 'sw.js', StringReplace(ReadFile(Off + 'sw-template.js'), '@VERSION@', V, [rfReplaceAll]));
      { Bibles that are no longer offered }
      if FindFirst(Bib + '*', faAnyFile, SR) = 0 then
      begin
        Txt := '';
        repeat
          if ((SR.Attr and faDirectory) = 0) and ((ExtractFileExt(SR.Name) = '.bin') or (ExtractFileExt(SR.Name) = '.txt')) and (Keep.IndexOf(SR.Name) < 0) then Txt := Txt + SR.Name + #10;
        until FindNext(SR) <> 0;
        FindClose(SR);
        Keep.Text := Txt;
        for i := 0 to Keep.Count - 1 do begin DeleteFile(Bib + Keep[i]); Report.Add('removed  ' + Keep[i]); end;
      end;
      Report.Add('ready: version ' + V + ' in ' + Dir);
      Result := True;
    except
      on E: Exception do Report.Add('FAILED   ' + E.Message);
    end;
  finally
    DeleteFile(Tmp);
    Keep.Free;
  end;
end;

end.
