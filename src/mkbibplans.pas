unit mkbibplans;
{$mode objfpc}{$H+}
{ Reading plans: the Bible (or a part of it) spread over days.  The days of a plan are made from the chapters of the module that is
  open; the plan in use, when it started and the days read are kept in the settings (the same plans as the Android app). }

interface

uses MKBibAbs;

type
  TChap = record B, C: Integer; V1, V2: Integer; end;      { V1 = 0: the whole chapter, else the verses V1 to V2 of it }
  TDayChaps = array of TChap;
  TPlanDays = array of TDayChaps;

function PlanCount: Integer;
function PlanName(I: Integer): String;
function PlanText(I: Integer): String;
function PlanLength(I: Integer): Integer;
function PlanId(I: Integer): String;
function PlanIsEven(I: Integer): Boolean;      { cut by verses: reads every verse of the Bible to find the places to stop, which takes a moment }
{ the days of plan I made from the books of Bib (the even plan reads every verse of it, which takes a moment) }
procedure BuildPlan(I: Integer; Bib: AbsBibPtr; out Days: TPlanDays);
{ The days of plan I through a cache file (the web program: the even plan takes seconds to make).  A file that is there and was made from
  the same text (see PlanSignature) is read; else, with Build, the days are made and written (False when the file cannot be written);
  without Build a missing or old file gives False. }
function PlanDaysCached(I: Integer; Bib: AbsBibPtr; const CacheFile: String; Build: Boolean; out Days: TPlanDays): Boolean;
{ what the days of a plan depend on: the number of verses of every chapter of the module }
function PlanSignature(Bib: AbsBibPtr): String;
{ 'Genesis 1-3, Matthew 1' }
function DayLabel(Bib: AbsBibPtr; const D: TDayChaps): String;

{ the plan in use: its index, or -1 }
function PlanActive: Integer;
procedure PlanStart(I: Integer);
procedure PlanStop;
function PlanStartDay: Integer;
procedure PlanSetStartDay(D: Integer);
function DayRead(N: Integer): Boolean;
procedure SetDayRead(N: Integer; Read: Boolean);
function DaysRead: Integer;
function TodayNumber: Integer;     { days since a fixed date: what PlanStartDay counts in }
{ for syncing (see mkbibsync): the plan in use as one line 'P <TAB> id <TAB> start (days since 1970) <TAB> days read <TAB> time of the last change',
  and the line of another device merged in: the newer plan wins, days read on the same plan are added; True if this device changed }
function PlanSyncLine: String;
function PlanMergeSync(const Text: String): Boolean;

implementation

uses SysUtils, Classes, Math, DateUtils, MKBibMkp, mkbiblecfg;

const
  OT = 'Gen Exod Lev Num Deut Josh Judg Ruth 1Sam 2Sam 1Kgs 2Kgs 1Chr 2Chr Ezra Neh Esth Job Ps Prov Eccl Song Isa Jer Lam Ezek Dan Hos Joel Amos Obad Jonah Mic Nah Hab Zeph Hag Zech Mal';
  OTnoPs = 'Gen Exod Lev Num Deut Josh Judg Ruth 1Sam 2Sam 1Kgs 2Kgs 1Chr 2Chr Ezra Neh Esth Job Prov Eccl Song Isa Jer Lam Ezek Dan Hos Joel Amos Obad Jonah Mic Nah Hab Zeph Hag Zech Mal';
  NT = 'Matt Mark Luke John Acts Rom 1Cor 2Cor Gal Eph Phil Col 1Thess 2Thess 1Tim 2Tim Titus Phlm Heb Jas 1Pet 2Pet 1John 2John 3John Jude Rev';
  Gospels = 'Matt Mark Luke John';

type
  TPlanDef = record
    Id, Name, Text: String;
    Days: Integer;
    Tracks: array[0..2] of String;     { the books of each track, '' = none }
    Even: Boolean;
  end;

const
  Plans: array[0..7] of TPlanDef = (
    (Id: 'bible365'; Name: 'Bible in a year'; Text: 'The whole Bible from Genesis to Revelation, about three chapters a day.'; Days: 365; Tracks: (OT + ' ' + NT, '', ''); Even: False),
    (Id: 'bible365even'; Name: 'Bible in a year, even days'; Text: 'The whole Bible cut into days of exactly the same number of verses: a long chapter is split over two days (Psalm 119:1-88), and a day may go from the end of one chapter into the next.'; Days: 365; Tracks: (OT + ' ' + NT, '', ''); Even: True),
    (Id: 'mixed365'; Name: 'Old Testament, New Testament and Psalms in a year'; Text: 'Every day a piece of the Old Testament, of the New Testament and a Psalm or two.'; Days: 365; Tracks: (OTnoPs, NT, 'Ps'); Even: False),
    (Id: 'nt90'; Name: 'New Testament in 90 days'; Text: 'The New Testament, about three chapters a day.'; Days: 90; Tracks: (NT, '', ''); Even: False),
    (Id: 'gospels30'; Name: 'The Gospels in 30 days'; Text: 'Matthew, Mark, Luke and John, three chapters a day.'; Days: 30; Tracks: (Gospels, '', ''); Even: False),
    (Id: 'psalms30'; Name: 'Psalms in a month'; Text: 'Five Psalms a day.'; Days: 30; Tracks: ('Ps', '', ''); Even: False),
    (Id: 'proverbs31'; Name: 'Proverbs in a month'; Text: 'One chapter of Proverbs a day.'; Days: 31; Tracks: ('Prov', '', ''); Even: False),
    (Id: 'bible730'; Name: 'Bible in two years'; Text: 'The whole Bible at a gentler pace, about a chapter and a half a day.'; Days: 730; Tracks: (OT + ' ' + NT, '', ''); Even: False));

function PlanCount: Integer; begin Result := Length(Plans); end;
function PlanName(I: Integer): String; begin Result := Plans[I].Name; end;
function PlanText(I: Integer): String; begin Result := Plans[I].Text + ' (' + IntToStr(Plans[I].Days) + ' days)'; end;
function PlanLength(I: Integer): Integer; begin Result := Plans[I].Days; end;
function PlanId(I: Integer): String; begin Result := Plans[I].Id; end;
function PlanIsEven(I: Integer): Boolean; begin Result := Plans[I].Even; end;

{ how natural a place to stop it is before verse V of a chapter: 2 a section with a heading starts there, 1 a paragraph, 0 neither }
function BreakStrength(Bib: AbsBibPtr; B, C, V: Integer): Integer;
var S: String;
begin
  Result := 0;
  try
    if not Bib^.SetRef(B, C, V) then Exit;
    S := MkpTranslate(Bib^.GetRawVerse, Bib^.GetMkpFormat, mfOSIS, [moHeadings]);
    if Pos('<title', S) > 0 then Result := 2
    else if (Pos(#$C2#$B6, S) > 0) or (Pos('x-p', S) > 0) or (Pos('<p>', S) > 0) or (Pos('<p ', S) > 0) then Result := 1;
  except
    Result := 0;
  end;
end;

procedure BuildPlan(I: Integer; Bib: AbsBibPtr; out Days: TPlanDays);
var
  T, K, B, C, D, From, To_, N, W, Before, V, E, G, TotalN, Win, Ideal, BestI, BestS, Sc: Integer;
  Str: array of Byte;
  Cut: array of Integer;
  Names: TStringList;
  Chaps: array of TChap;
  Wt: array of Integer;
  Total: Double;

  function BookOf(const Osis: String): Integer;
  var X: Integer;
  begin
    Result := 0;
    for X := 1 to Bib^.GetBookCount do
      if SameText(Bib^.GetBookOSIS(X), Osis) then begin Result := X; Exit; end;
  end;

begin
  SetLength(Days, Plans[I].Days);
  for D := 0 to High(Days) do SetLength(Days[D], 0);
  Names := TStringList.Create;
  try
    Names.Delimiter := ' ';
    Names.StrictDelimiter := True;
    for T := 0 to 2 do
    begin
      if Plans[I].Tracks[T] = '' then Continue;
      Names.DelimitedText := Plans[I].Tracks[T];
      SetLength(Chaps, 0);
      SetLength(Wt, 0);
      for K := 0 to Names.Count - 1 do
      begin
        B := BookOf(Names[K]);
        if B = 0 then Continue;
        for C := 1 to Bib^.GetChapterCount(B) do
        begin
          SetLength(Chaps, Length(Chaps) + 1);
          SetLength(Wt, Length(Wt) + 1);
          Chaps[High(Chaps)].B := B; Chaps[High(Chaps)].C := C; Chaps[High(Chaps)].V1 := 0; Chaps[High(Chaps)].V2 := 0;
          Wt[High(Wt)] := Bib^.GetVerseCount(B, C);
          if Wt[High(Wt)] < 1 then Wt[High(Wt)] := 1;
        end;
      end;
      N := Length(Chaps);
      if N = 0 then Continue;
      if Plans[I].Even then
      begin
        { every day gets about the same number of verses, but a day ends at a natural break near the exact place: the start of a chapter
          or of a section with a heading, or of a paragraph }
        Total := 0;
        for K := 0 to N - 1 do Total := Total + Wt[K];
        TotalN := Trunc(Total);
        SetLength(Str, TotalN);
        G := 0;
        for K := 0 to N - 1 do
          for V := 1 to Wt[K] do
          begin
            if V = 1 then Str[G] := 3 else Str[G] := BreakStrength(Bib, Chaps[K].B, Chaps[K].C, V);
            Inc(G);
          end;
        SetLength(Cut, Plans[I].Days + 1);
        Cut[0] := 0;
        Cut[Plans[I].Days] := TotalN;
        Win := Max(3, TotalN div Plans[I].Days div 4);
        for D := 1 to Plans[I].Days - 1 do
        begin
          Ideal := Round(D * Total / Plans[I].Days);
          BestI := Ideal; BestS := -1000;
          for G := Max(Cut[D - 1] + 1, Ideal - Win) to Min(TotalN - 1, Ideal + Win) do
          begin
            Sc := Str[G] * 6 - Abs(G - Ideal);
            if Sc > BestS then begin BestS := Sc; BestI := G; end;
          end;
          if BestI <= Cut[D - 1] then BestI := Min(TotalN, Cut[D - 1] + 1);
          Cut[D] := BestI;
        end;
        Before := 0;
        D := 0;
        for K := 0 to N - 1 do
        begin
          W := Wt[K];
          V := 1;
          while V <= W do
          begin
            while (D < Plans[I].Days - 1) and (Cut[D + 1] <= Before + V - 1) do Inc(D);
            E := V;
            while (E < W) and not ((D < Plans[I].Days - 1) and (Cut[D + 1] <= Before + E)) do Inc(E);
            SetLength(Days[D], Length(Days[D]) + 1);
            Days[D][High(Days[D])] := Chaps[K];
            if (V = 1) and (E = W) then begin Days[D][High(Days[D])].V1 := 0; Days[D][High(Days[D])].V2 := 0; end
            else begin Days[D][High(Days[D])].V1 := V; Days[D][High(Days[D])].V2 := E; end;
            V := E + 1;
          end;
          Inc(Before, W);
        end;
      end
      else
        for D := 0 to High(Days) do
        begin
          From := Int64(D) * N div Plans[I].Days;
          To_ := Int64(D + 1) * N div Plans[I].Days;
          for K := From to To_ - 1 do
          begin
            SetLength(Days[D], Length(Days[D]) + 1);
            Days[D][High(Days[D])] := Chaps[K];
          end;
        end;
    end;
  finally
    Names.Free;
  end;
end;

function PlanSignature(Bib: AbsBibPtr): String;
var B, C: Integer; H: Cardinal; N: Int64; Ver: String;
begin
  H := 2166136261; N := 0;
  for B := 1 to Bib^.GetBookCount do
    for C := 1 to Bib^.GetChapterCount(B) do
    begin
      H := (H xor Cardinal(Bib^.GetVerseCount(B, C) + 1000 * B + 100000 * C)) * 16777619;
      Inc(N, Bib^.GetVerseCount(B, C));
    end;
  { the module's own version and description too: the places the days end at come from its paragraph and heading marks, which a new
    edition can change without a verse being added }
  Ver := Bib^.GetVersion + '|' + Bib^.GetDescription;
  for B := 1 to Length(Ver) do H := (H xor Ord(Ver[B])) * 16777619;
  Result := IntToStr(Bib^.GetBookCount) + '-' + IntToStr(N) + '-' + IntToHex(H, 8);
end;

function PlanDaysCached(I: Integer; Bib: AbsBibPtr; const CacheFile: String; Build: Boolean; out Days: TPlanDays): Boolean;
const Head = 'mkbible-plan 1 ';
var
  L, Parts, Tok: TStringList;
  Sig, Id: String;
  D, K: Integer;
  F: TextFile;
  Tmp: String;
begin
  Result := False;
  SetLength(Days, 0);
  Sig := PlanSignature(Bib);
  Id := Plans[I].Id;
  if FileExists(CacheFile) then
  begin
    L := TStringList.Create; Parts := TStringList.Create; Tok := TStringList.Create;
    try
      try
        L.LoadFromFile(CacheFile);
        if (L.Count = Plans[I].Days + 1) and (L[0] = Head + Id + ' ' + Sig) then
        begin
          SetLength(Days, Plans[I].Days);
          Result := True;
          for D := 0 to Plans[I].Days - 1 do
          begin
            SetLength(Days[D], 0);
            if L[D + 1] = '' then Continue;
            Parts.Clear; Parts.Delimiter := ';'; Parts.StrictDelimiter := True; Parts.DelimitedText := L[D + 1];
            SetLength(Days[D], Parts.Count);
            for K := 0 to Parts.Count - 1 do
            begin
              Tok.Clear; Tok.Delimiter := ','; Tok.StrictDelimiter := True; Tok.DelimitedText := Parts[K];
              if Tok.Count <> 4 then begin Result := False; Break; end;
              Days[D][K].B := StrToIntDef(Tok[0], 0); Days[D][K].C := StrToIntDef(Tok[1], 0);
              Days[D][K].V1 := StrToIntDef(Tok[2], 0); Days[D][K].V2 := StrToIntDef(Tok[3], 0);
              if (Days[D][K].B < 1) or (Days[D][K].C < 1) then begin Result := False; Break; end;
            end;
            if not Result then Break;
          end;
        end;
      except
        Result := False;
      end;
    finally
      L.Free; Parts.Free; Tok.Free;
    end;
    if Result then Exit;
    SetLength(Days, 0);
  end;
  if not Build then Exit;
  BuildPlan(I, Bib, Days);
  { written to a temporary file and renamed, so that a request never reads half a file }
  Tmp := CacheFile + '.' + IntToStr(GetProcessID) + '.tmp';
  try
    AssignFile(F, Tmp);
    Rewrite(F);
    try
      WriteLn(F, Head + Id + ' ' + Sig);
      for D := 0 to High(Days) do
      begin
        for K := 0 to High(Days[D]) do
        begin
          if K > 0 then Write(F, ';');
          Write(F, Days[D][K].B, ',', Days[D][K].C, ',', Days[D][K].V1, ',', Days[D][K].V2);
        end;
        WriteLn(F);
      end;
    finally
      CloseFile(F);
    end;
    Result := RenameFile(Tmp, CacheFile);
    if not Result then DeleteFile(Tmp);
  except
    Result := False;
    DeleteFile(Tmp);
  end;
end;

function DayLabel(Bib: AbsBibPtr; const D: TDayChaps): String;
var
  I, J: Integer;
begin
  Result := '';
  if Length(D) = 0 then begin Result := '(rest day)'; Exit; end;
  I := 0;
  while I <= High(D) do
  begin
    if Result <> '' then Result := Result + ', ';
    if D[I].V1 > 0 then
    begin
      Result := Result + Bib^.GetBookName(D[I].B) + ' ' + IntToStr(D[I].C) + ':' + IntToStr(D[I].V1) + '-' + IntToStr(D[I].V2);
      Inc(I);
      Continue;
    end;
    J := I;
    while (J < High(D)) and (D[J + 1].V1 = 0) and (D[J + 1].B = D[I].B) and (D[J + 1].C = D[J].C + 1) do Inc(J);
    Result := Result + Bib^.GetBookName(D[I].B) + ' ' + IntToStr(D[I].C);
    if J > I then Result := Result + '-' + IntToStr(D[J].C);
    I := J + 1;
  end;
end;

function PlanActive: Integer;
var Id: String;
begin
  Id := GetSetting('plan', '');
  for Result := 0 to High(Plans) do
    if Plans[Result].Id = Id then Exit;
  Result := -1;
end;

function TodayNumber: Integer;
begin
  Result := Trunc(Date);
end;

function ReadList: TStringList;
begin
  Result := TStringList.Create;
  Result.CommaText := GetSetting('plan.done', '');
end;

procedure Touched;
begin
  PutSetting('plan.mod', IntToStr(Int64(DateTimeToUnix(Now, False)) * 1000));
end;

procedure PlanStart(I: Integer);
begin
  Touched;
  PutSetting('plan', Plans[I].Id);
  PutSetting('plan.start', IntToStr(TodayNumber));
  PutSetting('plan.done', '');
end;

procedure PlanStop;
begin
  Touched;
  PutSetting('plan', '');
  PutSetting('plan.done', '');
end;

function PlanStartDay: Integer;
begin
  Result := StrToIntDef(GetSetting('plan.start', ''), TodayNumber);
end;

procedure PlanSetStartDay(D: Integer);
begin
  Touched;
  PutSetting('plan.start', IntToStr(D));
end;

function DayRead(N: Integer): Boolean;
var L: TStringList;
begin
  L := ReadList;
  try Result := L.IndexOf(IntToStr(N)) >= 0; finally L.Free; end;
end;

procedure SetDayRead(N: Integer; Read: Boolean);
var L: TStringList; X: Integer;
begin
  L := ReadList;
  try
    X := L.IndexOf(IntToStr(N));
    if Read and (X < 0) then L.Add(IntToStr(N))
    else if (not Read) and (X >= 0) then L.Delete(X);
    PutSetting('plan.done', L.CommaText);
    Touched;
  finally
    L.Free;
  end;
end;

function DaysRead: Integer;
var L: TStringList;
begin
  L := ReadList;
  try Result := L.Count; finally L.Free; end;
end;


const
  EpochDelta = 25569;       { days from 1899-12-30 to 1970-01-01 }

function PlanSyncLine: String;
begin
  Result := 'P' + #9 + GetSetting('plan', '') + #9 + IntToStr(PlanStartDay - EpochDelta) + #9 + GetSetting('plan.done', '') + #9 + GetSetting('plan.mod', '0');
end;

function PlanMergeSync(const Text: String): Boolean;
var
  L, F, Mine, Theirs: TStringList;
  i, K: Integer;
  RId, RDone: String;
  RStart: Integer;
  RMod, LMod: Int64;
begin
  Result := False;
  L := TStringList.Create;
  F := TStringList.Create;
  Mine := TStringList.Create;
  Theirs := TStringList.Create;
  try
    L.Text := Text;
    F.Delimiter := #9;
    F.StrictDelimiter := True;
    for i := 0 to L.Count - 1 do
      if Copy(L[i], 1, 2) = 'P' + #9 then
        begin
        F.DelimitedText := L[i];
        if F.Count < 5 then Continue;
        RId := F[1]; RStart := StrToIntDef(F[2], 0) + EpochDelta; RDone := F[3]; RMod := StrToInt64Def(F[4], 0);
        LMod := StrToInt64Def(GetSetting('plan.mod', '0'), 0);
        if (RId = GetSetting('plan', '')) and (RId <> '') and (RStart = PlanStartDay) then
          begin
          { the same plan: the days read on either device count }
          Mine.CommaText := GetSetting('plan.done', '');
          Theirs.CommaText := RDone;
          for K := 0 to Theirs.Count - 1 do
            if Mine.IndexOf(Theirs[K]) < 0 then begin Mine.Add(Theirs[K]); Result := True; end;
          if Result then PutSetting('plan.done', Mine.CommaText);
          if RMod > LMod then PutSetting('plan.mod', IntToStr(RMod));
          end
        else if RMod > LMod then
          begin
          { another plan, or none: the newer choice wins }
          PutSetting('plan', RId);
          PutSetting('plan.start', IntToStr(RStart));
          PutSetting('plan.done', RDone);
          PutSetting('plan.mod', IntToStr(RMod));
          Result := True;
          end;
        end;
  finally
    L.Free; F.Free; Mine.Free; Theirs.Free;
  end;
end;

end.
