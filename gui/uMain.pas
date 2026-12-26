unit uMain;
{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, Graphics, Forms, Controls, StdCtrls, ExtCtrls, Menus, Clipbrd, LCLType, Math, Dialogs,
  BGRABitmap, BGRABitmapTypes, BGRAVirtualScreen, BCButton, BCTypes,
  LazUTF8, Types, RegExpr, uTheme, uAboutDlg, uDialogs,
  MKBibMod, MKBibAbs, MKBibAny, MKBibMkp, MKBibDic, MKDicAny, mkbiblecfg, mkbiblescan, mkbiblerepo, mkbibaids, mkbibversion, mkbibfind, mkbibfuzzy, mkbibsearch, mkbibtopics, mkbibcache, mkbibinter, mkbibword, mkbibvotd, mkbibsync;

type
  TTokKind = (tkWord, tkNum, tkHead, tkBreak, tkGap, tkNote, tkSNum);
  TTok = record
    Txt: String;
    Kind: TTokKind;
    Red, Ital, Bold, Mark, Glue: Boolean;   { Glue: no space before it (punctuation right after a word) }
    Strong: String;          { Strong's numbers of the word, 'H7225 G26' }
    Note: String;            { tkNote: the footnote text, or the cross references (separated by ';') }
    NoteX: Boolean;          { tkNote: a cross reference note }
    Ref: Integer;            { verse number, or the index of a search hit }
    Col: Integer;            { the column of a parallel view (0 the version of the tab) }
    Sub: Boolean;            { interlinear: the original word is shown under this word (the first word of a phrase with one number) }
  end;
  TRun = record
    X, Y, W: Integer;
    Hard: Boolean;           { starts a new line of its own (not a soft wrap) }
    T: TTok;
  end;


  TMenuItemDef = record
    Cap, Key: String;
    Cmd: Integer;
    Sep: Boolean;
  end;
  TSelPos = record
    Run, Ch: Integer;
  end;

  THit = record
    B, C, V: Integer;
    Txt: String;
    Src: String;                    { search of all Bibles: the Bibles that have the words in this verse }
  end;

  { where a search matched inside a verse text (1 based position and length in bytes) }
  TSpan = record
    P, L: Integer;
  end;
  TSpans = array of TSpan;

  { one open tab: what the reading area shows (the form keeps the live copy of the active tab's values) }
  TTab = class
  public
    Bib: AbsBibPtr;             { shared with the other tabs that show the same module }
    ModSpec, ModName, Short: String;
    Book, Chap, ScrollY: Integer;
    SearchMode: Boolean;
    HitTerm, HitInfo: String;
    HitFuzzy: Boolean;
    HitFlags: Integer;
    Hits: array of THit;
    PendV: Integer;             { verse to scroll to the first time the tab is shown }
    HistB, HistC: array of Integer;     { the chapters read in this tab, for Back and Forward }
    HistPos: Integer;
  end;

  TClosedTab = record
    Spec: String;
    Book, Chap, ScrollY, Index: Integer;
  end;

  TOpenMod = record
    Spec: String;
    Bib: AbsBibPtr;
    Refs: Integer;
  end;

  { TMainForm }
  TMainForm = class(TForm)
  private
    Top_: TPanel;
    MenuBar, Drop, LocBox, Pane, TabBar, ChipBar: TBGRAVirtualScreen;
    BtnMod, BtnPrev, BtnNext, BtnLoc, BtnCopy, BtnSmaller, BtnBigger: TBCButton;
    LocBook, LocHoverB, LocHoverC: Integer;
    LocEntered: Boolean;
    LocBRects: array[1..66] of TRect;
    LocCRects: array of TRect;
    DictG, DictH: AbsDictPtr;
    DictGSpec, DictHSpec: String;
    HoverRun: Integer;
    CopyNums: Boolean;        { include verse numbers when copying }
    ShowXrefs: Boolean;       { show the cross reference marks in the text }
    VerseLines: Boolean;      { every verse starts on a new line }
    StrongColor: Boolean;     { the words that carry a Strong's number are in blue }
    StrongNums: Boolean;      { the Strong's numbers are shown after their words }
    Interlinear: Boolean;     { the original word (Greek, Hebrew) under each word that has a Strong's number }
    InterTrans: Boolean;      { with its transliteration }
    InterCache: TStringList;  { 'G26' -> 'ἀγάπη' + tab + 'agapē' }
    MenuTitles: array of String;
    MenuRects: array of TRect;
    MenuOpen, MenuHover, DropHover: Integer;
    DropItems: array of TMenuItemDef;
    DropEntered: Boolean;
    SelA, SelB, SelAnchor: TSelPos;
    HasSel, Selecting, Moved: Boolean;
    DownX, DownY: Integer;
    SearchBox: TPanel;
    SearchEd: TEdit;
    TitleLbl: TLabel;
    Pop: TPopupMenu;
    Mods: TModEntries;
    Theme: TTheme;
    Dark: Boolean;
    Bib: AbsBibPtr;
    ModSpec, ModName: String;
    CurBook, CurChap: Integer;
    FontSize, FontBase: Integer;   { pixels on this screen / at 96 dpi }
    SerifName, SansName, ReadFont: String;
    Toks: array of TTok;
    Runs: array of TRun;
    ContentH, ScrollY: Integer;
    VerseY: array of Integer;
    VerseColor: array of Integer;      { highlight colour of each verse of the chapter (0 none) }
    VerseMark: array of String;        { ★ for a bookmark, ✎ for a note, after the verse number }
    SearchMode: Boolean;
    Hits: array of THit;
    HitTerm, HitInfo: String;     { what the shown hits were searched for, and how (scope, options) }
    HitFlags: Integer;
    HitSuggest: TSuggestions;     { "did you mean": other searches, shown above the hits when nothing (or not everything) was found }
    Vocab: TVocab;                { the words of the open module, for HitSuggest }
    VocabSpec: String;
    SrchPopular: Boolean;           { well known verses first }
    SrchAll: Boolean;               { search all the Bibles that are installed, not only the open one }
    HitAllN: Integer;               { how many Bibles the last search of all of them looked in }
    HitTopic: String;               { the search was a subject (Anxiety): the first HitTopicN hits are about it }
    HitTopicN: Integer;
    SrchWithin: Boolean;            { a new search looks only in the verses of the last one }
    HitExtra: array of String;      { the searches made within the results (HitTerm is the first search) }
    HitFuzzy, SrchFuzzy: Boolean;   { the phrase in quotes was matched loosely (no verse has it as typed) }
    SrchScope, SrchFlags: Integer;   { the search options in use: scope 0 Bible, 1 OT, 2 NT, 3 this book; flags 1 case, 2 words, 4 regex }
    Tabs: TList;
    ActiveTab: Integer;
    TabRects, TabClose: array of TRect;
    ChipRects: array of TRect;       { the search chips (scope, options, order) and what each one is: 0..9 scope, 20 Starts, 21 Words, 22 Regex, 23 Case, 30 well known first }
    ChipIds: array of Integer;
    PlusRect: TRect;
    TabHover, CloseHover: Integer;
    Reg: array of TOpenMod;
    Closed: array of TClosedTab;     { closed tabs, the last one closed at the end }
    DragFrom, DragX: Integer;
    HistB, HistC: array of Integer;
    HistPos: Integer;
    InHist: Boolean;
    TabDragging: Boolean;
    ParSpec: array of String;    { the other versions of the parallel view (at most two) }
    ParBib: array of AbsBibPtr;
    TokBib: AbsBibPtr;           { the module AddVerseToks reads the markup of }
    TokCol: Integer;
    ModMode: Integer;         { 0: the module list replaces the module of this tab, 1: opens the location in a new tab, 2: chooses the search fallback Bible }
    PendB, PendC, PendV: Integer;
    PaneMenu: TPopupMenu;
    procedure ShowOnce(Sender: TObject);
    procedure StrongTimer(Sender: TObject);
    procedure NoteTimer(Sender: TObject);
    procedure OpenLoc;
    procedure LocRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure LocMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure LocLeave(Sender: TObject);
    procedure LocUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure LocLayout;
    procedure LocClick(Sender: TObject);
    procedure BuildMenus;
    procedure OpenMenu(Idx: Integer);
    procedure CloseDrop;
    procedure DoCommand(Cmd: Integer);
    procedure MenuBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure MenuBarMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure MenuBarMouseLeave(Sender: TObject);
    procedure MenuBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure DropRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure DropMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure DropMouseLeave(Sender: TObject);
    procedure DropMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure PaneMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure PaneMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure PaneDblClick(Sender: TObject);
    function MeasureRun(const R: TRun; const Txt: String): Integer;
    function HitPos(X, Y: Integer): TSelPos;
    function SelText: String;
    procedure ClearSel;
    procedure CopySelection;
    procedure DoDownload;
    procedure FirstRun;
    procedure FirstRunAsync(Data: PtrInt);
    procedure DoPaths;
    procedure DoStrongsDict;
    procedure CopyChapter;
    procedure ShowStrongs(RunIdx, SX, SY: Integer);
    procedure ShowNote(RunIdx, SX, SY: Integer);
    function RunAt(X, Y: Integer): Integer;
    function AutoDict(const Feature: String): String;
    function OpenDict(var D: AbsDictPtr; var Spec: String; const SettingKey, Feature: String): Boolean;
    procedure DoFont;
    procedure BuildUI;
    procedure StyleButton(B: TBCButton; Accent: Boolean);
    procedure ApplyTheme;
    procedure DoResize(Sender: TObject);
    procedure PaneRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure PaneWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
    procedure PaneMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure SearchKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure SearchEnter(Sender: TObject);
    procedure ShowRecent;
    procedure RecentClick(Sender: TObject);
    procedure StrongsSearch(const Term, Num: String);
    procedure StrongFind(const Num: String);
    procedure StrongStudy(const Num: String);
    procedure DoVotd;
    procedure DoSync;
    procedure SyncQuiet;
    procedure SyncChanged(Sender: TObject);
    procedure AppActivated(Sender: TObject);
    procedure VotdAsync(Data: PtrInt);
    function HitCap: Integer;
    procedure WarmCaches;
    procedure RankHitList;
    function SrcLabel(const Src: String): String;
    function AllBibleSearch(const Term: String; B1, B2: Integer): Boolean;
    procedure AddTopicHits(const Term: String; B1, B2: Integer; Partial: Boolean);
    procedure SearchExit(Sender: TObject);
    function SearchText: String;
    procedure ModClick(Sender: TObject);
    procedure ModPicked(Sender: TObject);
    procedure PrevClick(Sender: TObject);
    procedure NextClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure ThemeClick(Sender: TObject);
    procedure SmallerClick(Sender: TObject);
    procedure BiggerClick(Sender: TObject);
    function PickFont(const Wanted: array of String; const Fallback: String): String;
    function OpenModule(const Spec: String): Boolean;
    procedure GoChapter(B, C: Integer);
    procedure GoVerse(B, C, V: Integer);
    procedure LoadChapterToks;
    procedure AddVerseToks(const Raw: String; V: Integer);
    procedure AddPlainToks(const S: String; Ref: Integer);
    procedure LayoutRuns;
    procedure RunSearch(const Term: String);
    procedure ScopeToText(Id: Integer);
    function TermScope: Integer;
    procedure RefineHits(const Term: String);
    procedure AddParallel(const Spec: String);
    procedure ClearParallel;
    function ParallelOn: Boolean;
    procedure LoadParallelToks;
    function StrongPixel: TColor;
    function InterOf(const Strong: String; out Lemma, Trans: String): Boolean;
    procedure MakeSuggestions(const Term: String);
    function KjvFallback(const Term: String; Multi: Boolean; const Items: TFindItems; B1, B2: Integer; out KName: String; const Strong: String = ''): Boolean;
    procedure ClampScroll;
    procedure Redraw;
    function AcquireBib(const Spec: String): AbsBibPtr;
    procedure ReleaseBib(B: AbsBibPtr);
    procedure ModNames(B: AbsBibPtr; const Spec: String; out ADesc, AShort: String);
    procedure UpdateModCaption;
    procedure HistGo(Delta: Integer);
    procedure SaveTabState;
    procedure LoadTabState;
    procedure ActivateTab(I: Integer);
    function NewTab(const Spec: String; B, C, V, AScroll: Integer; SwitchTo: Boolean): Boolean;
    procedure CloseTab(I: Integer);
    procedure MoveTab(From, ToIdx: Integer);
    procedure ReopenTab;
    function TabTitle(I: Integer): String;
    procedure TabBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure TabBarMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure TabBarMouseLeave(Sender: TObject);
    procedure ChipBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
    procedure ChipBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure TabBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure TabBarMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure ShowHits;
    procedure ShowModList;
    procedure ShowPaneMenu(X, Y: Integer);
    procedure MenuNewTabHere(Sender: TObject);
    procedure MenuOtherVersion(Sender: TObject);
    procedure MenuCompare(Sender: TObject);
    procedure MenuBookmark(Sender: TObject);
    procedure MenuHighlight(Sender: TObject);
    procedure MenuNote(Sender: TObject);
    procedure MenuTags(Sender: TObject);
    procedure LoadVerseAids;
    procedure AidsChanged;
    procedure DoAids;
    procedure RefOpen(B, C, V: Integer; InNewTab: Boolean);
    procedure SaveState;
    function MeasureText(const S: String; Size: Integer; Bold, Ital: Boolean; Serif: Boolean): Integer;
  public
    constructor Create(TheOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

function TopH: Integer; begin Result := S_(60); end;
function ColMax: Integer; begin Result := S_(700); end;
function TabH: Integer; begin Result := S_(36); end;

var
  Mz: TBGRABitmap;
  Hinting: Boolean = True;

const
  SearchHint = 'Search the Bible…';
  cmNewTab = 20; cmCloseTab = 21; cmReopenTab = 22;

{ ------------------------------------------------------------------ construction }

constructor TMainForm.Create(TheOwner: TComponent);
var
  Cur: String;
  B, C, N, i, P2: Integer;
  Def: TStringArray;
begin
  inherited CreateNew(TheOwner);
  Scaled := False;
  { the application icon (gui/mkbible.ico, built in as MAINICON) for the window }
  try
    Application.Icon.LoadFromResourceName(HInstance, 'MAINICON');
    Icon.Assign(Application.Icon);
  except
    { no built-in icon: the window keeps the default one }
  end;
  Caption := 'mkbible';
  Sc := Max(1.0, Screen.PixelsPerInch / 96);
  Width := S_(1120); Height := S_(740);
  Position := poScreenCenter;
  KeyPreview := True;
  OnKeyDown := @FormKey;
  OnResize := @DoResize;
  Mz := TBGRABitmap.Create(1, 1);
  ReadFont := GetSetting('gui.font', '');
  if (ReadFont <> '') and (Screen.Fonts.IndexOf(ReadFont) >= 0) then SerifName := ReadFont
  else begin ReadFont := ''; SerifName := PickFont(['Noto Serif', 'Georgia', 'Cambria', 'Liberation Serif', 'DejaVu Serif', 'Times New Roman'], 'serif'); end;
  SansName := PickFont(['Lato', 'Segoe UI', 'Cantarell', 'Noto Sans', 'DejaVu Sans', 'Arial'], 'sans');
  FontBase := Max(13, Min(32, StrToIntDef(GetSetting('gui.fontsize', '19'), 19)));
  FontSize := S_(FontBase);
  Dark := GetSetting('gui.dark', '0') = '1';
  Bib := nil;
  Tabs := TList.Create; ActiveTab := -1; DragFrom := -1; TabDragging := False; TabHover := -1; CloseHover := -1; ModMode := 0;
  DictG := nil; DictH := nil; HoverRun := -1;
  AidsLoad;
  CopyNums := GetSetting('gui.copy.numbers', '1') = '1';
  ShowXrefs := GetSetting('gui.xrefs', '1') = '1';
  VerseLines := GetSetting('gui.verselines', '0') = '1';
  SetLength(ParBib, 0); SetLength(ParSpec, 0);
  TokBib := nil; TokCol := 0;
  StrongColor := GetSetting('gui.strong.color', '0') = '1';
  StrongNums := GetSetting('gui.strong.nums', '0') = '1';
  Interlinear := GetSetting('gui.inter', '0') = '1';
  InterTrans := GetSetting('gui.inter.trans', '0') = '1';
  InterCache := TStringList.Create; InterCache.Sorted := True; InterCache.Duplicates := dupIgnore;
  SrchScope := Max(0, Min(ScopeLast, StrToIntDef(GetSetting('gui.search.scope', '0'), 0)));
  SrchPopular := GetSetting('gui.search.popular', '1') <> '0';
  SrchAll := GetSetting('gui.search.all', '0') = '1';
  SrchFlags := 0;       { Match case / Whole words / Regular expression start off in every session }
  CurBook := 1; CurChap := 1;
  BuildUI;
  ApplyTheme;
  { a first run has no module folders yet: start with the places downloaded and installed modules go }
  if Length(LoadPaths) = 0 then
    begin
    SetLength(Def, 0);
    SetLength(Def, 2);
    Def[0] := SwordInstallDir;
    Def[1] := LocalModuleDir;
{$IFNDEF WINDOWS}
    if DirectoryExists('/usr/share/sword') then begin SetLength(Def, 3); Def[2] := '/usr/share/sword'; end;
{$ENDIF}
    SavePaths(Def);
    end;
  { the tabs of last time; else one tab with the last module }
  N := StrToIntDef(GetSetting('gui.tabs', '0'), 0);
  for i := 1 to N do
    begin
    Cur := GetSetting('gui.tab.' + IntToStr(i), '');
    P2 := LastDelimiter('|', Cur);
    if P2 > 0 then
      begin
      C := StrToIntDef(Copy(Cur, P2 + 1, 20), 1);
      Cur := Copy(Cur, 1, P2 - 1);
      P2 := LastDelimiter('|', Cur);
      if P2 > 0 then begin B := StrToIntDef(Copy(Cur, P2 + 1, 20), 1); Cur := Copy(Cur, 1, P2 - 1); end else B := 1;
      if Cur <> '' then NewTab(Cur, B, C, 0, 0, False);
      end;
    end;
  if Tabs.Count > 0 then
    ActivateTab(Max(0, Min(Tabs.Count - 1, StrToIntDef(GetSetting('gui.tab.active', '1'), 1) - 1)))
  else
    begin
    Cur := GetSetting('gui.module', '');
    B := StrToIntDef(GetSetting('gui.book', '1'), 1);
    C := StrToIntDef(GetSetting('gui.chapter', '1'), 1);
    if Cur = '' then LoadLast(Cur, B, C);
    NewTab('', 1, 1, 0, 0, True);
    if (Cur <> '') and OpenModule(Cur) then GoChapter(B, C);
    end;
  DoResize(nil);
  OnShow := @ShowOnce;
end;

procedure TMainForm.StrongTimer(Sender: TObject);
var
  CC: Integer;
begin
  (Sender as TTimer).Enabled := False;
  for CC := 0 to High(Runs) do
    if Runs[CC].T.Strong <> '' then begin ShowStrongs(CC, Runs[CC].X, Runs[CC].Y - ScrollY + 40); Break; end;
end;

procedure TMainForm.NoteTimer(Sender: TObject);
var
  CC, Want: Integer;
begin
  (Sender as TTimer).Enabled := False;
  Want := (Sender as TTimer).Tag;
  for CC := 0 to High(Runs) do
    if (Runs[CC].T.Kind = tkNote) and (Runs[CC].T.NoteX = (Want = 2)) then
      begin ShowNote(CC, Runs[CC].X, Runs[CC].Y - ScrollY + 40); Break; end;
end;

{ the plain text of the installed Bibles is made ready in the background, so that the first search of each is quick too }
procedure TMainForm.WarmCaches;
var
  Arr: TModEntries;
  Paths: TStringArray;
  Specs: array of String;
  i: Integer;
begin
  Paths := LoadPaths;
  SetLength(Arr, 0);
  for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
  SetLength(Specs, Length(Arr));
  for i := 0 to High(Arr) do Specs[i] := Arr[i].Spec;
  WarmTextCaches(Specs);
end;

procedure TMainForm.ShowOnce(Sender: TObject);
var
  B, CC: Integer;
  Saved, One: String;
begin
  OnShow := nil;
  if Pane.CanFocus then Pane.SetFocus;
  Application.QueueAsyncCall(@FirstRunAsync, 0);
  Application.OnActivate := @AppActivated;
  if SyncOn then SyncQuiet;
  if GetSetting('gui.votd', '0') = '1' then Application.QueueAsyncCall(@VotdAsync, 0);
  { the parallel versions of the last time }
  Saved := GetSetting('gui.parallel', '');
  while (Saved <> '') and (Length(ParBib) < 2) do
    begin
    if Pos(';', Saved) > 0 then begin One := Copy(Saved, 1, Pos(';', Saved) - 1); Delete(Saved, 1, Pos(';', Saved)); end
    else begin One := Saved; Saved := ''; end;
    if (One <> '') and FileExists(One) then AddParallel(One);
    end;
  if Length(ParBib) > 0 then begin LoadChapterToks; LayoutRuns; Redraw; end;
  WarmCaches;
  { options for trying it out: --dark, --search WORD, --chapter BOOK CHAPTER }
  for B := 1 to ParamCount do
    begin
    if ParamStr(B) = '--dark' then begin Dark := True; ApplyTheme; end;
    if ParamStr(B) = '--goto' then OpenLoc;
    if (ParamStr(B) = '--menu') and (B < ParamCount) then OpenMenu(StrToIntDef(ParamStr(B + 1), 0));
    if ParamStr(B) = '--select' then
      begin
      if Length(Runs) > 10 then
        begin
        SelA.Run := 4; SelA.Ch := 2; SelB.Run := 24; SelB.Ch := 3; HasSel := True; Redraw;
        end;
      end;
    if (ParamStr(B) = '--dialog') and (B < ParamCount) then
      case ParamStr(B + 1) of
        'font': DoFont;
        'paths': DoPaths;
        'download': DoDownload;
        'dict': DoCommand(40);
        'about': DoCommand(11);
        'modules': DoCommand(41);
        'aids': DoCommand(42);
        'plans': DoCommand(51);
        'votd': DoCommand(54);
        'sync': DoCommand(56);
        'study': StrongStudy('G2316');
        'compare': begin PendB := CurBook; PendC := CurChap; PendV := 16; MenuCompare(nil); end;
        'note': begin PendB := CurBook; PendC := CurChap; PendV := 4; MenuNote(nil); end;
        'keys': DoCommand(10);
      end;
    if ParamStr(B) = '--strong' then
      with TTimer.Create(Self) do
        begin
        Interval := 1500;
        OnTimer := @StrongTimer;
        end;
    if (ParamStr(B) = '--note') or (ParamStr(B) = '--xref') then
      with TTimer.Create(Self) do
        begin
        Interval := 1500;
        if ParamStr(B) = '--xref' then Tag := 2 else Tag := 1;
        OnTimer := @NoteTimer;
        end;
    if (ParamStr(B) = '--search') and (B < ParamCount) then begin Hinting := False; SearchEd.Font.Color := Theme.Text; SearchEd.Text := ParamStr(B + 1); RunSearch(ParamStr(B + 1)); end;
    if (ParamStr(B) = '--chapter') and (B + 1 < ParamCount) then GoChapter(StrToIntDef(ParamStr(B + 1), 1), StrToIntDef(ParamStr(B + 2), 1));
    end;
end;

destructor TMainForm.Destroy;
var
  i: Integer;
begin
  FreeAndNil(Vocab);
  SaveState;
  for i := 0 to Tabs.Count - 1 do TTab(Tabs[i]).Free;
  Tabs.Free;
  for i := 0 to High(Reg) do
    if Reg[i].Bib <> nil then begin Reg[i].Bib^.CloseBible; FreeBibObj(Reg[i].Bib); end;
  SetLength(Reg, 0);
  Bib := nil;
  FreeDictObj(DictG);
  FreeDictObj(DictH);
  Mz.Free;
  inherited Destroy;
end;

function TMainForm.PickFont(const Wanted: array of String; const Fallback: String): String;
var
  i: Integer;
begin
  Result := Fallback;
  for i := 0 to High(Wanted) do
    if Screen.Fonts.IndexOf(Wanted[i]) >= 0 then begin Result := Wanted[i]; Exit; end;
end;

procedure TMainForm.StyleButton(B: TBCButton; Accent: Boolean);
begin
  StyleBtn(B, Theme, Accent);
end;

procedure TMainForm.BuildUI;

  function MakeBtn(const Cap: String; W: Integer; Click: TNotifyEvent): TBCButton;
  begin
    Result := TBCButton.Create(Self);
    Result.Parent := Top_;
    Result.Caption := Cap;
    Result.Width := W;
    Result.Height := S_(36);
    Result.OnClick := Click;
  end;

begin
  Top_ := TPanel.Create(Self);
  Top_.Parent := Self;
  Top_.Align := alTop;
  Top_.Height := TopH;
  Top_.BevelOuter := bvNone;
  MenuBar := TBGRAVirtualScreen.Create(Self);
  MenuBar.Parent := Self;
  MenuBar.Align := alTop;
  MenuBar.Height := S_(34);
  MenuBar.OnRedraw := @MenuBarRedraw;
  MenuBar.OnMouseMove := @MenuBarMouseMove;
  MenuBar.OnMouseLeave := @MenuBarMouseLeave;
  MenuBar.OnMouseUp := @MenuBarMouseUp;
  TabBar := TBGRAVirtualScreen.Create(Self);
  TabBar.Parent := Self;
  TabBar.Align := alTop;
  TabBar.Height := TabH;
  TabBar.OnRedraw := @TabBarRedraw;
  TabBar.OnMouseMove := @TabBarMouseMove;
  TabBar.OnMouseLeave := @TabBarMouseLeave;
  TabBar.OnMouseUp := @TabBarMouseUp;
  TabBar.OnMouseDown := @TabBarMouseDown;
  ChipBar := TBGRAVirtualScreen.Create(Self);
  ChipBar.Parent := Self;
  ChipBar.Align := alTop;
  ChipBar.Height := S_(40);
  ChipBar.Visible := False;
  ChipBar.Top := 10000;                    { below the other bars, above the text }
  ChipBar.OnRedraw := @ChipBarRedraw;
  ChipBar.OnMouseUp := @ChipBarMouseUp;
  Pane := TBGRAVirtualScreen.Create(Self);
  Pane.Parent := Self;
  Pane.Align := alClient;
  Pane.OnRedraw := @PaneRedraw;
  Pane.OnMouseWheel := @PaneWheel;
  Pane.OnMouseUp := @PaneMouseUp;
  Pane.OnMouseDown := @PaneMouseDown;
  Pane.OnMouseMove := @PaneMouseMove;
  Pane.OnDblClick := @PaneDblClick;
  Pane.Cursor := crIBeam;
  BtnMod := MakeBtn('Open module', S_(230), @ModClick);
  BtnPrev := MakeBtn('‹', S_(40), @PrevClick);
  BtnLoc := MakeBtn('Go to…', S_(220), @LocClick);
  BtnNext := MakeBtn('›', S_(40), @NextClick);
  BtnCopy := MakeBtn('Copy', S_(64), @CopyClick);
  BtnSmaller := MakeBtn('A−', S_(44), @SmallerClick);
  BtnBigger := MakeBtn('A+', S_(44), @BiggerClick);
  TitleLbl := TLabel.Create(Self);
  TitleLbl.Parent := Top_;
  TitleLbl.AutoSize := True;
  SearchBox := TPanel.Create(Self);
  SearchBox.Parent := Top_;
  SearchBox.BevelOuter := bvNone;
  SearchBox.Width := S_(230);
  SearchBox.Height := S_(36);
  SearchEd := TEdit.Create(Self);
  SearchEd.Parent := SearchBox;
  SearchEd.BorderStyle := bsNone;
  SearchEd.OnEnter := @SearchEnter;
  SearchEd.OnExit := @SearchExit;
  SearchEd.OnKeyDown := @SearchKey;
  Pop := TPopupMenu.Create(Self);
  PaneMenu := TPopupMenu.Create(Self);
  Drop := TBGRAVirtualScreen.Create(Self);
  Drop.Parent := Self;
  Drop.Visible := False;
  Drop.OnRedraw := @DropRedraw;
  Drop.OnMouseMove := @DropMouseMove;
  Drop.OnMouseLeave := @DropMouseLeave;
  Drop.OnMouseUp := @DropMouseUp;
  LocBox := TBGRAVirtualScreen.Create(Self);
  LocBox.Parent := Self;
  LocBox.Visible := False;
  LocBox.OnRedraw := @LocRedraw;
  LocBox.OnMouseMove := @LocMove;
  LocBox.OnMouseLeave := @LocLeave;
  LocBox.OnMouseUp := @LocUp;
  MenuBar.Top := 0;
  TabBar.Top := MenuBar.Height;
  Top_.Top := MenuBar.Height + TabBar.Height;
  MenuOpen := -1; MenuHover := -1; DropHover := -1;
  BuildMenus;
end;

procedure TMainForm.ApplyTheme;
begin
  if Dark then Theme := DarkTheme else Theme := LightTheme;
  Theme.SansName := SansName;
  Color := Theme.Bg;
  Top_.Color := Theme.Bg;
  SearchBox.Color := Theme.Panel;
  SearchEd.Color := Theme.Panel;
  if Hinting then begin SearchEd.Text := SearchHint; SearchEd.Font.Color := Theme.Muted; end else SearchEd.Font.Color := Theme.Text;
  SearchEd.Font.Name := SansName;
  SearchEd.Font.Size := 11;
  TitleLbl.Font.Name := SansName;
  TitleLbl.Font.Size := 15;
  TitleLbl.Font.Style := [fsBold];
  TitleLbl.Font.Color := Theme.Text;
  StyleButton(BtnMod, True);
  StyleButton(BtnPrev, False);
  StyleButton(BtnLoc, False);
  StyleButton(BtnNext, False);
  StyleButton(BtnCopy, False);
  StyleButton(BtnSmaller, False);
  StyleButton(BtnBigger, False);
  Redraw;
end;

procedure TMainForm.DoResize(Sender: TObject);
var
  X, Y, H: Integer;
begin
  H := S_(36);
  Y := (TopH - H) div 2;
  BtnMod.SetBounds(S_(16), Y, S_(230), H);
  BtnPrev.SetBounds(S_(16) + S_(230) + S_(20), Y, S_(40), H);
  BtnLoc.SetBounds(BtnPrev.Left + S_(44), Y, S_(220), H);
  BtnNext.SetBounds(BtnLoc.Left + S_(224), Y, S_(40), H);
  TitleLbl.Left := BtnNext.Left + S_(56);
  TitleLbl.Top := (TopH - TitleLbl.Height) div 2;
  X := ClientWidth - S_(16);
  X := X - BtnBigger.Width; BtnBigger.SetBounds(X, Y, BtnBigger.Width, H);
  X := X - S_(4) - BtnSmaller.Width; BtnSmaller.SetBounds(X, Y, BtnSmaller.Width, H);
  X := X - S_(8) - BtnCopy.Width; BtnCopy.SetBounds(X, Y, BtnCopy.Width, H);
  X := X - S_(12) - SearchBox.Width; SearchBox.SetBounds(X, Y, SearchBox.Width, H);
  SearchEd.SetBounds(S_(14), (H - SearchEd.Height) div 2, SearchBox.Width - S_(28), SearchEd.Height);
  LayoutRuns;
  Redraw;
end;

{ ------------------------------------------------------------------ the module and the chapter }

{ ------------------------------------------------------------------ open modules, shared by the tabs that show them }

function TMainForm.AcquireBib(const Spec: String): AbsBibPtr;
var
  i: Integer;
  NB: AbsBibPtr;
begin
  Result := nil;
  for i := 0 to High(Reg) do
    if Reg[i].Spec = Spec then begin Inc(Reg[i].Refs); Result := Reg[i].Bib; Exit; end;
  NB := NewBibObj(Spec);
  if NB^.OpenBible <> bibOk then begin FreeBibObj(NB); Exit; end;
  SetLength(Reg, Length(Reg) + 1);
  Reg[High(Reg)].Spec := Spec;
  Reg[High(Reg)].Bib := NB;
  Reg[High(Reg)].Refs := 1;
  Result := NB;
end;

procedure TMainForm.ReleaseBib(B: AbsBibPtr);
var
  i, j: Integer;
begin
  if B = nil then Exit;
  for i := 0 to High(Reg) do
    if Reg[i].Bib = B then
      begin
      Dec(Reg[i].Refs);
      if Reg[i].Refs <= 0 then
        begin
        B^.CloseBible;
        FreeBibObj(B);
        for j := i to High(Reg) - 1 do Reg[j] := Reg[j + 1];
        SetLength(Reg, Length(Reg) - 1);
        end;
      Exit;
      end;
end;

procedure TMainForm.ModNames(B: AbsBibPtr; const Spec: String; out ADesc, AShort: String);
begin
  if B = nil then begin ADesc := ''; AShort := 'New tab'; Exit; end;
  ADesc := B^.GetDescription;
  if ADesc = '' then ADesc := B^.GetName;
  if ADesc = '' then ADesc := ExtractFileName(Spec);
  AShort := Trim(B^.GetName);
  if AShort = '' then AShort := ChangeFileExt(ExtractFileName(Spec), '');
  if UTF8Length(AShort) > 14 then AShort := UTF8Copy(AShort, 1, 13) + '…';
end;

procedure TMainForm.UpdateModCaption;
begin
  if Bib = nil then begin BtnMod.Caption := 'Open module'; BtnMod.Hint := ''; Exit; end;
  if UTF8Length(ModName) > 25 then BtnMod.Caption := UTF8Copy(ModName, 1, 24) + '…' else BtnMod.Caption := ModName;
  BtnMod.Hint := ModName;
  BtnMod.ShowHint := True;
end;

function TMainForm.OpenModule(const Spec: String): Boolean;
var
  NB: AbsBibPtr;
  Short: String;
begin
  Result := False;
  NB := AcquireBib(Spec);
  if NB = nil then Exit;
  if Bib <> nil then ReleaseBib(Bib);
  Bib := NB;
  ModSpec := Spec;
  ModNames(Bib, Spec, ModName, Short);
  if (ActiveTab >= 0) and (ActiveTab < Tabs.Count) then TTab(Tabs[ActiveTab]).Short := Short;
  UpdateModCaption;
  SearchMode := False;
  CurBook := 1; CurChap := 1;
  Result := True;
end;

{ ------------------------------------------------------------------ tabs }

procedure TMainForm.SaveTabState;
var
  T: TTab;
begin
  if (ActiveTab < 0) or (ActiveTab >= Tabs.Count) then Exit;
  T := TTab(Tabs[ActiveTab]);
  T.Bib := Bib; T.ModSpec := ModSpec; T.ModName := ModName;
  T.Book := CurBook; T.Chap := CurChap; T.ScrollY := ScrollY;
  T.HistB := HistB; T.HistC := HistC; T.HistPos := HistPos;
  T.SearchMode := SearchMode; T.HitTerm := HitTerm; T.HitInfo := HitInfo; T.HitFlags := HitFlags; T.Hits := Hits; T.HitFuzzy := HitFuzzy;
end;

procedure TMainForm.LoadTabState;
var
  T: TTab;
begin
  if (ActiveTab < 0) or (ActiveTab >= Tabs.Count) then Exit;
  T := TTab(Tabs[ActiveTab]);
  Bib := T.Bib; ModSpec := T.ModSpec; ModName := T.ModName;
  CurBook := T.Book; CurChap := T.Chap;
  HistB := T.HistB; HistC := T.HistC; HistPos := T.HistPos;
  Hits := T.Hits; HitTerm := T.HitTerm; HitInfo := T.HitInfo; HitFlags := T.HitFlags; HitFuzzy := T.HitFuzzy;
  ClearSel;
  HoverRun := -1;
  UpdateModCaption;
  if Bib = nil then
    begin
    SearchMode := False;
    SetLength(Toks, 0); SetLength(Runs, 0); SetLength(VerseY, 0);
    ContentH := 0; ScrollY := 0;
    TitleLbl.Caption := '';
    BtnLoc.Caption := 'Go to…';
    end
  else if T.SearchMode then
    begin
    BtnLoc.Caption := Bib^.GetBookName(CurBook) + ' ' + IntToStr(CurChap) + '  ▾';
    ShowHits;
    ScrollY := T.ScrollY; ClampScroll;
    end
  else if T.PendV > 0 then
    begin
    GoVerse(CurBook, CurChap, T.PendV);
    T.PendV := 0;
    end
  else
    begin
    GoChapter(CurBook, CurChap);
    ScrollY := T.ScrollY; ClampScroll;
    end;
  { the search box shows this tab's search }
  if SearchMode then begin Hinting := False; SearchEd.Text := HitTerm; SearchEd.Font.Color := Theme.Text; end
  else begin Hinting := True; SearchEd.Text := SearchHint; SearchEd.Font.Color := Theme.Muted; end;
  Redraw;
  if Visible and Pane.CanFocus then Pane.SetFocus;
end;

procedure TMainForm.ActivateTab(I: Integer);
begin
  if (I < 0) or (I >= Tabs.Count) then Exit;
  if I <> ActiveTab then
    begin
    SaveTabState;
    ActiveTab := I;
    end;
  LoadTabState;
end;

function TMainForm.NewTab(const Spec: String; B, C, V, AScroll: Integer; SwitchTo: Boolean): Boolean;
var
  T: TTab;
  NB: AbsBibPtr;
begin
  Result := False;
  NB := nil;
  if Spec <> '' then
    begin
    NB := AcquireBib(Spec);
    if NB = nil then Exit;
    end;
  T := TTab.Create;
  T.Bib := NB; T.ModSpec := Spec;
  ModNames(NB, Spec, T.ModName, T.Short);
  T.Book := B; T.Chap := C; T.ScrollY := AScroll; T.PendV := V; T.SearchMode := False; T.HitTerm := '';
  if Tabs.Count > 0 then SaveTabState;
  { next to the tab it was opened from, as a browser does }
  if (ActiveTab >= 0) and (ActiveTab < Tabs.Count) then Tabs.Insert(ActiveTab + 1, T) else Tabs.Add(T);
  if SwitchTo then ActivateTab(Tabs.IndexOf(T)) else Redraw;
  Result := True;
end;

procedure TMainForm.CloseTab(I: Integer);
var
  T: TTab;
  WasActive: Boolean;
begin
  if (Tabs.Count <= 1) or (I < 0) or (I >= Tabs.Count) then Exit;
  SaveTabState;
  T := TTab(Tabs[I]);
  WasActive := I = ActiveTab;
  if T.ModSpec <> '' then
    begin
    SetLength(Closed, Length(Closed) + 1);
    Closed[High(Closed)].Spec := T.ModSpec;
    Closed[High(Closed)].Book := T.Book;
    Closed[High(Closed)].Chap := T.Chap;
    Closed[High(Closed)].ScrollY := T.ScrollY;
    Closed[High(Closed)].Index := I;
    if Length(Closed) > 12 then
      begin
      Move(Closed[1], Closed[0], 12 * SizeOf(TClosedTab));
      SetLength(Closed, 12);
      end;
    end;
  if WasActive then Bib := nil;
  if T.Bib <> nil then ReleaseBib(T.Bib);
  T.Free;
  Tabs.Delete(I);
  if WasActive then
    begin
    ActiveTab := Min(I, Tabs.Count - 1);
    LoadTabState;
    end
  else if I < ActiveTab then Dec(ActiveTab);
  Redraw;
end;

{ moves a tab to another place in the row; the same tab stays active }
procedure TMainForm.MoveTab(From, ToIdx: Integer);
begin
  if (From < 0) or (From >= Tabs.Count) or (ToIdx < 0) or (ToIdx >= Tabs.Count) or (From = ToIdx) then Exit;
  Tabs.Move(From, ToIdx);
  if ActiveTab = From then ActiveTab := ToIdx
  else if (From < ActiveTab) and (ToIdx >= ActiveTab) then Dec(ActiveTab)
  else if (From > ActiveTab) and (ToIdx <= ActiveTab) then Inc(ActiveTab);
  TabBar.DiscardBitmap;
end;

{ brings back the tab closed last, at the place it had }
procedure TMainForm.ReopenTab;
var
  C: TClosedTab;
begin
  if Length(Closed) = 0 then Exit;
  C := Closed[High(Closed)];
  SetLength(Closed, Length(Closed) - 1);
  if not NewTab(C.Spec, C.Book, C.Chap, 0, C.ScrollY, True) then Exit;
  MoveTab(ActiveTab, Min(C.Index, Tabs.Count - 1));
  Redraw;
end;

{ 'NKJV John 3', or the module and the search for a tab showing search results }
function TMainForm.TabTitle(I: Integer): String;
var
  T: TTab;
begin
  T := TTab(Tabs[I]);
  if T.Bib = nil then Result := 'New tab'
  else if T.SearchMode then Result := T.Short + ' “' + T.HitTerm + '”'
  else Result := T.Short + ' ' + T.Bib^.GetBookName(T.Book) + ' ' + IntToStr(T.Chap);
end;

{ the chips above the search results: where to search, the exact-words options, and the order }
procedure TMainForm.ChipBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
const
  ScopeChip: array[0..10] of String = ('Bible', 'OT', 'NT', 'This book', 'Law', 'History', 'Wisdom', 'Prophets', 'Gospels', 'Letters', 'This chapter');
var
  X, i, W: Integer;
  R: TRect;

  procedure Chip(Id: Integer; const T: String; Sel: Boolean);
  begin
    W := Bitmap.TextSize(T).cx + S_(18);
    R := Rect(X, S_(5), X + W, ChipBar.Height - S_(5));
    SetLength(ChipRects, Length(ChipRects) + 1); ChipRects[High(ChipRects)] := R;
    SetLength(ChipIds, Length(ChipIds) + 1); ChipIds[High(ChipIds)] := Id;
    if Sel then Bitmap.FillRoundRectAntialias(R.Left, R.Top, R.Right, R.Bottom, S_(10), S_(10), Pix(Theme.AccentSoft))
    else Bitmap.FillRoundRectAntialias(R.Left, R.Top, R.Right, R.Bottom, S_(10), S_(10), Pix(Theme.Panel));
    Bitmap.RoundRectAntialias(R.Left, R.Top, R.Right, R.Bottom, S_(10), S_(10), Pix(IfThen(Sel, Theme.Accent, Theme.Line)), 1);
    Bitmap.TextOut(R.Left + S_(9), R.Top + (R.Bottom - R.Top - Bitmap.TextSize(T).cy) div 2, T, Pix(IfThen(Sel, Theme.Accent, Theme.Muted)));
    X := R.Right + S_(4);
  end;

begin
  Bitmap.Fill(Pix(Theme.Bg));
  Bitmap.FontQuality := fqFineAntialiasing;
  Bitmap.FontName := SansName;
  Bitmap.FontHeight := S_(13);
  Bitmap.FontStyle := [];
  SetLength(ChipRects, 0); SetLength(ChipIds, 0);
  X := S_(10);
  Chip(30, 'Well known first', SrchPopular);
  Chip(31, 'All Bibles', SrchAll);
  Chip(32, 'Within results', SrchWithin);
  X := X + S_(8);
  Chip(20, 'Starts', (SrchFlags and 8) <> 0);
  Chip(21, 'Words', (SrchFlags and 2) <> 0);
  Chip(22, 'Regex', (SrchFlags and 4) <> 0);
  Chip(23, 'Case', (SrchFlags and 1) <> 0);
  X := X + S_(8);
  for i := 0 to 10 do Chip(i, ScopeChip[i], TermScope = i);
end;

procedure TMainForm.ChipBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i, Id: Integer;
begin
  if Button <> mbLeft then Exit;
  for i := 0 to High(ChipRects) do
    if PtInRect(ChipRects[i], Point(X, Y)) then
      begin
      Id := ChipIds[i];
      if Id <= 10 then
        begin
        ScopeToText(Id);                          { written into the search text as in:..., which searches again }
        Redraw;
        Exit;
        end
      else if Id = 20 then begin SrchFlags := (SrchFlags xor 8) and not 2; end
      else if Id = 21 then begin SrchFlags := (SrchFlags xor 2) and not 8; end
      else if Id = 22 then SrchFlags := SrchFlags xor 4
      else if Id = 23 then SrchFlags := SrchFlags xor 1
      else if Id = 32 then
        begin
        SrchWithin := not SrchWithin;
        if SrchWithin then begin Redraw; Exit; end;                 { the next search looks in these verses }
        if Length(HitExtra) = 0 then begin Redraw; Exit; end;       { off again: the whole search }
        end
      else if Id = 31 then begin SrchAll := not SrchAll; PutSetting('gui.search.all', IfThen(SrchAll, '1', '0')); end
      else if Id = 30 then begin SrchPopular := not SrchPopular; PutSetting('gui.search.popular', IfThen(SrchPopular, '1', '0')); end;
      Screen.Cursor := crHourGlass;
      try
        if HitTerm <> '' then RunSearch(HitTerm);
      finally
        Screen.Cursor := crDefault;
      end;
      Redraw;
      Exit;
      end;
end;

procedure TMainForm.TabBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  i, X, W, N, PlusW, Avail, CW: Integer;
  Ttl: String;
  Act, Hov: Boolean;
begin
  SaveTabState;
  Bitmap.Fill(Pix(Theme.Bg));
  Bitmap.FontQuality := fqFineAntialiasing;
  Bitmap.FontName := SansName;
  Bitmap.FontHeight := S_(14);
  N := Tabs.Count;
  SetLength(TabRects, N);
  SetLength(TabClose, N);
  PlusW := S_(32);
  Avail := TabBar.Width - S_(20) - PlusW - S_(6);
  W := Max(S_(96), Min(S_(220), Avail div Max(1, N)));
  CW := S_(18);
  X := S_(10);
  for i := 0 to N - 1 do
    begin
    Act := i = ActiveTab;
    Hov := i = TabHover;
    TabRects[i] := Rect(X, S_(3), X + W - S_(4), TabBar.Height - S_(3));
    TabClose[i] := Rect(TabRects[i].Right - CW - S_(6), TabRects[i].Top + (TabRects[i].Bottom - TabRects[i].Top - CW) div 2,
                        TabRects[i].Right - S_(6), TabRects[i].Top + (TabRects[i].Bottom - TabRects[i].Top - CW) div 2 + CW);
    if Act then Bitmap.FillRoundRectAntialias(TabRects[i].Left, TabRects[i].Top, TabRects[i].Right, TabRects[i].Bottom, S_(8), S_(8), Pix(Theme.AccentSoft))
    else if Hov then Bitmap.FillRoundRectAntialias(TabRects[i].Left, TabRects[i].Top, TabRects[i].Right, TabRects[i].Bottom, S_(8), S_(8), Pix(Theme.Hover))
    else Bitmap.FillRoundRectAntialias(TabRects[i].Left, TabRects[i].Top, TabRects[i].Right, TabRects[i].Bottom, S_(8), S_(8), Pix(Theme.Panel));
    Ttl := TabTitle(i);
    Avail := TabRects[i].Right - TabRects[i].Left - S_(24) - IfThen((N > 1) and (Act or Hov), CW + S_(2), 0);
    while (UTF8Length(Ttl) > 2) and (Bitmap.TextSize(Ttl).cx > Avail) do
      Ttl := UTF8Copy(Ttl, 1, UTF8Length(Ttl) - 2) + '…';
    if Act then Bitmap.FontStyle := [fsBold] else Bitmap.FontStyle := [];
    Bitmap.TextOut(TabRects[i].Left + S_(12), TabRects[i].Top + (TabRects[i].Bottom - TabRects[i].Top - Bitmap.TextSize(Ttl).cy) div 2,
      Ttl, Pix(IfThen(Act, Theme.Text, Theme.Muted)));
    Bitmap.FontStyle := [];
    if (N > 1) and (Act or Hov) then
      begin
      if i = CloseHover then
        Bitmap.FillRoundRectAntialias(TabClose[i].Left, TabClose[i].Top, TabClose[i].Right, TabClose[i].Bottom, S_(5), S_(5), Pix(Theme.Line));
      Bitmap.TextOut(TabClose[i].Left + (CW - Bitmap.TextSize('×').cx) div 2, TabClose[i].Top + (CW - Bitmap.TextSize('×').cy) div 2,
        '×', Pix(Theme.Muted));
      end;
    X := X + W;
    end;
  PlusRect := Rect(X + S_(2), S_(3), X + S_(2) + PlusW, TabBar.Height - S_(3));
  if TabHover = -2 then
    Bitmap.FillRoundRectAntialias(PlusRect.Left, PlusRect.Top, PlusRect.Right, PlusRect.Bottom, S_(8), S_(8), Pix(Theme.Hover));
  Bitmap.FontHeight := S_(18);
  Bitmap.TextOut(PlusRect.Left + (PlusW - Bitmap.TextSize('+').cx) div 2,
    PlusRect.Top + (PlusRect.Bottom - PlusRect.Top - Bitmap.TextSize('+').cy) div 2, '+', Pix(Theme.Muted));
end;

procedure TMainForm.TabBarMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  i, H, C, J: Integer;
begin
  if (DragFrom >= 0) and (ssLeft in Shift) then
    begin
    if (not TabDragging) and (Abs(X - DragX) > S_(6)) then TabDragging := True;
    if TabDragging then
      begin
      J := DragFrom;
      for i := 0 to High(TabRects) do
        if (X >= TabRects[i].Left) and (X < TabRects[i].Right + S_(4)) then J := i;
      if X < TabRects[0].Left then J := 0;
      if J <> DragFrom then begin MoveTab(DragFrom, J); DragFrom := J; end;
      Exit;
      end;
    end;
  H := -1; C := -1;
  for i := 0 to High(TabRects) do
    if PtInRect(TabRects[i], Point(X, Y)) then
      begin
      H := i;
      if PtInRect(TabClose[i], Point(X, Y)) then C := i;
      end;
  if PtInRect(PlusRect, Point(X, Y)) then H := -2;
  if (H <> TabHover) or (C <> CloseHover) then begin TabHover := H; CloseHover := C; TabBar.DiscardBitmap; end;
end;

procedure TMainForm.TabBarMouseLeave(Sender: TObject);
begin
  if (TabHover <> -1) or (CloseHover <> -1) then begin TabHover := -1; CloseHover := -1; TabBar.DiscardBitmap; end;
end;

{ a press on a tab selects it and may start dragging it; the close button waits for the release }
procedure TMainForm.TabBarMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  CloseDrop;
  TabDragging := False;
  DragFrom := -1;
  if Button <> mbLeft then Exit;
  for i := 0 to High(TabRects) do
    if PtInRect(TabRects[i], Point(X, Y)) then
      begin
      if (Tabs.Count > 1) and PtInRect(TabClose[i], Point(X, Y)) and ((i = ActiveTab) or (i = TabHover)) then Exit;
      DragFrom := i; DragX := X;
      if i <> ActiveTab then ActivateTab(i);
      Exit;
      end;
end;

procedure TMainForm.TabBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
  WasDrag: Boolean;
begin
  WasDrag := TabDragging;
  TabDragging := False;
  DragFrom := -1;
  if WasDrag then begin TabBar.DiscardBitmap; Exit; end;
  if PtInRect(PlusRect, Point(X, Y)) then
    begin
    if Button = mbLeft then DoCommand(cmNewTab);
    Exit;
    end;
  for i := 0 to High(TabRects) do
    if PtInRect(TabRects[i], Point(X, Y)) then
      begin
      if (Button = mbMiddle) or ((Button = mbLeft) and (Tabs.Count > 1) and PtInRect(TabClose[i], Point(X, Y)) and ((i = ActiveTab) or (i = TabHover))) then
        begin CloseTab(i); TabHover := -1; CloseHover := -1; end;
      Exit;
      end;
end;

procedure TMainForm.GoChapter(B, C: Integer);
begin
  if Bib = nil then Exit;
  if B < 1 then B := 1;
  if B > Bib^.GetBookCount then B := Bib^.GetBookCount;
  if C < 1 then C := 1;
  if C > Bib^.GetChapterCount(B) then C := Bib^.GetChapterCount(B);
  if not InHist then
    if (Length(HistB) = 0) or (HistB[HistPos] <> B) or (HistC[HistPos] <> C) then
      begin
      if Length(HistB) = 0 then HistPos := 0 else Inc(HistPos);          { going somewhere new drops what was ahead }
      SetLength(HistB, HistPos + 1); SetLength(HistC, HistPos + 1);
      HistB[HistPos] := B; HistC[HistPos] := C;
      if Length(HistB) > 100 then
        begin
        Move(HistB[1], HistB[0], 99 * SizeOf(Integer)); Move(HistC[1], HistC[0], 99 * SizeOf(Integer));
        SetLength(HistB, 100); SetLength(HistC, 100); HistPos := 99;
        end;
      end;
  CurBook := B; CurChap := C;
  SearchMode := False;
  ClearSel;
  HoverRun := -1;
  LoadChapterToks;
  LayoutRuns;
  ScrollY := 0;
  TitleLbl.Caption := '';
  BtnLoc.Caption := Bib^.GetBookName(B) + ' ' + IntToStr(C) + '  ▾';
  Redraw;
end;

{ Back (-1) and Forward (+1) through the chapters read in this tab }
procedure TMainForm.HistGo(Delta: Integer);
var N: Integer;
begin
  N := HistPos + Delta;
  if (N < 0) or (N > High(HistB)) then Exit;
  HistPos := N;
  InHist := True;
  try
    GoChapter(HistB[N], HistC[N]);
  finally
    InHist := False;
  end;
end;

procedure TMainForm.GoVerse(B, C, V: Integer);
begin
  GoChapter(B, C);
  if (V >= 1) and (V <= High(VerseY) + 1) then
    begin
    ScrollY := Max(0, VerseY[V - 1] - S_(70));
    ClampScroll;
    Redraw;
    end;
end;

{ one verse as tokens: the module's markup is translated to OSIS first, which carries everything we draw
  (words of Jesus, italics, bold, headings, line breaks, Strong's numbers on words) }
{ KJV style modules mark a new paragraph with a pilcrow at the start of the verse: take it off, say whether it was there }
function TakePilcrow(var S: String): Boolean;
begin
  Result := False;
  while (Length(S) > 0) and (S[1] = ' ') do Delete(S, 1, 1);
  if Copy(S, 1, 2) = #$C2#$B6 then
  begin
    Delete(S, 1, 2);
    while (Length(S) > 0) and (S[1] = ' ') do Delete(S, 1, 1);
    Result := True;
  end;
end;

procedure TMainForm.AddVerseToks(const Raw: String; V: Integer);
var
  S, W, Tg, Nm, Cur, TitleBuf, NoteBuf, NoteRefs: String;
  i, j, k, NoteDepth: Integer;
  Red, Ital, Bold, InTitle, NumDone, Closing, SelfClose, Gap, WGlue, LastWord, NoteIsX, Lead: Boolean;
  QStack: array of Boolean;
  HStack: array of Char;
  T: TTok;

  procedure Push(K: TTokKind; const Txt: String);
  begin
    T.Txt := Txt; T.Kind := K; T.Red := Red; T.Ital := Ital; T.Bold := Bold; T.Mark := False; T.Ref := V; T.Col := TokCol;
    T.Strong := Cur;
    T.Glue := False;
    T.Note := '';
    T.NoteX := False;
    SetLength(Toks, Length(Toks) + 1);
    Toks[High(Toks)] := T;
  end;

  procedure EnsureNum;
  var
    SaveCur: String;
  begin
    if NumDone then Exit;
    NumDone := True;
    if V = 0 then Exit;                    { text that comes before verse 1 has no number }
    SaveCur := Cur; Cur := '';
    if VerseLines and (Length(Toks) > 0) and not (Toks[High(Toks)].Kind in [tkBreak, tkHead, tkGap]) then Push(tkBreak, '');
    Push(tkNum, IntToStr(V));
    Cur := SaveCur;
  end;

  function Decode(const X: String): String;
  begin
    Result := StringReplace(StringReplace(StringReplace(StringReplace(X, '&lt;', '<', [rfReplaceAll]), '&gt;', '>', [rfReplaceAll]),
      '&quot;', '"', [rfReplaceAll]), '&amp;', '&', [rfReplaceAll]);
  end;

  function AttrOf(const Tag, Name: String): String;
  var
    P, E: Integer;
  begin
    Result := '';
    P := Pos(' ' + Name + '="', Tag);
    if P = 0 then Exit;
    P := P + Length(Name) + 3;
    E := PosEx('"', Tag, P);
    if E = 0 then E := Length(Tag) + 1;
    Result := Copy(Tag, P, E - P);
  end;

  { lemma="strong:H07225 strong:H0853"  ->  'H7225 H853' }
  function StrongsOf(const Lemma: String): String;
  var
    L, Item: String;
    P, N: Integer;
  begin
    Result := '';
    L := Lemma + ' ';
    while L <> '' do
      begin
      P := Pos(' ', L);
      Item := Copy(L, 1, P - 1);
      Delete(L, 1, P);
      if LowerCase(Copy(Item, 1, 7)) = 'strong:' then
        begin
        Item := Copy(Item, 8, Length(Item));
        if (Item <> '') and (UpCase(Item[1]) in ['G', 'H']) then
          begin
          N := StrToIntDef(Copy(Item, 2, Length(Item)), -1);
          if N >= 0 then
            begin
            if Result <> '' then Result := Result + ' ';
            Result := Result + UpCase(Item[1]) + IntToStr(N);
            end;
          end;
        end;
      end;
  end;

  procedure Flush;
  begin
    if W = '' then Exit;
    if NoteDepth > 0 then
      begin
      if NoteBuf <> '' then NoteBuf := NoteBuf + ' ';
      NoteBuf := NoteBuf + Decode(W);
      W := '';
      Exit;
      end;
    if InTitle then
      begin
      if TitleBuf <> '' then TitleBuf := TitleBuf + ' ';
      TitleBuf := TitleBuf + Decode(W);
      end
    else
      begin
      EnsureNum;
      Push(tkWord, Decode(W));
      Toks[High(Toks)].Glue := WGlue and LastWord;
      if StrongNums and (Cur <> '') then
        begin
        Push(tkSNum, StringReplace(Cur, ' ', ',', [rfReplaceAll]));
        Toks[High(Toks)].Glue := True;
        end;
      LastWord := True;
      Gap := False;
      end;
    W := '';
  end;

begin
  S := MkpTranslate(Raw, TokBib^.GetMkpFormat, mfOSIS, [moHeadings]);
  Red := False; Ital := False; Bold := False; InTitle := False; NumDone := False; NoteDepth := 0;
  Cur := ''; W := ''; TitleBuf := ''; NoteBuf := ''; NoteRefs := ''; NoteIsX := False; Gap := True; WGlue := False; LastWord := False;
  SetLength(QStack, 0);
  SetLength(HStack, 0);
  { KJV style modules mark a new paragraph with a pilcrow at the start of the verse: not shown, it starts a new line instead }
  Lead := False;
  while (Length(S) > 0) and (S[1] = ' ') do Delete(S, 1, 1);
  if Copy(S, 1, 2) = #$C2#$B6 then begin Delete(S, 1, 2); Lead := True; end;
  if Lead and (Length(Toks) > 0) and (V > 0) then Push(tkBreak, '');
  i := 1;
  while i <= Length(S) do
    begin
    if S[i] = '<' then
      begin
      j := PosEx('>', S, i);
      if j = 0 then j := Length(S);
      Flush;
      Tg := Copy(S, i + 1, j - i - 1);
      SelfClose := (Tg <> '') and (Tg[Length(Tg)] = '/');
      Closing := (Tg <> '') and (Tg[1] = '/');
      k := 1;
      if Closing then k := 2;
      Nm := '';
      while (k <= Length(Tg)) and not (Tg[k] in [' ', '/', '>']) do begin Nm := Nm + LowerCase(Tg[k]); Inc(k); end;
      if Nm = 'w' then
        begin
        if Closing then Cur := '' else Cur := StrongsOf(AttrOf(Tg, 'lemma'));
        end
      else if Nm = 'q' then
        begin
        if Closing then
          begin
          if Length(QStack) > 0 then
            begin
            if QStack[High(QStack)] then Red := False;
            SetLength(QStack, Length(QStack) - 1);
            end;
          end
        else if not SelfClose then
          begin
          SetLength(QStack, Length(QStack) + 1);
          QStack[High(QStack)] := Pos('Jesus', AttrOf(Tg, 'who')) > 0;
          if QStack[High(QStack)] then Red := True;
          end;
        end
      else if Nm = 'hi' then
        begin
        if Closing then
          begin
          if Length(HStack) > 0 then
            begin
            if HStack[High(HStack)] = 'i' then Ital := False else if HStack[High(HStack)] = 'b' then Bold := False;
            SetLength(HStack, Length(HStack) - 1);
            end;
          end
        else if not SelfClose then
          begin
          SetLength(HStack, Length(HStack) + 1);
          if AttrOf(Tg, 'type') = 'bold' then begin HStack[High(HStack)] := 'b'; Bold := True; end
          else begin HStack[High(HStack)] := 'i'; Ital := True; end;
          end;
        end
      else if Nm = 'note' then
        begin
        if Closing then
          begin
          if NoteDepth > 0 then Dec(NoteDepth);
          if (NoteDepth = 0) and (Trim(NoteBuf + NoteRefs) <> '') and (ShowXrefs or not NoteIsX) then
            begin
            EnsureNum;
            if NoteIsX then Push(tkNote, '†') else Push(tkNote, '*');
            Toks[High(Toks)].NoteX := NoteIsX;
            Toks[High(Toks)].Glue := True;
            if NoteIsX and (NoteRefs <> '') then Toks[High(Toks)].Note := NoteRefs
            else Toks[High(Toks)].Note := Trim(NoteBuf);
            Toks[High(Toks)].Strong := '';
            end;
          end
        else if not SelfClose then
          begin
          if NoteDepth = 0 then begin NoteBuf := ''; NoteRefs := ''; NoteIsX := AttrOf(Tg, 'type') = 'crossReference'; end;
          Inc(NoteDepth);
          end;
        end
      else if (Nm = 'reference') and (NoteDepth > 0) then
        begin
        if (not Closing) and (AttrOf(Tg, 'osisRef') <> '') then
          begin
          if NoteRefs <> '' then NoteRefs := NoteRefs + ';';
          NoteRefs := NoteRefs + AttrOf(Tg, 'osisRef');
          end;
        end
      else if Nm = 'title' then
        begin
        if Closing then
          begin
          if Trim(TitleBuf) <> '' then Push(tkHead, Trim(TitleBuf));
          InTitle := False; TitleBuf := '';
          end
        else begin InTitle := True; TitleBuf := ''; end;
        end
      else if (Nm = 'lb') or (Nm = 'p') or ((Nm = 'milestone') and (AttrOf(Tg, 'type') = 'x-p')) then
        begin
        if (not Closing) then begin if NumDone then Push(tkBreak, ''); LastWord := False; Gap := True; end;
        end;
      i := j + 1;
      end
    else if S[i] in [' ', #9, #10, #13] then
      begin
      Flush;
      Gap := True;
      Inc(i);
      end
    else
      begin
      if W = '' then WGlue := not Gap;
      W := W + S[i];
      Inc(i);
      end;
    end;
  Flush;
end;

{ ---- search matching: plain text, or a regular expression (also used for whole words) ---- }

var
  SrchRe: TRegExpr = nil;
  SrchReKey: String = '';
  SrchReErr: String = '';

{ make the expression for Term and Flags ready; False when it is not valid (SrchReErr says why) }
function SrchCompile(const Term: String; Flags: Integer): Boolean;
var
  Key, P: String;
begin
  Key := IntToStr(Flags) + '|' + Term;
  if Key = SrchReKey then begin Result := SrchReErr = ''; Exit; end;
  SrchReKey := Key; SrchReErr := '';
  if SrchRe = nil then SrchRe := TRegExpr.Create;
  try
    if (Flags and 4) <> 0 then P := Term else P := QuoteRegExprMetaChars(Term);
    if (Flags and 2) <> 0 then P := '\b(?:' + P + ')\b'
    else if (Flags and 8) <> 0 then P := '\b(?:' + P + ')';
    SrchRe.ModifierI := (Flags and 1) = 0;
    SrchRe.Expression := P;
    SrchRe.Compile;
  except
    on E: Exception do SrchReErr := E.Message;
  end;
  Result := SrchReErr = '';
end;

{ the places Term matches in S; False when there is none }
function FindSpans(const S, Term: String; Flags: Integer; var Spans: TSpans): Boolean;
var
  N, P: Integer;
  Items: TFindItems;
  Marks: TFindSpans;

  procedure Add(AP, AL: Integer);
  begin
    if N >= 300 then Exit;
    SetLength(Spans, N + 1);
    Spans[N].P := AP; Spans[N].L := AL;
    Inc(N);
  end;

begin
  SetLength(Spans, 0);
  N := 0;
  if (Flags and 14) <> 0 then
    begin
    if not SrchCompile(Term, Flags) then begin Result := False; Exit; end;
    try
      if SrchRe.Exec(S) then
        repeat
          if SrchRe.MatchLen[0] > 0 then Add(SrchRe.MatchPos[0], SrchRe.MatchLen[0]);
        until (N >= 300) or (not SrchRe.ExecNext);
    except
    end;
    end
  else
    begin
    { plain text: every word or "phrase" of the term is marked (mkbibfind) }
    SplitFindTerm(Term, Items);
    if FindMarks(S, Items, (Flags and 1) <> 0, (Flags and 2) <> 0, Marks, (Flags and 8) <> 0) then
      for P := 0 to High(Marks) do Add(Marks[P].P, Marks[P].L);
    end;
  Result := N > 0;
end;

procedure TMainForm.AddPlainToks(const S: String; Ref: Integer);
var
  i, St, k: Integer;
  W: String;
  T: TTok;
  Spans, More: TSpans;

  function Covered(A, B: Integer): Boolean;
  var k: Integer;
  begin
    Result := False;
    for k := 0 to High(Spans) do
      if (Spans[k].P <= B) and (Spans[k].P + Spans[k].L - 1 >= A) then begin Result := True; Exit; end;
  end;

  procedure Emit;
  begin
    if W = '' then Exit;
    T.Txt := W; T.Kind := tkWord; T.Red := False; T.Ital := False; T.Bold := False; T.Ref := Ref; T.Strong := ''; T.Glue := False; T.Note := ''; T.NoteX := False;
    T.Mark := Covered(St, St + Length(W) - 1);
    SetLength(Toks, Length(Toks) + 1);
    Toks[High(Toks)] := T;
    W := '';
  end;

begin
  SetLength(Spans, 0);
  FuzzyPhrases := HitFuzzy;
  if (HitTerm <> '') and not ((HitTopicN > 0) and (Ref < HitTopicN)) then FindSpans(S, HitTerm, HitFlags, Spans);
  for k := 0 to High(HitExtra) do
    begin
    FindSpans(S, HitExtra[k], HitFlags, More);
    for St := 0 to High(More) do begin SetLength(Spans, Length(Spans) + 1); Spans[High(Spans)] := More[St]; end;
    end;
  W := ''; St := 1;
  for i := 1 to Length(S) do
    if S[i] in [' ', #9, #10, #13] then Emit
    else begin
      if W = '' then St := i;
      W := W + S[i];
    end;
  Emit;
end;

function TMainForm.ParallelOn: Boolean;
begin
  Result := (Length(ParBib) > 0) and not SearchMode;
end;

procedure TMainForm.ClearParallel;
var i: Integer;
begin
  for i := 0 to High(ParBib) do ReleaseBib(ParBib[i]);
  SetLength(ParBib, 0);
  SetLength(ParSpec, 0);
  PutSetting('gui.parallel', '');
end;

procedure TMainForm.AddParallel(const Spec: String);
var NB: AbsBibPtr; i: Integer; Save: String;
begin
  if Length(ParBib) >= 2 then Exit;
  NB := AcquireBib(Spec);
  if NB = nil then begin ShowMessage('Could not open that version'); Exit; end;
  SetLength(ParBib, Length(ParBib) + 1);
  SetLength(ParSpec, Length(ParSpec) + 1);
  ParBib[High(ParBib)] := NB;
  ParSpec[High(ParSpec)] := Spec;
  Save := '';
  for i := 0 to High(ParSpec) do begin if i > 0 then Save := Save + ';'; Save := Save + ParSpec[i]; end;
  PutSetting('gui.parallel', Save);
end;

{ the chapter in every column: verse by verse (a row of the verse in each version), the heads are the names of the versions }
procedure TMainForm.LoadParallelToks;
var
  Cols: array of AbsBibPtr;
  Names: array of String;
  Books: array of Integer;
  V, N, c, k, Start, i: Integer;
  Osis: String;
  Raw: String;
begin
  SetLength(Cols, Length(ParBib) + 1);
  SetLength(Names, Length(Cols));
  SetLength(Books, Length(Cols));
  Cols[0] := Bib; Names[0] := UpperCase(ModuleBaseName(ModSpec)); Books[0] := CurBook;
  Osis := Bib^.GetBookOSIS(CurBook);
  for c := 1 to High(Cols) do
    begin
    Cols[c] := ParBib[c - 1];
    Names[c] := UpperCase(ModuleBaseName(ParSpec[c - 1]));
    Books[c] := 0;
    for k := 1 to Cols[c]^.GetBookCount do
      if SameText(Cols[c]^.GetBookOSIS(k), Osis) then Books[c] := k;
    end;
  { the heads: the names of the versions }
  for c := 0 to High(Cols) do
    begin
    TokBib := Cols[c]; TokCol := c;
    SetLength(Toks, Length(Toks) + 1);
    FillChar(Toks[High(Toks)], SizeOf(TTok), 0);
    with Toks[High(Toks)] do begin Txt := Names[c]; Kind := tkHead; Ref := -1; Col := c; end;
    end;
  N := Bib^.GetVerseCount(CurBook, CurChap);
  for V := 1 to N do
    for c := 0 to High(Cols) do
      begin
      TokBib := Cols[c]; TokCol := c;
      if Books[c] = 0 then Continue;
      if (CurChap > Cols[c]^.GetChapterCount(Books[c])) or (V > Cols[c]^.GetVerseCount(Books[c], CurChap)) then Continue;
      if not Cols[c]^.SetRef(Books[c], CurChap, V) then Continue;
      Raw := Cols[c]^.GetRawVerse;
      Start := Length(Toks);
      AddVerseToks(Raw, V);
      { the headings of the other versions would push their rows out of line }
      if c > 0 then
        begin
        k := Start;
        for i := Start to High(Toks) do
          if Toks[i].Kind <> tkHead then begin Toks[k] := Toks[i]; Inc(k); end;
        SetLength(Toks, k);
        end;
      end;
  TokBib := Bib; TokCol := 0;
  SetLength(VerseY, N);
  LoadVerseAids;
end;

procedure TMainForm.LoadChapterToks;
var
  V, N: Integer;
  Raw, Last: String;
begin
  SetLength(Toks, 0);
  if Bib = nil then Exit;
  TokBib := Bib; TokCol := 0;
  if ParallelOn and not Bib^.IsCommentary then begin LoadParallelToks; Exit; end;
  N := Bib^.GetVerseCount(CurBook, CurChap);
  Last := '';
  if Bib^.IsCommentary and Bib^.SetRef(CurBook, CurChap, 1) then
    begin
    { the introduction of a chapter in a commentary comes before the first verse }
    Raw := Bib^.GetHeading;
    if Raw <> '' then AddVerseToks(Raw, 0);
    end;
  for V := 1 to N do
    begin
    Bib^.SetRef(CurBook, CurChap, V);
    Raw := Bib^.GetRawVerse;
    { a commentary entry that covers several verses is stored for each of them: show it once }
    if Bib^.IsCommentary and ((Raw = '') or (Raw = Last)) then Continue;
    Last := Raw;
    AddVerseToks(Raw, V);
    end;
  SetLength(VerseY, N);
  LoadVerseAids;
end;

function TMainForm.MeasureText(const S: String; Size: Integer; Bold, Ital: Boolean; Serif: Boolean): Integer;
begin
  if Serif then Mz.FontName := SerifName else Mz.FontName := SansName;
  Mz.FontHeight := Size;
  Mz.FontStyle := [];
  if Bold then Mz.FontStyle := Mz.FontStyle + [fsBold];
  if Ital then Mz.FontStyle := Mz.FontStyle + [fsItalic];
  Result := Mz.TextSize(S).cx;
end;

{ greedy line breaking of the tokens into a centered column }
procedure TMainForm.LayoutRuns;
var
  ColW, X, Y, i, W, LineH, Sp, NumSz, HeadSz, Left0, Y0: Integer;
  T: TTok;
  Lines: Integer;
  NeedSp, PendHard: Boolean;
  Par, InterOn: Boolean;
  SubSz, SubH, CW: Integer;
  Lem, Trn, PrevStrong: String;
  NCol, ColGap, BaseLeft, CurCol, RowVerse, RowY, RowBottom: Integer;

  procedure NewLine(Extra: Integer);
  begin
    X := 0; Y := Y + LineH + Extra; NeedSp := False;
  end;

  procedure AddRun(var R: TRun);
  begin
    R.Hard := PendHard;
    PendHard := False;
    SetLength(Runs, Length(Runs) + 1);
    Runs[High(Runs)] := R;
  end;

var
  R: TRun;
  CurVerse: Integer;
begin
  SetLength(Runs, 0);
  if Pane = nil then Exit;
  Par := ParallelOn;
  NCol := 1;
  if Par then NCol := Length(ParBib) + 1;
  ColGap := S_(30);
  if Par then
    begin
    ColW := Min(ColMax, (Pane.Width - S_(60) - ColGap * (NCol - 1)) div NCol);
    if ColW < S_(160) then ColW := S_(160);
    BaseLeft := Max(S_(10), (Pane.Width - (ColW * NCol + ColGap * (NCol - 1))) div 2);
    Left0 := BaseLeft;
    end
  else
    begin
    ColW := Min(ColMax, Pane.Width - S_(80));
    if ColW < S_(200) then ColW := S_(200);
    Left0 := (Pane.Width - ColW) div 2;
    end;
  PrevStrong := '';
  CurCol := 0; RowVerse := -2; RowY := S_(34); RowBottom := 0;
  LineH := Round(FontSize * 1.7);
  InterOn := Interlinear and not SearchMode;
  SubSz := Max(S_(9), Round(FontSize * 0.62));
  SubH := 0;
  if InterOn then
    begin
    SubH := Round(SubSz * 1.4) * (1 + Ord(InterTrans));
    LineH := LineH + SubH;
    end;
  NumSz := Max(S_(10), Round(FontSize * 0.62));
  HeadSz := Max(S_(12), Round(FontSize * 0.85));
  Sp := MeasureText(' ', FontSize, False, False, not SearchMode);
  X := 0; Y := S_(34); NeedSp := False; CurVerse := 0; PendHard := False;
  if not SearchMode then for i := 0 to High(VerseY) do VerseY[i] := -1;     { verses without text of their own (commentaries) are filled in below }
  for i := 0 to High(Toks) do
    begin
    T := Toks[i];
    R.T := T;
    if Par and ((T.Ref <> RowVerse) or (T.Col <> CurCol)) then
      begin
      { a column of the row of a verse ends, the next one starts at the top of the row }
      if RowVerse <> -2 then RowBottom := Max(RowBottom, Y + LineH);
      if T.Ref <> RowVerse then begin if RowVerse <> -2 then RowY := RowBottom + S_(4); RowBottom := RowY; RowVerse := T.Ref; end;
      CurCol := T.Col;
      Left0 := BaseLeft + CurCol * (ColW + ColGap);
      Y := RowY; X := 0; NeedSp := False; PendHard := True;
      end;
    case T.Kind of
      tkNum:
        begin
        CurVerse := T.Ref;
        if (CurVerse >= 1) and (CurVerse <= Length(VerseY)) and not SearchMode and ((not Par) or (T.Col = 0)) then VerseY[CurVerse - 1] := Y;
        W := MeasureText(T.Txt, NumSz, True, False, False);
        if (not SearchMode) and (T.Ref >= 1) and (T.Ref <= Length(VerseMark)) and (VerseMark[T.Ref - 1] <> '') then
          W := W + S_(2) + MeasureText(VerseMark[T.Ref - 1], NumSz, True, False, False);     { room for ★ ✎ after the number }
        if (X > 0) and (X + Sp + W > ColW) then NewLine(0);
        if X > 0 then X := X + Sp;
        R.X := Left0 + X; R.Y := Y; R.W := W;
        AddRun(R);
        X := X + W + Max(3, Sp div 2);
        NeedSp := False;
        end;
      tkNote:
        begin
        W := MeasureText(T.Txt, Max(S_(14), Round(FontSize * 1.0)), True, False, False);
        if (X > 0) and (X + W > ColW) then NewLine(0);
        R.X := Left0 + X; R.Y := Y; R.W := W;
        AddRun(R);
        X := X + W + S_(3);
        NeedSp := True;
        end;
      tkSNum:
        begin
        W := MeasureText(T.Txt, Max(S_(9), Round(FontSize * 0.6)), False, False, False);
        if (X > 0) and (X + W > ColW) then NewLine(0);
        R.X := Left0 + X + S_(2); R.Y := Y; R.W := W;
        AddRun(R);
        X := X + W + S_(2);
        NeedSp := True;
        end;
      tkWord:
        begin
        W := MeasureText(T.Txt, FontSize, T.Bold, T.Ital, not SearchMode);
        CW := W;
        R.T.Sub := False;
        if InterOn and (T.Strong <> '') and (T.Strong <> PrevStrong) and InterOf(T.Strong, Lem, Trn) then
          begin
          R.T.Sub := True;
          CW := Max(W, MeasureText(Lem, SubSz, False, False, False));
          if InterTrans then CW := Max(CW, MeasureText(Trn, SubSz, False, True, False));
          end;
        if T.Glue and (X > 0) then
          { punctuation stays with the word before it }
        else if (X > 0) and NeedSp and (X + Sp + CW > ColW) then NewLine(0)
        else if NeedSp then X := X + Sp;
        R.X := Left0 + X; R.Y := Y; R.W := W;
        AddRun(R);
        PrevStrong := T.Strong;
        X := X + CW;
        NeedSp := True;
        end;
      tkHead:
        begin
        PendHard := Length(Runs) > 0;
        if X > 0 then NewLine(0);
        if Y > S_(40) then Y := Y + Round(LineH * 0.5);
        W := MeasureText(T.Txt, HeadSz, True, False, False);
        R.X := Left0; R.Y := Y; R.W := W;
        { a heading is one run per word, so that long ones wrap }
        R.T.Kind := tkHead;
        AddRun(R);
        Y := Y + Round(LineH * 0.9);
        X := 0; NeedSp := False; PendHard := True;
        if Par and (T.Col = 0) and (T.Ref >= 0) then RowY := Y;      { the other versions start their verse under the heading }
        end;
      tkBreak:
        begin
        PendHard := Length(Runs) > 0;
        if X > 0 then NewLine(0);
        end;
      tkGap:
        begin
        PendHard := Length(Runs) > 0;
        if X > 0 then NewLine(0);
        Y := Y + Round(LineH * 0.6);
        end;
    end;
    end;
  if Par then Y := Max(Y, RowBottom);
  Lines := Y + LineH + S_(60);
  if not SearchMode then
    begin
    Y0 := 0;
    for i := 0 to High(VerseY) do
      if VerseY[i] < 0 then VerseY[i] := Y0 else Y0 := VerseY[i];
    end;
  ContentH := Lines;
  ClampScroll;
end;

procedure TMainForm.ClampScroll;
begin
  if Pane = nil then Exit;
  ScrollY := Max(0, Min(ScrollY, ContentH - Pane.Height));
end;

procedure TMainForm.Redraw;
begin
  if MenuBar <> nil then MenuBar.DiscardBitmap;
  if TabBar <> nil then TabBar.DiscardBitmap;
  if Pane <> nil then Pane.DiscardBitmap;
  if LocBox <> nil then LocBox.DiscardBitmap;
  if ChipBar <> nil then
    begin
    if ChipBar.Visible <> SearchMode then ChipBar.Visible := SearchMode;
    ChipBar.DiscardBitmap;
    end;
end;

{ ------------------------------------------------------------------ drawing }

const
  AidColorNames: array[1..AidColors] of String = ('Yellow', 'Green', 'Blue', 'Pink', 'Orange');

function HighlightPixel(Color: Integer; Dark: Boolean): TBGRAPixel;
begin
  case Color of
    1: Result := BGRA(255, 235, 59, 0);
    2: Result := BGRA(102, 220, 140, 0);
    3: Result := BGRA(100, 170, 240, 0);
    4: Result := BGRA(240, 120, 170, 0);
    else Result := BGRA(255, 170, 60, 0);
  end;
  if Dark then Result.alpha := 90 else Result.alpha := 110;
end;

function HasPhraseItem(const Items: TFindItems): Boolean;
var i: Integer;
begin
  Result := False;
  for i := 0 to High(Items) do
    if Pos(' ', Items[i]) > 0 then Exit(True);
end;

{ what to try when a search finds nothing: the options that narrow it down first, then the words }
function NothingTips(const Term: String; Flags, Scope: Integer): TStringArray;

  procedure Add(const S: String);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := S;
  end;

var
  Words, i: Integer;
  Narrow: String;
begin
  SetLength(Result, 0);
  Words := 0;
  for i := 1 to Length(Trim(Term)) do
    if (Trim(Term)[i] = ' ') and (i > 1) and (Trim(Term)[i - 1] <> ' ') then Inc(Words);
  if (Flags and 4) <> 0 then
    begin
    Add('A regular expression is on (Search menu): turn it off to search for ordinary words.');
    Add('Or check the pattern: a bracket or a backslash that is not closed matches nothing.');
    Exit;
    end;
  Narrow := '';
  if (Flags and 1) <> 0 then Narrow := Narrow + 'Match case, ';
  if (Flags and 2) <> 0 then Narrow := Narrow + 'Whole words, ';
  if (Flags and 8) <> 0 then Narrow := Narrow + 'Word starts, ';
  if Narrow <> '' then Add('Turn off ' + Copy(Narrow, 1, Length(Narrow) - 2) + ' in the Search menu: they only allow the exact words.');
  if Scope <> 0 then Add('Search the whole Bible: the Search menu limits it to a part now.');
  if Words > 0 then Add('Try fewer or different words: a verse has to have all of them (a part of a word is enough: merc finds mercy).')
  else Add('Try a shorter part of the word (merc finds mercy and merciful).');
  Add('The words of this Bible may differ from the one you remember: try another module in the first box,');
  Add('or a subject (anxiety, forgiveness), a Strong''s number (G26), or a place (John 3:16).');
end;

procedure TMainForm.PaneRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  i, NumSz, HeadSz, Y, H, X0, X1: Integer;
  R: TRun;
  C: TBGRAPixel;
  Th: Integer;
  Tips: array of String;
  InterL, InterT: String;
begin
  Bitmap.Fill(Pix(Theme.Bg));
  Bitmap.FontQuality := fqFineAntialiasing;
  NumSz := Max(S_(10), Round(FontSize * 0.62));
  HeadSz := Max(S_(12), Round(FontSize * 0.85));
  H := Round(FontSize * 1.7);
  if (Bib = nil) then
    begin
    Bitmap.FontName := SansName;
    Bitmap.FontHeight := S_(20);
    Bitmap.FontStyle := [];
    Bitmap.TextOut(Pane.Width div 2, Pane.Height div 2 - S_(24), 'Choose a module to begin', Pix(Theme.Muted), taCenter);
    Bitmap.FontHeight := S_(15);
    Bitmap.TextOut(Pane.Width div 2, Pane.Height div 2 + S_(14), 'No Bible yet? Settings, Download modules… lists many to choose from.', Pix(Theme.Muted), taCenter);
    Exit;
    end;
  if SearchMode and (Length(Hits) = 0) then
    begin
    Bitmap.FontName := SansName;
    Bitmap.FontHeight := S_(18);
    Bitmap.FontStyle := [];
    Bitmap.TextOut(Pane.Width div 2, S_(120), 'Nothing found for “' + HitTerm + '”', Pix(Theme.Muted), taCenter);
    Bitmap.FontHeight := S_(15);
    Y := S_(160);
    Tips := NothingTips(HitTerm, SrchFlags, SrchScope);
    for i := 0 to High(Tips) do
      begin
      Bitmap.TextOut(Pane.Width div 2, Y, Tips[i], Pix(Theme.Muted), taCenter);
      Inc(Y, S_(24));
      end;
    Exit;
  end;
  if HasSel then
    begin
    C := Pix(Theme.Accent);
    C.alpha := 80;
    for i := SelA.Run to Min(SelB.Run, High(Runs)) do
      begin
      R := Runs[i];
      Y := R.Y - ScrollY;
      if (Y > Pane.Height) or (Y + H < 0) or (R.T.Kind = tkNum) then Continue;
      X0 := R.X;
      X1 := R.X + R.W;
      if i = SelA.Run then X0 := R.X + MeasureRun(R, UTF8Copy(R.T.Txt, 1, SelA.Ch));
      if i = SelB.Run then X1 := R.X + MeasureRun(R, UTF8Copy(R.T.Txt, 1, SelB.Ch))
      else if (i < High(Runs)) and (Runs[i + 1].Y = R.Y) then X1 := Runs[i + 1].X;
      if X1 > X0 then Bitmap.FillRect(X0, Y + S_(2), X1, Y + H - S_(2), C, dmDrawWithTransparency);
      end;
    end;
  { highlighted verses: a colour behind every word of the verse }
  if not SearchMode then
    for i := 0 to High(Runs) do
      begin
      R := Runs[i];
      Y := R.Y - ScrollY;
      if (Y > Pane.Height) or (Y + H < 0) or (R.T.Kind = tkHead) then Continue;
      if (R.T.Ref < 1) or (R.T.Ref > Length(VerseColor)) or (VerseColor[R.T.Ref - 1] = 0) then Continue;
      C := HighlightPixel(VerseColor[R.T.Ref - 1], Dark);
      { each run covers from its own start to the start of the next one of the verse on the line, so the colours do not overlap }
      X0 := R.X;
      if (i = 0) or (Runs[i - 1].Y <> R.Y) or (Runs[i - 1].T.Ref <> R.T.Ref) then X0 := R.X - S_(2);
      X1 := R.X + R.W + S_(2);
      if (i < High(Runs)) and (Runs[i + 1].Y = R.Y) and (Runs[i + 1].T.Ref = R.T.Ref) then X1 := Runs[i + 1].X;
      Bitmap.FillRect(X0, Y + S_(3), X1, Y + H - S_(3), C, dmDrawWithTransparency);
      end;
  for i := 0 to High(Runs) do
    begin
    R := Runs[i];
    Y := R.Y - ScrollY;
    if (Y > Pane.Height) or (Y + H < 0) then Continue;
    case R.T.Kind of
      tkNum:
        begin
        Bitmap.FontName := SansName;
        Bitmap.FontHeight := NumSz;
        Bitmap.FontStyle := [fsBold];
        Bitmap.TextOut(R.X, Y + S_(4), R.T.Txt, Pix(Theme.Accent));
        if (not SearchMode) and (R.T.Ref >= 1) and (R.T.Ref <= Length(VerseMark)) and (VerseMark[R.T.Ref - 1] <> '') then
          Bitmap.TextOut(R.X + Bitmap.TextSize(R.T.Txt).cx + S_(2), Y + S_(4), VerseMark[R.T.Ref - 1], Pix(RGBToColor(214, 150, 20)));
        end;
      tkNote:
        begin
        Bitmap.FontName := SansName;
        Bitmap.FontHeight := Max(S_(14), Round(FontSize * 1.0));
        Bitmap.FontStyle := [fsBold];
        if i = HoverRun then
          Bitmap.FillRoundRectAntialias(R.X - S_(4), Y + S_(3), R.X + R.W + S_(4), Y + H - S_(5), S_(5), S_(5), Pix(Theme.AccentSoft));
        Bitmap.TextOut(R.X, Y + S_(1), R.T.Txt, Pix(Theme.Accent));
        end;
      tkSNum:
        begin
        Bitmap.FontName := SansName;
        Bitmap.FontHeight := Max(S_(9), Round(FontSize * 0.6));
        Bitmap.FontStyle := [];
        Bitmap.TextOut(R.X, Y + S_(4), R.T.Txt, Pix(StrongPixel));
        end;
      tkHead:
        begin
        Bitmap.FontName := SansName;
        Bitmap.FontHeight := HeadSz;
        Bitmap.FontStyle := [fsBold];
        if SearchMode then C := Pix(Theme.Accent) else C := Pix(Theme.Muted);
        Bitmap.TextOut(R.X, Y + S_(3), R.T.Txt, C);
        end;
      tkWord:
        begin
        if SearchMode then Bitmap.FontName := SansName else Bitmap.FontName := SerifName;
        Bitmap.FontHeight := FontSize;
        Bitmap.FontStyle := [];
        if R.T.Bold then Bitmap.FontStyle := Bitmap.FontStyle + [fsBold];
        if R.T.Ital then Bitmap.FontStyle := Bitmap.FontStyle + [fsItalic];
        if R.T.Mark then
          Bitmap.FillRoundRectAntialias(R.X - S_(2), Y + S_(3), R.X + R.W + S_(2), Y + H - S_(3), S_(4), S_(4), Pix(Theme.Mark));
        if Interlinear and (not SearchMode) and R.T.Sub and InterOf(R.T.Strong, InterL, InterT) then
          begin
          Bitmap.FontName := SansName;
          Bitmap.FontHeight := Max(S_(9), Round(FontSize * 0.62));
          Bitmap.FontStyle := [];
          Bitmap.TextOut(R.X, Y + Round(FontSize * 1.3), InterL, Pix(StrongPixel));
          if InterTrans then
            begin
            Bitmap.FontStyle := [fsItalic];
            Bitmap.TextOut(R.X, Y + Round(FontSize * 1.3) + Round(Max(S_(9), Round(FontSize * 0.62)) * 1.4), InterT, Pix(Theme.Muted));
            end;
          if SearchMode then Bitmap.FontName := SansName else Bitmap.FontName := SerifName;
          Bitmap.FontHeight := FontSize;
          Bitmap.FontStyle := [];
          if R.T.Bold then Bitmap.FontStyle := Bitmap.FontStyle + [fsBold];
          if R.T.Ital then Bitmap.FontStyle := Bitmap.FontStyle + [fsItalic];
          end;
        if R.T.Red then C := Pix(Theme.Red)
        else if StrongColor and (R.T.Strong <> '') and not SearchMode then C := Pix(StrongPixel)
        else C := Pix(Theme.Text);
        Bitmap.TextOut(R.X, Y, R.T.Txt, C);
        if i = HoverRun then
          Bitmap.FillRect(R.X, Y + H - S_(8), R.X + R.W, Y + H - S_(8) + Max(1, S_(2)), Pix(Theme.Accent), dmSet);
        end;
    end;
    end;
  { a slim scrollbar }
  if ContentH > Pane.Height then
    begin
    Th := Max(S_(36), Round(Pane.Height * Pane.Height / ContentH));
    Y := Round(ScrollY / (ContentH - Pane.Height) * (Pane.Height - Th));
    Bitmap.FillRoundRectAntialias(Pane.Width - S_(10), Y + 2, Pane.Width - S_(4), Y + Th - 2, S_(3), S_(3), Pix(Theme.Line));
    end;
end;

{ ------------------------------------------------------------------ input }

procedure TMainForm.PaneWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
begin
  ScrollY := ScrollY - WheelDelta div 2;
  ClampScroll;
  Redraw;
  Handled := True;
end;

procedure TMainForm.PaneMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i, H: Integer;
  T: String;
begin
  Selecting := False;
  if Button = mbRight then begin ShowPaneMenu(X, Y); Exit; end;
  if Moved then Exit;
  if HasSel then begin ClearSel; Redraw; end;
  if (not SearchMode) and (Button = mbLeft) then
    begin
    i := RunAt(X, Y);
    if (i >= 0) and (Runs[i].T.Kind = tkNote) then ShowNote(i, X, Y)
    else if (i >= 0) and (Runs[i].T.Strong <> '') then ShowStrongs(i, X, Y);
    Exit;
    end;
  if not SearchMode then Exit;
  H := Round(FontSize * 1.7);
  for i := 0 to High(Runs) do
    if (X >= Runs[i].X) and (X <= Runs[i].X + Runs[i].W + S_(40)) and (Y + ScrollY >= Runs[i].Y) and (Y + ScrollY < Runs[i].Y + H) then
      begin
      if (Runs[i].T.Ref >= Length(Hits)) and (Runs[i].T.Ref < Length(Hits) + Length(HitSuggest)) then
        begin
        T := HitSuggest[Runs[i].T.Ref - Length(Hits)];
        Hinting := False; SearchEd.Font.Color := Theme.Text; SearchEd.Text := T;
        RunSearch(T);
        end
      else if Runs[i].T.Ref = Length(Hits) + Length(HitSuggest) then
        begin
        SrchPopular := not SrchPopular;
        PutSetting('gui.search.popular', IfThen(SrchPopular, '1', '0'));
        Screen.Cursor := crHourGlass;
        try
          if HitTerm <> '' then RunSearch(HitTerm);
        finally
          Screen.Cursor := crDefault;
        end;
        end
      else if (Runs[i].T.Ref >= 0) and (Runs[i].T.Ref < Length(Hits)) then
        begin
        if (Button = mbMiddle) or (ssCtrl in Shift) then
          NewTab(ModSpec, Hits[Runs[i].T.Ref].B, Hits[Runs[i].T.Ref].C, Hits[Runs[i].T.Ref].V, 0, True)
        else
          begin
          SearchMode := False;
          GoVerse(Hits[Runs[i].T.Ref].B, Hits[Runs[i].T.Ref].C, Hits[Runs[i].T.Ref].V);
          end;
        end;
      Exit;
      end;
end;

{ right click in the text: where the click is decides the location the items work on }
procedure TMainForm.ShowPaneMenu(X, Y: Integer);
var
  R, Ref, k: Integer;
  Mi, Sub: TMenuItem;
  Osis: String;
  P: TPoint;
begin
  if Bib = nil then Exit;
  Ref := -1;
  R := HitPos(X, Y).Run;
  if (R >= 0) and (R <= High(Runs)) then Ref := Runs[R].T.Ref;
  if SearchMode then
    begin
    if (Ref < 0) or (Ref > High(Hits)) then Exit;
    PendB := Hits[Ref].B; PendC := Hits[Ref].C; PendV := Hits[Ref].V;
    end
  else
    begin
    PendB := CurBook; PendC := CurChap;
    if Ref >= 1 then PendV := Ref else PendV := 1;
    end;
  PaneMenu.Items.Clear;
  Mi := TMenuItem.Create(PaneMenu);
  Mi.Caption := 'Open ' + Bib^.GetBookName(PendB) + ' ' + IntToStr(PendC) + ':' + IntToStr(PendV) + ' in a new tab';
  Mi.OnClick := @MenuNewTabHere;
  PaneMenu.Items.Add(Mi);
  Mi := TMenuItem.Create(PaneMenu);
  Mi.Caption := 'Open it in another version…';
  Mi.OnClick := @MenuOtherVersion;
  PaneMenu.Items.Add(Mi);
  Mi := TMenuItem.Create(PaneMenu);
  Mi.Caption := 'Compare this verse in all versions…';
  Mi.OnClick := @MenuCompare;
  PaneMenu.Items.Add(Mi);
  Mi := TMenuItem.Create(PaneMenu);
  Mi.Caption := '-';
  PaneMenu.Items.Add(Mi);
  Osis := Bib^.GetBookOSIS(PendB);
  Mi := TMenuItem.Create(PaneMenu);
  if AidIsBookmarked(Osis, PendC, PendV) then Mi.Caption := '★ Remove the bookmark' else Mi.Caption := '☆ Bookmark this verse';
  Mi.OnClick := @MenuBookmark;
  PaneMenu.Items.Add(Mi);
  Sub := TMenuItem.Create(PaneMenu);
  Sub.Caption := 'Highlight';
  PaneMenu.Items.Add(Sub);
  for k := 0 to AidColors do
    begin
    Mi := TMenuItem.Create(PaneMenu);
    if k = 0 then Mi.Caption := 'No highlight' else Mi.Caption := AidColorNames[k];
    Mi.Tag := k;
    Mi.Checked := AidColor(Osis, PendC, PendV) = k;
    Mi.OnClick := @MenuHighlight;
    Sub.Add(Mi);
    end;
  Mi := TMenuItem.Create(PaneMenu);
  if AidNote(Osis, PendC, PendV) <> '' then Mi.Caption := '✎ Edit the note…' else Mi.Caption := '✎ Add a note…';
  Mi.OnClick := @MenuNote;
  PaneMenu.Items.Add(Mi);
  Mi := TMenuItem.Create(PaneMenu);
  if AidTags(Osis, PendC, PendV) <> '' then Mi.Caption := '# Tags: ' + AidTags(Osis, PendC, PendV) + '…' else Mi.Caption := '# Add tags…';
  Mi.OnClick := @MenuTags;
  PaneMenu.Items.Add(Mi);
  Mi := TMenuItem.Create(PaneMenu);
  Mi.Caption := '-';
  PaneMenu.Items.Add(Mi);
  Mi := TMenuItem.Create(PaneMenu);
  Mi.Caption := 'Copy';
  Mi.OnClick := @CopyClick;
  PaneMenu.Items.Add(Mi);
  P := Pane.ClientToScreen(Point(X, Y));
  PaneMenu.PopUp(P.X, P.Y);
end;

procedure TMainForm.MenuNewTabHere(Sender: TObject);
begin
  NewTab(ModSpec, PendB, PendC, PendV, 0, True);
end;

{ the verse in every version of the module folders }
procedure TMainForm.MenuCompare(Sender: TObject);
var
  Paths: TStringArray;
  Arr: TModEntries;
  Names, Texts: array of String;
  i, k, B2: Integer;
  K2: AbsBibPtr;
  Osis, T: String;
begin
  if Bib = nil then Exit;
  Paths := LoadPaths;
  SetLength(Arr, 0);
  Screen.Cursor := crHourGlass;
  try
    for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
    Osis := Bib^.GetBookOSIS(PendB);
    SetLength(Names, 0); SetLength(Texts, 0);
    for i := 0 to High(Arr) do
      begin
      for k := 0 to High(Names) do
        if Names[k] = UpperCase(ModuleBaseName(Arr[i].Spec)) then Break;
      if (Length(Names) > 0) and (k <= High(Names)) and (Names[k] = UpperCase(ModuleBaseName(Arr[i].Spec))) then Continue;      { the same module in two folders }
      K2 := AcquireBib(Arr[i].Spec);
      if K2 = nil then Continue;
      try
        B2 := 0;
        for k := 1 to K2^.GetBookCount do
          if SameText(K2^.GetBookOSIS(k), Osis) then begin B2 := k; Break; end;
        if (B2 = 0) or (PendC > K2^.GetChapterCount(B2)) or (PendV > K2^.GetVerseCount(B2, PendC)) then Continue;
        if not K2^.SetRef(B2, PendC, PendV) then Continue;
        T := Trim(K2^.GetVerseText);
        if Copy(T, 1, 2) = #$C2#$B6 then T := Trim(Copy(T, 3, MaxInt));
        if T = '' then Continue;
        SetLength(Names, Length(Names) + 1); SetLength(Texts, Length(Texts) + 1);
        Names[High(Names)] := UpperCase(ModuleBaseName(Arr[i].Spec));
        Texts[High(Texts)] := T;
      finally
        ReleaseBib(K2);
      end;
      end;
  finally
    Screen.Cursor := crDefault;
  end;
  CompareDialog(Self, Theme, Bib^.GetBookName(PendB) + ' ' + IntToStr(PendC) + ':' + IntToStr(PendV), Names, Texts);
end;

procedure TMainForm.MenuOtherVersion(Sender: TObject);
begin
  ModMode := 1;
  ShowModList;
end;

{ ---- reading aids ---- }

{ the colour and marker of every verse of the chapter on screen }
procedure TMainForm.LoadVerseAids;
var
  V: Integer;
  Osis: String;
begin
  SetLength(VerseColor, Length(VerseY));
  SetLength(VerseMark, Length(VerseY));
  if Bib = nil then Exit;
  Osis := Bib^.GetBookOSIS(CurBook);
  for V := 1 to Length(VerseY) do
    begin
    VerseColor[V - 1] := AidColor(Osis, CurChap, V);
    VerseMark[V - 1] := '';
    if AidIsBookmarked(Osis, CurChap, V) then VerseMark[V - 1] := '★';
    if AidNote(Osis, CurChap, V) <> '' then VerseMark[V - 1] := VerseMark[V - 1] + '✎';
    end;
end;

{ merge with the sync folder, when there is one (nothing to say if all is well) }
procedure TMainForm.SyncQuiet;
var Msg: String;
begin
  if not SyncOn then Exit;
  SyncNow(Msg);
  LoadVerseAids;
  if not SearchMode then begin ClearSel; LayoutRuns; ClampScroll; end;
  Redraw;
end;

procedure TMainForm.SyncChanged(Sender: TObject);
begin
  LoadVerseAids;
  if not SearchMode then begin ClearSel; LayoutRuns; ClampScroll; end;
  Redraw;
end;

procedure TMainForm.DoSync;
begin
  SyncDialog(Self, Theme, @SyncChanged);
end;

procedure TMainForm.AppActivated(Sender: TObject);
begin
  if SyncOn and (Bib <> nil) then SyncQuiet;
end;

procedure TMainForm.AidsChanged;
var Msg: String;
begin
  if SyncOn then SyncNow(Msg);
  LoadVerseAids;
  if not SearchMode then begin ClearSel; LayoutRuns; ClampScroll; end;
  Redraw;
end;

procedure TMainForm.MenuBookmark(Sender: TObject);
begin
  AidToggleBookmark(Bib^.GetBookOSIS(PendB), PendC, PendV);
  AidsChanged;
end;

procedure TMainForm.MenuHighlight(Sender: TObject);
begin
  AidSetColor(Bib^.GetBookOSIS(PendB), PendC, PendV, (Sender as TMenuItem).Tag);
  AidsChanged;
end;

procedure TMainForm.MenuNote(Sender: TObject);
var
  Osis, T: String;
begin
  Osis := Bib^.GetBookOSIS(PendB);
  T := AidNote(Osis, PendC, PendV);
  if NoteDialog(Self, Theme, 'Note on ' + Bib^.GetBookName(PendB) + ' ' + IntToStr(PendC) + ':' + IntToStr(PendV), T) then
    begin
    AidSetNote(Osis, PendC, PendV, T);
    AidsChanged;
    end;
end;

procedure TMainForm.MenuTags(Sender: TObject);
var
  Osis, T: String;
begin
  Osis := Bib^.GetBookOSIS(PendB);
  T := AidTags(Osis, PendC, PendV);
  if TagsDialog(Self, Theme, 'Tags on ' + Bib^.GetBookName(PendB) + ' ' + IntToStr(PendC) + ':' + IntToStr(PendV), T) then
    begin
    AidSetTags(Osis, PendC, PendV, T);
    AidsChanged;
    end;
end;

procedure TMainForm.DoAids;
begin
  AidsDialog(Self, Theme, Bib, @RefOpen);
  AidsChanged;
end;

{ a reference from a cross reference pop-up }
procedure TMainForm.RefOpen(B, C, V: Integer; InNewTab: Boolean);
begin
  if InNewTab then NewTab(ModSpec, B, C, V, 0, True)
  else
    begin
    SearchMode := False;
    GoVerse(B, C, V);
    end;
end;

procedure TMainForm.FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { tab keys work wherever the focus is }
  if ssCtrl in Shift then
    case Key of
      VK_T: begin if ssShift in Shift then DoCommand(cmReopenTab) else DoCommand(cmNewTab); Key := 0; Exit; end;
      VK_W: begin DoCommand(cmCloseTab); Key := 0; Exit; end;
      VK_TAB, VK_NEXT, VK_PRIOR:
        if (Key = VK_TAB) or (Tabs.Count > 1) then
          begin
          if (Key = VK_PRIOR) or ((Key = VK_TAB) and (ssShift in Shift)) then ActivateTab((ActiveTab + Tabs.Count - 1) mod Tabs.Count)
          else ActivateTab((ActiveTab + 1) mod Tabs.Count);
          Key := 0; Exit;
          end;
      VK_1..VK_9:
        begin
        if Key = VK_9 then ActivateTab(Tabs.Count - 1) else ActivateTab(Key - VK_1);
        Key := 0; Exit;
        end;
      VK_D: if ssShift in Shift then begin ThemeClick(nil); Key := 0; Exit; end;
    end;
  if SearchEd.Focused then Exit;
  case Key of
    VK_LEFT: begin if ssAlt in Shift then HistGo(-1) else PrevClick(nil); Key := 0; end;
    VK_RIGHT: begin if ssAlt in Shift then HistGo(1) else NextClick(nil); Key := 0; end;
    VK_DOWN: begin Inc(ScrollY, S_(60)); ClampScroll; Redraw; Key := 0; end;
    VK_UP: begin Dec(ScrollY, S_(60)); ClampScroll; Redraw; Key := 0; end;
    VK_NEXT: begin Inc(ScrollY, Pane.Height - S_(80)); ClampScroll; Redraw; Key := 0; end;
    VK_PRIOR: begin Dec(ScrollY, Pane.Height - S_(80)); ClampScroll; Redraw; Key := 0; end;
    VK_HOME: begin ScrollY := 0; Redraw; Key := 0; end;
    VK_END: begin ScrollY := ContentH; ClampScroll; Redraw; Key := 0; end;
    VK_ESCAPE: if LocBox.Visible then begin CloseDrop; Key := 0; end else if Drop.Visible then begin CloseDrop; Key := 0; end else if HasSel then begin ClearSel; Redraw; Key := 0; end else if SearchMode then begin GoChapter(CurBook, CurChap); Key := 0; end;
    VK_F: if ssCtrl in Shift then begin SearchEd.SetFocus; SearchEd.SelectAll; Key := 0; end;
    VK_C: if ssCtrl in Shift then begin CopyClick(nil); Key := 0; end;
    VK_A: if ssCtrl in Shift then begin DoCommand(13); Key := 0; end;
    VK_Q: if ssCtrl in Shift then begin Close; Key := 0; end;
    VK_R: if ssCtrl in Shift then begin DoCommand(17); Key := 0; end;
    VK_ADD, VK_OEM_PLUS: if ssCtrl in Shift then begin BiggerClick(nil); Key := 0; end;
    VK_SUBTRACT, VK_OEM_MINUS: if ssCtrl in Shift then begin SmallerClick(nil); Key := 0; end;
    VK_G: if ssCtrl in Shift then begin OpenLoc; Key := 0; end;
    VK_O: if ssCtrl in Shift then begin ModClick(nil); Key := 0; end;
  end;
end;

procedure TMainForm.SearchEnter(Sender: TObject);
begin
  if Hinting then begin SearchEd.Text := ''; SearchEd.Font.Color := Theme.Text; Hinting := False; end;
  if Trim(SearchEd.Text) = '' then ShowRecent;
end;

{ the searches made before, under the search box }
procedure TMainForm.ShowRecent;
var L: TStringList; M: TPopupMenu; It: TMenuItem; i: Integer; P: TPoint;
begin
  L := TStringList.Create;
  try
    RecentSearches(L);
    if L.Count = 0 then Exit;
    M := TPopupMenu.Create(Self);
    for i := 0 to L.Count - 1 do
      begin
      It := TMenuItem.Create(M);
      It.Caption := L[i];
      It.Tag := i;
      It.OnClick := @RecentClick;
      M.Items.Add(It);
      end;
    It := TMenuItem.Create(M);
    It.Caption := '-';
    M.Items.Add(It);
    It := TMenuItem.Create(M);
    It.Caption := 'Clear recent searches';
    It.Tag := -1;
    It.OnClick := @RecentClick;
    M.Items.Add(It);
    P := SearchEd.ClientToScreen(Point(0, SearchEd.Height + S_(4)));
    M.PopUp(P.X, P.Y);
  finally
    L.Free;
  end;
end;

procedure TMainForm.RecentClick(Sender: TObject);
var L: TStringList; T: String;
begin
  if TMenuItem(Sender).Tag < 0 then begin ClearRecentSearches; Exit; end;
  L := TStringList.Create;
  try
    RecentSearches(L);
    if TMenuItem(Sender).Tag >= L.Count then Exit;
    T := L[TMenuItem(Sender).Tag];
  finally
    L.Free;
  end;
  Hinting := False; SearchEd.Font.Color := Theme.Text; SearchEd.Text := T;
  RunSearch(T);
end;

procedure TMainForm.SearchExit(Sender: TObject);
begin
  if Trim(SearchEd.Text) = '' then begin Hinting := True; SearchEd.Text := SearchHint; SearchEd.Font.Color := Theme.Muted; end;
end;

function TMainForm.SearchText: String;
begin
  if Hinting then Result := '' else Result := Trim(SearchEd.Text);
end;

procedure TMainForm.SearchKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
    begin
    if SrchWithin and SearchMode and (Length(Hits) > 0) and (SearchText <> '') then RefineHits(SearchText)
    else RunSearch(SearchText);
    Key := 0;
    end
  else if (Key = VK_DOWN) and (Trim(SearchEd.Text) = '') then
    begin
    ShowRecent;
    Key := 0;
    end
  else if Key = VK_ESCAPE then
    begin
    SearchEd.Text := '';
    if SearchMode then GoChapter(CurBook, CurChap);
    if Pane.CanFocus then Pane.SetFocus;
    Key := 0;
    end;
end;

{ the search results of Hits / HitTerm as the reading area }
procedure TMainForm.ShowHits;
var
  N, Avail: Integer;
  Cap: String;
begin
  SearchMode := True;
  ClearSel;
  SetLength(Toks, 0);
  for N := 0 to High(HitSuggest) do
    begin
    SetLength(Toks, Length(Toks) + 1);
    with Toks[High(Toks)] do
      begin
      Txt := 'Did you mean  ' + HitSuggest[N] + '  ?';
      Kind := tkHead; Ref := Length(Hits) + N; Red := False; Ital := False; Bold := True; Mark := False; Strong := ''; Glue := False; Note := ''; NoteX := False;
      end;
    end;
  for N := 0 to High(Hits) do
    begin
    if (HitTopicN > 0) and ((N = 0) or (N = HitTopicN)) then
      begin
      SetLength(Toks, Length(Toks) + 1);
      with Toks[High(Toks)] do
        begin
        if N = 0 then Txt := 'About “' + HitTopic + '”' else Txt := 'Verses with the words';
        Kind := tkHead; Ref := -1; Red := False; Ital := True; Bold := False; Mark := False; Strong := ''; Glue := False; Note := ''; NoteX := False;
        end;
      end;
    SetLength(Toks, Length(Toks) + 1);
    with Toks[High(Toks)] do
      begin
      Txt := Bib^.GetBookName(Hits[N].B) + ' ' + IntToStr(Hits[N].C) + ':' + IntToStr(Hits[N].V) + IfThen(Hits[N].Src <> '', '     ' + SrcLabel(Hits[N].Src), '');
      Kind := tkHead; Ref := N; Red := False; Ital := False; Bold := True; Mark := False; Strong := ''; Glue := False; Note := ''; NoteX := False;
      end;
    AddPlainToks(Hits[N].Txt, N);
    end;
  { as much of "N verses for “term” (how)" as fits before the search box }
  Avail := SearchBox.Left - TitleLbl.Left - S_(12);
  Cap := IntToStr(Length(Hits)) + ' verses for “' + HitTerm + '”';
  TitleLbl.Canvas.Font.Assign(TitleLbl.Font);
  if (HitInfo <> '') and (TitleLbl.Canvas.TextWidth(Cap + '  (' + HitInfo + ')') <= Avail) then Cap := Cap + '  (' + HitInfo + ')';
  if TitleLbl.Canvas.TextWidth(Cap) > Avail then Cap := IntToStr(Length(Hits)) + ' verses';
  TitleLbl.Hint := IntToStr(Length(Hits)) + ' verses for “' + HitTerm + '”' + IfThen(HitInfo <> '', '  (' + HitInfo + ')', '');
  TitleLbl.ShowHint := True;
  TitleLbl.Caption := Cap;
  LayoutRuns;
  ScrollY := 0;
  Redraw;
end;

{ close spellings of what was searched for (the words of the module are collected the first time) }
procedure TMainForm.MakeSuggestions(const Term: String);
var
  B, C, V, N: Integer;
  T: String;
begin
  SetLength(HitSuggest, 0);
  if (Bib = nil) or ((SrchFlags and 4) <> 0) then Exit;
  if (Vocab = nil) or (VocabSpec <> ModSpec) then
    begin
    FreeAndNil(Vocab);
    Vocab := TVocab.Create;
    VocabSpec := ModSpec;
    for B := 1 to Min(66, Bib^.GetBookCount) do
      for C := 1 to Bib^.GetChapterCount(B) do
        begin
        N := Bib^.GetVerseCount(B, C);
        for V := 1 to N do
          begin
          Bib^.SetRef(B, C, V);
          T := Bib^.GetVerseText;
          Vocab.AddText(T);
          end;
        end;
    end;
  Vocab.Suggest(Term, HitSuggest);
end;

{ The words people think in (the King James, or the Bible chosen in Settings): the verses of that fallback module (when it is
  installed) that have what was searched for, with their text in the open module, put in Hits.  False when there is no such
  module, or no verse. }
function TMainForm.KjvFallback(const Term: String; Multi: Boolean; const Items: TFindItems; B1, B2: Integer; out KName: String; const Strong: String): Boolean;
var
  Arr: TModEntries;
  Paths: TStringArray;
  Spans: TSpans;
  K: AbsBibPtr;
  Spec, Osis, T, T2: String;
  i, B, KB, C, V: Integer;
  Ok: Boolean;
  H: THit;
  KC: TTextCache;
  KI: Integer;
begin
  Result := False;
  KName := '';
  if ((SrchFlags and 4) <> 0) or (Bib = nil) then Exit;
  Paths := LoadPaths;
  SetLength(Arr, 0);
  for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
  i := FindSearchFallback(Arr);
  if i < 0 then Exit;
  Spec := Arr[i].Spec;
  if Spec = ModSpec then Exit;
  K := AcquireBib(Spec);
  if K = nil then Exit;
  try
    KName := K^.GetName;
    KC := TextCacheFor(K);
    SetLength(Hits, 0);
    for B := B1 to B2 do
      begin
      Osis := Bib^.GetBookOSIS(B);
      KB := 0;
      for i := 1 to K^.GetBookCount do
        if SameText(K^.GetBookOSIS(i), Osis) then KB := i;
      if KB = 0 then Continue;
      for C := 1 to K^.GetChapterCount(KB) do
        begin
        if (KC <> nil) and (C = 1) then KI := KC.First[KC.BookOf(Osis)];
        for V := 1 to K^.GetVerseCount(KB, C) do
          begin
          if (KC <> nil) and (Strong = '') then
            begin
            if (KI >= KC.After[KC.BookOf(Osis)]) or (KC.C[KI] <> C) or (KC.V[KI] <> V) then Continue;
            T := KC.T[KI]; Inc(KI);
            end
          else
            begin
            K^.SetRef(KB, C, V);
            if (Strong = '') and (not RawMayMatch(K^.GetRawVerse, Items, (SrchFlags and 2) <> 0)) then Continue;
            T := K^.GetVerseText;
            TakePilcrow(T);
            end;
          if Strong <> '' then Ok := VerseHasStrongs(K, Strong)
          else if Multi then Ok := FindCount(T, Items, (SrchFlags and 1) <> 0, (SrchFlags and 2) <> 0, (SrchFlags and 8) <> 0) = Length(Items)
          else Ok := FindSpans(T, Term, SrchFlags, Spans);
          if not Ok then Continue;
          if not Bib^.SetRef(B, C, V) then Continue;
          T2 := Bib^.GetVerseText;
          TakePilcrow(T2);
          if Trim(T2) = '' then Continue;
          H.B := B; H.C := C; H.V := V; H.Txt := T2;
          SetLength(Hits, Length(Hits) + 1);
          Hits[High(Hits)] := H;
          if Length(Hits) >= HitCap then Exit(True);
          end;
        end;
      end;
    RankHitList;
    Result := Length(Hits) > 0;
  finally
    ReleaseBib(K);
  end;
end;

{ the original word of the first Strong's number of a word (cached): Lemma and Trans can be empty }
function TMainForm.InterOf(const Strong: String; out Lemma, Trans: String): Boolean;
var
  Key, Nums, One, Raw, L, T: String;
  Idx, P: Integer;
  D: AbsDictPtr;
  Got: Boolean;
begin
  Lemma := ''; Trans := '';
  Result := False;
  Nums := Strong;
  while Nums <> '' do
    begin
    P := Pos(' ', Nums);
    if P = 0 then begin One := Nums; Nums := ''; end else begin One := Copy(Nums, 1, P - 1); Delete(Nums, 1, P); end;
    if One = '' then Continue;
    Key := One;
    Idx := InterCache.IndexOfName(Key);
    if Idx < 0 then
      begin
      L := ''; T := '';
      if UpCase(Key[1]) = 'G' then begin Got := OpenDict(DictG, DictGSpec, 'gui.strongs.greek', 'GreekDef'); D := DictG; end
      else begin Got := OpenDict(DictH, DictHSpec, 'gui.strongs.hebrew', 'HebrewDef'); D := DictH; end;
      if Got then
        begin
        P := D^.FindKey(Key);
        if P > 0 then begin Raw := D^.GetEntryAt(P); StrongsOrth(Raw, L, T); end;
        end;
      InterCache.Add(Key + '=' + L + #9 + T);
      Idx := InterCache.IndexOfName(Key);
      end;
    Raw := InterCache.ValueFromIndex[Idx];
    P := Pos(#9, Raw);
    L := Copy(Raw, 1, P - 1); T := Copy(Raw, P + 1, MaxInt);
    if L <> '' then
      begin
      if Lemma <> '' then begin Lemma := Lemma + ' '; Trans := Trans + ' '; end;
      Lemma := Lemma + L; Trans := Trans + T;
      Result := True;
      end;
    if Pos(' ', Lemma) > 0 then Break;      { two original words are enough }
    end;
end;

{ the blue of the words with a Strong's number and of their numbers: soft, so that it does not shout }
function TMainForm.StrongPixel: TColor;
begin
  if Dark then Result := RGBToColor(135, 172, 225) else Result := RGBToColor(68, 108, 170);
end;

{ the verses of the last search that also have the words of a new one (an exclusion, a phrase, NEAR... all work) }
procedure TMainForm.RefineHits(const Term: String);
var
  Items: TFindItems;
  Kept: array of THit;
  i: Integer;
  Spans: TSpans;
  Ok: Boolean;
begin
  if (SrchFlags and 4) = 0 then SplitFindTerm(Term, Items)
  else if not SrchCompile(Term, SrchFlags) then
    begin
    InfoDialog(Self, Theme, 'Search', 'That is not a valid regular expression:' + LineEnding + SrchReErr);
    Exit;
    end;
  SetLength(Kept, 0);
  for i := 0 to High(Hits) do
    begin
    if (SrchFlags and 4) = 0 then Ok := FindCount(Hits[i].Txt, Items, (SrchFlags and 1) <> 0, (SrchFlags and 2) <> 0, (SrchFlags and 8) <> 0) = Length(Items)
    else Ok := FindSpans(Hits[i].Txt, Term, SrchFlags, Spans);
    if not Ok then Continue;
    SetLength(Kept, Length(Kept) + 1);
    Kept[High(Kept)] := Hits[i];
    end;
  Hits := Kept;
  HitTopic := ''; HitTopicN := 0;
  SetLength(HitExtra, Length(HitExtra) + 1);
  HitExtra[High(HitExtra)] := Term;
  HitInfo := HitInfo + ', within the results: “' + Term + '”';
  SetLength(HitSuggest, 0);
  ShowHits;
end;

{ the scope chip that is lit: what the search text names with in: (when it is one of the chips), else the scope that was set }
function TMainForm.TermScope: Integer;
var Cur, Rest, V, BN: String; Sp: TFindItems; W: Integer;
begin
  Result := SrchScope;
  if (not SearchMode) or (HitTerm = '') or (Bib = nil) then Exit;
  if not ExtractInFilters(HitTerm, Rest, Sp) then Exit;
  if Length(Sp) = 0 then Exit;
  if Length(Sp) > 1 then Exit(-2);
  V := LowerCase(Trim(Sp[0]));
  W := InScopeWord(V);
  if W >= 0 then Exit(W);
  BN := LowerCase(Bib^.GetBookName(CurBook));
  if V = BN then Exit(3);
  if V = BN + ' ' + IntToStr(CurChap) then Exit(10);
  Result := -2;
end;

{ a click on a scope chip or a Search menu scope: it is written into the search text as in:..., so that people learn it }
procedure TMainForm.ScopeToText(Id: Integer);
var Cur, W: String;
begin
  Cur := '';
  if SearchMode and (HitTerm <> '') then Cur := HitTerm
  else if (not Hinting) and (Trim(SearchEd.Text) <> '') then Cur := Trim(SearchEd.Text);
  if (Cur = '') or (Bib = nil) then
    begin
    SrchScope := Id;
    PutSetting('gui.search.scope', IntToStr(SrchScope));
    Exit;
    end;
  SrchScope := 0;
  PutSetting('gui.search.scope', '0');
  case Id of
    0: W := '';
    1: W := 'ot';
    2: W := 'nt';
    3: W := LowerCase(Bib^.GetBookName(CurBook));
    4: W := 'law';
    5: W := 'history';
    6: W := 'wisdom';
    7: W := 'prophets';
    8: W := 'gospels';
    9: W := 'letters';
    else W := LowerCase(Bib^.GetBookName(CurBook)) + ' ' + IntToStr(CurChap);
  end;
  Cur := ReplaceInFilter(Cur, W);
  Hinting := False;
  SearchEd.Font.Color := Theme.Text;
  SearchEd.Text := Cur;
  if SearchMode then RunSearch(Cur);
end;

procedure TMainForm.RunSearch(const Term: String);
const
  ScopeNames: array[0..10] of String = ('', 'Old Testament', 'New Testament', '', 'Law', 'History', 'Wisdom and poetry', 'Prophets', 'Gospels', 'Letters', '');
var
  B, C, V, N, B1, B2, Cnt, K, J: Integer;
  T: String;
  H: THit;
  Spans: TSpans;
  Items: TFindItems;
  Multi: Boolean;
  AnyHits: array of THit;
  AnyCnt: array of Integer;
  SaveHits: array of THit;
  SaveInfo, KName, SNum: String;
  RefR: BibRef;
  Cache: TTextCache;
  CI: Integer;
  CoreO: TSearchOpts;
  CoreR: TSearchResult;
  CoreAlts: TFindItems;
  CoreRest: String;
begin
  if (Bib = nil) or (Term = '') then Exit;
  HitTopic := ''; HitTopicN := 0; HitAllN := 0;
  SetLength(HitExtra, 0);
  FuzzyPhrases := SrchFuzzy;
  { a place (John 3:16) goes there; a Strong's number (G26) finds the verses with it }
  if ReferenceTerm(Bib, Term, RefR) and not StrongsTerm(Term, SNum) then
    begin
    SearchMode := False;
    GoVerse(RefR.Book, RefR.Chapter, Max(1, RefR.Verse));
    if Pane.CanFocus then Pane.SetFocus;
    Exit;
    end;
  AddRecentSearch(Term);
  if StrongsTerm(Term, SNum) then begin StrongsSearch(Term, SNum); Exit; end;
  if ((SrchFlags and 14) <> 0) and not SrchCompile(Term, SrchFlags) then
    begin
    InfoDialog(Self, Theme, 'Search', 'That is not a valid regular expression:' + LineEnding + SrchReErr);
    Exit;
    end;
  { OR, brackets and in: are for the search of mkbibsearch (the same in every reader) }
  if ((SrchFlags and 4) = 0) and (ExpandFindTerm(Term, CoreAlts) or ExtractInFilters(Term, CoreRest, CoreAlts)) then
    begin
    SetLength(Hits, 0);
    HitTerm := Term;
    HitFlags := SrchFlags;
    HitInfo := '';
    if (SrchFlags and 1) <> 0 then HitInfo := HitInfo + ', match case';
    if (SrchFlags and 2) <> 0 then HitInfo := HitInfo + ', whole words';
    if (SrchFlags and 8) <> 0 then HitInfo := HitInfo + ', word starts';
    HitInfo := Trim(HitInfo);
    if Copy(HitInfo, 1, 1) = ',' then HitInfo := Trim(Copy(HitInfo, 2, Length(HitInfo)));
    Screen.Cursor := crHourGlass;
    try
      if SrchAll and AllBibleSearch(Term, 1, Min(66, Bib^.GetBookCount)) then
        begin
        SetLength(HitSuggest, 0);
        ShowHits;
        if Pane.CanFocus then Pane.SetFocus;
        Exit;
        end;
      CoreO := DefaultSearchOpts;
      CoreO.Scope := SrchScope; CoreO.Book := CurBook; CoreO.Chap := CurChap;
      CoreO.CaseSens := (SrchFlags and 1) <> 0; CoreO.Whole := (SrchFlags and 2) <> 0; CoreO.Starts := (SrchFlags and 8) <> 0;
      CoreO.Max := 400; CoreO.Popular := SrchPopular;
      SearchBible(Bib, Term, CoreO, CoreR);
    finally
      Screen.Cursor := crDefault;
    end;
    if CoreR.BadPlace <> '' then
      begin
      InfoDialog(Self, Theme, 'Search', CoreR.Err);
      Exit;
      end;
    SetLength(Hits, Length(CoreR.Hits));
    for J := 0 to High(CoreR.Hits) do
      begin
      Hits[J].B := CoreR.Hits[J].B; Hits[J].C := CoreR.Hits[J].C; Hits[J].V := CoreR.Hits[J].V; Hits[J].Txt := CoreR.Hits[J].Txt; Hits[J].Src := '';
      end;
    HitFuzzy := False;
    if Length(Hits) > 1 then HitInfo := HitInfo + IfThen(HitInfo <> '', ', ', '') + IfThen(SrchPopular, 'well known verses first', 'Bible order');
    SetLength(HitSuggest, 0);
    if Length(Hits) = 0 then MakeSuggestions(Term);
    ShowHits;
    if Pane.CanFocus then Pane.SetFocus;
    Exit;
    end;
  { several words (not a regular expression): all of them in the verse, else any of them }
  Multi := (SrchFlags and 4) = 0;
  if Multi then
    begin
    SplitFindTerm(Term, Items);
    Multi := (Length(Items) > 1) or (Length(ExcludeItems) > 0) or (Pos('*', Term) > 0);     { words left out and wildcards are counted like several words }
    end;
  ScopeBooks(SrchScope, CurBook, Min(66, Bib^.GetBookCount), B1, B2);
  Screen.Cursor := crHourGlass;
  try
    SetLength(Hits, 0);
    SetLength(AnyHits, 0);
    SetLength(AnyCnt, 0);
    HitTerm := Term;
    HitFlags := SrchFlags;
    HitInfo := ScopeNames[SrchScope];
    if SrchScope = 3 then HitInfo := Bib^.GetBookName(CurBook);
    if SrchScope = 10 then HitInfo := Bib^.GetBookName(CurBook) + ' ' + IntToStr(CurChap);
    if (SrchFlags and 1) <> 0 then HitInfo := HitInfo + ', match case';
    if (SrchFlags and 2) <> 0 then HitInfo := HitInfo + ', whole words';
    if (SrchFlags and 8) <> 0 then HitInfo := HitInfo + ', word starts';
    if (SrchFlags and 4) <> 0 then HitInfo := HitInfo + ', regular expression';
    HitInfo := Trim(HitInfo);
    if Copy(HitInfo, 1, 1) = ',' then HitInfo := Trim(Copy(HitInfo, 2, Length(HitInfo)));
    if SrchAll and ((SrchFlags and 4) = 0) and AllBibleSearch(Term, B1, B2) then
      begin
      SetLength(HitSuggest, 0);
      ShowHits;
      if Pane.CanFocus then Pane.SetFocus;
      Exit;
      end;
    Cache := TextCacheFor(Bib);
    if SrchScope = 10 then Cache := nil;
    for B := B1 to B2 do
      for C := 1 to Bib^.GetChapterCount(B) do
       if (SrchScope <> 10) or (C = CurChap) then
        begin
        N := Bib^.GetVerseCount(B, C);
        if (Cache <> nil) and (C = 1) then CI := Cache.First[B - 1];
        for V := 1 to N do
          begin
          if Cache <> nil then
            begin
            { the plain text from the cache: the verses are in the order of the module }
            if (CI >= Cache.After[B - 1]) or (Cache.C[CI] <> C) or (Cache.V[CI] <> V) then
              begin
              { a verse without text is not in the cache }
              Continue;
              end;
            T := Cache.T[CI]; Inc(CI);
            end
          else
            begin
            Bib^.SetRef(B, C, V);
            if ((SrchFlags and 4) = 0) and (not RawMayMatch(Bib^.GetRawVerse, Items, (SrchFlags and 2) <> 0)) then Continue;
            T := Bib^.GetVerseText;
            TakePilcrow(T);
            end;
          if Multi then
            begin
            Cnt := FindCount(T, Items, (SrchFlags and 1) <> 0, (SrchFlags and 2) <> 0, (SrchFlags and 8) <> 0);
            if Cnt = 0 then Continue;
            H.B := B; H.C := C; H.V := V; H.Txt := T;
            if Cnt = Length(Items) then
              begin
              SetLength(Hits, Length(Hits) + 1);
              Hits[High(Hits)] := H;
              if Length(Hits) >= HitCap then Break;
              end
            else if Length(AnyHits) < 400 then
              begin
              SetLength(AnyHits, Length(AnyHits) + 1);
              SetLength(AnyCnt, Length(AnyHits));
              AnyHits[High(AnyHits)] := H;
              AnyCnt[High(AnyHits)] := Cnt;
              end;
            end
          else if FindSpans(T, Term, SrchFlags, Spans) then
            begin
            H.B := B; H.C := C; H.V := V; H.Txt := T;
            SetLength(Hits, Length(Hits) + 1);
            Hits[High(Hits)] := H;
            if Length(Hits) >= HitCap then Break;
            end;
          end;
        if Length(Hits) >= HitCap then Break;
        end;
    { a phrase in quotes that no verse has as typed: the verses that have its words near each other, in order }
    if (Length(Hits) = 0) and (not SrchFuzzy) and ((SrchFlags and 4) = 0) and HasPhraseItem(Items) then
      begin
      SrchFuzzy := True;
      try
        RunSearch(Term);
      finally
        SrchFuzzy := False;
      end;
      Exit;
      end;
    HitFuzzy := SrchFuzzy;
    FuzzyPhrases := SrchFuzzy;
    if HitFuzzy and (Length(Hits) > 0) then HitInfo := HitInfo + ', the words of the phrase in order';
    RankHitList;
    if Length(Hits) > 1 then HitInfo := HitInfo + IfThen(HitInfo <> '', ', ', '') + IfThen(SrchPopular, 'well known verses first', 'Bible order');
    AddTopicHits(Term, B1, B2, Multi and (Length(Hits) = 0) and (Length(AnyHits) > 0));
    if HitTopic <> '' then SetLength(AnyHits, 0);
    { no verse has all the words: the verses with any of them, those with most of the words first }
    if Multi and (Length(Hits) = 0) and (Length(AnyHits) > 0) then
      begin
      for K := Length(Items) - 1 downto 1 do
        for J := 0 to High(AnyHits) do
          if AnyCnt[J] = K then
            begin
            SetLength(Hits, Length(Hits) + 1);
            Hits[High(Hits)] := AnyHits[J];
            end;
      if HitInfo <> '' then HitInfo := HitInfo + '; ';
      HitInfo := HitInfo + 'no verse has all the words, these have some of them';
      end;
    SetLength(HitSuggest, 0);
    if (Length(Hits) = 0) or (Multi and (Pos('some of them', HitInfo) > 0)) then
      begin
      SaveHits := Copy(Hits);
      SaveInfo := HitInfo;
      if KjvFallback(Term, Multi, Items, B1, B2, KName) then
        HitInfo := 'found in ' + KName + ', shown in ' + ModName
      else
        begin
        Hits := SaveHits;
        HitInfo := SaveInfo;
        MakeSuggestions(Term);
        end;
      end;
  finally
    Screen.Cursor := crDefault;
  end;
  ShowHits;
  if Pane.CanFocus then Pane.SetFocus;
end;

{ how many hits are collected: with the well known verses first, all of them (up to a few thousand) are found, ordered, and then cut to 400 }
function TMainForm.HitCap: Integer;
begin
  if SrchPopular then Result := 4000 else Result := 400;
end;

procedure TMainForm.RankHitList;
var L: TSearchHits; i: Integer;
begin
  if (not SrchPopular) or (Length(Hits) < 2) then Exit;
  SetLength(L, Length(Hits));
  for i := 0 to High(Hits) do begin L[i].B := Hits[i].B; L[i].C := Hits[i].C; L[i].V := Hits[i].V; L[i].Txt := Hits[i].Txt; end;
  RankHits(L);
  if Length(L) > 400 then SetLength(L, 400);
  SetLength(Hits, Length(L));
  for i := 0 to High(L) do begin Hits[i].B := L[i].B; Hits[i].C := L[i].C; Hits[i].V := L[i].V; Hits[i].Txt := L[i].Txt; end;
end;

{ the Bibles of a verse found by a search of all of them: their names, or how many when there are many }
function TMainForm.SrcLabel(const Src: String): String;
var i, N: Integer;
begin
  N := 1;
  for i := 1 to Length(Src) do if Src[i] = ' ' then Inc(N);
  if N <= 4 then Result := Src else if HitAllN >= N then Result := IntToStr(N) + ' of ' + IntToStr(HitAllN) + ' Bibles' else Result := IntToStr(N) + ' Bibles';
end;

{ The words in every Bible that is installed: the verses are listed once, those found in most Bibles first, each with the Bibles
  that have them (Src), and the text shown is the open Bible's.  Names of the Bibles are the short module names. }
function TMainForm.AllBibleSearch(const Term: String; B1, B2: Integer): Boolean;
var
  Arr: TModEntries;
  Paths: TStringArray;
  Keys, Seen: TStringList;
  Via: AbsBibPtr;
  O: TSearchOpts;
  R: TSearchResult;
  i, j, k, Cnt, MaxCnt, Idx, NMods: Integer;
  Key, Nm: String;
  TH: array of THit;
  L: TSearchHits;
  Placed: array of Boolean;
begin
  Result := False;
  O := DefaultSearchOpts;
  O.Scope := SrchScope; O.Book := CurBook; O.Chap := CurChap;
  O.CaseSens := (SrchFlags and 1) <> 0; O.Whole := (SrchFlags and 2) <> 0; O.Starts := (SrchFlags and 8) <> 0;
  O.Max := 3000; O.Popular := False; O.Topics := False;
  Paths := LoadPaths;
  SetLength(Arr, 0);
  for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
  Keys := TStringList.Create;
  Keys.Sorted := True; Keys.Duplicates := dupIgnore;
  Seen := TStringList.Create;
  try
    NMods := 0;
    SetLength(TH, 0);
    for i := 0 to High(Arr) do
      begin
      if Seen.IndexOf(UpperCase(ModuleBaseName(Arr[i].Spec))) >= 0 then Continue;       { the same module in two folders }
      Seen.Add(UpperCase(ModuleBaseName(Arr[i].Spec)));
      if Arr[i].Spec = ModSpec then Via := Bib else Via := AcquireBib(Arr[i].Spec);
      if Via = nil then Continue;
      try
        if Via^.IsCommentary or (Via^.GetBookCount < 39) then Continue;
        Nm := UpperCase(ModuleBaseName(Arr[i].Spec));
        Inc(NMods);
        SearchBibleVia(Bib, Via, Term, O, R);
        for j := 0 to High(R.Hits) do
          begin
          Key := Format('%.3d%.3d%.3d', [R.Hits[j].B, R.Hits[j].C, R.Hits[j].V]);
          if Keys.Find(Key, Idx) then
            begin
            k := PtrInt(Keys.Objects[Idx]);
            TH[k].Src := TH[k].Src + ' ' + Nm;
            end
          else
            begin
            SetLength(TH, Length(TH) + 1);
            TH[High(TH)].B := R.Hits[j].B; TH[High(TH)].C := R.Hits[j].C; TH[High(TH)].V := R.Hits[j].V;
            TH[High(TH)].Txt := R.Hits[j].Txt; TH[High(TH)].Src := Nm;
            Keys.AddObject(Key, TObject(PtrInt(High(TH))));
            end;
          end;
      finally
        if Via <> Bib then ReleaseBib(Via);
      end;
      end;
    if (NMods < 2) or (Length(TH) = 0) then Exit;
    HitAllN := NMods;
    { most Bibles first; inside that the well known verses (or Bible order) }
    MaxCnt := 0;
    SetLength(Placed, Length(TH));
    for i := 0 to High(TH) do
      begin
      Cnt := 1;
      for j := 1 to Length(TH[i].Src) do if TH[i].Src[j] = ' ' then Inc(Cnt);
      if Cnt > MaxCnt then MaxCnt := Cnt;
      end;
    SetLength(Hits, 0);
    for k := MaxCnt downto 1 do
      begin
      SetLength(L, 0);
      for i := 0 to High(TH) do
        begin
        Cnt := 1;
        for j := 1 to Length(TH[i].Src) do if TH[i].Src[j] = ' ' then Inc(Cnt);
        if Cnt <> k then Continue;
        SetLength(L, Length(L) + 1);
        L[High(L)].B := TH[i].B; L[High(L)].C := TH[i].C; L[High(L)].V := TH[i].V; L[High(L)].Txt := TH[i].Src;     { Txt carries the Bibles }
        end;
      if SrchPopular and (Length(L) > 1) then RankHits(L);
      for i := 0 to High(L) do
        begin
        if Keys.Find(Format('%.3d%.3d%.3d', [L[i].B, L[i].C, L[i].V]), Idx) then
          begin
          SetLength(Hits, Length(Hits) + 1);
          Hits[High(Hits)] := TH[PtrInt(Keys.Objects[Idx])];
          end;
        if Length(Hits) >= HitCap then Break;
        end;
      if Length(Hits) >= HitCap then Break;
      end;
    HitInfo := 'all ' + IntToStr(NMods) + ' Bibles, ' + HitInfo;
    Result := Length(Hits) > 0;
  finally
    Keys.Free;
    Seen.Free;
  end;
end;

{ a search that is a subject (anxiety, when I am afraid): the verses about it go first, before the verses with the words }
procedure TMainForm.AddTopicHits(const Term: String; B1, B2: Integer; Partial: Boolean);
var
  TName: String;
  TV: TTopicVerses;
  TH: array of THit;
  i, j, N: Integer;
  T: String;
  Dup: Boolean;
  Old: array of THit;
begin
  HitTopic := ''; HitTopicN := 0;
  if ((SrchFlags and 15) <> 0) or IsNearTerm(Term) then Exit;                      { regular expression or exact words asked for: no subject }
  if not TopicMatch(Term, False, TName, TV) then
    begin
    if (Length(Hits) > 0) and not Partial then Exit;
    if not TopicMatch(Term, True, TName, TV) then Exit;
    end;
  SetLength(TH, 0);
  for i := 0 to High(TV) do
    begin
    if (TV[i].B < B1) or (TV[i].B > B2) then Continue;
    if (SrchScope = 10) and (TV[i].C <> CurChap) then Continue;
    if not Bib^.SetRef(TV[i].B, TV[i].C, TV[i].V) then Continue;
    T := Bib^.GetVerseText;
    TakePilcrow(T);
    if Trim(T) = '' then Continue;
    SetLength(TH, Length(TH) + 1);
    TH[High(TH)].B := TV[i].B; TH[High(TH)].C := TV[i].C; TH[High(TH)].V := TV[i].V; TH[High(TH)].Txt := T;
    end;
  if Length(TH) = 0 then Exit;
  N := Length(TH);
  Old := Copy(Hits);
  SetLength(Hits, N);
  for i := 0 to N - 1 do Hits[i] := TH[i];
  for i := 0 to High(Old) do
    begin
    Dup := False;
    for j := 0 to N - 1 do
      if (TH[j].B = Old[i].B) and (TH[j].C = Old[i].C) and (TH[j].V = Old[i].V) then begin Dup := True; Break; end;
    if not Dup then begin SetLength(Hits, Length(Hits) + 1); Hits[High(Hits)] := Old[i]; end;
    end;
  HitTopic := TName;
  HitTopicN := N;
  HitInfo := 'about “' + TName + '”' + IfThen(HitInfo <> '', ', ' + HitInfo, '');
end;

{ the verses that have the Strong's number on a word (the scope of the Search menu applies) }
procedure TMainForm.StrongsSearch(const Term, Num: String);
var B, C, V, N, B1, B2: Integer; T, KName: String; H: THit; NoItems: TFindItems;
begin
  SetLength(NoItems, 0);
  ScopeBooks(SrchScope, CurBook, Min(66, Bib^.GetBookCount), B1, B2);
  Screen.Cursor := crHourGlass;
  try
    SetLength(Hits, 0);
    SetLength(HitSuggest, 0);
    HitTerm := Term;
    HitFlags := 0;
    HitInfo := 'Strong''s ' + Num + ' (the words with this number are in the verses below)';
    for B := B1 to B2 do
      for C := 1 to Bib^.GetChapterCount(B) do
       if (SrchScope <> 10) or (C = CurChap) then
        begin
        N := Bib^.GetVerseCount(B, C);
        for V := 1 to N do
          begin
          Bib^.SetRef(B, C, V);
          if not VerseHasStrongs(Bib, Num) then Continue;
          T := Bib^.GetVerseText;
          TakePilcrow(T);
          H.B := B; H.C := C; H.V := V; H.Txt := T;
          SetLength(Hits, Length(Hits) + 1);
          Hits[High(Hits)] := H;
          if Length(Hits) >= HitCap then Break;
          end;
        if Length(Hits) >= HitCap then Break;
        end;
    RankHitList;
    if Length(Hits) = 0 then
      begin
      { this Bible has no Strong's numbers: the fallback Bible (the King James) has them }
      if KjvFallback(Term, False, NoItems, B1, B2, KName, Num) then
        HitInfo := 'Strong''s ' + Num + ', found in ' + KName + ', shown in ' + ModName
      else
        HitInfo := 'no verse of ' + ModName + ' has the Strong''s number ' + Num + ' (the module may have none)';
      end;
  finally
    Screen.Cursor := crDefault;
  end;
  ShowHits;
  if Pane.CanFocus then Pane.SetFocus;
end;

{ the word study: use of the number in this Bible, how it is translated, and the dictionary entry }
procedure TMainForm.StrongStudy(const Num: String);
var
  R: TWordStudy;
  Body, Entry, Nm: String;
  i, Idx: Integer;
  D: AbsDictPtr;
  Got: Boolean;
begin
  if (Bib = nil) or (Length(Num) < 2) then Exit;
  Nm := UpCase(Num[1]) + IntToStr(StrToIntDef(Copy(Num, 2, 10), 0));
  Screen.Cursor := crHourGlass;
  try
    StudyWord(Bib, Nm, R);
    if UpCase(Nm[1]) = 'G' then begin Got := OpenDict(DictG, DictGSpec, 'gui.strongs.greek', 'GreekDef'); D := DictG; end
    else begin Got := OpenDict(DictH, DictHSpec, 'gui.strongs.hebrew', 'HebrewDef'); D := DictH; end;
  finally
    Screen.Cursor := crDefault;
  end;
  Body := 'Used in ' + IntToStr(R.Verses) + ' verses (' + IntToStr(R.Words) + ' times) of ' + ModName;
  if R.NTVerses + R.OTVerses > 0 then Body := Body + ': ' + IntToStr(R.OTVerses) + ' in the Old Testament, ' + IntToStr(R.NTVerses) + ' in the New.';
  if R.Verses = 0 then Body := Body + LineEnding + '(This version may not mark the words with Strong''s numbers.)';
  Body := Body + LineEnding + LineEnding;
  if Length(R.Renders) > 0 then
    begin
    Body := Body + 'Translated as:' + LineEnding;
    for i := 0 to High(R.Renders) do
      begin
      if i >= 40 then Break;
      Body := Body + '   ' + R.Renders[i].Txt + '  (' + IntToStr(R.Renders[i].N) + ')' + LineEnding;
      end;
    Body := Body + LineEnding;
    end;
  Entry := '';
  if Got then
    begin
    Idx := D^.FindKey(Nm);
    if Idx > 0 then Entry := Trim(D^.GetEntryTextAt(Idx));
    end;
  if Entry <> '' then Body := Body + 'Dictionary:' + LineEnding + Entry;
  WordStudyDialog(Self, Theme, 'Word study ' + Nm, Body, Nm, @StrongFind);
end;

procedure TMainForm.DoVotd;
var H, T: String; B, C, V: Integer;
begin
  if Bib = nil then Exit;
  if VotdText(Bib, Date, H, T, B, C, V) then VotdDialog(Self, Theme, H, T, ModName, B, C, V, @RefOpen)
  else ShowMessage('This version does not have today''s verse (' + VotdRef(Date) + ').');
end;

procedure TMainForm.VotdAsync(Data: PtrInt);
begin
  DoVotd;
end;

procedure TMainForm.StrongFind(const Num: String);
begin
  Hinting := False; SearchEd.Font.Color := Theme.Text; SearchEd.Text := Num;
  RunSearch(Num);
end;

procedure TMainForm.PrevClick(Sender: TObject);
begin
  if Bib = nil then Exit;
  if SearchMode then begin GoChapter(CurBook, CurChap); Exit; end;
  if CurChap > 1 then GoChapter(CurBook, CurChap - 1)
  else if CurBook > 1 then GoChapter(CurBook - 1, Bib^.GetChapterCount(CurBook - 1));
end;

procedure TMainForm.NextClick(Sender: TObject);
begin
  if Bib = nil then Exit;
  if SearchMode then begin GoChapter(CurBook, CurChap); Exit; end;
  if CurChap < Bib^.GetChapterCount(CurBook) then GoChapter(CurBook, CurChap + 1)
  else if CurBook < Bib^.GetBookCount then GoChapter(CurBook + 1, 1);
end;

procedure TMainForm.CopyClick(Sender: TObject);
begin
  if HasSel then CopySelection else CopyChapter;
end;

procedure TMainForm.CopyChapter;
var
  S, T: String;
  V: Integer;
begin
  if (Bib = nil) or SearchMode then Exit;
  S := Bib^.GetBookName(CurBook) + ' ' + IntToStr(CurChap) + LineEnding;
  for V := 1 to Bib^.GetVerseCount(CurBook, CurChap) do
    begin
    Bib^.SetRef(CurBook, CurChap, V);
    T := Bib^.GetVerseText;
    if TakePilcrow(T) and (V > 1) then S := S + LineEnding;      { a new paragraph: a blank line }
    if CopyNums then S := S + IntToStr(V) + ' ';
    S := S + T + LineEnding;
    end;
  Clipboard.AsText := S;
end;

procedure TMainForm.ThemeClick(Sender: TObject);
begin
  Dark := not Dark;
  ApplyTheme;
end;

procedure TMainForm.SmallerClick(Sender: TObject);
begin
  if FontBase > 13 then Dec(FontBase);
  FontSize := S_(FontBase);
  LayoutRuns; Redraw;
end;

procedure TMainForm.BiggerClick(Sender: TObject);
begin
  if FontBase < 32 then Inc(FontBase);
  FontSize := S_(FontBase);
  LayoutRuns; Redraw;
end;

procedure TMainForm.ModClick(Sender: TObject);
begin
  ModMode := 0;
  ShowModList;
end;

procedure TMainForm.ShowModList;
var
  Paths: TStringArray;
  NFav, NRec, i: Integer;
  Mi: TMenuItem;
  P: TPoint;
begin
  Paths := LoadPaths;
  SetLength(Mods, 0);
  Screen.Cursor := crHourGlass;
  try
    for i := 0 to High(Paths) do ScanDir(Paths[i], Mods);
    OrderModules(Mods, NFav, NRec);
  finally
    Screen.Cursor := crDefault;
  end;
  Pop.Items.Clear;
  if ModMode = 2 then
    begin
    Mi := TMenuItem.Create(Pop);
    if SearchFallbackName = '' then Mi.Caption := '✓  None: do not look in another Bible' else Mi.Caption := '    None: do not look in another Bible';
    Mi.Tag := -1;
    Mi.OnClick := @ModPicked;
    Pop.Items.Add(Mi);
    Mi := TMenuItem.Create(Pop);
    Mi.Caption := '-';
    Pop.Items.Add(Mi);
    end;
  if Length(Mods) = 0 then
    begin
    Mi := TMenuItem.Create(Pop);
    Mi.Caption := 'No modules found: Settings, Download modules… gets some, Module folders… adds a folder';
    Mi.Enabled := False;
    Pop.Items.Add(Mi);
    end;
  for i := 0 to High(Mods) do
    begin
    if ((i = NFav) and (NFav > 0)) or ((i = NFav + NRec) and (NRec > 0)) then
      begin
      Mi := TMenuItem.Create(Pop);
      Mi.Caption := '-';
      Pop.Items.Add(Mi);
      end;
    Mi := TMenuItem.Create(Pop);
    if i < NFav then Mi.Caption := '★  ' + Mods[i].Disp else Mi.Caption := Mods[i].Disp;
    if (ModMode = 2) and (ModuleBaseName(Mods[i].Spec) = SearchFallbackName) then Mi.Caption := '✓  ' + Mods[i].Disp;
    Mi.Tag := i;
    Mi.OnClick := @ModPicked;
    Pop.Items.Add(Mi);
    end;
  if ModMode <> 0 then P := Mouse.CursorPos else P := BtnMod.ClientToScreen(Point(0, BtnMod.Height + 4));
  Pop.PopUp(P.X, P.Y);
end;

procedure TMainForm.ModPicked(Sender: TObject);
var
  I: Integer;
begin
  I := (Sender as TMenuItem).Tag;
  if ModMode = 2 then
    begin
    ModMode := 0;
    if I < 0 then SaveSearchFallback('') else SaveSearchFallback(ModuleBaseName(Mods[I].Spec));
    Exit;
    end;
  if ModMode = 3 then
    begin
    ModMode := 0;
    AddParallel(Mods[I].Spec);
    if not SearchMode then begin ClearSel; HoverRun := -1; LoadChapterToks; LayoutRuns; ClampScroll; end;
    Redraw;
    Exit;
    end;
  if ModMode = 1 then
    begin
    ModMode := 0;
    if NewTab(Mods[I].Spec, PendB, PendC, PendV, 0, True) then NoteRecent(Mods[I].Spec)
    else ShowMessage('Could not open ' + Mods[I].Disp);
    Exit;
    end;
  if OpenModule(Mods[I].Spec) then begin NoteRecent(Mods[I].Spec); GoChapter(1, 1); end
  else ShowMessage('Could not open ' + Mods[I].Disp);
end;



{ ------------------------------------------------------------------ the book and chapter picker }

const
  LocCols = 7;         { books across }
  LocBookW = 88;
  LocBookH = 38;
  LocChapCols = 10;
  LocChapW = 42;

function LocW: Integer; begin Result := S_(16 + LocCols * LocBookW + 24 + LocChapCols * LocChapW + 16); end;
function LocH: Integer; begin Result := S_(560); end;

procedure TMainForm.LocClick(Sender: TObject);
begin
  OpenLoc;
end;

procedure TMainForm.LocLayout;
var
  i, n, rows, cw, ch, X0, Y0: Integer;
begin
  { the books: Old Testament, then New Testament, in a grid }
  for i := 1 to 66 do
    begin
    if i <= 39 then
      LocBRects[i] := Rect(S_(16 + ((i - 1) mod LocCols) * LocBookW), S_(44 + ((i - 1) div LocCols) * LocBookH),
        S_(16 + ((i - 1) mod LocCols) * LocBookW + LocBookW - 4), S_(44 + ((i - 1) div LocCols) * LocBookH + LocBookH - 4))
    else
      LocBRects[i] := Rect(S_(16 + ((i - 40) mod LocCols) * LocBookW), S_(44 + 6 * LocBookH + 52 + ((i - 40) div LocCols) * LocBookH),
        S_(16 + ((i - 40) mod LocCols) * LocBookW + LocBookW - 4), S_(44 + 6 * LocBookH + 52 + ((i - 40) div LocCols) * LocBookH + LocBookH - 4));
    end;
  { the chapters of the chosen book }
  n := 0;
  if (Bib <> nil) and (LocBook >= 1) then n := Bib^.GetChapterCount(LocBook);
  SetLength(LocCRects, n);
  if n = 0 then Exit;
  rows := (n + LocChapCols - 1) div LocChapCols;
  cw := S_(LocChapW);
  ch := Min(S_(40), (LocH - S_(44) - S_(16)) div rows);
  X0 := S_(16 + LocCols * LocBookW + 24);
  Y0 := S_(44);
  for i := 0 to n - 1 do
    LocCRects[i] := Rect(X0 + (i mod LocChapCols) * cw, Y0 + (i div LocChapCols) * ch,
      X0 + (i mod LocChapCols) * cw + cw - S_(4), Y0 + (i div LocChapCols) * ch + ch - S_(4));
end;

procedure TMainForm.OpenLoc;
begin
  if Bib = nil then Exit;
  if LocBox.Visible then begin CloseDrop; Exit; end;
  CloseDrop;
  LocBook := CurBook;
  LocHoverB := 0; LocHoverC := -1;
  LocEntered := False;
  LocLayout;
  LocBox.SetBounds(Max(S_(8), Min(BtnPrev.Left, ClientWidth - LocW - S_(8))), MenuBar.Height + TabH + TopH, LocW, LocH);
  LocBox.Visible := True;
  LocBox.BringToFront;
  LocBox.DiscardBitmap;
end;

procedure TMainForm.LocRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  i, N: Integer;
  R: TRect;
  Fill, Txt: TColor;
  Ab: String;
begin
  Bitmap.Fill(Pix(Theme.Line));
  Bitmap.FillRect(1, 1, LocBox.Width - 1, LocBox.Height - 1, Pix(Theme.Bg), dmSet);
  Bitmap.FontQuality := fqFineAntialiasing;
  Bitmap.FontName := SansName;
  Bitmap.FontStyle := [fsBold];
  Bitmap.FontHeight := S_(12);
  Bitmap.TextOut(S_(18), S_(16), 'OLD TESTAMENT', Pix(Theme.Muted));
  Bitmap.TextOut(S_(18), S_(44 + 6 * LocBookH + 24), 'NEW TESTAMENT', Pix(Theme.Muted));
  if Bib <> nil then
    Bitmap.TextOut(S_(16 + LocCols * LocBookW + 24), S_(16), UpperCase(Bib^.GetBookName(LocBook)) + ' — CHAPTER', Pix(Theme.Muted));
  { books: the full name is in the hint line at the bottom }
  for i := 1 to Min(66, Bib^.GetBookCount) do
    begin
    R := LocBRects[i];
    if i = LocBook then begin Fill := Theme.Accent; Txt := Theme.Bg; end
    else if i = CurBook then begin Fill := Theme.AccentSoft; Txt := Theme.Accent; end
    else if i = LocHoverB then begin Fill := Theme.Hover; Txt := Theme.Text; end
    else begin Fill := Theme.Panel; Txt := Theme.Text; end;
    Bitmap.FillRoundRectAntialias(R.Left, R.Top, R.Right, R.Bottom, S_(8), S_(8), Pix(Fill));
    Ab := Bib^.GetBookAbbrev(i);
    if Ab = '' then Ab := Copy(Bib^.GetBookName(i), 1, 4);
    Bitmap.FontHeight := S_(15);
    Bitmap.FontStyle := [];
    Bitmap.TextOut((R.Left + R.Right - Bitmap.TextSize(Ab).cx) div 2, R.Top + S_(8), Ab, Pix(Txt));
    end;
  { chapters }
  N := Length(LocCRects);
  for i := 0 to N - 1 do
    begin
    R := LocCRects[i];
    if (LocBook = CurBook) and (i + 1 = CurChap) then begin Fill := Theme.Accent; Txt := Theme.Bg; end
    else if i = LocHoverC then begin Fill := Theme.AccentSoft; Txt := Theme.Accent; end
    else begin Fill := Theme.Panel; Txt := Theme.Text; end;
    Bitmap.FillRoundRectAntialias(R.Left, R.Top, R.Right, R.Bottom, S_(8), S_(8), Pix(Fill));
    Bitmap.FontHeight := S_(14);
    Bitmap.FontStyle := [];
    Bitmap.TextOut((R.Left + R.Right - Bitmap.TextSize(IntToStr(i + 1)).cx) div 2, (R.Top + R.Bottom) div 2 - S_(9), IntToStr(i + 1), Pix(Txt));
    end;
  { the name of the book under the pointer }
  if (LocHoverB >= 1) and (Bib <> nil) then
    begin
    Bitmap.FontHeight := S_(13);
    Bitmap.FontStyle := [];
    Bitmap.TextOut(S_(18), LocBox.Height - S_(30), Bib^.GetBookName(LocHoverB), Pix(Theme.Muted));
    end;
end;

procedure TMainForm.LocMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  i, HB, HC: Integer;
  P: TPoint;
begin
  LocEntered := True;
  P := Point(X, Y);
  HB := 0; HC := -1;
  for i := 1 to 66 do
    if PtInRect(LocBRects[i], P) then HB := i;
  for i := 0 to High(LocCRects) do
    if PtInRect(LocCRects[i], P) then HC := i;
  if (HB <> LocHoverB) or (HC <> LocHoverC) then
    begin
    LocHoverB := HB; LocHoverC := HC;
    LocBox.DiscardBitmap;
    end;
end;

procedure TMainForm.LocLeave(Sender: TObject);
begin
  if LocEntered then CloseDrop;
end;

procedure TMainForm.LocUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
  P: TPoint;
begin
  if Bib = nil then Exit;
  P := Point(X, Y);
  for i := 1 to Min(66, Bib^.GetBookCount) do
    if PtInRect(LocBRects[i], P) then
      begin
      if Bib^.GetChapterCount(i) = 1 then begin CloseDrop; GoChapter(i, 1); Exit; end;
      LocBook := i;
      LocLayout;
      LocBox.DiscardBitmap;
      Exit;
      end;
  for i := 0 to High(LocCRects) do
    if PtInRect(LocCRects[i], P) then
      begin
      CloseDrop;
      GoChapter(LocBook, i + 1);
      Exit;
      end;
end;

{ ------------------------------------------------------------------ menus }

const
  cmOpen = 1; cmPaths = 2; cmCopySel = 3; cmCopyChap = 4; cmQuit = 5; cmTheme = 6; cmBigger = 7; cmSmaller = 8;
  cmFont = 9; cmStrongs = 14; cmCopyNums = 15; cmGoto = 16; cmKeys = 10; cmAbout = 11; cmFind = 12; cmSelAll = 13; cmXrefs = 17; cmDownload = 18; cmPin = 19; cmFallback = 43; cmVerseLines = 44; cmParAdd = 47; cmPlans = 51; cmVotd = 54; cmSync = 56; cmVotdStart = 55; cmBack = 52; cmForward = 53; cmInter = 49; cmInterTr = 50; cmParClear = 48; cmStrongColor = 45; cmStrongNums = 46;
  cmDict = 40; cmModules = 41; cmAids = 42; cmScope0 = 30; cmScopeG = 60; cmCase = 34; cmWords = 35; cmRegex = 36; cmStarts = 37; cmPopular = 38; cmAll = 39;     { cmScope0 + 0..3: whole Bible, OT, NT, this book }

procedure TMainForm.BuildMenus;
begin
  SetLength(MenuTitles, 5);
  MenuTitles[0] := 'File';
  MenuTitles[1] := 'View';
  MenuTitles[2] := 'Search';
  MenuTitles[3] := 'Settings';
  MenuTitles[4] := 'Help';
  SetLength(MenuRects, 5);
end;

procedure TMainForm.MenuBarRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  i, X, W: Integer;
begin
  Bitmap.Fill(Pix(Theme.Bg));
  Bitmap.FontQuality := fqFineAntialiasing;
  Bitmap.FontName := SansName;
  Bitmap.FontHeight := S_(15);
  Bitmap.FontStyle := [];
  X := S_(10);
  for i := 0 to High(MenuTitles) do
    begin
    W := Bitmap.TextSize(MenuTitles[i]).cx + S_(28);
    MenuRects[i] := Rect(X, S_(4), X + W, MenuBar.Height - S_(2));
    if (i = MenuOpen) or (i = MenuHover) then
      Bitmap.FillRoundRectAntialias(X, S_(4), X + W, MenuBar.Height - S_(2), S_(8), S_(8), Pix(Theme.Hover));
    Bitmap.TextOut(X + S_(14), S_(7), MenuTitles[i], Pix(Theme.Text));
    X := X + W + S_(2);
    end;
end;

procedure TMainForm.MenuBarMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  i, H: Integer;
begin
  H := -1;
  for i := 0 to High(MenuRects) do
    if PtInRect(MenuRects[i], Point(X, Y)) then H := i;
  if H <> MenuHover then begin MenuHover := H; MenuBar.DiscardBitmap; end;
  if (H >= 0) and (MenuOpen >= 0) and (H <> MenuOpen) then OpenMenu(H);
end;

procedure TMainForm.MenuBarMouseLeave(Sender: TObject);
begin
  if MenuHover <> -1 then begin MenuHover := -1; MenuBar.DiscardBitmap; end;
end;

procedure TMainForm.MenuBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  for i := 0 to High(MenuRects) do
    if PtInRect(MenuRects[i], Point(X, Y)) then
      begin
      if MenuOpen = i then CloseDrop else OpenMenu(i);
      Exit;
      end;
  CloseDrop;
end;

procedure TMainForm.OpenMenu(Idx: Integer);

  procedure Add(const Cap, Key: String; Cmd: Integer);
  begin
    SetLength(DropItems, Length(DropItems) + 1);
    DropItems[High(DropItems)].Cap := Cap;
    DropItems[High(DropItems)].Key := Key;
    DropItems[High(DropItems)].Cmd := Cmd;
    DropItems[High(DropItems)].Sep := Cmd = 0;
  end;

const
  ScopeCaps: array[0..10] of String = ('Whole Bible', 'Old Testament', 'New Testament', 'This book', 'Law', 'History', 'Wisdom and poetry', 'Prophets', 'Gospels', 'Letters', 'This chapter');

  function ScopeMark(On: Boolean): String;
  begin
    if On then Result := '●  ' else Result := '    ';
  end;

  function CheckMark(On: Boolean): String;
  begin
    if On then Result := '✓  ' else Result := '    ';
  end;

var
  i, H: Integer;
begin
  SetLength(DropItems, 0);
  case Idx of
    0: begin
       Add('Open module…', 'Ctrl+O', cmOpen);
       Add('New tab', 'Ctrl+T', cmNewTab);
       if Tabs.Count > 1 then Add('Close tab', 'Ctrl+W', cmCloseTab);
       if Length(Closed) > 0 then Add('Reopen closed tab', 'Ctrl+Shift+T', cmReopenTab);
       Add('', '', 0);
       Add('Copy (selection, else the chapter)', 'Ctrl+C', cmCopySel);
       Add('Copy the whole chapter', '', cmCopyChap);
       Add('Select chapter text', 'Ctrl+A', cmSelAll);
       Add('', '', 0);
       if ModSpec <> '' then
         begin
         if IsFavorite(ModSpec) then Add('Unpin this module from the top of the list', '', cmPin)
         else Add('Pin this module to the top of the list', '', cmPin);
         Add('', '', 0);
         end;
       Add('Quit', 'Ctrl+Q', cmQuit);
       end;
    1: begin
       Add('Larger text', 'Ctrl++', cmBigger);
       Add('Smaller text', 'Ctrl+−', cmSmaller);
       Add('', '', 0);
       if Dark then Add('Light theme', 'Ctrl+Shift+D', cmTheme) else Add('Dark theme', 'Ctrl+Shift+D', cmTheme);
       Add('', '', 0);
       Add('Go to book and chapter…', 'Ctrl+G', cmGoto);
       Add('Bookmarks and notes…', '', cmAids);
       Add('Reading plans…', '', cmPlans);
       Add('Verse of the day…', '', cmVotd);
       Add('Sync…', '', cmSync);
       Add(CheckMark(GetSetting('gui.votd', '0') = '1') + 'Show the verse of the day at start', '', cmVotdStart);
       Add('Back', 'Alt+Left', cmBack);
       Add('Forward', 'Alt+Right', cmForward);
       Add('Dictionaries…', '', cmDict);
       Add('', '', 0);
       if ShowXrefs then Add('Hide cross references', 'Ctrl+R', cmXrefs) else Add('Show cross references', 'Ctrl+R', cmXrefs);
       Add('', '', 0);
       if Length(ParBib) < 2 then Add('Add a parallel version…', '', cmParAdd);
       if Length(ParBib) > 0 then Add('Remove the parallel versions', '', cmParClear);
       end;
    2: begin
       Add('Find…', 'Ctrl+F', cmFind);
       Add('', '', 0);
       for i := 0 to 3 do
         Add(ScopeMark(i = TermScope) + ScopeCaps[i], '', cmScope0 + i);
       for i := 4 to ScopeLast do
         Add(ScopeMark(i = TermScope) + ScopeCaps[i], '', cmScopeG + i - 4);
       Add('', '', 0);
       Add(CheckMark((SrchFlags and 1) <> 0) + 'Match case', '', cmCase);
       Add(CheckMark((SrchFlags and 8) <> 0) + 'Word starts (own: own, owner)', '', cmStarts);
       Add(CheckMark(SrchPopular) + 'Well known verses first', '', cmPopular);
       Add(CheckMark(SrchAll) + 'Search all Bibles', '', cmAll);
       Add(CheckMark((SrchFlags and 2) <> 0) + 'Whole words', '', cmWords);
       Add(CheckMark((SrchFlags and 4) <> 0) + 'Regular expression', '', cmRegex);
       end;
    3: begin
       Add('Module folders…', '', cmPaths);
       Add('Download modules…', '', cmDownload);
       Add('Manage modules…', '', cmModules);
       Add('Reading font…', '', cmFont);
       Add('Strong''s dictionaries…', '', cmStrongs);
       if SearchFallbackName = '' then Add('Search fallback Bible: none…', '', cmFallback)
       else Add('Search fallback Bible: ' + UpperCase(SearchFallbackName) + '…', '', cmFallback);
       Add('', '', 0);
       if CopyNums then Add('Copy with verse numbers: on', '', cmCopyNums) else Add('Copy with verse numbers: off', '', cmCopyNums);
       Add(CheckMark(VerseLines) + 'Each verse on its own line', '', cmVerseLines);
       Add(CheckMark(StrongColor) + 'Color words that have a Strong''s number', '', cmStrongColor);
       Add(CheckMark(StrongNums) + 'Show Strong''s numbers in the text', '', cmStrongNums);
       Add(CheckMark(Interlinear) + 'Interlinear: the original words under the text', '', cmInter);
       if Interlinear then Add(CheckMark(InterTrans) + 'Interlinear with transliteration', '', cmInterTr);
       end;
    4: begin
       Add('Keyboard shortcuts', '', cmKeys);
       Add('About mkbible', '', cmAbout);
       end;
  end;
  H := S_(10);
  for i := 0 to High(DropItems) do if DropItems[i].Sep then Inc(H, S_(13)) else Inc(H, S_(34));
  MenuOpen := Idx;
  DropHover := -1;
  DropEntered := False;
  Drop.SetBounds(MenuRects[Idx].Left, MenuBar.Top + MenuBar.Height, S_(360), H);
  Drop.Visible := True;
  Drop.BringToFront;
  Drop.DiscardBitmap;
  MenuBar.DiscardBitmap;
end;

procedure TMainForm.CloseDrop;
begin
  if LocBox.Visible then LocBox.Visible := False;
  if Drop.Visible then Drop.Visible := False;
  if MenuOpen <> -1 then begin MenuOpen := -1; MenuBar.DiscardBitmap; end;
end;

procedure TMainForm.DropRedraw(Sender: TObject; Bitmap: TBGRABitmap);
var
  i, Y, IH: Integer;
begin
  Bitmap.Fill(Pix(Theme.Line));
  Bitmap.FillRect(1, 1, Drop.Width - 1, Drop.Height - 1, Pix(Theme.Bg), dmSet);
  Bitmap.FontQuality := fqFineAntialiasing;
  Bitmap.FontName := SansName;
  Y := S_(5);
  for i := 0 to High(DropItems) do
    begin
    if DropItems[i].Sep then
      begin
      Bitmap.FillRect(S_(12), Y + S_(6), Drop.Width - S_(12), Y + S_(7), Pix(Theme.Line), dmSet);
      Inc(Y, S_(13));
      Continue;
      end;
    IH := S_(34);
    if i = DropHover then Bitmap.FillRoundRectAntialias(S_(6), Y, Drop.Width - S_(6), Y + IH, S_(8), S_(8), Pix(Theme.AccentSoft));
    Bitmap.FontHeight := S_(15);
    Bitmap.FontStyle := [];
    Bitmap.TextOut(S_(18), Y + S_(7), DropItems[i].Cap, Pix(Theme.Text));
    if DropItems[i].Key <> '' then
      begin
      Bitmap.FontHeight := S_(13);
      Bitmap.TextOut(Drop.Width - S_(18), Y + S_(9), DropItems[i].Key, Pix(Theme.Muted), taRightJustify);
      end;
    Inc(Y, IH);
    end;
end;

procedure TMainForm.DropMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  i, YY, Hov: Integer;
begin
  DropEntered := True;
  Hov := -1;
  YY := S_(5);
  for i := 0 to High(DropItems) do
    if DropItems[i].Sep then Inc(YY, S_(13))
    else
      begin
      if (Y >= YY) and (Y < YY + S_(34)) then Hov := i;
      Inc(YY, S_(34));
      end;
  if Hov <> DropHover then begin DropHover := Hov; Drop.DiscardBitmap; end;
end;

procedure TMainForm.DropMouseLeave(Sender: TObject);
begin
  if DropEntered then CloseDrop;
end;

procedure TMainForm.DropMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Cmd: Integer;
begin
  DropMouseMove(Sender, Shift, X, Y);
  if DropHover < 0 then Exit;
  Cmd := DropItems[DropHover].Cmd;
  CloseDrop;
  DoCommand(Cmd);
end;

procedure TMainForm.DoCommand(Cmd: Integer);
var
  i: Integer;
  Open_: TStringArray;
begin
  case Cmd of
    cmOpen: ModClick(nil);
    cmNewTab: NewTab(ModSpec, CurBook, CurChap, 0, ScrollY, True);
    cmCloseTab: CloseTab(ActiveTab);
    cmReopenTab: ReopenTab;
    cmPaths: DoPaths;
    cmDownload: DoDownload;
    cmFallback: begin ModMode := 2; ShowModList; end;
    cmPin: if ModSpec <> '' then ToggleFavorite(ModSpec);
    cmCopySel: CopyClick(nil);
    cmCopyChap: CopyChapter;
    cmQuit: Close;
    cmTheme: ThemeClick(nil);
    cmBigger: BiggerClick(nil);
    cmSmaller: SmallerClick(nil);
    cmFont: DoFont;
    cmStrongs: DoStrongsDict;
    cmGoto: OpenLoc;
    cmDict: DictionaryDialog(Self, Theme, LoadPaths);
    cmAids: DoAids;
    cmPlans: begin PlansDialog(Self, Theme, Bib, @RefOpen); SyncQuiet; end;
    cmVotd: DoVotd;
    cmSync: DoSync;
    cmVotdStart: if GetSetting('gui.votd', '0') = '1' then PutSetting('gui.votd', '0') else PutSetting('gui.votd', '1');
    cmBack: HistGo(-1);
    cmForward: HistGo(1);
    cmModules:
      begin
      SetLength(Open_, Tabs.Count);
      for i := 0 to Tabs.Count - 1 do
        if i = ActiveTab then Open_[i] := ModSpec else Open_[i] := TTab(Tabs[i]).ModSpec;
      ModulesDialog(Self, Theme, LoadPaths, Open_, ModSpec);
      end;
    cmCopyNums:
      begin
      CopyNums := not CopyNums;
      PutSetting('gui.copy.numbers', IntToStr(Ord(CopyNums)));
      end;
    cmInter, cmInterTr:
      begin
      if Cmd = cmInter then begin Interlinear := not Interlinear; PutSetting('gui.inter', IntToStr(Ord(Interlinear))); end
      else begin InterTrans := not InterTrans; PutSetting('gui.inter.trans', IntToStr(Ord(InterTrans))); end;
      if not SearchMode then begin ClearSel; HoverRun := -1; LoadChapterToks; LayoutRuns; ClampScroll; end;
      Redraw;
      end;
    cmParAdd: begin ModMode := 3; ShowModList; end;
    cmParClear:
      begin
      ClearParallel;
      if not SearchMode then begin ClearSel; HoverRun := -1; LoadChapterToks; LayoutRuns; ClampScroll; end;
      Redraw;
      end;
    cmVerseLines, cmStrongColor, cmStrongNums:
      begin
      if Cmd = cmVerseLines then begin VerseLines := not VerseLines; PutSetting('gui.verselines', IntToStr(Ord(VerseLines))); end
      else if Cmd = cmStrongColor then begin StrongColor := not StrongColor; PutSetting('gui.strong.color', IntToStr(Ord(StrongColor))); end
      else begin StrongNums := not StrongNums; PutSetting('gui.strong.nums', IntToStr(Ord(StrongNums))); end;
      if not SearchMode then begin ClearSel; HoverRun := -1; LoadChapterToks; LayoutRuns; ClampScroll; end;
      Redraw;
      end;
    cmXrefs:
      begin
      ShowXrefs := not ShowXrefs;
      PutSetting('gui.xrefs', IntToStr(Ord(ShowXrefs)));
      if not SearchMode then
        begin
        ClearSel; HoverRun := -1;
        LoadChapterToks; LayoutRuns; ClampScroll; Redraw;
        end;
      end;
    cmFind: begin SearchEd.SetFocus; SearchEd.SelectAll; end;
    cmScope0..cmScope0 + 3, cmScopeG..cmScopeG + ScopeLast - 4, cmCase, cmWords, cmRegex, cmStarts, cmPopular, cmAll:
      begin
      if Cmd = cmCase then SrchFlags := SrchFlags xor 1
      else if Cmd = cmWords then begin SrchFlags := SrchFlags xor 2; SrchFlags := SrchFlags and not 8; end
      else if Cmd = cmStarts then begin SrchFlags := SrchFlags xor 8; SrchFlags := SrchFlags and not 2; end
      else if Cmd = cmRegex then SrchFlags := SrchFlags xor 4
      else if Cmd = cmAll then begin SrchAll := not SrchAll; PutSetting('gui.search.all', IfThen(SrchAll, '1', '0')); end
      else if Cmd = cmPopular then begin SrchPopular := not SrchPopular; PutSetting('gui.search.popular', IfThen(SrchPopular, '1', '0')); end
      else if Cmd >= cmScopeG then begin ScopeToText(Cmd - cmScopeG + 4); Exit; end
      else if (Cmd >= cmScope0) and (Cmd <= cmScope0 + 3) then begin ScopeToText(Cmd - cmScope0); Exit; end;
      { the results on screen are searched again with the new options }
      if SearchMode and (HitTerm <> '') then RunSearch(HitTerm);
      end;
    cmSelAll:
      if Length(Runs) > 0 then
        begin
        SelA.Run := 0; SelA.Ch := 0;
        SelB.Run := High(Runs); SelB.Ch := UTF8Length(Runs[High(Runs)].T.Txt);
        HasSel := True;
        Redraw;
        end;
    cmKeys: InfoDialog(Self, Theme, 'Keyboard shortcuts',
      'Left / Right: previous / next chapter' + LineEnding +
      'Alt+Left / Alt+Right: back / forward through the chapters read' + LineEnding +
      'Up / Down, Page Up / Page Down, Home / End: scroll' + LineEnding +
      'Ctrl+G: go to a book and chapter' + LineEnding +
      'Ctrl+F: search, Esc: clear the search or the selection' + LineEnding +
      'Ctrl+O: open a module' + LineEnding +
      'Ctrl+C: copy the selected text (the whole chapter when nothing is selected)' + LineEnding +
      'Ctrl+A: select the chapter text' + LineEnding +
      'Ctrl++ / Ctrl+-: text size' + LineEnding +
      'Ctrl+Shift+D: light / dark theme' + LineEnding +
      'Ctrl+R: show / hide the cross references' + LineEnding +
      'Ctrl+T: new tab (a copy of this one), Ctrl+W: close it, Ctrl+Shift+T: reopen the last closed tab' + LineEnding +
      'Ctrl+Tab / Ctrl+Shift+Tab (or Ctrl+Page Down / Up): next / previous tab, Ctrl+1 .. 9: a tab' + LineEnding +
      'Drag a tab to move it' + LineEnding +
      'Ctrl+Q: quit' + LineEnding + LineEnding +
      'With the mouse: drag across the text (or double-click a word) to select it. Right-click a verse for a new tab, another version, ' +
      'compare, bookmark, highlight, note and tags. Click a word with a Strong''s number, a * or a † for its pop-up. ' +
      'Ctrl+click or middle-click a reference or a search hit to open it in a new tab. The View menu has the reading plans, ' +
      'the verse of the day, sync and the bookmarks list.', True);
    cmAbout: begin
      uTheme.Theme := Theme; uTheme.Dark := Dark;       { mkgui's About dialog is drawn from the unit's own palette }
      AboutDialog(Self, MkVersion, 'mkbible', 'github.com/mythicalkingdom/mkbible',
        'Reads Sword, theWord, MySword, STEP, OSIS, Zefania, USFX, USFM, USX, Beblia, Unbound and verse-per-line modules. ' +
        'Drawn with BGRABitmap and BGRAControls on Lazarus.');
    end;
  end;
  i := 0;
end;

{ A first run, with no Bible module anywhere: offer a few to download (once; Skip is remembered) and open the first one that arrives }
procedure TMainForm.FirstRun;
var
  Paths: TStringArray;
  Arr: TModEntries;
  First, Spec: String;
  i: Integer;
begin
  if (Bib <> nil) or (GetSetting('gui.firstrun', '') = '1') then Exit;
  Paths := LoadPaths;
  SetLength(Arr, 0);
  for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
  if Length(Arr) > 0 then Exit;
  PutSetting('gui.firstrun', '1');
  if not FirstRunDialog(Self, Theme, First) then Exit;
  Paths := LoadPaths;
  SetLength(Arr, 0);
  for i := 0 to High(Paths) do ScanDir(Paths[i], Arr);
  if Length(Arr) = 0 then Exit;
  Spec := Arr[0].Spec;
  for i := 0 to High(Arr) do
    if (First <> '') and SameText(ChangeFileExt(ExtractFileName(Arr[i].Spec), ''), First) then Spec := Arr[i].Spec;
  if OpenModule(Spec) then NoteRecent(Spec);
  GoChapter(1, 1);
end;

procedure TMainForm.FirstRunAsync(Data: PtrInt);
begin
  FirstRun;
end;

procedure TMainForm.DoDownload;
begin
  DownloadDialog(Self, Theme);
end;

procedure TMainForm.DoPaths;
var
  P: TStringArray;
begin
  P := LoadPaths;
  if PathsDialog(Self, Theme, P) then SavePaths(P);
end;

procedure TMainForm.DoFont;
var
  N: String;
  Sz: Integer;
begin
  N := ReadFont;
  Sz := FontBase;
  if not FontDialog(Self, Theme, N, Sz,
    'In the beginning God created the heavens and the earth. And the earth was waste and void; and darkness was upon the face of the deep.') then Exit;
  ReadFont := N;
  if (N <> '') and (Screen.Fonts.IndexOf(N) >= 0) then SerifName := N
  else SerifName := PickFont(['Noto Serif', 'Georgia', 'Cambria', 'Liberation Serif', 'DejaVu Serif', 'Times New Roman'], 'serif');
  FontBase := Max(13, Min(32, Sz));
  FontSize := S_(FontBase);
  PutSetting('gui.font', ReadFont);
  ClearSel;
  LayoutRuns;
  Redraw;
end;

{ ------------------------------------------------------------------ selecting text in the reading pane }

function TMainForm.MeasureRun(const R: TRun; const Txt: String): Integer;
begin
  case R.T.Kind of
    tkNum: Result := MeasureText(Txt, Max(S_(10), Round(FontSize * 0.62)), True, False, False);
    tkNote: Result := MeasureText(Txt, Max(S_(14), Round(FontSize * 1.0)), True, False, False);
    tkSNum: Result := MeasureText(Txt, Max(S_(9), Round(FontSize * 0.6)), False, False, False);
    tkHead: Result := MeasureText(Txt, Max(S_(12), Round(FontSize * 0.85)), True, False, False);
  else
    Result := MeasureText(Txt, FontSize, R.T.Bold, R.T.Ital, not SearchMode);
  end;
end;

procedure TMainForm.ClearSel;
begin
  HasSel := False;
  Selecting := False;
  Moved := False;
end;

{ the run and the character offset under a point (the nearest one when the point is outside the text) }
function TMainForm.HitPos(X, Y: Integer): TSelPos;
var
  i, H, Line, First, Last, Len, K, WPrev, WK: Integer;
  yy: Integer;
begin
  Result.Run := 0;
  Result.Ch := 0;
  if Length(Runs) = 0 then Exit;
  H := Round(FontSize * 1.7);
  yy := Y + ScrollY;
  Line := -1;
  for i := 0 to High(Runs) do
    if Runs[i].Y <= yy then Line := Runs[i].Y else Break;
  if Line < 0 then Line := Runs[0].Y;
  First := -1; Last := -1;
  for i := 0 to High(Runs) do
    if Runs[i].Y = Line then begin if First < 0 then First := i; Last := i; end;
  if First < 0 then Exit;
  if X <= Runs[First].X then begin Result.Run := First; Exit; end;
  for i := First to Last do
    if (X < Runs[i].X + Runs[i].W) or (i = Last) or (X < Runs[i + 1].X) then
      begin
      Result.Run := i;
      if X >= Runs[i].X + Runs[i].W then begin Result.Ch := UTF8Length(Runs[i].T.Txt); Exit; end;
      Len := UTF8Length(Runs[i].T.Txt);
      WPrev := 0;
      for K := 1 to Len do
        begin
        WK := MeasureRun(Runs[i], UTF8Copy(Runs[i].T.Txt, 1, K));
        if X - Runs[i].X < (WPrev + WK) div 2 then begin Result.Ch := K - 1; Exit; end;
        WPrev := WK;
        end;
      Result.Ch := Len;
      Exit;
      end;
end;

procedure TMainForm.PaneMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  CloseDrop;
  if Pane.CanFocus then Pane.SetFocus;
  if Button <> mbLeft then Exit;
  Selecting := True;
  Moved := False;
  DownX := X; DownY := Y;
  SelAnchor := HitPos(X, Y);
  if HasSel then begin HasSel := False; Redraw; end;
end;

procedure TMainForm.PaneMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  P: TSelPos;
  R: Integer;
begin
  if not Selecting then
    begin
    R := -1;
    if not SearchMode then
      begin
      R := RunAt(X, Y);
      if (R >= 0) and (Runs[R].T.Strong = '') and (Runs[R].T.Kind <> tkNote) then R := -1;
      end;
    if R <> HoverRun then
      begin
      HoverRun := R;
      if R >= 0 then Pane.Cursor := crHandPoint else Pane.Cursor := crIBeam;
      Pane.DiscardBitmap;
      end;
    Exit;
    end;
  if (not Moved) and (Abs(X - DownX) < 4) and (Abs(Y - DownY) < 4) then Exit;
  Moved := True;
  if Y < 0 then Dec(ScrollY, S_(24)) else if Y > Pane.Height then Inc(ScrollY, S_(24));
  ClampScroll;
  P := HitPos(X, Y);
  if (P.Run < SelAnchor.Run) or ((P.Run = SelAnchor.Run) and (P.Ch < SelAnchor.Ch)) then begin SelA := P; SelB := SelAnchor; end
  else begin SelA := SelAnchor; SelB := P; end;
  HasSel := (SelA.Run <> SelB.Run) or (SelA.Ch <> SelB.Ch);
  Pane.DiscardBitmap;
end;

procedure TMainForm.PaneDblClick(Sender: TObject);
var
  P: TSelPos;
begin
  if SearchMode then Exit;
  P := HitPos(DownX, DownY);
  if (P.Run < 0) or (P.Run > High(Runs)) or (Runs[P.Run].T.Kind <> tkWord) then Exit;
  SelA.Run := P.Run; SelA.Ch := 0;
  SelB.Run := P.Run; SelB.Ch := UTF8Length(Runs[P.Run].T.Txt);
  HasSel := True;
  Moved := True;
  Pane.DiscardBitmap;
end;

function TMainForm.SelText: String;
var
  i, C0, C1: Integer;
  T: String;
begin
  Result := '';
  if not HasSel then Exit;
  for i := SelA.Run to Min(SelB.Run, High(Runs)) do
    begin
    if (Runs[i].T.Kind = tkNum) and ((not CopyNums) or ((i = SelA.Run) and (SelA.Ch > 0)) or ((i = SelB.Run) and (SelB.Ch = 0))) then Continue;
    if Runs[i].T.Kind in [tkNote, tkSNum] then Continue;
    T := Runs[i].T.Txt;
    C0 := 0;
    C1 := UTF8Length(T);
    if i = SelA.Run then C0 := SelA.Ch;
    if i = SelB.Run then C1 := SelB.Ch;
    T := UTF8Copy(T, C0 + 1, C1 - C0);
    if T = '' then Continue;
    if Result <> '' then
      begin
      if Runs[i].Hard or (Runs[i].T.Kind = tkHead) then Result := Result + LineEnding
      else if not Runs[i].T.Glue then Result := Result + ' ';
      end;
    Result := Result + T;
    end;
end;

procedure TMainForm.CopySelection;
begin
  if HasSel then Clipboard.AsText := SelText;
end;


{ ------------------------------------------------------------------ Strong's numbers }

function TMainForm.RunAt(X, Y: Integer): Integer;
var
  i, H: Integer;
begin
  Result := -1;
  H := Round(FontSize * 1.7);
  for i := 0 to High(Runs) do
    if (Runs[i].T.Kind = tkNote) and (X >= Runs[i].X - S_(4)) and (X <= Runs[i].X + Runs[i].W + S_(4)) and
       (Y + ScrollY >= Runs[i].Y) and (Y + ScrollY < Runs[i].Y + H) then
      begin
      Result := i;
      Exit;
      end;
  for i := 0 to High(Runs) do
    if (Runs[i].T.Kind = tkWord) and (X >= Runs[i].X) and (X <= Runs[i].X + Runs[i].W) and
       (Y + ScrollY >= Runs[i].Y) and (Y + ScrollY < Runs[i].Y + H) then
      begin
      Result := i;
      Exit;
      end;
end;

{ the first Sword module on the module paths that has the Feature (GreekDef / HebrewDef) }
function TMainForm.AutoDict(const Feature: String): String;
begin
  Result := FindDictByFeature(LoadPaths, Feature);
end;

function TMainForm.OpenDict(var D: AbsDictPtr; var Spec: String; const SettingKey, Feature: String): Boolean;
var
  Use: String;
begin
  Result := D <> nil;
  if Result then Exit;
  Use := GetSetting(SettingKey, '');
  if (Use = '') or not FileExists(Use) then Use := AutoDict(Feature);
  if Use = '' then Exit;
  D := NewDictObj(Use);
  if D^.OpenBible <> bibOk then begin FreeDictObj(D); Exit; end;
  Spec := Use;
  Result := True;
end;

procedure TMainForm.ShowStrongs(RunIdx, SX, SY: Integer);
var
  Nums: TStringList;
  i, Idx: Integer;
  Body, One, Key: String;
  D: AbsDictPtr;
  Got: Boolean;
  P: TPoint;
begin
  Nums := TStringList.Create;
  try
    Nums.Delimiter := ' ';
    Nums.StrictDelimiter := True;
    Nums.DelimitedText := Runs[RunIdx].T.Strong;
    Body := '';
    for i := 0 to Nums.Count - 1 do
      begin
      Key := Nums[i];
      if Key = '' then Continue;
      if UpCase(Key[1]) = 'G' then
        begin Got := OpenDict(DictG, DictGSpec, 'gui.strongs.greek', 'GreekDef'); D := DictG; end
      else
        begin Got := OpenDict(DictH, DictHSpec, 'gui.strongs.hebrew', 'HebrewDef'); D := DictH; end;
      if Body <> '' then Body := Body + LineEnding + LineEnding;
      if Nums.Count > 1 then Body := Body + Key + LineEnding;
      if not Got then
        begin
        if UpCase(Key[1]) = 'G' then One := 'No Strong''s Greek dictionary found.' else One := 'No Strong''s Hebrew dictionary found.';
        Body := Body + One + LineEnding + 'Add the folder with the Sword StrongsGreek / StrongsHebrew modules under Settings, Module folders, or pick a dictionary under Settings, Strong''s dictionaries.';
        Continue;
        end;
      Idx := D^.FindKey(Key);
      if Idx = 0 then Body := Body + 'No entry for ' + Key + ' in this dictionary.'
      else Body := Body + Trim(D^.GetEntryTextAt(Idx));
      end;
    P := Pane.ClientToScreen(Point(SX, SY));
    StrongsPopup(Self, Theme, Runs[RunIdx].T.Strong + '   ' + Runs[RunIdx].T.Txt, Body, P, Runs[RunIdx].T.Strong, @StrongFind, @StrongStudy);
  finally
    Nums.Free;
  end;
end;


{ ------------------------------------------------------------------ footnotes and cross references }

procedure TMainForm.ShowNote(RunIdx, SX, SY: Integer);
var
  Item, Human, Lbl, Txt, T2: String;
  Items: TStringList;
  Links: array of TRefLink;
  i, V, V2, P, K: Integer;
  R, R2: BibRef;
  Ok: Boolean;
  Pt: TPoint;

  function Human_(const Ref: String): String;
  begin
    if (Pos('.', Ref) > 0) and (Pos(' ', Ref) = 0) then Result := MkpOsisToHuman(Ref) else Result := Ref;
  end;

begin
  Pt := Pane.ClientToScreen(Point(SX, SY));
  if not Runs[RunIdx].T.NoteX then
    begin
    StrongsPopup(Self, Theme, 'Note', Runs[RunIdx].T.Note, Pt);
    Exit;
    end;
  Items := TStringList.Create;
  try
    Items.Delimiter := ';';
    Items.StrictDelimiter := True;
    Items.DelimitedText := Runs[RunIdx].T.Note;
    SetLength(Links, 0);
    for i := 0 to Items.Count - 1 do
      begin
      Item := Trim(Items[i]);
      if Item = '' then Continue;
      { a range (Gen.1.1-Gen.1.3, or John 1:1-3) is looked up as its first verse and the verses up to the last }
      V2 := 0;
      Human := Human_(Item);
      P := Pos('-', Item);
      if P > 0 then
        begin
        Human := Human_(Copy(Item, 1, P - 1));
        Lbl := Trim(Copy(Item, P + 1, Length(Item)));
        if StrToIntDef(Lbl, -1) > 0 then V2 := StrToInt(Lbl)
        else if Bib^.ParseRef(Human_(Lbl), R2) then V2 := R2.Verse;
        end;
      Ok := (Bib <> nil) and Bib^.ParseRef(Human, R);
      if Ok and (not Bib^.ValidRef(R.Book, R.Chapter, R.Verse)) then Ok := False;
      K := Length(Links);
      SetLength(Links, K + 1);
      Links[K].B := 0; Links[K].C := 0; Links[K].V := 0; Links[K].Body := '';
      if not Ok then begin Links[K].Caption := Item; Continue; end;
      if (V2 < R.Verse) or (V2 > R.Verse + 11) then V2 := R.Verse;
      Lbl := Bib^.GetBookName(R.Book) + ' ' + IntToStr(R.Chapter) + ':' + IntToStr(R.Verse);
      if V2 > R.Verse then Lbl := Lbl + '–' + IntToStr(V2);
      Links[K].Caption := Lbl;
      Links[K].B := R.Book; Links[K].C := R.Chapter; Links[K].V := R.Verse;
      Txt := '';
      for V := R.Verse to V2 do
        if Bib^.ValidRef(R.Book, R.Chapter, V) then
          begin
          Bib^.SetRef(R.Book, R.Chapter, V);
          if Txt <> '' then Txt := Txt + LineEnding;
          T2 := Bib^.GetVerseText;
          TakePilcrow(T2);
          Txt := Txt + Trim(T2);
          end;
      Links[K].Body := Txt;
      end;
  finally
    Items.Free;
  end;
  RefsPopup(Self, Theme, 'Cross references', Links, Pt, @RefOpen);
end;

procedure TMainForm.DoStrongsDict;
var
  G, H: String;
begin
  G := GetSetting('gui.strongs.greek', '');
  H := GetSetting('gui.strongs.hebrew', '');
  if StrongsDialog(Self, Theme, G, H, AutoDict('GreekDef'), AutoDict('HebrewDef')) then
    begin
    PutSetting('gui.strongs.greek', G);
    PutSetting('gui.strongs.hebrew', H);
    FreeDictObj(DictG);
    FreeDictObj(DictH);
    end;
end;

procedure TMainForm.SaveState;
var
  i: Integer;
begin
  PutSetting('gui.dark', IntToStr(Ord(Dark)));
  PutSetting('gui.fontsize', IntToStr(FontBase));
  SaveTabState;
  PutSetting('gui.tabs', IntToStr(Tabs.Count));
  PutSetting('gui.tab.active', IntToStr(ActiveTab + 1));
  for i := 0 to Tabs.Count - 1 do
    PutSetting('gui.tab.' + IntToStr(i + 1), TTab(Tabs[i]).ModSpec + '|' + IntToStr(TTab(Tabs[i]).Book) + '|' + IntToStr(TTab(Tabs[i]).Chap));
  if Bib <> nil then
    begin
    PutSetting('gui.module', ModSpec);
    PutSetting('gui.book', IntToStr(CurBook));
    PutSetting('gui.chapter', IntToStr(CurChap));
    end;
end;

end.
