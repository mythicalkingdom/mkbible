program testfind;
{$mode objfpc}{$H+}
{ Tests of mkbibfind (the word search of the readers).  tools/test-find.sh builds and runs it. }
uses SysUtils, mkbibfind;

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

var
  It: TFindItems;
  Sp: TFindSpans;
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
  Check('marks: places', (Sp[0].P = 21) and (Sp[0].L = 8) and (Sp[1].P = 58) and (Sp[1].L = 5));
  SplitFindTerm('Moses''s Moses', It);
  Check('apostrophe word', FindCount('in Moses'' seat', It, False, False) = 1);
  SplitFindTerm('lov love', It);
  FindMarks('loved', It, False, False, Sp);
  Check('overlapping marks merge', (Length(Sp) = 1) and (Sp[0].P = 1) and (Sp[0].L = 4));

  SplitFindTerm('Pharisee Moses', It);
  SetFindQuery(It, False, False, False);
  Check('hook all: yes', FindHook(V));
  Check('hook all: no', not FindHook('Moses alone'));
  SetFindQuery(It, False, False, True);
  Check('hook any: yes', FindHook('Moses alone'));
  Check('hook any: none', not FindHook('nothing here'));
  Check('hook on a long verse (past 255 bytes)', FindHook(StringOfChar('x', 400) + ' Pharisees Moses'));

  WriteLn(Fails, ' failed');
  if Fails > 0 then Halt(1);
end.
