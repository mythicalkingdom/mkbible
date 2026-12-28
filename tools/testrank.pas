program testrank;
{$mode objfpc}{$H+}
{ How well the order of a search puts the verse people expect near the top: reads tools/relevance.txt, runs each search in the
  given Bible with each ordering and says where the expected verse came.  tools/test-rank.sh runs it.
  testrank MODULE.conf [relevance.txt] [--min-top3 N] [--list]   exit status 1 when the share in the first three is below N percent }
uses SysUtils, Classes, MKBibMod, MKBibAbs, MKBibAny, mkbibsearch;

function BookNo(B: AbsBibPtr; const Osis: String): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 1 to B^.GetBookCount do if SameText(B^.GetBookOSIS(i), Osis) then Exit(i);
end;

type
  TStat = record N, Found, Top1, Top3, Top10: Integer; Mrr: Double; end;

procedure Count(var S: TStat; Rank: Integer);
begin
  Inc(S.N);
  if Rank > 0 then begin Inc(S.Found); S.Mrr := S.Mrr + 1 / Rank; end;
  if (Rank = 1) then Inc(S.Top1);
  if (Rank >= 1) and (Rank <= 3) then Inc(S.Top3);
  if (Rank >= 1) and (Rank <= 10) then Inc(S.Top10);
end;

procedure Show(const Name: String; const S: TStat);
begin
  WriteLn(Format('%-12s found %2d/%d   first %2d   first 3 %2d   first 10 %2d   mean reciprocal rank %.3f',
    [Name, S.Found, S.N, S.Top1, S.Top3, S.Top10, S.Mrr / S.N]));
end;

var
  Bib: AbsBibPtr;
  Lines, Parts, Refs: TStringList;
  i, j, k, Rank, MinTop3, Modes, M, Hit: Integer;
  Line, Q: String;
  O: TSearchOpts;
  R: TSearchResult;
  St: array[0..1] of TStat;
  Row: array[0..1] of Integer;
  List: Boolean;
  P: TStringArray;
  Bk, Ch, Vs: Integer;
  Names: array[0..1] of String = ('Bible order', 'Ranked');
begin
  if ParamCount < 1 then begin WriteLn('testrank MODULE.conf [relevance.txt] [--min-top3 N] [--list]'); Halt(2); end;
  Bib := NewBibObj(ParamStr(1));
  if Bib^.OpenBible <> bibOk then begin WriteLn('cannot open ', ParamStr(1)); Halt(2); end;
  MinTop3 := 0; List := False;
  Q := '';
  for i := 2 to ParamCount do
    if ParamStr(i) = '--min-top3' then MinTop3 := StrToIntDef(ParamStr(i + 1), 0)
    else if ParamStr(i) = '--list' then List := True
    else if (Q = '') and (Copy(ParamStr(i), 1, 2) <> '--') and (StrToIntDef(ParamStr(i), -1) = -1) then Q := ParamStr(i);
  if Q = '' then Q := ExtractFilePath(ParamStr(0)) + '../tools/relevance.txt';
  if not FileExists(Q) then Q := 'tools/relevance.txt';
  Lines := TStringList.Create; Lines.LoadFromFile(Q);
  FillChar(St, SizeOf(St), 0);
  for i := 0 to Lines.Count - 1 do
  begin
    Line := Lines[i];
    if (Trim(Line) = '') or (Line[1] = '#') then Continue;
    Parts := TStringList.Create; Parts.Delimiter := #9; Parts.StrictDelimiter := True; Parts.DelimitedText := Line;
    if Parts.Count < 2 then begin Parts.Free; Continue; end;
    Refs := TStringList.Create; Refs.Delimiter := ' '; Refs.StrictDelimiter := True; Refs.DelimitedText := Parts[1];
    for M := 0 to 1 do
    begin
      O := DefaultSearchOpts;
      O.Max := 400;
      O.Popular := M = 1;
      SearchBible(Bib, Parts[0], O, R);
      Rank := 0;
      for j := 0 to High(R.Hits) do
      begin
        for k := 0 to Refs.Count - 1 do
        begin
          if Refs[k] = '' then Continue;
          P := Refs[k].Split('.');
          Bk := BookNo(Bib, P[0]); Ch := StrToIntDef(P[1], 0); Vs := StrToIntDef(P[2], 0);
          if (R.Hits[j].B = Bk) and (R.Hits[j].C = Ch) and (R.Hits[j].V = Vs) then begin Rank := j + 1; Break; end;
        end;
        if Rank > 0 then Break;
      end;
      Row[M] := Rank;
      Count(St[M], Rank);
    end;
    if List then WriteLn(Format('%-40s order %4s   ranked %4s   (%d verses)', [Parts[0], IntToStr(Row[0]), IntToStr(Row[1]), Length(R.Hits)]));
    Refs.Free; Parts.Free;
  end;
  WriteLn;
  for M := 0 to 1 do Show(Names[M], St[M]);
  if (MinTop3 > 0) and (St[1].Top3 * 100 < MinTop3 * St[1].N) then begin WriteLn('FAIL  fewer than ', MinTop3, '% in the first three'); Halt(1); end;
end.
