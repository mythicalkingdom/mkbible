{ Word study: how often a Strong's number is used in a Bible and what it is translated with. }
unit mkbibword;

{$mode objfpc}{$H+}

interface

uses MKBibAbs;

type
  TWordStudy = record
    Verses, Words, OTVerses, NTVerses: Integer;
    Renders: array of record Txt: String; N: Integer; end;       { the English words, the most used first }
  end;

{ Num is 'G26' / 'H1254'; scans the whole of B }
procedure StudyWord(B: AbsBibPtr; const Num: String; out R: TWordStudy);
{ the study as text for the apps: 'S<tab>verses<tab>words<tab>ot<tab>nt' then 'R<tab>text<tab>count' lines (at most Max) }
function StudyText(B: AbsBibPtr; const Num: String; Max: Integer): String;

implementation

uses SysUtils, Classes, MKBibMkp;

function StripTags(const S: String): String;
var i: Integer; InTag: Boolean;
begin
  Result := '';
  InTag := False;
  for i := 1 to Length(S) do
    if S[i] = '<' then InTag := True
    else if S[i] = '>' then InTag := False
    else if not InTag then Result := Result + S[i];
end;

{ the words that carry the number in one verse's OSIS: adds them to Words, returns how many }
function WordsIn(const OsisText, Num: String; Words: TStringList): Integer;
var
  S, Tag, L, Txt: String;
  P, E, K, V, Want: Integer;
  Hit: Boolean;
begin
  Result := 0;
  Want := StrToIntDef(Copy(Num, 2, 10), -2);
  S := OsisText;
  while True do
  begin
    P := Pos('<w ', S);
    if P = 0 then Exit;
    Delete(S, 1, P - 1);
    E := Pos('>', S);
    if E = 0 then Exit;
    Tag := Copy(S, 1, E);
    Delete(S, 1, E);
    P := Pos('lemma="', Tag);
    if P = 0 then Continue;
    L := Copy(Tag, P + 7, Length(Tag));
    L := LowerCase(Copy(L, 1, Pos('"', L) - 1)) + ' ';
    Hit := False;
    while L <> '' do
    begin
      K := Pos(' ', L);
      if Copy(L, 1, 7) = 'strong:' then
      begin
        V := StrToIntDef(Copy(L, 9, K - 9), -1);
        if (L[8] = LowerCase(Num[1])) and (V = Want) then Hit := True;
      end;
      Delete(L, 1, K);
    end;
    if not Hit then Continue;
    E := Pos('</w>', S);
    if E = 0 then Txt := '' else Txt := Copy(S, 1, E - 1);
    Txt := Trim(StripTags(Txt));
    while (Txt <> '') and (Txt[Length(Txt)] in [',', '.', ';', ':', '!', '?', '"']) do Delete(Txt, Length(Txt), 1);
    while (Txt <> '') and (Txt[1] in ['"', '(']) do Delete(Txt, 1, 1);
    if Txt <> '' then Words.Add(LowerCase(Txt));
    Inc(Result);
  end;
end;

procedure StudyWord(B: AbsBibPtr; const Num: String; out R: TWordStudy);
var
  Bk, C, V, NT, K, J: Integer;
  Raw: String;
  Ws, Sorted: TStringList;
  Dig: String;
  N: Integer;
begin
  R.Verses := 0; R.Words := 0; R.OTVerses := 0; R.NTVerses := 0;
  SetLength(R.Renders, 0);
  if (B = nil) or (Length(Num) < 2) then Exit;
  Dig := Copy(Num, 2, 10);
  NT := 0;
  for Bk := 1 to B^.GetBookCount do
    if B^.GetBookOSIS(Bk) = 'Matt' then NT := Bk;
  Ws := TStringList.Create;
  Sorted := TStringList.Create;
  try
    Ws.Sorted := True;
    Ws.Duplicates := dupAccept;
    for Bk := 1 to B^.GetBookCount do
      for C := 1 to B^.GetChapterCount(Bk) do
        for V := 1 to B^.GetVerseCount(Bk, C) do
        begin
          if not B^.SetRef(Bk, C, V) then Continue;
          Raw := B^.GetRawVerse;
          if Pos(Dig, Raw) = 0 then Continue;
          N := WordsIn(MkpTranslate(Raw, B^.GetMkpFormat, mfOSIS, []), Num, Ws);
          if N = 0 then Continue;
          Inc(R.Verses); Inc(R.Words, N);
          if (NT > 0) and (Bk >= NT) then Inc(R.NTVerses) else Inc(R.OTVerses);
        end;
    { count the equal words, then sort by count }
    K := 0;
    while K < Ws.Count do
    begin
      J := K;
      while (J + 1 < Ws.Count) and (Ws[J + 1] = Ws[K]) do Inc(J);
      Sorted.AddObject(Ws[K], TObject(PtrInt(J - K + 1)));
      K := J + 1;
    end;
    SetLength(R.Renders, Sorted.Count);
    for K := 0 to Sorted.Count - 1 do
    begin
      R.Renders[K].Txt := Sorted[K];
      R.Renders[K].N := PtrInt(Sorted.Objects[K]);
    end;
    { insertion sort by count, descending (the lists are short) }
    for K := 1 to High(R.Renders) do
    begin
      J := K;
      while (J > 0) and (R.Renders[J].N > R.Renders[J - 1].N) do
      begin
        Raw := R.Renders[J].Txt; N := R.Renders[J].N;
        R.Renders[J].Txt := R.Renders[J - 1].Txt; R.Renders[J].N := R.Renders[J - 1].N;
        R.Renders[J - 1].Txt := Raw; R.Renders[J - 1].N := N;
        Dec(J);
      end;
    end;
  finally
    Ws.Free;
    Sorted.Free;
  end;
end;

function StudyText(B: AbsBibPtr; const Num: String; Max: Integer): String;
var R: TWordStudy; i: Integer;
begin
  StudyWord(B, Num, R);
  Result := 'S'#9 + IntToStr(R.Verses) + #9 + IntToStr(R.Words) + #9 + IntToStr(R.OTVerses) + #9 + IntToStr(R.NTVerses) + #10;
  for i := 0 to High(R.Renders) do
  begin
    if i >= Max then Break;
    Result := Result + 'R'#9 + R.Renders[i].Txt + #9 + IntToStr(R.Renders[i].N) + #10;
  end;
end;

end.
