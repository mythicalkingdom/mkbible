program mkbiblet;
{$mode objfpc}{$H+}
{ mkbiblet - a simple text mode Bible reader with an always visible menu bar (unlike MKEdit's, which
  only appears while a menu is open).

  usage: mkbiblet [module]
    module   a Sword module name or .conf, a MySword .mybible file, a theWord .ont/.ontx/.ot/.nt
             file, a STEP directory, or a .vpl, OSIS, Zefania, Haggai, USFX, USFM, USX, Beblia or Unbound file.  With none, mkbiblet resumes where it left off.

  Left/Right        previous / next chapter
  Up/Down/PgUp/PgDn/Home/End   scroll the chapter text
  Alt+B             Book/Chapter... (a pick list of the 66 books, then of that book's chapters)
  Alt+O             Open Module...  (a pick list of the modules found on the configured paths: pinned ones first
                    (Del pins / unpins the highlighted one), then the last few opened, then the rest alphabetically)
  Alt+C             Copy Chapter    (the chapter's text, to the system clipboard)
  F10 or Esc        the menu bar    Alt+<letter> also opens a menu directly
  F1                this key list   q             quit }

uses
  SysUtils, Classes, StrUtils, RegExpr, Process, BaseUnix, termio, Math, base64,
  Video, uScreen, uCP437, uKeys, uPick,
  MKBibMod, MKBibAbs, MKBibAny, mkbiblecfg, mkbiblescan, mkbibversion, mkbibfind, mkbibfuzzy, mkbibsearch,
  mkbibvotd, mkbibplans, mkbibaids, mkbibsync;

const
  VERSION = MkVersion;
  cmNone        = 0;
  cmOpenModule  = 1;
  cmPaths       = 2;
  cmQuit        = 3;
  cmBookChapter = 4;
  cmCopy        = 5;
  cmKeys        = 6;
  cmAbout       = 7;
  cmFind        = 8;
  cmFindNext    = 9;
  cmFindPrev    = 10;
  cmResults     = 11;
  cmClearHi     = 12;
  cmColors      = 13;
  cmCase        = 14;
  cmFallback    = 99;
  cmRegex       = 15;
  cmBack        = 20;
  cmForward     = 21;
  cmVotd        = 22;
  cmPlans       = 23;
  cmAids        = 24;
  cmSyncNow     = 25;
  cmSyncFolder  = 26;
  MaxHits       = 5000;
  BibOTBooksN   = 39;

  ColorNames: array[0..15] of String = ('Black', 'Blue', 'Green', 'Cyan', 'Red', 'Magenta', 'Brown', 'Light gray',
    'Dark gray', 'Light blue', 'Light green', 'Light cyan', 'Light red', 'Light magenta', 'Yellow', 'White');

type
  THit = record
    B, C, V: Integer;
    Snip: String;
  end;
  TColorItem = record
    Name, Key: String;
    Fg, Bg: PByte;               { Bg = nil: only the foreground is a setting }
    DefFg, DefBg: Byte;
  end;

var
  { colours: foreground 0..15, background 0..7 (the same palette MKEdit defaults to); the menu, dialog and
    list colours are in uPick }
  cTextFg: Byte = 7;   cTextBg: Byte = 1;
  cStatFg: Byte = 0;   cStatBg: Byte = 3;
  cNumFg: Byte = 14;                       { verse numbers }
  cFindFg: Byte = 0;   cFindBg: Byte = 6;  { a search hit }
  Colors: array of TColorItem;
  Hits: array of THit;
  HitCount, HitIdx, LastScope: Integer;
  SearchTerm, LastSearch: String;
  SearchCase, SearchRegex: Boolean;
  HitsAnyWord: Boolean;                    { the hits have some of the words, no verse has them all }
  HiRegex, HiCase: Boolean;                { how the term on screen was searched for }
  Re: TRegExpr;
  HiBook, HiChap, HiVerse: Integer;        { the verse of the hit being shown }
  LineVerse: array of Integer;
  LineFirst: array of Boolean;
  Menus: TMenuDefs;
  Bib: AbsBibPtr;
  ModSpec: String;
  CurBook, CurChap: Integer;
  Lines: array of String;
  Top: Integer;
  Paths: TStringArray;
  StatusMsg: String;
  Quitting: Boolean;
  Resized: Boolean;

{ ===================================================================== menu bar }

procedure BuildMenus;
var CaseMark: String;
begin
  SetLength(Menus, 6);
  Menus[0].Title := '&File';
  SetLength(Menus[0].Items, 3);
  Menus[0].Items[0].Text := '&Open Module...'; Menus[0].Items[0].Cmd := cmOpenModule;
  Menus[0].Items[1].Text := 'Module &Paths...'; Menus[0].Items[1].Cmd := cmPaths;
  Menus[0].Items[2].Text := '&Quit';            Menus[0].Items[2].Cmd := cmQuit;
  Menus[1].Title := '&Go';
  SetLength(Menus[1].Items, 6);
  Menus[1].Items[0].Text := '&Book/Chapter...  Alt+B'; Menus[1].Items[0].Cmd := cmBookChapter;
  Menus[1].Items[1].Text := 'Bac&k  [';                Menus[1].Items[1].Cmd := cmBack;
  Menus[1].Items[2].Text := '&Forward  ]';             Menus[1].Items[2].Cmd := cmForward;
  Menus[1].Items[3].Text := '&Verse of the day  Alt+V'; Menus[1].Items[3].Cmd := cmVotd;
  Menus[1].Items[4].Text := 'Reading &plans...  Alt+P'; Menus[1].Items[4].Cmd := cmPlans;
  Menus[1].Items[5].Text := 'Bookmarks and &notes...  Alt+N'; Menus[1].Items[5].Cmd := cmAids;
  Menus[2].Title := '&Search';
  SetLength(Menus[2].Items, 5);
  Menus[2].Items[0].Text := '&Find...  /';           Menus[2].Items[0].Cmd := cmFind;
  Menus[2].Items[1].Text := 'Find &Next  n  F3';     Menus[2].Items[1].Cmd := cmFindNext;
  Menus[2].Items[2].Text := 'Find &Previous  N';     Menus[2].Items[2].Cmd := cmFindPrev;
  Menus[2].Items[3].Text := '&Results...';           Menus[2].Items[3].Cmd := cmResults;
  Menus[2].Items[4].Text := '&Clear Highlight';      Menus[2].Items[4].Cmd := cmClearHi;
  Menus[3].Title := '&Edit';
  SetLength(Menus[3].Items, 1);
  Menus[3].Items[0].Text := '&Copy Chapter  Alt+C'; Menus[3].Items[0].Cmd := cmCopy;
  Menus[4].Title := 'Se&ttings';
  SetLength(Menus[4].Items, 6);
  if SearchCase then CaseMark := '[x]' else CaseMark := '[ ]';
  Menus[4].Items[0].Text := '&Colors...';                         Menus[4].Items[0].Cmd := cmColors;
  Menus[4].Items[1].Text := CaseMark + ' Case &Sensitive Search'; Menus[4].Items[1].Cmd := cmCase;
  if SearchRegex then CaseMark := '[x]' else CaseMark := '[ ]';
  Menus[4].Items[2].Text := CaseMark + ' &Regular Expression Search'; Menus[4].Items[2].Cmd := cmRegex;
  if SearchFallbackName = '' then CaseMark := 'none' else CaseMark := UpperCase(SearchFallbackName);
  Menus[4].Items[3].Text := 'Search &Fallback Bible (' + CaseMark + ')...'; Menus[4].Items[3].Cmd := cmFallback;
  Menus[4].Items[4].Text := 'Sync &folder...';           Menus[4].Items[4].Cmd := cmSyncFolder;
  Menus[4].Items[5].Text := 'Sync &now';                 Menus[4].Items[5].Cmd := cmSyncNow;
  Menus[5].Title := '&Help';
  SetLength(Menus[5].Items, 2);
  Menus[5].Items[0].Text := '&Keys  F1'; Menus[5].Items[0].Cmd := cmKeys;
  Menus[5].Items[1].Text := '&About';    Menus[5].Items[1].Cmd := cmAbout;
end;

{ ===================================================================== drawing }

function StatusLine: String;
begin
  if Bib = nil then Result := 'mkbiblet - no module open  (Alt+O to open one)'
  { the reference comes first so it is never crowded out by a long module description }
  else Result := Bib^.GetBookName(CurBook) + ' ' + IntToStr(CurChap) + '   ' + Bib^.GetDescription;
end;

procedure DrawLine(i, y: Integer);
var
  S: String;
  P, From, VL: Integer;
  HiItems: TFindItems;
  Marks: TFindSpans;
begin
  S := Lines[i];
  ScrPutsN(1, y, S, ScrW - 2, cTextFg, cTextBg);
  From := 1;
  if LineFirst[i] then
    begin
    VL := Length(IntToStr(LineVerse[i]));
    if (LineVerse[i] = HiVerse) and (HiBook = CurBook) and (HiChap = CurChap) then
      ScrAttr(1, y, VL, cFindFg, cFindBg)
    else ScrAttr(1, y, VL, cNumFg, cTextBg);
    From := VL + 2;
    end;
  if SearchTerm <> '' then
    begin
    if HiRegex then
      begin
      try
        if Re.Exec(S) then
          repeat
            if (Re.MatchPos[0] >= From) and (Re.MatchLen[0] > 0) then
              ScrAttr(1 + Utf8Len(Copy(S, 1, Re.MatchPos[0] - 1)), y, Utf8Len(Copy(S, Re.MatchPos[0], Re.MatchLen[0])),
                      cFindFg, cFindBg);
          until not Re.ExecNext;
      except
        { a pattern that fails on this line is simply not highlighted }
      end;
      end
    else
      begin
      SplitFindTerm(SearchTerm, HiItems);
      if FindMarks(S, HiItems, HiCase, False, Marks) then
        for P := 0 to High(Marks) do
          if Marks[P].P >= From then
            ScrAttr(1 + Utf8Len(Copy(S, 1, Marks[P].P - 1)), y, Utf8Len(Copy(S, Marks[P].P, Marks[P].L)), cFindFg, cFindBg);
      end;
    end;
end;

procedure RedrawScreen;
var
  i, h: Integer;
begin
  ScrClear(cTextFg, cTextBg);
  DrawMenuBar(Menus, -1);
  ScrFill(0, 1, ScrW, 32, cStatFg, cStatBg);
  ScrPutsN(1, 1, StatusLine, ScrW - 2, cStatFg, cStatBg);
  h := Max(1, ScrH - 3);
  for i := 0 to h - 1 do
    if Top + i <= High(Lines) then DrawLine(Top + i, 2 + i);
  ScrFill(0, ScrH - 1, ScrW, 32, cStatFg, cStatBg);
  if StatusMsg <> '' then ScrPutsN(1, ScrH - 1, StatusMsg, ScrW - 2, cStatFg, cStatBg)
  else ScrPutsN(1, ScrH - 1,
    'Alt+B:Book  Alt+O:Open  /:Find  n:Next  Alt+C:Copy  F1:Help  Esc:Menu  q:Quit',
    ScrW - 2, cStatFg, cStatBg);
  ScrHideCursor;
  ScrFlush;
end;

{ ===================================================================== chapter text }

{ The KJV style modules mark a new paragraph with a pilcrow at the start of the verse: take it off and say whether it was there }
function TakePilcrow(var S: String): Boolean;
begin
  Result := False;
  while (Length(S) > 0) and (S[1] = ' ') do Delete(S, 1, 1);
  if Copy(S, 1, 2) = #$C2#$B6 then begin
    Delete(S, 1, 2);
    while (Length(S) > 0) and (S[1] = ' ') do Delete(S, 1, 1);
    Result := True;
  end;
end;

function SplitWords(const S: String): TStringArray;
var
  i, Start, N: Integer;
begin
  SetLength(Result, 0);
  N := 0;
  i := 1;
  while i <= Length(S) do begin
    while (i <= Length(S)) and (S[i] = ' ') do Inc(i);
    if i > Length(S) then Break;
    Start := i;
    while (i <= Length(S)) and (S[i] <> ' ') do Inc(i);
    SetLength(Result, N + 1);
    Result[N] := Copy(S, Start, i - Start);
    Inc(N);
  end;
end;

procedure LoadChapter;
var
  v, n: Integer;
  T, LastT: String;

  procedure AppendLine(const S: String; First: Boolean);
  begin
    SetLength(Lines, Length(Lines) + 1);
    Lines[High(Lines)] := S;
    SetLength(LineVerse, Length(Lines));
    SetLength(LineFirst, Length(Lines));
    LineVerse[High(Lines)] := v;
    LineFirst[High(Lines)] := First;
  end;

  procedure WrapVerse(VNum: Integer; const Txt: String);
  var
    Prefix, Indent, Cur: String;
    Words: TStringArray;
    i, MaxW: Integer;
    FirstOut: Boolean;
  begin
    Prefix := IntToStr(VNum) + ' ';
    Indent := StringOfChar(' ', Length(Prefix));
    MaxW := Max(10, ScrW - 2);
    Words := SplitWords(Txt);
    Cur := Prefix;
    FirstOut := True;
    for i := 0 to High(Words) do begin
      if (Cur <> Prefix) and (Cur <> Indent) and (Length(Cur) + 1 + Length(Words[i]) > MaxW) then begin
        AppendLine(Cur, FirstOut);
        FirstOut := False;
        Cur := Indent;
      end;
      if (Cur = Prefix) or (Cur = Indent) then Cur := Cur + Words[i]
      else Cur := Cur + ' ' + Words[i];
    end;
    AppendLine(Cur, FirstOut);
  end;

begin
  SetLength(Lines, 0);
  SetLength(LineVerse, 0);
  SetLength(LineFirst, 0);
  Top := 0;
  LastT := '';
  if Bib = nil then Exit;
  n := Bib^.GetVerseCount(CurBook, CurChap);
  for v := 1 to n do begin
    Bib^.SetRef(CurBook, CurChap, v);
    T := Bib^.GetVerseText;
    { a commentary entry that covers several verses is stored for each of them: show it once }
    if Bib^.IsCommentary and ((T = '') or (T = LastT)) then Continue;
    LastT := T;
    if TakePilcrow(T) and (v > 1) then AppendLine('', False);       { a new paragraph: a blank line }
    WrapVerse(v, T);
  end;
end;

{ the chapters read, for Back and Forward }
var
  HistB, HistC: array of Integer;
  HistPos: Integer = -1;

procedure HistPush(B, C: Integer);
var i: Integer;
begin
  if (HistPos >= 0) and (HistB[HistPos] = B) and (HistC[HistPos] = C) then Exit;
  SetLength(HistB, HistPos + 2);                  { what was forward of here is dropped }
  SetLength(HistC, HistPos + 2);
  Inc(HistPos);
  HistB[HistPos] := B; HistC[HistPos] := C;
  if HistPos >= 100 then
  begin
    for i := 0 to HistPos - 1 do begin HistB[i] := HistB[i + 1]; HistC[i] := HistC[i + 1]; end;
    Dec(HistPos);
    SetLength(HistB, HistPos + 1); SetLength(HistC, HistPos + 1);
  end;
end;

procedure GotoChapter(B, C: Integer);
begin
  if Bib = nil then Exit;
  if HistPos < 0 then HistPush(CurBook, CurChap);
  CurBook := B; CurChap := C;
  LoadChapter;
  SaveLast(ModSpec, CurBook, CurChap);
  HistPush(B, C);
end;

procedure HistGo(Delta: Integer);
var N: Integer;
begin
  if Bib = nil then Exit;
  N := HistPos + Delta;
  if (N < 0) or (N > High(HistB)) then begin StatusMsg := 'No chapter to go ' + IfThen(Delta < 0, 'back', 'forward') + ' to'; Exit; end;
  if (HistB[N] > Bib^.GetBookCount) or (HistC[N] > Bib^.GetChapterCount(HistB[N])) then Exit;
  HistPos := N;
  CurBook := HistB[N]; CurChap := HistC[N];
  LoadChapter;
  SaveLast(ModSpec, CurBook, CurChap);
end;

procedure NextChapter;
begin
  if Bib = nil then Exit;
  if CurChap < Bib^.GetChapterCount(CurBook) then GotoChapter(CurBook, CurChap + 1)
  else if CurBook < Bib^.GetBookCount then GotoChapter(CurBook + 1, 1);
end;

procedure PrevChapter;
begin
  if Bib = nil then Exit;
  if CurChap > 1 then GotoChapter(CurBook, CurChap - 1)
  else if CurBook > 1 then GotoChapter(CurBook - 1, Bib^.GetChapterCount(CurBook - 1));
end;

{ ===================================================================== commands }

procedure GoBookChapter;
var
  Names: array of String;
  i, b, c, sel: Integer;
begin
  if Bib = nil then begin ShowMessage('', ['Open a module first (Alt+O).'], @RedrawScreen); Exit; end;
  SetLength(Names, Bib^.GetBookCount);
  for i := 0 to High(Names) do Names[i] := Bib^.GetBookName(i + 1);
  sel := PickList('Book', Names, CurBook - 1, @RedrawScreen);
  if sel < 0 then Exit;
  b := sel + 1;
  SetLength(Names, Bib^.GetChapterCount(b));
  for i := 0 to High(Names) do Names[i] := 'Chapter ' + IntToStr(i + 1);
  if b = CurBook then sel := CurChap - 1 else sel := 0;
  sel := PickList(Bib^.GetBookName(b), Names, sel, @RedrawScreen);
  if sel < 0 then Exit;
  c := sel + 1;
  GotoChapter(b, c);
end;

procedure DoOpenModule;
var
  Entries: TModEntries;
  Disp: array of String;
  i, sel, NFav, NRec, Start: Integer;
  NewBib: AbsBibPtr;
  Pinned: Boolean;
  Spec: String;
begin
  SetLength(Entries, 0);
  for i := 0 to High(Paths) do ScanDir(Paths[i], Entries);
  if Length(Entries) = 0 then
    begin
    ShowMessage('', ['No Bible modules found on the configured paths.',
                      'Use Alt+F, Module Paths... to add one.'], @RedrawScreen);
    Exit;
    end;
  Start := 0;
  repeat
    OrderModules(Entries, NFav, NRec);
    SetLength(Disp, Length(Entries));
    for i := 0 to High(Entries) do
      if i < NFav then Disp[i] := '* ' + Entries[i].Disp else Disp[i] := Entries[i].Disp;
    sel := PickListDel('Open Module  (Enter opens, Del pins / unpins at the top)', Disp, Start, @RedrawScreen, Pinned);
    if sel < 0 then Exit;
    if not Pinned then Break;
    Spec := Entries[sel].Spec;
    ToggleFavorite(Spec);
    OrderModules(Entries, NFav, NRec);
    Start := 0;
    for i := 0 to High(Entries) do if Entries[i].Spec = Spec then Start := i;
  until False;
  NewBib := NewBibObj(Entries[sel].Spec);
  if NewBib^.OpenBible <> bibOk then
    begin
    ShowMessage('', ['Could not open ' + Entries[sel].Disp], @RedrawScreen);
    FreeBibObj(NewBib);
    Exit;
    end;
  if Bib <> nil then begin Bib^.CloseBible; FreeBibObj(Bib); end;
  Bib := NewBib;
  ModSpec := Entries[sel].Spec;
  NoteRecent(ModSpec);
  CurBook := 1; CurChap := 1;
  LoadChapter;
  SaveLast(ModSpec, CurBook, CurChap);
end;

procedure DoPaths;
var
  Disp: array of String;
  i, sel: Integer;
  NewPath: String;
  Deleted: Boolean;
begin
  repeat
    SetLength(Disp, Length(Paths) + 1);
    for i := 0 to High(Paths) do Disp[i] := Paths[i];
    Disp[High(Disp)] := '+ Add a path...';
    sel := PickListDel('Module Paths  (Enter edits, Del removes, Esc when done)', Disp, 0, @RedrawScreen, Deleted);
    if sel < 0 then Break;
    if Deleted then
      begin
      if sel < High(Disp) then
        begin
        for i := sel to High(Paths) - 1 do Paths[i] := Paths[i + 1];
        SetLength(Paths, Length(Paths) - 1);
        SavePaths(Paths);
        end;
      end
    else if sel = High(Disp) then
      begin
      if PromptLine('Directory to search for Bible modules:', '', @RedrawScreen, NewPath) and (NewPath <> '') then
        begin
        SetLength(Paths, Length(Paths) + 1);
        Paths[High(Paths)] := NewPath;
        SavePaths(Paths);
        end;
      end
    else
      begin
      if PromptLine('Directory to search for Bible modules:', Paths[sel], @RedrawScreen, NewPath) and (NewPath <> '') then
        begin
        Paths[sel] := NewPath;
        SavePaths(Paths);
        end;
      end;
  until False;
end;

function RunWithStdin(const Exe: String; const Args: array of String; const Data: String): Boolean;
var
  P: TProcess;
  i: Integer;
begin
  Result := False;
  P := TProcess.Create(nil);
  try
    P.Executable := Exe;
    for i := 0 to High(Args) do P.Parameters.Add(Args[i]);
    P.Options := [poUsePipes];
    try
      P.Execute;
    except
      Exit(False);
    end;
    if Length(Data) > 0 then P.Input.Write(Data[1], Length(Data));
    P.CloseInput;
    P.WaitOnExit;
    Result := P.ExitStatus = 0;
  finally
    P.Free;
  end;
end;

procedure SendOSC52(const S: String);
begin
  Write(#27']52;c;' + EncodeStringBase64(S) + #7);
  Flush(StdOut);
end;

function CopyToClipboard(const S: String): String;
begin
  if RunWithStdin('xclip', ['-selection', 'clipboard'], S) then Exit('Copied to the clipboard (xclip)');
  if RunWithStdin('xsel', ['--clipboard', '--input'], S) then Exit('Copied to the clipboard (xsel)');
  if RunWithStdin('wl-copy', [], S) then Exit('Copied to the clipboard (wl-copy)');
  SendOSC52(S);
  Result := 'Sent to the terminal''s clipboard (OSC 52) - works if your terminal supports it';
end;

procedure DoCopyChapter;
var
  S, T: String;
  i: Integer;
begin
  if Bib = nil then begin ShowMessage('', ['Nothing to copy - open a module first.'], @RedrawScreen); Exit; end;
  S := Bib^.GetDescription + ' - ' + Bib^.GetBookName(CurBook) + ' ' + IntToStr(CurChap) + LineEnding + LineEnding;
  for i := 1 to Bib^.GetVerseCount(CurBook, CurChap) do
    begin
    Bib^.SetRef(CurBook, CurChap, i);
    T := Bib^.GetVerseText;
    if TakePilcrow(T) and (i > 1) then S := S + LineEnding;
    S := S + IntToStr(i) + ' ' + T + LineEnding;
    end;
  StatusMsg := CopyToClipboard(S);
end;

{ ---- colours ---- }
procedure AddColor(const Name, Key: String; Fg, Bg: PByte; DFg, DBg: Byte);
begin
  SetLength(Colors, Length(Colors) + 1);
  Colors[High(Colors)].Name := Name;
  Colors[High(Colors)].Key := Key;
  Colors[High(Colors)].Fg := Fg;
  Colors[High(Colors)].Bg := Bg;
  Colors[High(Colors)].DefFg := DFg;
  Colors[High(Colors)].DefBg := DBg;
end;

procedure InitColors;
begin
  SetLength(Colors, 0);
  AddColor('Text', 'text', @cTextFg, @cTextBg, 7, 1);
  AddColor('Verse numbers', 'numbers', @cNumFg, nil, 14, 0);
  AddColor('Search hit', 'find', @cFindFg, @cFindBg, 0, 6);
  AddColor('Status lines', 'status', @cStatFg, @cStatBg, 0, 3);
  AddColor('Menu bar', 'menu', @cBarFg, @cBarBg, 0, 7);
  AddColor('Selected menu title', 'menuselect', @cBarSelFg, @cBarSelBg, 15, 1);
  AddColor('Menu hot letter', 'menuhot', @cHotFg, nil, 4, 0);
  AddColor('Dialog boxes', 'box', @cBoxFg, @cBoxBg, 15, 1);
  AddColor('Selected list item', 'select', @cSelFg, @cSelBg, 0, 7);
end;

function ColorText(i: Integer): String;
begin
  Result := Colors[i].Name + StringOfChar(' ', Max(1, 22 - Length(Colors[i].Name))) + ColorNames[Colors[i].Fg^];
  if Colors[i].Bg <> nil then Result := Result + ' on ' + ColorNames[Colors[i].Bg^];
end;

{ "color_<key> = fg,bg" lines of the configuration file }
procedure LoadColors;
var
  i, P, F, B: Integer;
  V: String;
begin
  for i := 0 to High(Colors) do
    begin
    V := GetSetting('color_' + Colors[i].Key, '');
    if V = '' then Continue;
    P := Pos(',', V);
    if P = 0 then P := Length(V) + 1;
    F := StrToIntDef(Trim(Copy(V, 1, P - 1)), -1);
    B := StrToIntDef(Trim(Copy(V, P + 1, 10)), -1);
    if (F >= 0) and (F <= 15) then Colors[i].Fg^ := F;
    if (Colors[i].Bg <> nil) and (B >= 0) and (B <= 7) then Colors[i].Bg^ := B;
    end;
end;

procedure SaveColor(i: Integer);
var V: String;
begin
  V := IntToStr(Colors[i].Fg^);
  if Colors[i].Bg <> nil then V := V + ',' + IntToStr(Colors[i].Bg^) else V := V + ',0';
  PutSetting('color_' + Colors[i].Key, V);
end;

procedure DoColors;
var
  Disp: array of String;
  i, sel, f, b: Integer;
begin
  sel := 0;
  repeat
    SetLength(Disp, Length(Colors) + 1);
    for i := 0 to High(Colors) do Disp[i] := ColorText(i);
    Disp[High(Disp)] := 'Reset all colours to the defaults';
    sel := PickList('Colors  (Enter changes one, Esc when done)', Disp, sel, @RedrawScreen);
    if sel < 0 then Break;
    if sel = High(Disp) then
      begin
      for i := 0 to High(Colors) do
        begin
        Colors[i].Fg^ := Colors[i].DefFg;
        if Colors[i].Bg <> nil then Colors[i].Bg^ := Colors[i].DefBg;
        SaveColor(i);
        end;
      Continue;
      end;
    f := PickList(Colors[sel].Name + ' - foreground', ColorNames, Colors[sel].Fg^, @RedrawScreen);
    if f < 0 then Continue;
    Colors[sel].Fg^ := f;
    if Colors[sel].Bg <> nil then
      begin
      b := PickList(Colors[sel].Name + ' - background', Slice(ColorNames, 8), Colors[sel].Bg^, @RedrawScreen);
      if b >= 0 then Colors[sel].Bg^ := b;
      end;
    SaveColor(sel);
  until False;
end;

{ ---- search ---- }
procedure ClearHighlight;
begin
  SearchTerm := '';
  HiBook := 0; HiChap := 0; HiVerse := 0;
end;

{ show hit Idx: its chapter, scrolled so that the verse is in view }
procedure ShowHit(Idx: Integer);
var
  i, h: Integer;
begin
  if (Idx < 0) or (Idx >= HitCount) then Exit;
  HitIdx := Idx;
  HiBook := Hits[Idx].B; HiChap := Hits[Idx].C; HiVerse := Hits[Idx].V;
  GotoChapter(HiBook, HiChap);
  h := Max(1, ScrH - 3);
  for i := 0 to High(Lines) do
    if LineFirst[i] and (LineVerse[i] = HiVerse) then
      begin
      if (i < Top) or (i >= Top + h) then Top := Max(0, i - 1);
      if Top > Max(0, High(Lines) - h + 1) then Top := Max(0, High(Lines) - h + 1);
      Break;
      end;
  StatusMsg := 'Hit ' + IntToStr(Idx + 1) + ' of ' + IntToStr(HitCount) + ':  ' + Bib^.GetBookName(HiBook) + ' ' +
    IntToStr(HiChap) + ':' + IntToStr(HiVerse);
end;

{ False: the regular expression does not compile (the message is in ErrText) }
function RunSearch(const Term: String; Scope: Integer; out ErrText: String): Boolean;
var
  AltTerms: TFindItems;
  AltRest: String;
  Cap, B, C, V, B1, B2, Pass: Integer;
  T, SNum: String;
  Items: TFindItems;
  O: TSearchOpts;
  SR: TSearchResult;

  procedure AddHit(Bk, Ch, Vs: Integer; const Txt: String);
  begin
    if HitCount >= Cap then begin Cap := Cap * 2; SetLength(Hits, Cap); end;
    Hits[HitCount].B := Bk;
    Hits[HitCount].C := Ch;
    Hits[HitCount].V := Vs;
    Hits[HitCount].Snip := Copy(Txt, 1, 200);
    Inc(HitCount);
  end;

begin
  Result := True;
  ErrText := '';
  HitsAnyWord := False;
  HitCount := 0; HitIdx := -1;
  Cap := 256;
  SetLength(Hits, Cap);
  if SearchRegex then
    begin
    try
      Re.Expression := Term;
      Re.ModifierI := not SearchCase;
      Re.Exec('');                                   { compiles it; an error is raised here }
    except
      on E: Exception do begin ErrText := E.Message; Result := False; SetLength(Hits, 0); Exit; end;
    end;
    end;
  StatusMsg := 'Searching...';
  RedrawScreen;
  StatusMsg := '';
  Bib^.SetRef(CurBook, CurChap, 1);
  if StrongsTerm(Term, SNum) then
    begin
    { a Strong's number: the verses that have it on a word }
    B1 := 1; B2 := Bib^.GetBookCount;
    ScopeBooks(Scope, CurBook, Bib^.GetBookCount, B1, B2);
    for B := B1 to B2 do
      for C := 1 to Bib^.GetChapterCount(B) do
        for V := 1 to Bib^.GetVerseCount(B, C) do
          begin
          if HitCount >= MaxHits then Break;
          Bib^.SetRef(B, C, V);
          if VerseHasStrongs(Bib, SNum) then
            begin
            T := Bib^.GetVerseText;
            TakePilcrow(T);
            AddHit(B, C, V, T);
            end;
          end;
    end
  else if (Scope >= 4) or ((not SearchRegex) and (ExpandFindTerm(Term, AltTerms) or ExtractInFilters(Term, AltRest, AltTerms))) then
    begin
    { Law, Gospels ..., or OR and brackets: the search of mkbibsearch }
    O := DefaultSearchOpts;
    O.Scope := Scope; O.Book := CurBook; O.Chap := CurChap; O.CaseSens := SearchCase; O.Regex := SearchRegex; O.Max := MaxHits;
    SearchBible(Bib, Term, O, SR);
    for B := 0 to High(SR.Hits) do
      begin
      T := SR.Hits[B].Txt;
      AddHit(SR.Hits[B].B, SR.Hits[B].C, SR.Hits[B].V, T);
      end;
    HitsAnyWord := SR.AnyWord;
    if SR.BadPlace <> '' then begin ErrText := SR.Err; Result := False; SetLength(Hits, 0); Exit; end;
    end
  else if SearchRegex then
    begin
    B1 := 1; B2 := Bib^.GetBookCount;
    ScopeBooks(Scope, CurBook, Bib^.GetBookCount, B1, B2);
    for B := B1 to B2 do
      for C := 1 to Bib^.GetChapterCount(B) do
        for V := 1 to Bib^.GetVerseCount(B, C) do
          begin
          if HitCount >= MaxHits then Break;
          Bib^.SetRef(B, C, V);
          T := Bib^.GetVerseText;
          if (T <> '') and Re.Exec(T) then begin TakePilcrow(T); AddHit(B, C, V, T); end;
          end;
    end
  else
    begin
    case Scope of
      1: Bib^.SetSearchScope(bsOT);
      2: Bib^.SetSearchScope(bsNT);
      3: Bib^.SetSearchScope(bsBook);
      else Bib^.SetSearchScope(bsAll);
    end;
    SplitFindTerm(Term, Items);
    if Length(Items) >= 1 then
      begin
      { words (and their other forms): all of them in the verse; if no verse has them all, the verses with any of them }
      BibMatchHook := @FindHook;
      try
        for Pass := 0 to Min(1, Length(Items) - 1) do
          begin
          SetFindQuery(Items, SearchCase, False, Pass = 1);
          HitCount := 0;
          Bib^.SearchFirst(Items[0], SearchCase);
          while Bib^.SearchFound and (HitCount < MaxHits) do
            begin
            T := Bib^.GetVerseText;
            TakePilcrow(T);
            AddHit(Bib^.GetBook, Bib^.GetChapter, Bib^.GetVerse, T);
            Bib^.SearchNext;
            end;
          if HitCount > 0 then
            begin
            HitsAnyWord := Pass = 1;
            Break;
            end;
          end;
      finally
        BibMatchHook := nil;
      end;
      end
    else
      begin
      Bib^.SearchFirst(Term, SearchCase);
      while Bib^.SearchFound and (HitCount < MaxHits) do
        begin
        T := Bib^.GetVerseText;
        TakePilcrow(T);
        AddHit(Bib^.GetBook, Bib^.GetChapter, Bib^.GetVerse, T);
        Bib^.SearchNext;
        end;
      end;
    end;
  SetLength(Hits, HitCount);
  Bib^.SetRef(CurBook, CurChap, 1);
end;

procedure ShowResults;
var
  Disp: array of String;
  i, sel: Integer;
begin
  if HitCount = 0 then
    begin ShowMessage('', ['No search results yet - use Search, Find... (/)'], @RedrawScreen); Exit; end;
  SetLength(Disp, HitCount);
  for i := 0 to HitCount - 1 do
    Disp[i] := Bib^.GetBookName(Hits[i].B) + ' ' + IntToStr(Hits[i].C) + ':' + IntToStr(Hits[i].V) + '  ' + Hits[i].Snip;
  sel := PickList('"' + LastSearch + '" - ' + IntToStr(HitCount) + ' verses', Disp, Max(HitIdx, 0), @RedrawScreen);
  if sel >= 0 then ShowHit(sel);
end;

var
  Vocab: TVocab;
  VocabBib: AbsBibPtr;

{ "did you mean": close spellings of what was searched for, as 'Moses' or 'Moses', 'Medes'; '' if there are none }
function DidYouMean(const Term: String): String;
var
  Q: TSuggestions;
  i: Integer;
begin
  Result := '';
  if SearchRegex or (Bib = nil) then Exit;
  if (Vocab = nil) or (VocabBib <> Bib) then
    begin
    FreeAndNil(Vocab);
    Vocab := TVocab.Create;
    VocabBib := Bib;
    Bib^.SetSearchScope(bsAll);
    VocabBegin(Vocab);
    BibMatchHook := @VocabHook;
    try
      Bib^.SearchFirst(' ', False);
      while Bib^.SearchFound do Bib^.SearchNext;
    finally
      BibMatchHook := nil;
      VocabBegin(nil);
    end;
    end;
  Vocab.Suggest(Term, Q);
  for i := 0 to High(Q) do
    begin
    if i > 0 then Result := Result + ', ';
    Result := Result + '"' + Q[i] + '"';
    end;
end;

{ The words people think in (the King James, or the Bible chosen in Settings): the verses of the fallback module (when it is installed) that have all the words, with their text
  in the open module, as the hits.  False when there is no KJV, or no verse (the hits are then as they were). }
function KjvFallback(const Term: String; Scope: Integer; out KName: String): Boolean;
var
  Arr: TModEntries;
  Items: TFindItems;
  K: AbsBibPtr;
  Spec, Osis, T: String;
  i, B, KB, C, V, B1, B2, N: Integer;
  NewHits: array of THit;
  SNum: String;
begin
  Result := False;
  KName := '';
  if SearchRegex or (Bib = nil) then Exit;
  SetLength(Arr, 0);
  for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
  i := FindSearchFallback(Arr);
  if i < 0 then Exit;
  Spec := Arr[i].Spec;
  if Spec = ModSpec then Exit;
  K := NewBibObj(Spec);
  if K = nil then Exit;
  try
    if K^.OpenBible <> bibOk then Exit;
    KName := K^.GetName;
    SplitFindTerm(Term, Items);
    B1 := 1; B2 := Bib^.GetBookCount;
    ScopeBooks(Scope, CurBook, Bib^.GetBookCount, B1, B2);
    N := 0;
    SetLength(NewHits, 0);
    for B := B1 to B2 do
      begin
      Osis := Bib^.GetBookOSIS(B);
      KB := 0;
      for i := 1 to K^.GetBookCount do
        if SameText(K^.GetBookOSIS(i), Osis) then KB := i;
      if KB = 0 then Continue;
      for C := 1 to K^.GetChapterCount(KB) do
        for V := 1 to K^.GetVerseCount(KB, C) do
          begin
          if N >= MaxHits then Break;
          K^.SetRef(KB, C, V);
          T := K^.GetVerseText;
          if StrongsTerm(Term, SNum) then begin if not VerseHasStrongs(K, SNum) then Continue; end
          else if FindCount(T, Items, SearchCase, False) < Length(Items) then Continue;
          if not Bib^.SetRef(B, C, V) then Continue;
          T := Bib^.GetVerseText;
          TakePilcrow(T);
          if Trim(T) = '' then Continue;
          SetLength(NewHits, N + 1);
          NewHits[N].B := B; NewHits[N].C := C; NewHits[N].V := V; NewHits[N].Snip := Copy(T, 1, 200);
          Inc(N);
          end;
      end;
    if N = 0 then Exit;
    Hits := NewHits;
    HitCount := N;
    HitIdx := -1;
    Result := True;
  finally
    K^.CloseBible;
    FreeBibObj(K);
  end;
end;

{ Settings, Search Fallback Bible: the module a search looks in when the open one has no verse with the words }
procedure DoFallbackSetting;
var
  Arr: TModEntries;
  Items: array of String;
  i, Sel, Cur: Integer;
begin
  SetLength(Arr, 0);
  for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
  SetLength(Items, Length(Arr) + 1);
  Items[0] := 'None: do not look in another Bible';
  for i := 0 to High(Arr) do Items[i + 1] := Arr[i].Disp;
  Cur := FindSearchFallback(Arr) + 1;
  Sel := PickList('Search fallback Bible', Items, Cur, @RedrawScreen);
  if Sel < 0 then Exit;
  if Sel = 0 then SaveSearchFallback('') else SaveSearchFallback(ModuleBaseName(Arr[Sel - 1].Spec));
  BuildMenus;
end;

procedure DoFind;
var
  S, Err, Sug, KName: String;
  Scopes: array of String;
  sc: Integer;
  RefR: BibRef;
begin
  if Bib = nil then begin ShowMessage('', ['Open a module first (Alt+O).'], @RedrawScreen); Exit; end;
  if not PromptLine('Find ' + IfThen(SearchRegex, 'regular expression', 'text') + ' (' + IfThen(SearchCase, 'case sensitive', 'any case') + '):',
                    LastSearch, @RedrawScreen, S) then Exit;
  S := Trim(S);
  if S = '' then Exit;
  { a place (John 3:16) goes there }
  if (not SearchRegex) and ReferenceTerm(Bib, S, RefR) and not StrongsTerm(S, KName) then
    begin
    HiBook := 0; HiChap := 0; HiVerse := 0;
    GotoChapter(RefR.Book, RefR.Chapter);
    StatusMsg := Bib^.GetBookName(RefR.Book) + ' ' + IntToStr(RefR.Chapter);
    Exit;
    end;
  SetLength(Scopes, ScopeLast + 1);
  for sc := 0 to ScopeLast do Scopes[sc] := ScopeLabels[sc];
  Scopes[0] := 'The whole Bible'; Scopes[3] := 'This book: ' + Bib^.GetBookName(CurBook);
  Scopes[10] := 'This chapter: ' + Bib^.GetBookName(CurBook) + ' ' + IntToStr(CurChap);
  sc := PickList('Search in', Scopes, LastScope, @RedrawScreen);
  if sc < 0 then Exit;
  LastScope := sc;
  LastSearch := S;
  SearchTerm := S;
  PutSetting('search.text', S);
  if not RunSearch(S, sc, Err) then
    begin
    SearchTerm := '';
    ShowMessage(IfThen(Pos('no book', Err) = 1, 'Not a place for in:', 'Not a valid regular expression'), [Err], @RedrawScreen);
    Exit;
    end;
  HiRegex := SearchRegex;
  HiCase := SearchCase;
  if ((HitCount = 0) or HitsAnyWord) and KjvFallback(S, sc, KName) then
    begin
    HitsAnyWord := False;
    StatusMsg := 'No verse has these words; these verses of ' + KName + ' do, shown here in this module.';
    ShowResults;
    Exit;
    end;
  if HitCount = 0 then
    begin
    Sug := DidYouMean(S);
    if Sug <> '' then ShowMessage('', ['No verse contains "' + S + '".', 'Did you mean ' + Sug + '?'], @RedrawScreen)
    else ShowMessage('', ['No verse contains "' + S + '".'], @RedrawScreen);
    Exit;
    end;
  if HitCount >= MaxHits then StatusMsg := 'Only the first ' + IntToStr(MaxHits) + ' verses are listed.';
  if HitsAnyWord then
    begin
    StatusMsg := 'No verse has all the words; these verses have some of them.';
    Sug := DidYouMean(S);
    if Sug <> '' then StatusMsg := StatusMsg + ' Did you mean ' + Sug + '?';
    end;
  ShowResults;
end;

procedure FindNext(Backwards: Boolean);
begin
  if Bib = nil then Exit;
  if HitCount = 0 then begin DoFind; Exit; end;
  if Backwards then
    begin
    if HitIdx <= 0 then ShowHit(HitCount - 1) else ShowHit(HitIdx - 1);
    end
  else if HitIdx + 1 >= HitCount then ShowHit(0)
  else ShowHit(HitIdx + 1);
  if SearchTerm = '' then SearchTerm := LastSearch;
end;

procedure ToggleRegex;
begin
  SearchRegex := not SearchRegex;
  PutSetting('search.regex', IfThen(SearchRegex, '1', '0'));
  BuildMenus;
  StatusMsg := IfThen(SearchRegex, 'Searches use regular expressions', 'Searches are plain text');
end;

procedure ToggleCase;
begin
  SearchCase := not SearchCase;
  PutSetting('search.case', IfThen(SearchCase, '1', '0'));
  BuildMenus;
  StatusMsg := IfThen(SearchCase, 'Searches are case sensitive', 'Searches ignore case');
end;

procedure ShowKeys;
begin
  ShowMessage('mkbiblet ' + VERSION + ' - keys', [
    'Left / Right        previous / next chapter',
    'Up / Down            scroll one line',
    'PgUp / PgDn / Home / End   scroll a page / to the top or bottom',
    'Alt+B                Book/Chapter...  (pick a book, then a chapter)',
    'Alt+O                Open Module...',
    'Alt+C                Copy Chapter  (to the system clipboard)',
    '[  ]  or  Alt+Left/Right   back / forward through the chapters read',
    'Alt+V                Verse of the day',
    'Alt+P                Reading plans (the same plan as the other readers)',
    'Alt+N                Bookmarks, highlights and notes (made in the other readers)',
    '/                    Find text (whole Bible, a testament, a part, this book or this chapter); lists the verses',
    'n  or  F3            next hit          N  or  Shift+F3    previous hit',
    'Settings menu        Colors...,  case sensitive search,  regular expression search',
    'F10 or Esc           the menu bar          Alt+<letter>  opens a menu directly',
    'F1                   this list             q             quit'],
    @RedrawScreen);
end;

procedure ShowAbout;
begin
  ShowMessage('', [
    'mkbiblet ' + VERSION,
    'A simple text mode Bible reader, built on this project''s Bible objects',
    '(Sword, MySword, theWord, STEP, .vpl) and on MKEdit''s terminal toolkit.'],
    @RedrawScreen);
end;


{ ---- the verse of the day, reading plans, bookmarks and notes, sync: the same settings and files as the other readers ---- }

{ the chapter, scrolled so that the verse is in view and marked like a search hit }
procedure GoVerse(B, C, V: Integer);
var i, h: Integer;
begin
  HiBook := B; HiChap := C; HiVerse := V;
  SearchTerm := '';
  GotoChapter(B, C);
  h := Max(1, ScrH - 3);
  for i := 0 to High(Lines) do
    if LineFirst[i] and (LineVerse[i] = V) then
      begin
      Top := Max(0, Min(i - 1, High(Lines) - h + 1));
      Break;
      end;
end;

function WrapLines(const S: String; W: Integer; Dest: TStrings): Integer;
var Words: TStringArray; i: Integer; Cur: String;
begin
  Words := SplitWords(S);
  Cur := '';
  for i := 0 to High(Words) do
    if (Cur <> '') and (Length(Cur) + 1 + Length(Words[i]) > W) then begin Dest.Add(Cur); Cur := Words[i]; end
    else if Cur = '' then Cur := Words[i]
    else Cur := Cur + ' ' + Words[i];
  if Cur <> '' then Dest.Add(Cur);
  Result := Dest.Count;
end;

procedure DoVotd;
var
  Heading, Txt: String;
  B, C, V, i: Integer;
  L: TStringList;
  Show: array of String;
begin
  if Bib = nil then begin ShowMessage('', ['Open a module first (Alt+O).'], @RedrawScreen); Exit; end;
  if not VotdText(Bib, Now, Heading, Txt, B, C, V) then
    begin ShowMessage('', ['This module does not have today''s verse.', 'Try another version.'], @RedrawScreen); Exit; end;
  L := TStringList.Create;
  try
    WrapLines(Txt, Max(20, Min(70, ScrW - 12)), L);
    SetLength(Show, L.Count + 3);
    Show[0] := Heading;
    Show[1] := '';
    for i := 0 to L.Count - 1 do Show[2 + i] := L[i];
    Show[L.Count + 2] := '(any key: read it in its chapter)';
  finally
    L.Free;
  end;
  ShowMessage('Verse of the day', Show, @RedrawScreen);
  GoVerse(B, C, V);
end;

function BookOfOsis(const Osis: String): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 1 to Bib^.GetBookCount do
    if SameText(Bib^.GetBookOSIS(i), Osis) then begin Result := i; Exit; end;
end;

procedure DoAids;
var
  Items: array of String;
  Idx: array of Integer;
  Order: array of Int64;
  i, j, n, sel, Bk: Integer;
  S, Mark: String;
  Tmp: Int64;
  TmpI: Integer;
begin
  if Bib = nil then begin ShowMessage('', ['Open a module first (Alt+O).'], @RedrawScreen); Exit; end;
  AidsLoad;
  n := 0;
  SetLength(Idx, Length(Aids));
  SetLength(Order, Length(Aids));
  for i := 0 to High(Aids) do
  begin
    Bk := BookOfOsis(Aids[i].Osis);
    if Bk = 0 then Continue;
    Idx[n] := i;
    Order[n] := Int64(Bk) * 1000000 + Aids[i].Chapter * 1000 + Aids[i].Verse;
    Inc(n);
  end;
  if n = 0 then
    begin ShowMessage('', ['No bookmarks, highlights or notes yet.', 'They are made in the graphical reader or in the Android app', '(and come here when the two use the same sync folder or the same settings).'], @RedrawScreen); Exit; end;
  for i := 0 to n - 2 do
    for j := i + 1 to n - 1 do
      if Order[j] < Order[i] then
      begin
        Tmp := Order[i]; Order[i] := Order[j]; Order[j] := Tmp;
        TmpI := Idx[i]; Idx[i] := Idx[j]; Idx[j] := TmpI;
      end;
  SetLength(Items, n);
  for i := 0 to n - 1 do
  begin
    with Aids[Idx[i]] do
    begin
      Mark := '';
      if Bookmark > 0 then Mark := Mark + '*';
      if Color > 0 then Mark := Mark + '#' + IntToStr(Color);
      if NoteText <> '' then Mark := Mark + ' ' + StringReplace(Copy(NoteText, 1, 50), #10, ' ', [rfReplaceAll]);
      if Tags <> '' then Mark := Mark + ' [' + Tags + ']';
      Items[i] := Bib^.GetBookName(BookOfOsis(Osis)) + ' ' + IntToStr(Chapter) + ':' + IntToStr(Verse) + '  ' + Mark;
    end;
  end;
  sel := PickList('Bookmarks (*), highlights (#colour) and notes', Items, 0, @RedrawScreen);
  if sel < 0 then Exit;
  with Aids[Idx[sel]] do
  begin
    if NoteText <> '' then
    begin
      S := NoteText;
      ShowMessage(Bib^.GetBookName(BookOfOsis(Osis)) + ' ' + IntToStr(Chapter) + ':' + IntToStr(Verse), [StringReplace(S, #10, ' ', [rfReplaceAll]), '', '(any key: read the verse)'], @RedrawScreen);
    end;
    GoVerse(BookOfOsis(Osis), Chapter, Verse);
  end;
end;

{ the plan in use: its days, the one to read next, and what to do with a day }
procedure DoPlans;
var
  Items: array of String;
  Days: TPlanDays;
  i, sel, act, Next, Total, TodayNo: Integer;
  Acts: array of String;
  Segs: TDayChaps;
  Names: array of String;
begin
  if Bib = nil then begin ShowMessage('', ['Open a module first (Alt+O).'], @RedrawScreen); Exit; end;
  if PlanActive < 0 then
  begin
    SetLength(Names, PlanCount);
    for i := 0 to PlanCount - 1 do Names[i] := PlanName(i) + ' (' + IntToStr(PlanLength(i)) + ' days)';
    sel := PickList('Reading plans: start one', Names, 0, @RedrawScreen);
    if sel < 0 then Exit;
    ShowMessage('', [PlanText(sel), '', 'Starting today.'], @RedrawScreen);
    PlanStart(sel);
  end;
  repeat
    if PlanActive < 0 then Exit;
    StatusMsg := 'Preparing the plan...';
    RedrawScreen;
    BuildPlan(PlanActive, Bib, Days);
    Total := Length(Days);
    SetLength(Items, Total);
    Next := 0;
    for i := 0 to Total - 1 do
    begin
      if DayRead(i + 1) then Items[i] := '[x] ' else begin Items[i] := '[ ] '; if Next = 0 then Next := i + 1; end;
      Items[i] := Items[i] + 'Day ' + IntToStr(i + 1) + '  ' + DayLabel(Bib, Days[i]);
    end;
    TodayNo := PlanStartDay;
    TodayNo := TodayNumber - TodayNo + 1;
    if Next = 0 then Next := 1;
    sel := PickList(PlanName(PlanActive) + ': ' + IntToStr(DaysRead) + ' of ' + IntToStr(Total) + ' days read, the plan is at day ' +
      IntToStr(Max(1, Min(Total, TodayNo))), Items, Next - 1, @RedrawScreen);
    if sel < 0 then Exit;
    SetLength(Acts, 4);
    Acts[0] := 'Read it (go to the first chapter)';
    if DayRead(sel + 1) then Acts[1] := 'Mark the day as not read' else Acts[1] := 'Mark the day as read';
    Acts[2] := 'Start today from this day';
    Acts[3] := 'Stop this plan (the progress is forgotten)';
    act := PickList('Day ' + IntToStr(sel + 1) + ': ' + DayLabel(Bib, Days[sel]), Acts, 0, @RedrawScreen);
    Segs := Days[sel];
    case act of
      0: if Length(Segs) > 0 then
           begin
           if Segs[0].V1 > 0 then GoVerse(Segs[0].B, Segs[0].C, Segs[0].V1) else begin HiBook := 0; HiChap := 0; HiVerse := 0; GotoChapter(Segs[0].B, Segs[0].C); end;
           Exit;
           end;
      1: SetDayRead(sel + 1, not DayRead(sel + 1));
      2: PlanSetStartDay(TodayNumber - sel);
      3: PlanStop;
    end;
  until False;
end;

procedure DoSyncNow;
var Msg: String;
begin
  if not SyncOn then
    begin ShowMessage('', ['Syncing is off. Settings, Sync folder... chooses the folder', 'your sync tool (Syncthing, Nextcloud, Dropbox ...) carries to your other devices.'], @RedrawScreen); Exit; end;
  SyncNow(Msg);
  ShowMessage('Sync', [Msg], @RedrawScreen);
end;

procedure DoSyncFolder;
var Dir: String;
begin
  if not PromptLine('Sync folder (empty: syncing off):', SyncFolder, @RedrawScreen, Dir) then Exit;
  Dir := Trim(Dir);
  if (Dir <> '') and not DirectoryExists(Dir) then begin ShowMessage('', ['There is no folder ' + Dir], @RedrawScreen); Exit; end;
  SetSyncFolder(Dir);
  if Dir <> '' then DoSyncNow else StatusMsg := 'Syncing is off';
end;

procedure DoCmd(Cmd: Integer);
begin
  case Cmd of
    cmBack: HistGo(-1);
    cmForward: HistGo(1);
    cmVotd: DoVotd;
    cmPlans: DoPlans;
    cmAids: DoAids;
    cmSyncNow: DoSyncNow;
    cmSyncFolder: DoSyncFolder;
    cmOpenModule: DoOpenModule;
    cmPaths: DoPaths;
    cmQuit: Quitting := True;
    cmBookChapter: GoBookChapter;
    cmCopy: DoCopyChapter;
    cmKeys: ShowKeys;
    cmAbout: ShowAbout;
    cmFind: DoFind;
    cmFindNext: FindNext(False);
    cmFindPrev: FindNext(True);
    cmResults: ShowResults;
    cmClearHi: ClearHighlight;
    cmColors: DoColors;
    cmCase: ToggleCase;
    cmRegex: ToggleRegex;
    cmFallback: DoFallbackSetting;
  end;
end;

{ ===================================================================== main loop }

procedure CheckResize;
var
  ws: TWinSize;
  m: TVideoMode;
begin
  if fpIoctl(1, TIOCGWINSZ, @ws) = 0 then
    if (ws.ws_col > 0) and ((ws.ws_col <> ScreenWidth) or (ws.ws_row <> ScreenHeight)) then
      begin
      GetVideoMode(m);
      m.Col := ws.ws_col;
      m.Row := ws.ws_row;
      SetVideoMode(m);
      UpdateScreen(True);
      Resized := True;
      end;
end;

function WaitKey: TKey;
begin
  repeat
    if KeyRead(Result) then Exit;
    if Hangup then begin Result.code := kcChar; Result.mods := []; Result.ch := 'q'; Result.n := 0; Exit; end;
    CheckResize;
    if Resized then begin Resized := False; Result.code := kcNone; Result.mods := []; Result.ch := ''; Exit; end;
    KeyWait(100);
  until False;
end;

procedure RunApp;
var
  k: TKey;
  h, i: Integer;
  c: Char;
  cmd: Integer;
begin
  Quitting := False;
  repeat
    RedrawScreen;
    k := WaitKey;
    h := Max(1, ScrH - 3);
    StatusMsg := '';
    case k.code of
      kcNone: ;
      kcEsc: begin cmd := RunMenuBar(Menus, 0, False, @RedrawScreen); DoCmd(cmd); end;
      kcF: if k.n = 10 then begin cmd := RunMenuBar(Menus, 0, False, @RedrawScreen); DoCmd(cmd); end
           else if k.n = 1 then ShowKeys
           else if k.n = 3 then FindNext(mShift in k.mods);
      kcLeft: if mAlt in k.mods then HistGo(-1) else PrevChapter;
      kcRight: if mAlt in k.mods then HistGo(1) else NextChapter;
      kcUp: if Top > 0 then Dec(Top);
      kcDown: if Top < High(Lines) - h + 1 then Inc(Top);
      kcPgUp: Top := Max(0, Top - h);
      kcPgDn: Top := Max(0, Min(High(Lines) - h + 1, Top + h));
      kcHome: Top := 0;
      kcEnd: Top := Max(0, High(Lines) - h + 1);
      kcChar: if (Length(k.ch) = 1) then
        begin
        c := UpCase(k.ch[1]);
        if mAlt in k.mods then
          begin
          if c = 'B' then GoBookChapter
          else if c = 'V' then DoVotd
          else if c = 'P' then DoPlans
          else if c = 'N' then DoAids
          else if c = 'O' then DoOpenModule
          else if c = 'C' then DoCopyChapter
          else
            begin
            cmd := cmNone;
            for i := 0 to High(Menus) do
              if MnemonicOf(Menus[i].Title) = c then
                begin cmd := RunMenuBar(Menus, i, True, @RedrawScreen); Break; end;
            DoCmd(cmd);
            end;
          end
        else if (k.mods = []) and (c = 'Q') then Quitting := True
        else if (k.mods = []) and (k.ch = '[') then HistGo(-1)
        else if (k.mods = []) and (k.ch = ']') then HistGo(1)
        else if (k.mods = []) and (k.ch = '/') then DoFind
        else if (k.mods = []) and (k.ch = 'n') then FindNext(False)
        else if (k.mods = []) and (k.ch = 'N') then FindNext(True);
        end;
    end;
  until Quitting;
end;

{ ===================================================================== startup }

procedure ClampPosition;
begin
  if Bib = nil then Exit;
  if CurBook < 1 then CurBook := 1;
  if CurBook > Bib^.GetBookCount then CurBook := Bib^.GetBookCount;
  if CurChap < 1 then CurChap := 1;
  if CurChap > Bib^.GetChapterCount(CurBook) then CurChap := Bib^.GetChapterCount(CurBook);
end;

var
  Failure: String;
begin
  if (IsATTY(0) = 0) or (IsATTY(1) = 0) then
    begin
    WriteLn(StdErr, 'mkbiblet: standard input and output must be a terminal');
    Halt(1);
    end;
  InitColors;
  LoadColors;
  SearchCase := GetSetting('search.case', '0') = '1';
  SearchRegex := GetSetting('search.regex', '0') = '1';
  HiRegex := False; HiCase := False;
  Re := TRegExpr.Create;
  LastSearch := GetSetting('search.text', '');
  LastScope := 0; HitCount := 0; HitIdx := -1; SearchTerm := '';
  BuildMenus;
  Paths := LoadPaths;
  Bib := nil; ModSpec := ''; CurBook := 1; CurChap := 1; StatusMsg := '';
  if ParamCount >= 1 then ModSpec := ParamStr(1) else LoadLast(ModSpec, CurBook, CurChap);
  if ModSpec <> '' then
    begin
    Bib := NewBibObj(ModSpec);
    if Bib^.OpenBible <> bibOk then begin FreeBibObj(Bib); Bib := nil; ModSpec := ''; end;
    end;
  ClampPosition;
  Failure := '';
  if SyncOn then SyncNow(Failure);          { the folder of the other devices is merged in at the start }
  Failure := '';
  InitVideo;
  KeysInit;
  try
    try
      if Bib <> nil then LoadChapter;
      RunApp;
      if Bib <> nil then SaveLast(ModSpec, CurBook, CurChap);
    except
      on E: Exception do Failure := E.ClassName + ': ' + E.Message;
    end;
  finally
    KeysDone;
    DoneVideo;
  end;
  if Bib <> nil then begin Bib^.CloseBible; FreeBibObj(Bib); end;
  if Failure <> '' then begin WriteLn(StdErr, 'mkbiblet: ', Failure); Halt(2); end;
  Write(#27'[2J'#27'[H');
end.
