unit mkbibxref;
{$mode objfpc}{$H+}
{ mkbibxref - the cross references of a verse from a commentary of the Treasury of Scripture Knowledge kind (the Sword module TSK, public
  domain: about 500 000 references and parallel passages).  For each verse the Treasury gives a few words of the verse and, under each, the
  places that say something about them:

      <br />beginning.<br /><scripRef>Pr 8:22-24; 16:4; Mr 13:19; Joh 1:1-3; Heb 1:10; 1Jo 1:1</scripRef>
      <br />gave.<br /><scripRef>1:14,18; Ge 22:12; Mr 12:6; Ro 5:10; 8:32</scripRef>

  The books are written as the Treasury writes them (Ge, Ex, Mt, Mr, Lu, Joh, 1Co, Re ...); a list that begins with a chapter or a verse
  (1:14,18  or  15) is in the book (and chapter) of the verse it belongs to.  ParseXrefEntry turns such an entry into groups of places
  with the OSIS ids of the books, so they can be opened in any Bible. }

interface

uses
  Classes, SysUtils, MKBibAbs;

type
  TXRef = record
    Osis: String;                  { Gen, 1John ... }
    Chapter, V1, V2: Integer;      { V2 >= V1; V2 = 999: the whole chapter }
  end;
  TXRefs = array of TXRef;
  TXGroup = record
    Phrase: String;                { the words of the verse the places are about ('beginning'); '' when the entry has no words }
    Refs: TXRefs;
  end;
  TXGroups = array of TXGroup;

{ the OSIS id of a book as the Treasury abbreviates it (Joh, 1Co, Jud, Jude), '' when it is not one }
function TskBookOsis(const Abbr: String): String;
{ the groups of the entry Raw (the stored text of the commentary for the verse Osis Chapter:Verse) }
procedure ParseXrefEntry(const Raw, Osis: String; Chapter: Integer; out Groups: TXGroups);
{ the groups of a verse of the commentary Com (the Treasury); False when it has no entry for the verse }
function XrefsOfVerse(Com: AbsBibPtr; const Osis: String; Chapter, Verse: Integer; out Groups: TXGroups): Boolean;
{ how many places the groups have }
function XrefCount(const Groups: TXGroups): Integer;

implementation

const
  { the Treasury's abbreviation, the OSIS id }
  Books: array[0..65, 0..1] of String = (
    ('Ge', 'Gen'), ('Ex', 'Exod'), ('Le', 'Lev'), ('Nu', 'Num'), ('De', 'Deut'), ('Jos', 'Josh'), ('Jud', 'Judg'), ('Ru', 'Ruth'),
    ('1Sa', '1Sam'), ('2Sa', '2Sam'), ('1Ki', '1Kgs'), ('2Ki', '2Kgs'), ('1Ch', '1Chr'), ('2Ch', '2Chr'), ('Ezr', 'Ezra'), ('Ne', 'Neh'),
    ('Es', 'Esth'), ('Job', 'Job'), ('Ps', 'Ps'), ('Pr', 'Prov'), ('Ec', 'Eccl'), ('So', 'Song'), ('Isa', 'Isa'), ('Jer', 'Jer'),
    ('La', 'Lam'), ('Eze', 'Ezek'), ('Da', 'Dan'), ('Ho', 'Hos'), ('Joe', 'Joel'), ('Am', 'Amos'), ('Ob', 'Obad'), ('Jon', 'Jonah'),
    ('Mic', 'Mic'), ('Na', 'Nah'), ('Hab', 'Hab'), ('Zep', 'Zeph'), ('Hag', 'Hag'), ('Zec', 'Zech'), ('Mal', 'Mal'),
    ('Mt', 'Matt'), ('Mr', 'Mark'), ('Lu', 'Luke'), ('Joh', 'John'), ('Ac', 'Acts'), ('Ro', 'Rom'), ('1Co', '1Cor'), ('2Co', '2Cor'),
    ('Ga', 'Gal'), ('Eph', 'Eph'), ('Php', 'Phil'), ('Col', 'Col'), ('1Th', '1Thess'), ('2Th', '2Thess'), ('1Ti', '1Tim'), ('2Ti', '2Tim'),
    ('Tit', 'Titus'), ('Phm', 'Phlm'), ('Heb', 'Heb'), ('Jas', 'Jas'), ('1Pe', '1Pet'), ('2Pe', '2Pet'), ('1Jo', '1John'), ('2Jo', '2John'),
    ('3Jo', '3John'), ('Jude', 'Jude'), ('Re', 'Rev'));
  { the books of one chapter: "Jude 14" is the verse 14 }
  OneChapter = ' Obad Phlm 2John 3John Jude ';

function TskBookOsis(const Abbr: String): String;
var i: Integer;
begin
  for i := 0 to High(Books) do
    if SameText(Books[i, 0], Abbr) then Exit(Books[i, 1]);
  Result := '';
end;

function IsDigit(C: Char): Boolean;
begin
  Result := C in ['0'..'9'];
end;

{ the numbers of S up to a non-digit; P moves past them, 0 when there are none }
function TakeInt(const S: String; var P: Integer): Integer;
var Start: Integer;
begin
  Start := P;
  while (P <= Length(S)) and IsDigit(S[P]) do Inc(P);
  Result := StrToIntDef(Copy(S, Start, P - Start), 0);
end;

procedure AddRef(var Refs: TXRefs; const Osis: String; Chapter, V1, V2: Integer);
begin
  if (Osis = '') or (Chapter < 1) or (V1 < 1) then Exit;
  if V2 < V1 then V2 := V1;
  SetLength(Refs, Length(Refs) + 1);
  Refs[High(Refs)].Osis := Osis;
  Refs[High(Refs)].Chapter := Chapter;
  Refs[High(Refs)].V1 := V1;
  Refs[High(Refs)].V2 := V2;
end;

{ the places of one <scripRef> list: items separated by ; each a book and chapter and verses (Ps 89:11,12), a chapter and verses (96:5)
  or verses (15), in the book and chapter that came before }
procedure ParseRefList(const List: String; var Osis: String; var Chapter: Integer; var Refs: TXRefs);
var
  Items: TStringList;
  k, P, N, V1, V2: Integer;
  It, Abbr, O: String;
  HaveBook: Boolean;
begin
  Items := TStringList.Create;
  try
    Items.Delimiter := ';';
    Items.StrictDelimiter := True;
    Items.DelimitedText := List;
    for k := 0 to Items.Count - 1 do
    begin
      It := Trim(Items[k]);
      if (It = '') or (It[1] = '*') then Continue;                    { *marg:, *title ... are notes about the text, not places }
      P := 1;
      HaveBook := False;
      { a book: a digit and letters (1Co), or letters (Ps), then a space and a number }
      Abbr := '';
      if (P <= Length(It)) and IsDigit(It[P]) and (P < Length(It)) and (It[P + 1] in ['A'..'Z', 'a'..'z']) then
      begin
        Abbr := It[P]; Inc(P);
        while (P <= Length(It)) and (It[P] in ['A'..'Z', 'a'..'z']) do begin Abbr := Abbr + It[P]; Inc(P); end;
        HaveBook := True;
      end
      else if (P <= Length(It)) and (It[P] in ['A'..'Z', 'a'..'z']) then
      begin
        while (P <= Length(It)) and (It[P] in ['A'..'Z', 'a'..'z']) do begin Abbr := Abbr + It[P]; Inc(P); end;
        HaveBook := True;
      end;
      if HaveBook then
      begin
        O := TskBookOsis(Abbr);
        if O = '' then Continue;
        Osis := O;
        while (P <= Length(It)) and (It[P] = ' ') do Inc(P);
        Chapter := 0;
      end;
      { chapter:verses, or verses, or (after a book) a chapter }
      N := TakeInt(It, P);
      if N = 0 then Continue;
      if (P <= Length(It)) and (It[P] = ':') then
      begin
        Chapter := N;
        Inc(P);
        N := TakeInt(It, P);
      end
      else if HaveBook and (Pos(' ' + Osis + ' ', OneChapter) = 0) then
      begin
        { a whole chapter: Ps 23 }
        Chapter := N;
        AddRef(Refs, Osis, Chapter, 1, 999);
        Continue;
      end
      else if HaveBook then Chapter := 1;
      { the verses: 8,9  22-24  12,14-16 }
      while N > 0 do
      begin
        V1 := N; V2 := N;
        if (P <= Length(It)) and (It[P] = '-') then
        begin
          Inc(P);
          V2 := TakeInt(It, P);
          if (P <= Length(It)) and (It[P] = ':') then begin V2 := V1; while (P <= Length(It)) and (It[P] <> ',') do Inc(P); end;   { 1:1-2:3 : the first verse }
        end;
        AddRef(Refs, Osis, Chapter, V1, V2);
        if (P <= Length(It)) and (It[P] = ',') then
        begin
          Inc(P);
          while (P <= Length(It)) and (It[P] = ' ') do Inc(P);
          if (P <= Length(It)) and (It[P] in ['A'..'Z', 'a'..'z']) or ((P < Length(It)) and IsDigit(It[P]) and (It[P + 1] in ['A'..'Z', 'a'..'z'])) then
          begin
            { a comma between two places (39:2, Jer 25:22): the rest is a list of its own }
            ParseRefList(Copy(It, P, MaxInt), Osis, Chapter, Refs);
            N := 0;
          end
          else N := TakeInt(It, P);
        end
        else N := 0;
      end;
    end;
  finally
    Items.Free;
  end;
end;

{ the text of S without the tags (<...>) }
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

procedure ParseXrefEntry(const Raw, Osis: String; Chapter: Integer; out Groups: TXGroups);
var
  Lines: TStringList;
  i, P, Q: Integer;
  L, Before, Phrase, Inner: String;
  CurOsis: String;
  CurCh: Integer;
  G: Integer;

  procedure NewGroup(const Phr: String);
  begin
    SetLength(Groups, Length(Groups) + 1);
    Groups[High(Groups)].Phrase := Phr;
    SetLength(Groups[High(Groups)].Refs, 0);
    G := High(Groups);
  end;

begin
  SetLength(Groups, 0);
  G := -1;
  CurOsis := Osis; CurCh := Chapter;
  Lines := TStringList.Create;
  try
    Lines.Text := StringReplace(StringReplace(StringReplace(Raw, '<br />', #10, [rfReplaceAll]), '<br/>', #10, [rfReplaceAll]), '<br>', #10, [rfReplaceAll]);
    for i := 0 to Lines.Count - 1 do
    begin
      L := Lines[i];
      { the outline of a chapter, with the places in the attribute passage="": not what the verse's words point to }
      if Pos('<scripRef passage=', L) > 0 then Continue;
      P := Pos('<scripRef>', L);
      if P = 0 then
      begin
        Phrase := Trim(StripTags(L));
        if Phrase = '' then Continue;
        if (Phrase[Length(Phrase)] in ['.', ':']) then Delete(Phrase, Length(Phrase), 1);
        NewGroup(Trim(Phrase));
        Continue;
      end;
      Before := Trim(StripTags(Copy(L, 1, P - 1)));
      if Before <> '' then
      begin
        if Before[Length(Before)] in ['.', ':'] then Delete(Before, Length(Before), 1);
        NewGroup(Trim(Before));
      end
      else if G < 0 then NewGroup('');
      while P > 0 do
      begin
        Q := Pos('</scripRef>', L);
        if Q = 0 then Break;
        Inner := Copy(L, P + 10, Q - P - 10);
        CurOsis := Osis; CurCh := Chapter;                { a list that starts with a chapter or a verse is in the verse's own book }
        ParseRefList(StripTags(Inner), CurOsis, CurCh, Groups[G].Refs);
        L := Copy(L, Q + 11, MaxInt);
        P := Pos('<scripRef>', L);
      end;
    end;
  finally
    Lines.Free;
  end;
  { a group of words without any place is of no use }
  Q := 0;
  for i := 0 to High(Groups) do
    if Length(Groups[i].Refs) > 0 then begin Groups[Q] := Groups[i]; Inc(Q); end;
  SetLength(Groups, Q);
end;

function XrefsOfVerse(Com: AbsBibPtr; const Osis: String; Chapter, Verse: Integer; out Groups: TXGroups): Boolean;
var K, Bk: Integer; Raw: String;
begin
  SetLength(Groups, 0);
  Result := False;
  if Com = nil then Exit;
  Bk := 0;
  for K := 1 to Com^.GetBookCount do
    if SameText(Com^.GetBookOSIS(K), Osis) then begin Bk := K; Break; end;
  if (Bk = 0) or (Chapter > Com^.GetChapterCount(Bk)) or (Verse > Com^.GetVerseCount(Bk, Chapter)) then Exit;
  if not Com^.SetRef(Bk, Chapter, Verse) then Exit;
  Raw := Com^.GetRawVerse;
  if Raw = '' then Exit;
  ParseXrefEntry(Raw, Osis, Chapter, Groups);
  Result := Length(Groups) > 0;
end;

function XrefCount(const Groups: TXGroups): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to High(Groups) do Inc(Result, Length(Groups[i].Refs));
end;

end.
