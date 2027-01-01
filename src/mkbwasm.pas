library mkbwasm;
{$mode objfpc}{$H+}
{ The web program for browsers (WebAssembly): answers the same requests as mkbible-web, on the device of the reader, from modules that were
  downloaded (see web/offline and mkbiboffline.pas).  Built with tools/build-wasm.sh, not with build.sh: it needs a newer Free Pascal.

  The files are in memory, given by web/offline/wasi.js: /m/w.conf (the configuration), /m/mods.d, /m/modules and /m/cache.  From JavaScript:
    mk_init        reads the configuration; 0, or 1 with the reason as the answer
    mk_buf(n)      room for a request of n bytes: the name of the endpoint, ? and the query (passage?ref=John+3:16&v=KJV)
    mk_req         answers it: the status (200, 404 ...)
    mk_ans, mk_len where the answer is }
uses SysUtils, Classes, mkbibweb, mkbibcache;

var
  Conf: TWebConfig;
  Ans, Err, InBuf: String;

function mk_buf(N: LongInt): Pointer;
begin
  SetLength(InBuf, N);
  Result := Pointer(InBuf);
end;

function mk_init: LongInt;
begin
  SetTextCacheDir('/m/cache');
  if LoadWebConfig('/m/w.conf', Conf, Err) then Result := 0 else begin Ans := Err; Result := 1; end;
end;

function mk_req: LongInt;
var P: TStringList; R: TWebReply; I: Integer;
begin
  P := TStringList.Create;
  try
    I := Pos('?', InBuf);
    if I = 0 then I := Length(InBuf) + 1;
    ParseQuery(Copy(InBuf, I + 1, MaxInt), P);
    try
      HandleRequest(Conf, P, Copy(InBuf, 1, I - 1), R);
      Ans := R.Body;
      Result := R.Status;
    except
      on E: Exception do begin Ans := '{"error":' + JsonStr(E.Message) + '}'; Result := 500; end;
    end;
  finally
    P.Free;
  end;
end;

function mk_ans: Pointer;
begin
  Result := Pointer(Ans);
end;

function mk_len: LongInt;
begin
  Result := Length(Ans);
end;

exports mk_buf, mk_init, mk_req, mk_ans, mk_len;

begin
end.
