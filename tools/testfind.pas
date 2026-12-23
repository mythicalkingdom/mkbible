program testfind;
{$mode objfpc}{$H+}
{ Tests of mkbibfind (the word search of the readers).  tools/test-find.sh builds and runs it. }
uses SysUtils, mkbibfind, mkbibfuzzy, mkbibforms, mkbibtopics;

var Fails: Integer = 0;

procedure Check(const Name: String; Ok: Boolean);
begin
  if Ok then WriteLn('ok    ', Name) else begin WriteLn('FAIL  ', Name); Inc(Fails); end;
end;

function Joined(const It: TFindItems): String;
var i: Integer;
begin
  Result := '';
  for i := 0 to High(It) do begin if i > 0 then Result := Result + '|'; Result := Result + It[i]; end;
end;

function Split(const T: String): String;
var It: TFindItems;
begin
  SplitFindTerm(T, It);
  Result := Joined(It);
end;

const
  V = 'The scribes and the Pharisees are seated in the chair of Moses.';

function Sug(Voc: TVocab; const T: String): String;
var Q: TSuggestions; i: Integer;
begin
  Voc.Suggest(T, Q);
  Result := '';
  for i := 0 to High(Q) do begin if i > 0 then Result := Result + '|'; Result := Result + Q[i]; end;
end;

var
  It: TFindItems;
  Sp: TFindSpans;
  Voc: TVocab;

function Has(const W, F: String): Boolean;
var A: TWordForms; i: Integer;
begin
  WordForms(W, A);
  Result := False;
  for i := 0 to High(A) do if A[i] = F then Result := True;
end;

function FormCount(const W: String): Integer;
var A: TWordForms;
begin
  WordForms(W, A);
  Result := Length(A);
end;

function Split2(const T: String): TFindItems;
begin
  SplitFindTerm(T, Result);
end;



function Topic(const Q: String; Loose: Boolean = False): String;
var N: String; V: TTopicVerses;
begin
  if TopicMatch(Q, Loose, N, V) then Result := N else Result := '';
end;


begin
  Check('one word stays as typed', Split('love') = 'love');
  Check('one word keeps its blanks', Split(' the ') = ' the ');
  Check('two words', Split('Pharisee Moses') = 'Pharisee|Moses');
  Check('extra blanks between words', Split('  Pharisee    Moses ') = 'Pharisee|Moses');
  Check('a quoted phrase is one item', Split('"in the beginning"') = 'in the beginning');
  Check('phrase and words', Split('"the Lord" God  loved') = 'the Lord|God|loved');
  Check('empty term', Split('') = '');
  Check('at most eight items', Split('a b c d e f g h i j') = 'a|b|c|d|e|f|g|h');

  SplitFindTerm('Pharisee Moses', It);
  Check('both words occur, inside words (Pharisees)', FindCount(V, It, False, False) = 2);
  Check('whole words: Pharisee is not Pharisees', FindCount(V, It, False, True) = 1);
  SplitFindTerm('pharisee Moses', It);
  Check('match case: Moses yes, pharisee no', FindCount(V, It, True, False) = 1);
  SplitFindTerm('moses pharisee', It);
  Check('any order, any case', FindCount(V, It, False, False) = 2);
  SplitFindTerm('Pharisee Zebulun', It);
  Check('only one of two words', FindCount(V, It, False, False) = 1);
  SplitFindTerm('"chair of" Moses', It);
  Check('phrase must match exactly', FindCount(V, It, False, False) = 2);
  SplitFindTerm('"of chair" Moses', It);
  Check('a phrase in the wrong order does not', FindCount(V, It, False, False) = 1);

  SplitFindTerm('Pharisee Moses', It);
  Check('marks: both words', FindMarks(V, It, False, False, Sp) and (Length(Sp) = 2));
  Check('marks: places', (Sp[0].P = 21) and (Sp[0].L = 9) and (Sp[1].P = 58) and (Sp[1].L = 5));
  SplitFindTerm('Moses''s Moses', It);
  Check('apostrophe word', FindCount('in Moses'' seat', It, False, False) = 1);
  SplitFindTerm('lov love', It);
  FindMarks('loved', It, False, False, Sp);
  Check('overlapping marks merge', (Length(Sp) = 1) and (Sp[0].P = 1) and (Sp[0].L = 5));

  SplitFindTerm('Pharisee Moses', It);
  SetFindQuery(It, False, False, False);
  Check('hook all: yes', FindHook(V));
  Check('hook all: no', not FindHook('Moses alone'));
  SetFindQuery(It, False, False, True);
  Check('hook any: yes', FindHook('Moses alone'));
  Check('hook any: none', not FindHook('nothing here'));
  Check('hook on a long verse (past 255 bytes)', FindHook(StringOfChar('x', 400) + ' Pharisees Moses'));

  { word starts: own finds own, owns, owner; not down }
  SplitFindTerm('own', It);
  Check('starts: own at the start of a word', FindCount('Do you own it', It, False, False, True) = 1);
  Check('starts: owner, owns', (FindCount('the owner', It, False, False, True) = 1) and (FindCount('he owns it', It, False, False, True) = 1));
  Check('starts: not inside a word (down, shown)', (FindCount('go down', It, False, False, True) = 0) and (FindCount('was shown', It, False, False, True) = 0));
  Check('starts: any case', FindCount('Own it', It, False, False, True) = 1);
  Check('starts: match case', (FindCount('Own it', It, True, False, True) = 0) and (FindCount('own it', It, True, False, True) = 1));
  Check('starts: whole words are stricter', (FindCount('the owner', It, False, True, True) = 0) and (FindCount('his own', It, False, True, True) = 1));
  Check('anywhere still finds down', FindCount('go down', It, False, False, False) = 1);
  FindMarks('the owner owns down', It, False, False, Sp, True);
  Check('starts: marks only the word starts', (Length(Sp) = 2) and (Sp[0].P = 5) and (Sp[0].L = 3) and (Sp[1].P = 11));
  SplitFindTerm('own thing', It);
  Check('starts: several words', (FindCount('he owns a thing', It, False, False, True) = 2) and (FindCount('he owns a something', It, False, False, True) = 1));
  SplitFindTerm('own', It);
  SetFindQuery(It, False, False, False, True);
  Check('starts: the hook', FindHook('an owner') and not FindHook('shut down'));

  { did you mean }
  Voc := TVocab.Create;
  VocabBegin(Voc);
  VocabHook('<w lemma="strong:H1">In</w> the days of Nebuchadnezzar king of Babylon &amp; Melchizedek king of Salem');
  VocabHook('And Philippians, Jeremiah and Isaac; Pharisees and Pharisee with Moses and Moses'' law, Nebuchadnezzar again');
  VocabHook('Jonah and John; Gideon and Rehoboam and Jehovah and Zebulun; Jerusalem');
  VocabBegin(nil);
  Check('vocabulary has words', Voc.Count > 20);
  Check('tags are not words', not Voc.Known('lemma') and not Voc.Known('strong'));
  Check('known inside a word', Voc.Known('Pharis') and Voc.Known('nebuchad'));
  Check('edit distance', (EditDistance('moses', 'moeses') = 1) and (EditDistance('abcd', 'abdc') = 1) and (EditDistance('a', 'abc') = 2));
  Check('sound: Melchizedek / Melchisedec', SoundKey('Melchizedek') = SoundKey('Melchisedec'));
  Check('sound: Isaac / Issac', SoundKey('Isaac') = SoundKey('Issac'));
  Check('sound: Phillipians / Philippians', SoundKey('Phillipians') = SoundKey('Philippians'));
  Check('sound: different words differ', SoundKey('Moses') <> SoundKey('Aaron'));
  Check('Nebuchadnezer', Sug(Voc, 'Nebuchadnezer') = 'Nebuchadnezzar');
  Check('Melchisedec', Sug(Voc, 'Melchisedec') = 'Melchizedek');
  Check('Phillipians', Sug(Voc, 'Phillipians') = 'Philippians');
  Check('Jeramiah', Sug(Voc, 'Jeramiah') = 'Jeremiah');
  Check('lower case stays lower case', Sug(Voc, 'jeramiah') = 'jeremiah');
  Check('Issac', Sug(Voc, 'Issac') = 'Isaac');
  Check('Gideon spelled Giddeon', Sug(Voc, 'Giddeon') = 'Gideon');
  Check('Rehoboam spelled Rehobam', Sug(Voc, 'Rehobam') = 'Rehoboam');
  Check('swapped letters', Sug(Voc, 'Moess') = 'Moses');
  Check('two words, one wrong', Sug(Voc, 'Pharisee Moeses') = 'Pharisee Moses');
  Check('a short word does not turn into an unrelated one', Sug(Voc, 'Moeses') = 'Moses');
  Check('known words give nothing', Sug(Voc, 'Pharisee Moses') = '');
  Check('a part of a word is known', Sug(Voc, 'Nebuchad') = '');
  Check('nothing close gives nothing', Sug(Voc, 'Xyzzyqk') = '');
  Check('short words are left alone', Sug(Voc, 'qz') = '');
  Voc.Free;


  { word forms }
  Check('forms: loving has love', Has('loving', 'love') and Has('loving', 'loves') and Has('loving', 'loved'));
  Check('forms: love has loving and the old loveth', Has('love', 'loving') and Has('love', 'loveth') and Has('love', 'lovest'));
  Check('forms: ran has run', Has('ran', 'run') and Has('ran', 'running'));
  Check('forms: running has run and ran', Has('running', 'run') and Has('running', 'ran'));
  Check('forms: wives has wife', Has('wives', 'wife'));
  Check('forms: children has child', Has('children', 'child'));
  Check('forms: cried has cry and cries', Has('cried', 'cry') and Has('cried', 'cries'));
  Check('forms: has has hath', Has('has', 'hath') and Has('hath', 'has'));
  Check('forms: stopped has stop and stopping', Has('stopped', 'stop') and Has('stopped', 'stopping'));
  Check('forms: forgave has forgive and forgiven', Has('forgave', 'forgive') and Has('forgave', 'forgiven'));
  Check('forms: died has die and dying', Has('died', 'die') and Has('died', 'dying'));
  Check('forms: the capitals follow the word', Has('Loving', 'Love') and Has('LOVING', 'LOVE'));
  Check('forms: a phrase or number has none', (FormCount('a b') = 1) and (FormCount('12') = 1) and (FormCount('go') = 1));
  Check('forms: serving has serve', Has('serving', 'serve'));
  Check('forms: no junk base for loving (lov)', not Has('loving', 'lov') and not Has('loving', 'lovs'));
  Check('find: loving finds a verse with love', FindCount('God so loved the world', Split2('loving'), False, False) = 1);
  Check('find: ran finds a verse with run', FindCount('they run and are not weary', Split2('ran'), False, False) = 1);
  Check('find: ran does not find "grand"', FindCount('a grand house', Split2('ran'), False, False) = 1);
  Check('find: whole words are exactly the word', FindCount('God so loved the world', Split2('loving'), False, True) = 0);
  Check('find: the short form run is a whole word only', FindCount('a prune tree', Split2('ran'), False, False) = 0);
  Check('find: has finds hath', FindCount('he hath spoken', Split2('has'), False, False) = 1);

  { topics }
  Check('topic: anxiety', Topic('anxiety') = 'Anxiety');
  Check('topic: a word people use (worried)', Topic('worried') = 'Anxiety');
  Check('topic: a question (when I am afraid)', Topic('when I am afraid') = 'Fear');
  Check('topic: what does the Bible say about money', Topic('what does the Bible say about money') = 'Money');
  Check('topic: God''s love', Topic('God''s love') = 'God''s love');
  Check('topic: love is Love', Topic('love') = 'Love');
  Check('topic: a form of the word (forgiving)', Topic('forgiving') = 'Forgiveness');
  Check('topic: words of one topic (marriage husband wife)', Topic('husband and wife') = 'Marriage');
  Check('topic: quotes are a phrase, not a subject', Topic('"anxiety"') = '');
  Check('topic: a place or number is not a subject', (Topic('John 3:16') = '') and (Topic('G26') = ''));
  Check('topic: ordinary words are not', (Topic('Pharisee') = '') and (Topic('Moses') = '') and (Topic('chariot') = ''));
  Check('topic: two subjects need loose', (Topic('forgive my husband') = '') and (Topic('forgive my husband', True) = 'Forgiveness'));
  Check('topic: the topics are there', TopicCount >= 80);

  WriteLn(Fails, ' failed');
  if Fails > 0 then Halt(1);
end.
