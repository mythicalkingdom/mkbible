{ Sync between devices without a server or an account: the reading aids (bookmarks, highlights, notes, tags) and the reading plan are
  kept in one text file, mkbible-sync.txt, in a folder the reader chooses.  A tool of the reader's own (Syncthing, Nextcloud, Dropbox,
  OneDrive, a USB stick ...) carries the folder between the devices; this unit only merges the file with what is on this device and
  writes it back.  The file is the aids export (see mkbibaids) followed by a P line for the plan (see mkbibplans).  Copies made by the
  sync tool when two devices wrote at once ('mkbible-sync (conflicted copy).txt', 'mkbible-sync.sync-conflict-...txt') are merged too. }
unit mkbibsync;

{$mode objfpc}{$H+}

interface

const
  SyncFileBase = 'mkbible-sync';

function SyncFolder: String;
procedure SetSyncFolder(const Dir: String);       { '' turns syncing off }
function SyncOn: Boolean;
{ merge the file in with this device and write it back; Msg tells what happened; False if the folder could not be used }
function SyncNow(out Msg: String): Boolean;
function SyncLast: String;                        { 'Synced 14:05' or the last problem }

implementation

uses SysUtils, Classes, StrUtils, mkbiblecfg, mkbibaids, mkbibplans;

function SyncFolder: String;
begin
  Result := GetSetting('sync.folder', '');
end;

procedure SetSyncFolder(const Dir: String);
begin
  PutSetting('sync.folder', Dir);
  PutSetting('sync.last', '');
end;

function SyncOn: Boolean;
begin
  Result := SyncFolder <> '';
end;

function SyncLast: String;
begin
  Result := GetSetting('sync.last', '');
end;

function ReadAll(const FileName: String): String;
var Fs: TFileStream;
begin
  Result := '';
  Fs := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, Fs.Size);
    if Fs.Size > 0 then Fs.ReadBuffer(Result[1], Fs.Size);
  finally
    Fs.Free;
  end;
end;

function SyncNow(out Msg: String): Boolean;
var
  Dir, Main, Text, Mine: String;
  SR: TSearchRec;
  Changed: Integer;
  PlanChanged: Boolean;
  Tmp: TFileStream;
  Names: TStringList;
  i: Integer;
begin
  Result := False;
  Msg := '';
  Dir := SyncFolder;
  if Dir = '' then begin Msg := 'Syncing is off.'; Exit; end;
  Dir := IncludeTrailingPathDelimiter(Dir);
  if not DirectoryExists(Dir) then begin Msg := 'The sync folder is not there: ' + Dir; PutSetting('sync.last', Msg); Exit; end;
  Main := Dir + SyncFileBase + '.txt';
  Changed := 0;
  PlanChanged := False;
  try
    { the file of the other devices, and any copies the sync tool made }
    Names := TStringList.Create;
    try
      if FindFirst(Dir + SyncFileBase + '*', faAnyFile, SR) = 0 then
        begin
        repeat
          if ((SR.Attr and faDirectory) = 0) and (ExtractFileExt(SR.Name) <> '.tmp') then Names.Add(Dir + SR.Name);
        until FindNext(SR) <> 0;
        FindClose(SR);
        end;
      for i := 0 to Names.Count - 1 do
        begin
        Text := ReadAll(Names[i]);
        Inc(Changed, AidsMergeSync(Text));
        if PlanMergeSync(Text) then PlanChanged := True;
        end;
    finally
      Names.Free;
    end;
    { and write back what the merge came to, if the file does not say it already }
    Mine := AidsExportText + PlanSyncLine + #10;
    if (not FileExists(Main)) or (ReadAll(Main) <> Mine) then
      begin
      Tmp := TFileStream.Create(Main + '.tmp', fmCreate);
      try
        Tmp.WriteBuffer(Mine[1], Length(Mine));
      finally
        Tmp.Free;
      end;
      if FileExists(Main) then DeleteFile(Main);
      if not RenameFile(Main + '.tmp', Main) then raise Exception.Create('cannot write ' + Main);
      end;
    Msg := 'Synced at ' + FormatDateTime('hh:nn', Now);
    if (Changed > 0) or PlanChanged then Msg := Msg + ': ' + IntToStr(Changed) + ' verse(s) changed here' + IfThen(PlanChanged, ', reading plan updated', '');
    PutSetting('sync.last', Msg);
    Result := True;
  except
    on E: Exception do begin Msg := 'Sync failed: ' + E.Message; PutSetting('sync.last', Msg); end;
  end;
end;

end.
