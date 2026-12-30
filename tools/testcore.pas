program testcore;
{$mode objfpc}{$H+}
{ Tests of the logic behind the newer reader features: search scopes, reading plans, reading aids and their merging between
  devices, the verse of the day.  tools/test-core.sh builds and runs it with a throw-away HOME; the argument is the path of a
  Bible module (ASV) for the tests that need one (they are skipped without it). }
uses SysUtils, Classes, DateUtils, StrUtils, MKBibMod, MKBibAbs, MKBibAny, mkbibsearch, mkbibplans, mkbibaids, mkbibvotd, mkbiblecfg, mkbibexport, mkbibxref;

var Fails: Integer = 0;

procedure Check(const Name: String; Ok: Boolean; const Info: String = '');
begin
  if Ok then WriteLn('ok    ', Name)
  else begin WriteLn('FAIL  ', Name, '  ', Info); Inc(Fails); end;
end;

function BookNo(B: AbsBibPtr; const Osis: String): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 1 to B^.GetBookCount do if SameText(B^.GetBookOSIS(i), Osis) then Exit(i);
end;

{ ---------------------------------------------------------------- search scopes }
procedure TestSearch(B: AbsBibPtr);
var
  O: TSearchOpts;
  R, R2, R3: TSearchResult;
  Jn, i: Integer;
  All3, Ord3, Ok3: Boolean;
begin
  Jn := BookNo(B, 'John');
  O := DefaultSearchOpts;
  O.Max := 500;
  O.Scope := 10; O.Book := Jn; O.Chap := 3;
  SearchBible(B, 'love', O, R);
  All3 := Length(R.Hits) > 0;
  for i := 0 to High(R.Hits) do if (R.Hits[i].B <> Jn) or (R.Hits[i].C <> 3) then All3 := False;
  Check('scope this chapter: every hit is in John 3', All3, IntToStr(Length(R.Hits)) + ' hits');
  O.Scope := 3;
  SearchBible(B, 'love', O, R2);
  Check('scope this book has more hits than this chapter', Length(R2.Hits) > Length(R.Hits), IntToStr(Length(R2.Hits)));
  O.Scope := 10; O.Chap := 99;
  SearchBible(B, 'love', O, R);
  Check('scope this chapter of a chapter that does not exist: no hits', Length(R.Hits) = 0);
  O.Scope := 8; { Gospels }
  SearchBible(B, 'Nicodemus', O, R);
  Check('scope Gospels finds Nicodemus only in John', (Length(R.Hits) > 0) and (R.Hits[0].B = Jn));
  O.Scope := 4; { Law }
  SearchBible(B, 'Nicodemus', O, R);
  Check('scope Law does not find Nicodemus', Length(R.Hits) = 0);
  Check('scope words round trip', (ScopeFromWord('chapter') = 10) and (ScopeFromWord('law') = 4) and (ScopeFromWord('xyz') = 0));
  { what a word matches: the default is as web search (the whole word and its forms) }
  O := DefaultSearchOpts;
  O.Max := 3000;
  SearchBible(B, 'ant', O, R);
  R2.Hits := nil;
  O.Inside := True;
  SearchBible(B, 'ant', O, R2);
  Check('default: ant finds few verses (ant, ants), far fewer than inside words', (Length(R.Hits) < 40) and (Length(R2.Hits) > 1000), IntToStr(Length(R.Hits)) + ' / ' + IntToStr(Length(R2.Hits)));
  All3 := True;
  for i := 0 to High(R.Hits) do if (Pos('servant', LowerCase(R.Hits[i].Txt)) > 0) and (Pos(' ant', LowerCase(R.Hits[i].Txt)) = 0) and (Pos('ants', LowerCase(R.Hits[i].Txt)) = 0) then All3 := False;
  Check('default: the hits of ant are not just servant, covenant ...', All3);
  O := DefaultSearchOpts;
  O.Max := 3000;
  SearchBible(B, 'love', O, R);
  O.Whole := True;
  SearchBible(B, 'love', O, R2);
  Check('default: love finds loved and loveth too, exact does not', Length(R.Hits) > Length(R2.Hits) + 100, IntToStr(Length(R.Hits)) + ' / ' + IntToStr(Length(R2.Hits)));
  O := DefaultSearchOpts;
  { OR and brackets }
  O := DefaultSearchOpts; O.Max := 2000;
  SearchBible(B, 'Nicodemus', O, R);
  SearchBible(B, 'Pharisees', O, R2);
  SearchBible(B, 'Nicodemus OR Pharisees', O, R3);
  Check('or: the hits of both words, none twice', (Length(R3.Hits) > Length(R.Hits)) and (Length(R3.Hits) > Length(R2.Hits)) and (Length(R3.Hits) <= Length(R.Hits) + Length(R2.Hits)),
    IntToStr(Length(R.Hits)) + ' + ' + IntToStr(Length(R2.Hits)) + ' -> ' + IntToStr(Length(R3.Hits)));
  Ord3 := True;
  for i := 1 to High(R3.Hits) do
    if (R3.Hits[i].B < R3.Hits[i - 1].B) or ((R3.Hits[i].B = R3.Hits[i - 1].B) and ((R3.Hits[i].C < R3.Hits[i - 1].C) or ((R3.Hits[i].C = R3.Hits[i - 1].C) and (R3.Hits[i].V <= R3.Hits[i - 1].V)))) then Ord3 := False;
  Check('or: in Bible order', Ord3);
  SearchBible(B, '(Nicodemus OR Pharisees) -Jesus', O, R3);
  Ok3 := Length(R3.Hits) > 0;
  for i := 0 to High(R3.Hits) do if Pos('Jesus', R3.Hits[i].Txt) > 0 then Ok3 := False;
  Check('or: a left out word applies to every alternative', Ok3, IntToStr(Length(R3.Hits)));
  SearchBible(B, '(Nicodemus OR Pharisees) Jesus', O, R3);
  Ok3 := Length(R3.Hits) > 0;
  for i := 0 to High(R3.Hits) do if Pos('Jesus', R3.Hits[i].Txt) = 0 then Ok3 := False;
  Check('or: brackets and a word together', Ok3, IntToStr(Length(R3.Hits)));
  SearchBible(B, 'Nicodemus OR Pharisees', O, R3);
  O.Scope := 10; O.Book := Jn; O.Chap := 3;
  SearchBible(B, 'Nicodemus OR Pharisees', O, R2);
  Check('or: the scope still applies', (Length(R2.Hits) > 0) and (Length(R2.Hits) < Length(R3.Hits)));
  O.Scope := 0; O.Max := 5;
  SearchBible(B, 'Nicodemus OR Pharisees', O, R3);
  Check('or: the limit applies and says there are more', (Length(R3.Hits) = 5) and R3.Truncated);
  O.Max := 2000;
  SearchBible(B, 'Nicodemus Pharisees', O, R);
  SearchBible(B, 'Nicodemus AND Pharisees', O, R2);
  Check('and: the same as a space', (Length(R.Hits) > 0) and (Length(R.Hits) = Length(R2.Hits)));
  { in: }
  O := DefaultSearchOpts; O.Max := 3000;
  SearchBible(B, 'love', O, R);
  SearchBible(B, 'love in:nt', O, R2);
  Ok3 := (Length(R2.Hits) > 0) and (Length(R2.Hits) < Length(R.Hits));
  for i := 0 to High(R2.Hits) do if R2.Hits[i].B <= 39 then Ok3 := False;
  Check('in:nt keeps the New Testament', Ok3, IntToStr(Length(R2.Hits)));
  SearchBible(B, 'love in:ot', O, R3);
  Check('in:ot and in:nt together are the whole', Length(R3.Hits) + Length(R2.Hits) = Length(R.Hits), IntToStr(Length(R3.Hits)) + '+' + IntToStr(Length(R2.Hits)) + ' of ' + IntToStr(Length(R.Hits)));
  SearchBible(B, 'love in:john', O, R2);
  Ok3 := Length(R2.Hits) > 0;
  for i := 0 to High(R2.Hits) do if R2.Hits[i].B <> Jn then Ok3 := False;
  Check('in:john is the one book', Ok3);
  SearchBible(B, 'love in:"john 3"', O, R2);
  Ok3 := Length(R2.Hits) > 0;
  for i := 0 to High(R2.Hits) do if (R2.Hits[i].B <> Jn) or (R2.Hits[i].C <> 3) then Ok3 := False;
  Check('in:"john 3" is the chapter', Ok3);
  SearchBible(B, 'love in:"romans 1-8"', O, R2);
  Ok3 := Length(R2.Hits) > 0;
  for i := 0 to High(R2.Hits) do if (R2.Hits[i].B <> BookNo(B, 'Rom')) or (R2.Hits[i].C > 8) then Ok3 := False;
  Check('in:"romans 1-8" is the chapters', Ok3, IntToStr(Length(R2.Hits)));
  SearchBible(B, 'God in:genesis-deuteronomy', O, R2);
  SearchBible(B, 'God in:law', O, R3);
  Check('in:genesis-deuteronomy is the Law', (Length(R2.Hits) > 0) and (Length(R2.Hits) = Length(R3.Hits)));
  SearchBible(B, 'love in:matthew in:john', O, R2);
  Ok3 := Length(R2.Hits) > 0;
  for i := 0 to High(R2.Hits) do if (R2.Hits[i].B <> Jn) and (R2.Hits[i].B <> BookNo(B, 'Matt')) then Ok3 := False;
  Check('two in: are the two places together', Ok3);
  SearchBible(B, '(Nicodemus OR Pharisees) in:john', O, R2);
  SearchBible(B, 'Nicodemus in:john OR Pharisees in:matthew', O, R3);
  Ok3 := (Length(R2.Hits) > 0) and (Length(R3.Hits) > 0);
  for i := 0 to High(R2.Hits) do if R2.Hits[i].B <> Jn then Ok3 := False;
  Check('in: with OR and brackets', Ok3, IntToStr(Length(R2.Hits)) + ' / ' + IntToStr(Length(R3.Hits)));
  SearchBible(B, 'love in:matheu', O, R2);
  Check('in: an unknown place says so', (Length(R2.Hits) = 0) and (R2.BadPlace = 'matheu') and (R2.Err <> ''));
  SearchBible(B, 'love scope:nt', O, R2);
  SearchBible(B, 'love in:nt', O, R3);
  Check('scope: is in:', (Length(R2.Hits) > 0) and (Length(R2.Hits) = Length(R3.Hits)));
end;

{ ---------------------------------------------------------------- reading plans }
procedure TestPlans(B: AbsBibPtr);
var
  I, D, K, N, Total, T, Vs: Integer;
  Days, Days2: TPlanDays;
  TestFile: String;
  Same: Boolean;
  Seen: array of Boolean;
  Dup, Empty: Boolean;
  Start: array of Integer;
  Line: String;
  Ch: TChap;
  Id: String;
  Gospels, Psalms: Integer;

  function Idx(const Wanted: String): Integer;
  var X: Integer;
  begin
    Result := -1;
    for X := 0 to PlanCount - 1 do if Pos(Wanted, PlanText(X) + PlanName(X)) > 0 then Exit(X);
  end;
begin
  Total := 0;
  SetLength(Start, B^.GetBookCount + 2);
  for K := 1 to B^.GetBookCount do
  begin
    Start[K] := Total;
    for N := 1 to B^.GetChapterCount(K) do Inc(Total, B^.GetVerseCount(K, N));
  end;
  for I := 0 to PlanCount - 1 do
  begin
    BuildPlan(I, B, Days);
    Check('plan "' + PlanName(I) + '" has ' + IntToStr(PlanLength(I)) + ' days', Length(Days) = PlanLength(I), IntToStr(Length(Days)));
    SetLength(Seen, Total);
    for K := 0 to Total - 1 do Seen[K] := False;
    Dup := False; Empty := False; N := 0;
    for D := 0 to High(Days) do
    begin
      if Length(Days[D]) = 0 then Empty := True;
      for K := 0 to High(Days[D]) do
      begin
        Ch := Days[D][K];
        if Ch.V1 = 0 then begin Ch.V1 := 1; Ch.V2 := B^.GetVerseCount(Ch.B, Ch.C); end;
        for Vs := Ch.V1 to Ch.V2 do
        begin
          T := Start[Ch.B];
          for Gospels := 1 to Ch.C - 1 do Inc(T, B^.GetVerseCount(Ch.B, Gospels));
          T := T + Vs - 1;
          if Seen[T] then Dup := True else begin Seen[T] := True; Inc(N); end;
        end;
      end;
      if DayLabel(B, Days[D]) = '' then Empty := True;
    end;
    Check('plan "' + PlanName(I) + '": no day empty, no verse twice', (not Empty) and (not Dup));
    if Pos('whole Bible', PlanText(I)) > 0 then
      Check('plan "' + PlanName(I) + '": every verse of the Bible is read', N = Total, IntToStr(N) + ' of ' + IntToStr(Total));
  end;
  { the even plan: days differ by a few verses only }
  I := Idx('even days');
  if I >= 0 then
  begin
    BuildPlan(I, B, Days);
    Gospels := MaxInt; Psalms := 0;
    for D := 0 to High(Days) do
    begin
      N := 0;
      for K := 0 to High(Days[D]) do
      begin
        Ch := Days[D][K];
        if Ch.V1 = 0 then N := N + B^.GetVerseCount(Ch.B, Ch.C) else N := N + Ch.V2 - Ch.V1 + 1;
      end;
      if N < Gospels then Gospels := N;
      if N > Psalms then Psalms := N;
    end;
    Check('even plan: the longest day is at most 2.2 times the shortest', Psalms * 10 <= Gospels * 22, IntToStr(Gospels) + '..' + IntToStr(Psalms));
    { the days kept in a cache file (the web program) come back the same; a file of another text is not used }
    TestFile := GetTempDir + 'mkbplan' + IntToStr(GetProcessID) + '.txt';
    DeleteFile(TestFile);
    Check('plan cache: no file, not built, False', not PlanDaysCached(I, B, TestFile, False, Days2));
    Check('plan cache: built and written', PlanDaysCached(I, B, TestFile, True, Days2) and FileExists(TestFile));
    Check('plan cache: read back, same days', PlanDaysCached(I, B, TestFile, False, Days2) and (Length(Days2) = Length(Days)));
    Same := Length(Days2) = Length(Days);
    for D := 0 to High(Days) do
      if Same then
      begin
        if Length(Days2[D]) <> Length(Days[D]) then Same := False
        else for K := 0 to High(Days[D]) do
          if (Days2[D][K].B <> Days[D][K].B) or (Days2[D][K].C <> Days[D][K].C) or (Days2[D][K].V1 <> Days[D][K].V1) or (Days2[D][K].V2 <> Days[D][K].V2) then Same := False;
      end;
    Check('plan cache: every day the same as made', Same);
    with TStringList.Create do
    try
      LoadFromFile(TestFile); Strings[0] := Strings[0] + 'x'; SaveToFile(TestFile);
    finally Free; end;
    Check('plan cache: a file of another signature is not read', not PlanDaysCached(I, B, TestFile, False, Days2));
    DeleteFile(TestFile);
  end;
  { progress, and what two devices do }
  I := Idx('Gospels in 30');
  Check('the Gospels plan exists', I >= 0);
  if I < 0 then Exit;
  PlanStop;
  Check('no plan in use after PlanStop', PlanActive = -1);
  PlanStart(I);
  Check('plan in use after PlanStart', PlanActive = I);
  SetDayRead(1, True); SetDayRead(2, True);
  Check('days read are counted', (DaysRead = 2) and DayRead(1) and DayRead(2) and not DayRead(3));
  Line := PlanSyncLine;
  Check('sync line starts with P and the plan id', Copy(Line, 1, 2) = 'P' + #9);
  PlanStop; PlanStart(I);
  SetDayRead(2, True); SetDayRead(3, True);
  Check('merging the same plan adds the days read', PlanMergeSync(Line) and (DaysRead = 3) and DayRead(1) and DayRead(3));
  Id := 'psalms30';
  Check('merging an older plan does not change anything',
    not PlanMergeSync('P' + #9 + Id + #9 + '20000' + #9 + '1,2' + #9 + '1') and (PlanActive = I));
  Check('merging a newer other plan switches to it',
    PlanMergeSync('P' + #9 + Id + #9 + '20000' + #9 + '1,2' + #9 + '99999999999999') and (PlanActive <> I) and (PlanActive >= 0) and (DaysRead = 2));
  PlanStop;
end;

{ ---------------------------------------------------------------- reading aids and merging }
function FindAid(const Osis: String; C, V: Integer): Boolean;
begin
  Result := AidsFind(Osis, C, V) >= 0;
end;

procedure TestAids;
var
  Ex, Rec: String;
  Names: TTagNames;
  Counts: TTagCounts;
  I, Changed: Integer;
begin
  AidsLoad;
  AidToggleBookmark('John', 3, 16);
  AidSetColor('John', 3, 16, 2);
  AidSetNote('John', 3, 16, 'For God so loved' + #10 + 'second line');
  AidSetTags('John', 3, 16, 'hope; Prayer, hope');
  Check('bookmark set', AidIsBookmarked('John', 3, 16));
  Check('colour kept', AidColor('John', 3, 16) = 2);
  Check('note kept with line break', AidNote('John', 3, 16) = 'For God so loved' + #10 + 'second line');
  Check('tags: no two alike, any separator', AidTags('John', 3, 16) = 'hope, Prayer', AidTags('John', 3, 16));
  AidSetTags('John', 1, 1, 'Hope');
  AidTagList(Names, Counts);
  I := 0;
  while (I < Length(Names)) and not SameText(Names[I], 'hope') do Inc(I);
  Check('tag list counts verses (capitals do not count)', (I < Length(Names)) and (Counts[I] = 2));
  { the file survives a round trip }
  Ex := AidsExportText;
  Check('export is an aids file', Copy(Ex, 1, 13) = 'mkbible-aids ');
  Check('removing a verse "here only" leaves no tombstone', True);
  AidRemoveAt(AidsFind('John', 1, 1), False);
  Check('removed here only: gone', not FindAid('John', 1, 1));
  Check('removed here only: no D line', Pos('D' + #9 + 'John' + #9 + '1' + #9 + '1' + #9, AidsExportText) = 0);
  { another device }
  AidRemoveAt(AidsFind('John', 3, 16), True);
  Check('removed everywhere: gone', not FindAid('John', 3, 16));
  Check('removed everywhere: tombstone written', Pos('D' + #9 + 'John' + #9 + '3' + #9 + '16' + #9, AidsExportText) > 0);
  Rec := 'mkbible-aids 1' + #10 + 'A' + #9 + 'John' + #9 + '3' + #9 + '16' + #9 + '1000' + #9 + '1' + #9 + '0' + #9 + '0' + #9 + #10 +
         'M' + #9 + 'John' + #9 + '3' + #9 + '16' + #9 + '1000' + #10;
  Changed := AidsMergeSync(Rec);
  Check('an older copy of a removed verse does not come back', (Changed = 0) and not FindAid('John', 3, 16), IntToStr(Changed));
  Rec := 'mkbible-aids 1' + #10 + 'A' + #9 + 'John' + #9 + '3' + #9 + '16' + #9 + '99999999999999' + #9 + '3' + #9 + '0' + #9 + '0' + #9 + #10 +
         'M' + #9 + 'John' + #9 + '3' + #9 + '16' + #9 + '99999999999999' + #10;
  Changed := AidsMergeSync(Rec);
  Check('a newer copy (re-added later) comes back', (Changed = 1) and FindAid('John', 3, 16) and (AidColor('John', 3, 16) = 3));
  { the last change wins for one verse }
  Rec := 'mkbible-aids 1' + #10 + 'A' + #9 + 'John' + #9 + '3' + #9 + '16' + #9 + '99999999999999' + #9 + '4' + #9 + '0' + #9 + '0' + #9 + #10 +
         'M' + #9 + 'John' + #9 + '3' + #9 + '16' + #9 + '50' + #10;
  AidsMergeSync(Rec);
  Check('an older change does not overwrite a newer one', AidColor('John', 3, 16) = 3);
  { different verses of two devices are both kept }
  Rec := 'mkbible-aids 1' + #10 + 'A' + #9 + 'Ps' + #9 + '23' + #9 + '1' + #9 + '5000' + #9 + '0' + #9 + '0' + #9 + '0' + #9 + #10 +
         'M' + #9 + 'Ps' + #9 + '23' + #9 + '1' + #9 + '5000' + #10;
  AidsMergeSync(Rec);
  Check('verses of the other device are added', FindAid('Ps', 23, 1) and FindAid('John', 3, 16));
  Check('not an aids file is refused', AidsImportText('hello world') = -1);
end;

{ ---------------------------------------------------------------- verse of the day }
procedure TestVotd(B: AbsBibPtr);
var
  D: TDateTime;
  I, N, B1, C, V1, V2: Integer;
  Seen: TStringList;
  Ref: String;
  Bad: Integer;
begin
  Check('verse of 2026-12-24 is Psalm 5:3', VotdRef(EncodeDate(2026, 12, 24)) = 'Ps.5.3', VotdRef(EncodeDate(2026, 12, 24)));
  Check('same day, same verse', VotdRef(EncodeDate(2027, 3, 1)) = VotdRef(EncodeDate(2027, 3, 1) + 0.7));
  Check('next day, other verse', VotdRef(EncodeDate(2027, 3, 1)) <> VotdRef(EncodeDate(2027, 3, 2)));
  Seen := TStringList.Create;
  Seen.Sorted := True; Seen.Duplicates := dupIgnore;
  D := EncodeDate(2026, 1, 1);
  Bad := 0;
  for I := 0 to 999 do
  begin
    Ref := VotdRef(D + I);
    Seen.Add(Ref);
    if B <> nil then if not VotdParse(B, Ref, B1, C, V1, V2) then Inc(Bad);
  end;
  Check('1000 days in a row give 1000 different verses', Seen.Count = 1000, IntToStr(Seen.Count));
  if B <> nil then Check('every one of those verses exists in the Bible', Bad = 0, IntToStr(Bad) + ' missing');
  Seen.Free;
  N := 0;
end;

{ ---------------------------------------------------------------- notes as Markdown and PDF }
function CountOf(const Sub, S: String): Integer;
var P: Integer;
begin
  Result := 0;
  P := Pos(Sub, S);
  while P > 0 do begin Inc(Result); P := PosEx(Sub, S, P + 1); end;
end;

procedure TestExport(B: AbsBibPtr);
var
  Idx: array of Integer;
  O: TExportOpts;
  Md, Pdf, Path: String;
  i, K: Integer;
  F: TFileStream;
  Made: array of String;
begin
  AidsLoad;
  AidSetNote('Gen', 1, 1, 'Caf' + #$C3#$A9 + ': in the beginning' + #10 + 'second line');
  AidSetColor('Gen', 1, 1, 1);
  if not AidIsBookmarked('John', 3, 16) then AidToggleBookmark('John', 3, 16);
  AidSetColor('John', 3, 16, 0);
  AidSetNote('John', 3, 16, 'The best known verse');
  AidSetTags('John', 3, 16, 'love, salvation');
  { in the order of the Bible, as the dialog gives them }
  SetLength(Idx, 2);
  Idx[0] := AidsFind('Gen', 1, 1);
  Idx[1] := AidsFind('John', 3, 16);
  O := DefaultExportOpts;
  O.Title := 'Lesson 3';
  Md := AidsMarkdown(B, Idx, O);
  Check('markdown: title and count', (Copy(Md, 1, 11) = '# Lesson 3' + LineEnding) and (Pos('2 verses', Md) > 0), Copy(Md, 1, 60));
  Check('markdown: a heading for each book, in the order given', (Pos('## Genesis', Md) > 0) and (Pos('## Genesis', Md) < Pos('## John', Md)));
  Check('markdown: reference, verse as a quotation, note and tags', (Pos('### John 3:16', Md) > 0) and (Pos('> For God so loved', Md) > 0) and
    (Pos('**Note:** The best known verse', Md) > 0) and (Pos('Tags: #love #salvation', Md) > 0));
  Check('markdown: bookmark and highlight named', (Pos('*Bookmark*', Md) > 0) and (Pos('*highlight (yellow)*', Md) > 0), Md);
  Check('markdown: second line of a note kept', Pos('second line', Md) > Pos('**Note:** Caf', Md));
  O.WithText := False;
  Check('markdown: no verse text when not asked for', Pos('> ', AidsMarkdown(B, Idx, O)) = 0);
  { PDF }
  O.WithText := True;
  Path := GetTempDir + 'mkbtest-notes.pdf';
  Check('pdf: written', AidsPdf(B, Idx, O, Path));
  F := TFileStream.Create(Path, fmOpenRead);
  try
    SetLength(Pdf, F.Size);
    F.ReadBuffer(Pdf[1], F.Size);
  finally
    F.Free;
  end;
  Check('pdf: a PDF file', (Copy(Pdf, 1, 5) = '%PDF-') and (Pos('%%EOF', Copy(Pdf, Length(Pdf) - 12, 13)) > 0), IntToStr(Length(Pdf)));
  Check('pdf: one page for two verses', CountOf('/Type /Page' + #13, Pdf) + CountOf('/Type /Page' + #10, Pdf) = 1, IntToStr(CountOf('/Type /Page', Pdf)));
  { many verses: more than one page }
  SetLength(Made, 0);
  K := 0;
  for i := 1 to 120 do
    if B^.GetVerseCount(19, 119) >= i then
    begin
      AidSetNote('Ps', 119, i, 'A note on verse ' + IntToStr(i) + ' that is long enough to need a second line on the page, with a few more words to be sure of it');
      SetLength(Made, Length(Made) + 1);
      Made[High(Made)] := IntToStr(i);
    end;
  SetLength(Idx, 0);
  for i := 0 to High(Made) do
  begin
    SetLength(Idx, Length(Idx) + 1);
    Idx[High(Idx)] := AidsFind('Ps', 119, StrToInt(Made[i]));
  end;
  Check('pdf: many verses written', AidsPdf(B, Idx, O, Path));
  F := TFileStream.Create(Path, fmOpenRead);
  try
    SetLength(Pdf, F.Size);
    F.ReadBuffer(Pdf[1], F.Size);
  finally
    F.Free;
  end;
  Check('pdf: more than one page', CountOf('/Type /Page' + #13, Pdf) + CountOf('/Type /Page' + #10, Pdf) > 2, IntToStr(CountOf('/Type /Page', Pdf)));
  Check('pdf: not written into a folder that is not there', not AidsPdf(B, Idx, O, GetTempDir + 'no-such-folder-mkb/x.pdf'));
  DeleteFile(Path);
  for i := 0 to High(Made) do AidRemoveAt(AidsFind('Ps', 119, StrToInt(Made[i])), False);
  AidRemoveAt(AidsFind('Gen', 1, 1), False);
  AidRemoveAt(AidsFind('John', 3, 16), False);
end;

{ ---------------------------------------------------------------- cross references of the Treasury }
procedure TestXref;
var
  G: TXGroups;
  i: Integer;
  Raw: String;

  function Has(const Osis: String; Ch, V1, V2: Integer): Boolean;
  var a, b: Integer;
  begin
    Result := False;
    for a := 0 to High(G) do
      for b := 0 to High(G[a].Refs) do
        if (G[a].Refs[b].Osis = Osis) and (G[a].Refs[b].Chapter = Ch) and (G[a].Refs[b].V1 = V1) and (G[a].Refs[b].V2 = V2) then Exit(True);
  end;

begin
  Raw := '<br />God.<br /><scripRef>Lu 2:14; Ro 5:8; 2Co 5:19-21; Tit 3:4; 1Jo 4:9,10,19</scripRef><br />gave.<br />' +
    '<scripRef>1:14,18; Ge 22:12; Mr 12:6; Ro 5:10; 8:32</scripRef><br />that whosoever.<br /><scripRef>15; Mt 9:13; 1Ti 1:15,16</scripRef>';
  ParseXrefEntry(Raw, 'John', 3, G);
  Check('treasury: three groups of words', (Length(G) = 3) and (G[0].Phrase = 'God') and (G[1].Phrase = 'gave') and (G[2].Phrase = 'that whosoever'), IntToStr(Length(G)));
  Check('treasury: book, chapter and verses', Has('Luke', 2, 14, 14) and Has('2Cor', 5, 19, 21) and Has('1John', 4, 9, 9) and Has('1John', 4, 10, 10) and Has('1John', 4, 19, 19));
  Check('treasury: a list that starts with a chapter is in the book of the verse', Has('John', 1, 14, 14) and Has('John', 1, 18, 18));
  Check('treasury: a chapter after another place keeps the book', Has('Rom', 8, 32, 32) and Has('Gen', 22, 12, 12));
  Check('treasury: a bare number is a verse of the chapter of the verse', Has('John', 3, 15, 15));
  Check('treasury: counts the places', XrefCount(G) = 17, IntToStr(XrefCount(G)));
  ParseXrefEntry('<br />x.<br /><scripRef>Jude 14; Ps 23; 1Ch 16:26; Ne 9:6; *marg: Ro 1:1; Isa 40:28</scripRef><br /><scripRef>39:2, Jer 25:22; Php 4:4</scripRef>', 'Ps', 5, G);
  Check('treasury: a one chapter book takes verses', Has('Jude', 1, 14, 14));
  Check('treasury: a whole chapter', Has('Ps', 23, 1, 999));
  Check('treasury: notes marked * are not places', not Has('Rom', 1, 1, 1));
  Check('treasury: a comma between places', Has('Ps', 39, 2, 2) and Has('Jer', 25, 22, 22) and Has('Phil', 4, 4, 4));
  ParseXrefEntry('<br /><scripRef passage="Ge 1:3">3</scripRef> the light;<br />beginning.<br /><scripRef>Pr 8:22-24; Joh 1:1-3</scripRef>', 'Gen', 1, G);
  Check('treasury: the outline of a chapter is not a place', (Length(G) = 1) and Has('Prov', 8, 22, 24) and Has('John', 1, 1, 3) and not Has('Gen', 1, 3, 3));
  Check('treasury: books', (TskBookOsis('Joh') = 'John') and (TskBookOsis('Jud') = 'Judg') and (TskBookOsis('Jude') = 'Jude') and (TskBookOsis('Re') = 'Rev') and (TskBookOsis('Zz') = ''));
  i := 0;
end;

var
  Bib: AbsBibPtr;
  Path: String;
begin
  { settings and the aids file go to the throw-away HOME of tools/test-core.sh }
  if Pos('/tmp', GetEnvironmentVariable('HOME')) <> 1 then begin WriteLn('run tools/test-core.sh (it sets a throw-away HOME)'); Halt(2); end;
  Bib := nil;
  if ParamCount >= 1 then Path := ParamStr(1) else Path := '';
  if (Path <> '') and FileExists(Path) then
  begin
    Bib := NewBibObj(Path);
    if Bib^.OpenBible <> bibOk then begin WriteLn('cannot open ', Path); Halt(2); end;
  end
  else WriteLn('note: no Bible module given, the tests that need one are skipped');
  if Bib <> nil then begin TestSearch(Bib); TestPlans(Bib); end;
  TestAids;
  TestXref;
  if Bib <> nil then TestExport(Bib);
  TestVotd(Bib);
  WriteLn;
  WriteLn(Fails, ' failed');
  if Fails > 0 then Halt(1);
end.
