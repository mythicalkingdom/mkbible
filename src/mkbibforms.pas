unit mkbibforms;
{$mode objfpc}{$H+}
{ The other forms of a word, so that a search for "loving" finds "love", "ran" finds "run", "wives" finds "wife" and a modern "has"
  or "loves" finds the King James "hath" and "loveth".  Not a dictionary: a few rules for regular words (loves, loved, loving,
  cries, stopped) and a table of the irregular words the Bible uses most.  A search matches the word as typed as it always did
  (inside words); these forms come on top of it. }

interface

type
  TWordForms = array of String;

{ Word and its forms (Word itself first), in the capitals of Word; just [Word] when it is not a plain word of three letters
  or more, or has no other form }
procedure WordForms(const Word: String; out Forms: TWordForms);

implementation

uses SysUtils, Classes;

const
  { the irregular words and their relatives, one group a line (all the forms are listed) }
  Groups: array[0..95] of String = (
    'go goes went gone going goeth goest wentest',
    'come comes came coming cometh comest',
    'see sees saw seen seeing seeth seest',
    'say says said saying saith sayest',
    'speak speaks spoke spake spoken speaking speaketh speakest',
    'know knows knew known knowing knoweth knowest',
    'give gives gave given giving giveth givest',
    'take takes took taken taking taketh takest',
    'make makes made making maketh makest',
    'find finds found finding findeth findest',
    'get gets got gotten getting',
    'eat eats ate eaten eating eateth eatest',
    'drink drinks drank drunk drunken drinking drinketh',
    'write writes wrote written writing writeth',
    'rise rises rose risen rising riseth',
    'fall falls fell fallen falling falleth',
    'bear bears bore born borne bearing beareth',
    'begin begins began begun beginning beginneth',
    'bring brings brought bringing bringeth',
    'build builds built building buildeth',
    'buy buys bought buying',
    'catch catches caught catching',
    'choose chooses chose chosen choosing',
    'die dies died dying dieth',
    'fight fights fought fighting',
    'flee flees fled fleeing',
    'forgive forgives forgave forgiven forgiving forgiveth',
    'forget forgets forgot forgotten forgetting',
    'hear hears heard hearing heareth',
    'hold holds held holding holdeth',
    'keep keeps kept keeping keepeth',
    'lead leads led leading leadeth',
    'leave leaves left leaving leaveth',
    'lose loses lost losing',
    'meet meets met meeting',
    'pay pays paid paying',
    'run runs ran running runneth',
    'sell sells sold selling',
    'send sends sent sending',
    'shine shines shone shining shineth',
    'sit sits sat sitting sitteth',
    'sleep sleeps slept sleeping sleepeth',
    'stand stands stood standing standeth',
    'steal steals stole stolen stealing',
    'swear swears swore sworn swearing',
    'teach teaches taught teaching teacheth',
    'tear tears tore torn tearing',
    'tell tells told telling',
    'think thinks thought thinking thinketh',
    'throw throws threw thrown throwing',
    'wake wakes woke woken waking',
    'wear wears wore worn wearing',
    'weep weeps wept weeping',
    'win wins won winning',
    'have has had having hath hast',
    'seek seeks sought seeking seeketh',
    'smite smites smote smitten smiting smiteth',
    'slay slays slew slain slaying',
    'sing sings sang sung singing singeth',
    'ride rides rode ridden riding rideth',
    'drive drives drove driven driving',
    'hide hides hid hidden hiding hideth',
    'bite bites bit bitten biting',
    'grow grows grew grown growing groweth',
    'draw draws drew drawn drawing draweth',
    'fly flies flew flown flying',
    'lay lays laid laying layeth',
    'bind binds bound binding bindeth',
    'blow blows blew blown blowing',
    'break breaks broke broken breaking breaketh',
    'burn burns burnt burned burning burneth',
    'deal deals dealt dealing dealeth',
    'dig digs dug digging',
    'dwell dwells dwelt dwelled dwelling dwelleth',
    'feed feeds fed feeding feedeth',
    'feel feels felt feeling feeleth',
    'hang hangs hung hanged hanging hangeth',
    'lend lends lent lending',
    'let lets letting',
    'mean means meant meaning',
    'rend rends rent rending',
    'reap reaps reaped reaping reapeth',
    'sow sows sowed sown sowing soweth',
    'spend spends spent spending',
    'spread spreads spreading spreadeth',
    'strike strikes struck stricken striking',
    'strive strives strove striven striving striveth',
    'swim swims swam swum swimming',
    'sweep sweeps swept sweeping',
    'child children',
    'man men',
    'woman women',
    'wife wives',
    'life lives',
    'foot feet',
    'tooth teeth');
  { and these: a word with only these forms, one group per line too (kept apart for the nouns that differ from the verbs) }
  Nouns: array[0..9] of String = (
    'brother brothers brethren',
    'ox oxen',
    'leaf leaves',
    'knife knives',
    'calf calves',
    'sheep',
    'goose geese',
    'mouse mice',
    'thief thieves',
    'wolf wolves');

function IsVowel(C: Char): Boolean;
begin
  Result := C in ['a', 'e', 'i', 'o', 'u'];
end;

function IsLetters(const S: String): Boolean;
var i: Integer;
begin
  Result := S <> '';
  for i := 1 to Length(S) do if not (S[i] in ['a'..'z']) then Exit(False);
end;

function EndsWith(const S, Suf: String): Boolean;
begin
  Result := (Length(S) >= Length(Suf)) and (Copy(S, Length(S) - Length(Suf) + 1, Length(Suf)) = Suf);
end;

procedure GroupWords(const G: String; Into: TStringList);
var P: Integer; S: String;
begin
  S := G + ' ';
  while S <> '' do
  begin
    P := Pos(' ', S);
    if P > 1 then Into.Add(Copy(S, 1, P - 1));
    Delete(S, 1, P);
  end;
end;

{ add what the table has for a word }
procedure AddGroup(const W: String; Dest: TStringList);
var i: Integer; L: TStringList;
begin
  L := TStringList.Create;
  try
    for i := 0 to High(Groups) do
    begin
      L.Clear;
      GroupWords(Groups[i], L);
      if L.IndexOf(W) >= 0 then Dest.AddStrings(L);
    end;
    for i := 0 to High(Nouns) do
    begin
      L.Clear;
      GroupWords(Nouns[i], L);
      if L.IndexOf(W) >= 0 then Dest.AddStrings(L);
    end;
  finally
    L.Free;
  end;
end;

{ the regular forms of a base word }
procedure RegularForms(const B: String; Dest: TStringList);
var Last, Pre: Char; Stem: String;
begin
  if Length(B) < 3 then Exit;
  Last := B[Length(B)];
  Pre := B[Length(B) - 1];
  Dest.Add(B);
  if (Last = 'y') and not IsVowel(Pre) then
  begin
    Stem := Copy(B, 1, Length(B) - 1);
    Dest.Add(Stem + 'ies'); Dest.Add(Stem + 'ied'); Dest.Add(B + 'ing'); Dest.Add(Stem + 'ieth'); Dest.Add(Stem + 'iest');
  end
  else if Last = 'e' then
  begin
    Stem := Copy(B, 1, Length(B) - 1);
    Dest.Add(B + 's'); Dest.Add(B + 'd'); Dest.Add(Stem + 'ing'); Dest.Add(B + 'th'); Dest.Add(B + 'st');
  end
  else
  begin
    if (Last in ['s', 'x', 'z', 'o']) or EndsWith(B, 'ch') or EndsWith(B, 'sh') then Dest.Add(B + 'es') else Dest.Add(B + 's');
    Dest.Add(B + 'ed'); Dest.Add(B + 'ing'); Dest.Add(B + 'eth'); Dest.Add(B + 'est');
    { a short word that ends in vowel + consonant doubles it: stop, stopped, stopping }
    if (Length(B) <= 5) and not IsVowel(Last) and not (Last in ['w', 'x', 'y']) and IsVowel(Pre) and
       ((Length(B) < 3) or not IsVowel(B[Length(B) - 2])) then
    begin
      Dest.Add(B + Last + 'ed'); Dest.Add(B + Last + 'ing');
    end;
  end;
end;

procedure WordForms(const Word: String; out Forms: TWordForms);
var
  W: String;
  Bases, All: TStringList;
  i, j: Integer;
  Cap, Up: Boolean;

  procedure Base(const B: String; MinLen: Integer);
  begin
    if (Length(B) >= MinLen) and (Bases.IndexOf(B) < 0) then Bases.Add(B);
  end;

  { drop a doubled last consonant: running -> run }
  function Undouble(const S: String): String;
  begin
    Result := S;
    if (Length(S) >= 3) and (S[Length(S)] = S[Length(S) - 1]) and not IsVowel(S[Length(S)]) and not (S[Length(S)] in ['l', 's', 'f', 'z']) then
      Result := Copy(S, 1, Length(S) - 1);
  end;

var S: String;
begin
  SetLength(Forms, 1);
  Forms[0] := Word;
  if (Length(Word) < 3) or (Length(Word) > 20) then Exit;
  W := LowerCase(Word);
  if not IsLetters(W) then Exit;
  Cap := (Word[1] in ['A'..'Z']) and (Word = Word[1] + LowerCase(Copy(Word, 2, Length(Word))));
  Up := (Word = UpperCase(Word)) and (Length(Word) > 1);
  Bases := TStringList.Create;
  All := TStringList.Create;
  try
    All.CaseSensitive := True;
    Bases.Add(W);
    { from the forms back to the word: loving, loved, cried, running, loveth, wives, boxes (not the s of a name: Jesus, Judas) }
    begin
    if (Length(W) >= 6) and EndsWith(W, 'ing') then
    begin
      S := Copy(W, 1, Length(W) - 3);
      Base(S, 4); Base(S + 'e', 4); if Undouble(S) <> S then Base(Undouble(S), 3);
      if EndsWith(W, 'ying') then Base(Copy(W, 1, Length(W) - 3), 3);
    end;
    if (Length(W) >= 5) and EndsWith(W, 'ed') then
    begin
      S := Copy(W, 1, Length(W) - 2);
      Base(S, 4); Base(S + 'e', 4); if Undouble(S) <> S then Base(Undouble(S), 3);
      if EndsWith(S, 'i') then Base(Copy(S, 1, Length(S) - 1) + 'y', 3);
    end;
    if (Length(W) >= 6) and EndsWith(W, 'eth') then
    begin
      S := Copy(W, 1, Length(W) - 3);
      Base(S, 4); Base(S + 'e', 4);
    end;
    if (Length(W) >= 5) and EndsWith(W, 'ies') then Base(Copy(W, 1, Length(W) - 3) + 'y', 3);
    if (Length(W) >= 5) and EndsWith(W, 'es') then begin Base(Copy(W, 1, Length(W) - 2), 4); Base(Copy(W, 1, Length(W) - 1), 4); end;
    if (Length(W) >= 4) and EndsWith(W, 's') and not EndsWith(W, 'ss') and not EndsWith(W, 'us') and not EndsWith(W, 'is') and not EndsWith(W, 'as') then
      Base(Copy(W, 1, Length(W) - 1), 3);
    end;
    for i := 0 to Bases.Count - 1 do
    begin
      RegularForms(Bases[i], All);
      AddGroup(Bases[i], All);
    end;
    { the word as typed first, then the others once, in the capitals of the word }
    for i := 0 to All.Count - 1 do
    begin
      S := All[i];
      if S = W then Continue;
      if Up then S := UpperCase(S)
      else if Cap then S := UpCase(S[1]) + Copy(S, 2, Length(S));
      j := Length(Forms);
      if j >= 30 then Break;
      SetLength(Forms, j + 1);
      Forms[j] := S;
    end;
    { drop doubles }
    for i := High(Forms) downto 1 do
      for j := 0 to i - 1 do
        if Forms[i] = Forms[j] then begin Forms[i] := ''; Break; end;
    j := 0;
    for i := 0 to High(Forms) do if Forms[i] <> '' then begin Forms[j] := Forms[i]; Inc(j); end;
    SetLength(Forms, j);
  finally
    Bases.Free;
    All.Free;
  end;
end;

end.
