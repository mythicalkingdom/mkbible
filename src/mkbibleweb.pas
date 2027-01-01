program mkbibleweb;
{$mode objfpc}{$H+}
{ mkbible-web: Bible passages for web pages, as a CGI program (Apache, nginx with fcgiwrap, ...).

    mkbible-web.cgi?ref=John+3:16-18&v=KJV&format=html           (CGI: the query comes from the server)
    mkbible-web --conf FILE --query 'ref=John+3:16&v=KJV'        (command line: try a request)
    mkbible-web --conf FILE --build-plans                        (make the plan cache files, see plan_cache)
    mkbible-web --conf FILE --build-offline FOLDER               (make the Bibles to download for mobile.html, see offline)
    mkbible-web --conf FILE --check                              (check the configuration and the modules)

  The configuration file is --conf FILE, else $MKBIBLE_WEB_CONF, else mkbible-web.conf next to the program,
  else /etc/mkbible-web.conf.  See docs/mkbible-web.md. }

uses SysUtils, Classes, mkbibweb, mkbiboffline;

function FindConfFile(const Given: String): String;
var Dir: String;
begin
  Result := Given;
  if Result <> '' then Exit;
  Result := GetEnvironmentVariable('MKBIBLE_WEB_CONF');
  if Result <> '' then Exit;
  Dir := ExtractFilePath(ParamStr(0));
  Result := Dir + 'mkbible-web.conf';
  if FileExists(Result) then Exit;
  Result := '/etc/mkbible-web.conf';
end;

procedure Emit(const Status: Integer; const CT, Body: String; const C: TWebConfig; Head: Boolean);
var Reason: String;
begin
  case Status of
    200: Reason := 'OK';
    400: Reason := 'Bad Request';
    404: Reason := 'Not Found';
    405: Reason := 'Method Not Allowed';
    413: Reason := 'Payload Too Large';
    414: Reason := 'URI Too Long';
  else Reason := 'Error';
  end;
  Write('Status: ', Status, ' ', Reason, #13#10);
  Write('Content-Type: ', CT, #13#10);
  if C.Cors <> '' then Write('Access-Control-Allow-Origin: ', C.Cors, #13#10);
  if (Status = 200) and (C.CacheSecs > 0) then Write('Cache-Control: public, max-age=', C.CacheSecs, #13#10)
  else Write('Cache-Control: no-store', #13#10);
  Write('X-Content-Type-Options: nosniff', #13#10);
  Write(#13#10);
  if not Head then Write(Body);
end;

var
  OffDir, ConfName, Query, Endpoint, Err, Method, PathInfo: String;
  Conf: TWebConfig;
  Params, Report: TStringList;
  Reply: TWebReply;
  i, P: Integer;
  CheckOnly, Cli, Plans: Boolean;
begin
  OffDir := ''; ConfName := ''; Query := ''; CheckOnly := False; Cli := False; Plans := False; Endpoint := '';
  i := 1;
  while i <= ParamCount do
  begin
    if (ParamStr(i) = '--conf') and (i < ParamCount) then begin Inc(i); ConfName := ParamStr(i); end
    else if (ParamStr(i) = '--query') and (i < ParamCount) then begin Inc(i); Query := ParamStr(i); Cli := True; end
    else if (ParamStr(i) = '--endpoint') and (i < ParamCount) then begin Inc(i); Endpoint := ParamStr(i); end
    else if ParamStr(i) = '--check' then CheckOnly := True
    else if ParamStr(i) = '--build-plans' then Plans := True
    else if (ParamStr(i) = '--build-offline') and (i < ParamCount) then begin Inc(i); OffDir := ParamStr(i); end
    else begin WriteLn('usage: mkbible-web [--conf FILE] (--check | --build-plans | --build-offline FOLDER | --query "ref=John+3:16&v=KJV" [--endpoint modules|books|get_chapter])'); Halt(2); end;
    Inc(i);
  end;
  ConfName := FindConfFile(ConfName);
  if not LoadWebConfig(ConfName, Conf, Err) then
  begin
    if CheckOnly or Cli or Plans or (OffDir <> '') then begin WriteLn(ConfName, ': ', Err); Halt(1); end;
    Emit(500, 'application/json; charset=utf-8', '{"error":"server is not configured"}' + #10, Conf, False);
    Halt(0);
  end;
  if Plans or (OffDir <> '') then
  begin
    Report := TStringList.Create;
    try
      P := 0;
      if Plans and not BuildPlanCaches(Conf, Report) then P := 1;
      if (OffDir <> '') and not BuildOffline(Conf, OffDir, Report) then P := 1;
      Write(Report.Text);
    finally
      Report.Free;
    end;
    Halt(P);
  end;
  if CheckOnly then
  begin
    Report := TStringList.Create;
    try
      if CheckWebConfig(Conf, Report) then Report.Add('all modules are ready') else Report.Add('there are problems');
      Write(Report.Text);
      if Pos('problems', Report.Text) > 0 then Halt(1);
    finally
      Report.Free;
    end;
    Halt(0);
  end;
  Method := GetEnvironmentVariable('REQUEST_METHOD');
  if not Cli then
  begin
    Query := GetEnvironmentVariable('QUERY_STRING');
    if Method = '' then Method := 'GET';
    if (Method <> 'GET') and (Method <> 'HEAD') and (Method <> 'OPTIONS') then
    begin
      Emit(405, 'application/json; charset=utf-8', '{"error":"GET only"}' + #10, Conf, False);
      Halt(0);
    end;
    if Method = 'OPTIONS' then begin Emit(200, 'text/plain', '', Conf, True); Halt(0); end;
    if Endpoint = '' then
    begin
      PathInfo := GetEnvironmentVariable('PATH_INFO');
      P := Length(PathInfo);
      while (P > 0) and (PathInfo[P] <> '/') do Dec(P);
      Endpoint := Copy(PathInfo, P + 1, MaxInt);
    end;
  end;
  if Length(Query) > 2000 then
  begin
    Emit(414, 'application/json; charset=utf-8', '{"error":"request too long"}' + #10, Conf, False);
    Halt(0);
  end;
  Params := TStringList.Create;
  try
    ParseQuery(Query, Params);
    if (Endpoint = '') then Endpoint := Params.Values['do'];
    HandleRequest(Conf, Params, Endpoint, Reply);
  finally
    Params.Free;
  end;
  Emit(Reply.Status, Reply.ContentType, Reply.Body, Conf, Method = 'HEAD');
end.
