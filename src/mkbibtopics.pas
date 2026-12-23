unit mkbibtopics;
{$mode objfpc}{$H+}
{ Topics: when what someone searches for is a subject (anxiety, forgiveness, "when I am afraid") and not words of a verse, the
  verses about it (data/topics.txt, references only) can be put first.  A topic has a name and other words people use for it. }

interface

type
  TTopicVerse = record
    B, C, V: Integer;
  end;
  TTopicVerses = array of TTopicVerse;

{ whether Query is a topic: its name and its verses (in the order of the list); False when it is not one, or is a phrase in
  quotes or a place or number.  Loose: also the topic that has most of the words (when no topic has all of them). }
function TopicMatch(const Query: String; Loose: Boolean; out Name: String; out Verses: TTopicVerses): Boolean;
function TopicCount: Integer;

implementation

uses SysUtils, Classes, mkbibforms;

const
{$I mkbibtopics.inc}
  BookIds: array[1..66] of String = ('Gen', 'Exod', 'Lev', 'Num', 'Deut', 'Josh', 'Judg', 'Ruth', '1Sam', '2Sam', '1Kgs', '2Kgs',
    '1Chr', '2Chr', 'Ezra', 'Neh', 'Esth', 'Job', 'Ps', 'Prov', 'Eccl', 'Song', 'Isa', 'Jer', 'Lam', 'Ezek', 'Dan', 'Hos', 'Joel',
    'Amos', 'Obad', 'Jonah', 'Mic', 'Nah', 'Hab', 'Zeph', 'Hag', 'Zech', 'Mal', 'Matt', 'Mark', 'Luke', 'John', 'Acts', 'Rom',
    '1Cor', '2Cor', 'Gal', 'Eph', 'Phil', 'Col', '1Thess', '2Thess', '1Tim', '2Tim', 'Titus', 'Phlm', 'Heb', 'Jas', '1Pet', '2Pet',
    '1John', '2John', '3John', 'Jude', 'Rev');
  { words that only wrap a question: "when I am afraid", "what does the Bible say about anxiety" }
  StopWords = ' when i im i''m ive i''ve am is are was how to do does did what say says said bible biblical verse verses scripture ' +
    'scriptures about on in for of the a an my me and with why can should find show regarding concerning feel feeling feels feel ' +
    'being be need needs help helps you your we our us it its that this there any some tell give want looking look search ' +
    'passage passages quote quotes ';

type
  TTopic = record
    Name: String;
    Phrases: TStringList;          { the name and the other words, each a phrase, in lower case }
    Words: TStringList;            { every word of those phrases }
    Verses: TTopicVerses;
  end;

var
  Topics: array of TTopic;
  Loaded: Boolean = False;

function BookNumber(const Id: String): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 1 to 66 do if SameText(BookIds[i], Id) then Exit(i);
end;

procedure Split(const S: String; Sep: Char; L: TStringList);
var P: Integer; T: String;
begin
  T := S;
  while T <> '' do
  begin
    P := Pos(Sep, T);
    if P = 0 then begin L.Add(Trim(T)); T := ''; end
    else begin L.Add(Trim(Copy(T, 1, P - 1))); Delete(T, 1, P); end;
  end;
end;

procedure Load;
var
  Lines, Parts, Al, Rf, Wd: TStringList;
  i, j, k, N, B, C, V1, V2, P, Q: Integer;
  Tok, A: String;
  TV: TTopicVerse;
begin
  Loaded := True;
  Lines := TStringList.Create; Parts := TStringList.Create; Al := TStringList.Create; Rf := TStringList.Create; Wd := TStringList.Create;
  try
    Lines.Text := TopicText;
    for i := 0 to Lines.Count - 1 do
    begin
      if Trim(Lines[i]) = '' then Continue;
      Parts.Clear; Split(Lines[i], '|', Parts);
      if Parts.Count < 3 then Continue;
      N := Length(Topics);
      SetLength(Topics, N + 1);
      Topics[N].Name := Parts[0];
      Topics[N].Phrases := TStringList.Create;
      Topics[N].Words := TStringList.Create;
      Topics[N].Words.Sorted := True; Topics[N].Words.Duplicates := dupIgnore;
      Topics[N].Phrases.Add(LowerCase(Parts[0]));
      Al.Clear; Split(Parts[1], ',', Al);
      for j := 0 to Al.Count - 1 do if Al[j] <> '' then Topics[N].Phrases.Add(Al[j]);
      for j := 0 to Topics[N].Phrases.Count - 1 do
      begin
        Wd.Clear; Split(StringReplace(Topics[N].Phrases[j], '''', '', [rfReplaceAll]), ' ', Wd);
        for k := 0 to Wd.Count - 1 do if Wd[k] <> '' then Topics[N].Words.Add(Wd[k]);
      end;
      SetLength(Topics[N].Verses, 0);
      Rf.Clear; Split(Parts[2], ' ', Rf);
      for j := 0 to Rf.Count - 1 do
      begin
        Tok := Rf[j];
        if Tok = '' then Continue;
        P := Pos('.', Tok); A := Copy(Tok, 1, P - 1); Delete(Tok, 1, P);
        B := BookNumber(A);
        P := Pos('.', Tok); C := StrToIntDef(Copy(Tok, 1, P - 1), 0); Delete(Tok, 1, P);
        Q := Pos('-', Tok);
        if Q > 0 then begin V1 := StrToIntDef(Copy(Tok, 1, Q - 1), 0); V2 := StrToIntDef(Copy(Tok, Q + 1, 9), 0); end
        else begin V1 := StrToIntDef(Tok, 0); V2 := V1; end;
        if (B = 0) or (C = 0) or (V1 = 0) then Continue;
        for k := V1 to V2 do
        begin
          TV.B := B; TV.C := C; TV.V := k;
          SetLength(Topics[N].Verses, Length(Topics[N].Verses) + 1);
          Topics[N].Verses[High(Topics[N].Verses)] := TV;
        end;
      end;
    end;
  finally
    Lines.Free; Parts.Free; Al.Free; Rf.Free; Wd.Free;
  end;
end;

{ two words are the same word: equal, or one is a form of the other (afraid / afraids, loving / love) }
function SameWord(const A, B: String): Boolean;
var F: TWordForms; i: Integer;
begin
  if A = B then Exit(True);
  WordForms(A, F);
  for i := 0 to High(F) do if LowerCase(F[i]) = B then Exit(True);
  WordForms(B, F);
  for i := 0 to High(F) do if LowerCase(F[i]) = A then Exit(True);
  Result := False;
end;

function PhraseSame(const A, B: TStringList): Boolean;
var i: Integer;
begin
  Result := A.Count = B.Count;
  if Result then for i := 0 to A.Count - 1 do if not SameWord(A[i], B[i]) then Exit(False);
end;

function TopicMatch(const Query: String; Loose: Boolean; out Name: String; out Verses: TTopicVerses): Boolean;
var
  K, PW: TStringList;
  S, W: String;
  i, j, p, Cov, Best, BestCov: Integer;
  Exact, Hit: Boolean;
begin
  Result := False;
  Name := '';
  SetLength(Verses, 0);
  if (Pos('"', Query) > 0) or (Length(Query) > 80) then Exit;
  if not Loaded then Load;
  K := TStringList.Create; PW := TStringList.Create;
  try
    { the words of the query without the words that only wrap a question }
    S := '';
    for i := 1 to Length(Query) do
      if Query[i] in ['a'..'z', 'A'..'Z', ''''] then S := S + LowerCase(Query[i])
      else if Query[i] in ['0'..'9'] then Exit        { a place or a number: not a topic }
      else S := S + ' ';
    S := StringReplace(S + ' ', '''s ', ' ', [rfReplaceAll]);       { God's -> God }
    Split(S, ' ', PW);
    for i := 0 to PW.Count - 1 do
    begin
      W := StringReplace(PW[i], '''', '', [rfReplaceAll]);
      if (W = '') or (Pos(' ' + PW[i] + ' ', StopWords) > 0) or (Pos(' ' + W + ' ', StopWords) > 0) then Continue;
      K.Add(W);
    end;
    if K.Count = 0 then Exit;
    Best := -1; BestCov := 0; Exact := False;
    for i := 0 to High(Topics) do
    begin
      { the whole of what was asked is the name or another word of the topic }
      Hit := False;
      for j := 0 to Topics[i].Phrases.Count - 1 do
      begin
        PW.Clear; Split(StringReplace(Topics[i].Phrases[j], '''', '', [rfReplaceAll]), ' ', PW);
        if PhraseSame(K, PW) then begin Hit := True; Break; end;
      end;
      if Hit then
      begin
        if (not Exact) then begin Best := i; Exact := True; end;
        Break;
      end;
      { several words: every one of them is a word of the topic }
      if (not Exact) and ((K.Count > 1) or Loose) then
      begin
        Cov := 0;
        for p := 0 to K.Count - 1 do
          for j := 0 to Topics[i].Words.Count - 1 do
            if SameWord(K[p], Topics[i].Words[j]) then begin Inc(Cov); Break; end;
        if ((Cov = K.Count) or (Loose and (Cov > 0))) and (Cov > BestCov) then begin Best := i; BestCov := Cov; end;
      end;
    end;
    if Best >= 0 then
    begin
      Name := Topics[Best].Name;
      Verses := Topics[Best].Verses;
      Result := True;
    end;
  finally
    K.Free; PW.Free;
  end;
end;

function TopicCount: Integer;
begin
  if not Loaded then Load;
  Result := Length(Topics);
end;

end.
