program testfind;
{$mode objfpc}{$H+}
{ Tests of mkbibfind (the word search of the readers).  tools/test-find.sh builds and runs it. }
uses SysUtils, mkbibfind, mkbibfuzzy, mkbibforms, mkbibtopics;

var Fails: Integer = 0;
    A: TFindItems;
    Rest: String;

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



function Occ(const S, Phrase: String; CaseSens, Whole: Boolean): Boolean;
var It: TFindItems;
begin
  SetLength(It, 1);
  It[0] := Phrase;
  Result := FindCount(S, It, CaseSens, Whole) = 1;
end;



function NearCount(const S, Term: String): Integer;
var It: TFindItems;
begin
  SplitFindTerm(Term, It);
  Result := FindCount(S, It, False, False);
  NearDist := 0;
end;



function OccQ(const S, Term: String; CaseSens, Whole: Boolean): Boolean;
var It: TFindItems;
begin
  SplitFindTerm(Term, It);
  Result := FindCount(S, It, CaseSens, Whole) = Length(It);
end;


begin
  Check('one word stays as typed', Split('love') = 'love');
  Check('one word keeps its blanks', Split(' the ') = ' the ');
  Check('two words', Split('Pharisee Moses') = 'Pharisee|Moses');
  Check('extra blanks between words', Split('  Pharisee    Moses ') = 'Pharisee|Moses');
  Check('a quoted phrase is one item (marked exact)', Split('"in the beginning"') = ExactMark + 'in the beginning');
  Check('phrase and words', Split('"the Lord" God  loved') = ExactMark + 'the Lord|God|loved');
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
  FindInside := True;
  Check('inside: finds down in "go down"', FindCount('go down', It, False, False, False) = 1);
  FindInside := False;
  Check('default: a whole word, not inside down', FindCount('go down', It, False, False, False) = 0);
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
  Check('find: ran does not find "grand" (the default is whole words)', FindCount('a grand house', Split2('ran'), False, False) = 0);
  FindInside := True;
  Check('find: ran finds "grand" when inside words are asked for', FindCount('a grand house', Split2('ran'), False, False) = 1);
  FindInside := False;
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

  { a phrase matched loosely }
  FuzzyPhrases := False;
  Check('fuzzy off: a phrase must match exactly', not Occ('created the heavens and the earth', 'created heaven and earth', False, False));
  FuzzyPhrases := True;
  Check('fuzzy: words in order with other words between', Occ('In the beginning God created the heaven and the earth.', 'created heavens and earth', False, False));
  Check('fuzzy: another form of a word', Occ('Who created the heavens', 'created heaven', False, False));
  Check('fuzzy: a letter wrong', Occ('The LORD is my shepherd; I shall not want.', 'the lord is my sheperd', False, False));
  Check('fuzzy: a word missing (3 of 4)', Occ('Love your enemies, bless them that curse you, and pray', 'love your enemies sincerely pray', False, False));
  Check('fuzzy: the wrong order is not it', not Occ('The earth and the heaven were created', 'created heaven and earth', False, False));
  Check('fuzzy: too far apart is not it', not Occ('God created man. Then there were many days and years and long ages before the earth was filled and the heaven', 'created heaven earth', False, False));
  Check('fuzzy: one word that matters is left to the plain search', not Occ('Mercy and truth', 'the mercy', False, False));
  FuzzyPhrases := False;

  { NEAR }
  Check('near: close together, any order', NearCount('Thou shalt love thy neighbour as thyself', 'love NEAR neighbour') = 2);
  Check('near: the other order', NearCount('Thy neighbour you shall love', 'love NEAR neighbour') = 2);
  Check('near: too far apart', NearCount('Love is patient and kind and does not envy or boast or ever stop being near its neighbour', 'love NEAR neighbour') = 0);
  Check('near: a distance', (NearCount('love thy good neighbour', 'love NEAR/1 neighbour') = 0) and (NearCount('love thy good neighbour', 'love NEAR/3 neighbour') = 2));
  Check('near: a phrase and a word', NearCount('The LORD is my shepherd; I shall not want', '"the lord" NEAR shepherd') = 2);
  Check('near: three words', (NearCount('God so loved the world', 'God NEAR/2 loved NEAR/2 world') = 3) and (NearCount('God so loved the big wide world', 'God NEAR/2 loved NEAR/2 world') = 0));
  Check('near: lower case near is a word', NearCount('He was near the city', 'near city') = 2);
  Check('near: NEAR at an end is a word', NearDist = 0);

  { in quotes: exactly this (like Google) }
  FuzzyPhrases := False;
  Check('quoted word: only the word', OccQ('Greater love hath no man', '"love"', False, False) and not OccQ('He loved them', '"love"', False, False) and not OccQ('the beloved', '"love"', False, False));
  Check('unquoted word: other forms, not parts of words', OccQ('He loved them', 'love', False, False) and not OccQ('the beloved', 'love', False, False));
  FindInside := True;
  Check('unquoted word, inside words asked for: other forms and parts of words', OccQ('He loved them', 'love', False, False) and OccQ('the beloved', 'love', False, False));
  FindInside := False;
  { the default is as web search: the whole word and its forms }
  Check('web: ant finds ant and ants', OccQ('the ant is wise', 'ant', False, False) and OccQ('go to the ants', 'ant', False, False));
  Check('web: ant does not find plant, pleasant, servant', not OccQ('a plant', 'ant', False, False) and not OccQ('pleasant to the eyes', 'ant', False, False) and not OccQ('the servant', 'ant', False, False));
  Check('web: love finds loves, loved, loving, loveth', OccQ('he loves', 'love', False, False) and OccQ('he loved', 'love', False, False) and OccQ('loving kindness', 'love', False, False) and OccQ('he that loveth', 'love', False, False));
  Check('web: love does not find beloved', not OccQ('my beloved', 'love', False, False));
  Check('web: run finds running and ran, not drunken', OccQ('he was running', 'run', False, False) and OccQ('he ran', 'run', False, False) and not OccQ('drunken men', 'run', False, False));
  Check('web: exact means only the word typed', OccQ('he loved', 'love', False, True) = False and OccQ('he love it', 'love', False, True));
  FindInside := False;
  Check('quoted word: case does not matter', OccQ('LOVE never fails', '"love"', False, False) and not OccQ('LOVE never fails', '"love"', True, False));
  Check('quoted phrase: whole words', OccQ('Thus saith the LORD, is love', '"is love"', False, False) and not OccQ('this love', '"is love"', False, False));
  Check('quoted phrase with a comma at its end', OccQ('Whoever loves, and trusts', '"loves,"', False, False));
  Check('quoted word with another word', NearCount('love thy neighbour', '"love" NEAR neighbour') = 2);

  { exclusions and wildcards }
  Check('exclude: the word is left out', (OccQ('Love is kind', 'love -brotherly', False, False)) and not OccQ('Love and brotherly kindness', 'love -brotherly', False, False));
  Check('exclude: a phrase in quotes', not OccQ('the brotherly love of all', 'love -"brotherly love"', False, False) and OccQ('Love one another, brotherly', 'love -"brotherly love"', False, False));
  Check('exclude: only exclusions are the words as typed', Split('-love') = '-love');
  Check('exclude: the words searched for stay', Split('faith -works hope') = 'faith|hope');
  Check('exclude: a hyphen inside a word is not one', Split('God-fearing') = 'God-fearing');
  Check('wildcard: the end of a word', OccQ('He loved them', 'lov*', False, False) and OccQ('a lovely day', 'lov*', False, False) and not OccQ('the beloved', 'lov*', False, False));
  Check('wildcard: the start of a word', OccQ('he was running', '*ing', False, False) and not OccQ('ingot', '*ing', False, False));
  Check('wildcard: the middle of a word', OccQ('I love you', 'l*ve', False, False) and OccQ('live and let live', 'l*ve', False, False));
  Check('wildcard: a word of a phrase', OccQ('the Spirit of God moved', '"the * of God"', False, False) and not OccQ('the of God', '"the * of God"', False, False));
  Check('wildcard: case', OccQ('LOVED', 'lov*', False, False) and not OccQ('LOVED', 'lov*', True, False));


  { OR and brackets }
  Check('or: two alternatives', (ExpandFindTerm('love OR charity', A)) and (Joined(A) = 'love|charity'));
  Check('or: brackets multiply', (ExpandFindTerm('(love OR charity) neighbour', A)) and (Joined(A) = 'love neighbour|charity neighbour'));
  Check('or: two groups', (ExpandFindTerm('(a OR b) (c OR d)', A)) and (Joined(A) = 'a c|a d|b c|b d'));
  Check('or: NEAR and a left out word go into each alternative', (ExpandFindTerm('(love OR charity) NEAR/5 neighbour -brotherly', A)) and (Joined(A) = 'love NEAR/5 neighbour -brotherly|charity NEAR/5 neighbour -brotherly'));
  Check('or: in quotes it is a word', not ExpandFindTerm('"this OR that"', A));
  Check('or: a plain search is not one', not ExpandFindTerm('love neighbour', A) and not ExpandFindTerm('faith AND works', A));
  Check('or: brackets only', ExpandFindTerm('(love)', A) and (Joined(A) = 'love'));
  Check('or: an open bracket does not break it', ExpandFindTerm('(love OR charity', A) and (Joined(A) = 'love|charity'));
  Check('or: a lonely closing bracket', ExpandFindTerm('love) OR hope', A) and (Joined(A) = 'love|hope'));
  Check('or: phrases stay whole', ExpandFindTerm('"one another" OR "each other"', A) and (Joined(A) = '"one another"|"each other"'));
  Check('or: marking gives the words of all alternatives', Split('(love OR charity) neighbour') = 'love|charity|neighbour');
  Check('and: means a space', Split('faith AND works') = 'faith|works');

  { in: }
  Check('in: one place', ExtractInFilters('love in:nt', Rest, A) and (Rest = 'love') and (Joined(A) = 'nt'));
  Check('in: scope: is the same', ExtractInFilters('love scope:Gospels', Rest, A) and (Rest = 'love') and (Joined(A) = 'Gospels'));
  Check('in: a place with blanks in quotes', ExtractInFilters('grace in:"romans 1-8" faith', Rest, A) and (Rest = 'grace faith') and (Joined(A) = 'romans 1-8'));
  Check('in: two places', ExtractInFilters('in:matthew love in:john', Rest, A) and (Rest = 'love') and (Joined(A) = 'matthew|john'));
  Check('in: not in quotes', not ExtractInFilters('"love in:nt"', Rest, A));
  Check('in: a reference is not one', not ExtractInFilters('John 3:16', Rest, A));
  Check('in: an empty value is dropped', ExtractInFilters('love in:', Rest, A) and (Rest = 'love') and (Length(A) = 0));
  Check('in: marking leaves it out', Split('love in:nt faith') = 'love|faith');
  Check('in: with or', ExpandFindTerm('(love OR charity) in:nt', A) and (Joined(A) = 'love in:nt|charity in:nt'));
  Check('in: chip text replaces', ReplaceInFilter('love in:nt', 'gospels') = 'love in:gospels');
  Check('in: chip text adds', ReplaceInFilter('love', 'john 3') = 'love in:"john 3"');
  Check('in: chip text removes', ReplaceInFilter('love in:nt faith', '') = 'love faith');
  Check('in: chip text with OR gets brackets', ReplaceInFilter('love OR charity in:ot', 'nt') = '(love OR charity) in:nt');
  Check('in: chip text: brackets already there stay single', ReplaceInFilter('(love OR charity) neighbour', 'nt') = '(love OR charity) neighbour in:nt');
  Check('in: chip text keeps a quoted phrase', ReplaceInFilter('"one another" in:ot', 'nt') = '"one another" in:nt');

  WriteLn(Fails, ' failed');
  if Fails > 0 then Halt(1);
end.
