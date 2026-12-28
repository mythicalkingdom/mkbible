unit uDialogs;
{$mode objfpc}{$H+}
{ small themed dialogs: module paths, reading font, plain information }

interface

uses
  Classes, SysUtils, StrUtils, Types, Graphics, Forms, Controls, StdCtrls, ExtCtrls, Dialogs, Math, LCLType, BCButton, uTheme, uFlat, MKBibAbs, mkbibxref;

function PathsDialog(Owner: TForm; const Th: TTheme; var Paths: TStringArray): Boolean;
function FontDialog(Owner: TForm; const Th: TTheme; var FontName: String; var FontSize: Integer; const SampleText: String): Boolean;
procedure InfoDialog(Owner: TForm; const Th: TTheme; const Title, Text: String; Wide: Boolean = False);
  { Wide: a larger box, for a long text }
  { the program name and version, the logo, the licence and the project address }
function ConfirmDialog(Owner: TForm; const Th: TTheme; const Title, Text, YesCap, NoCap: String): Boolean;
function RemoveChoiceDialog(Owner: TForm; const Th: TTheme; const Title, Text: String): Integer;
  { 0 keep, 1 remove on this device only, 2 remove on every device that syncs }
procedure SyncDialog(Owner: TForm; const Th: TTheme; OnSynced: TNotifyEvent);
  { the sync folder: choose it, sync now, turn syncing off }
  { a question with two buttons; the second one (the safe one) is the highlighted one }
function StrongsDialog(Owner: TForm; const Th: TTheme; var Greek, Hebrew: String; const GreekNow, HebrewNow: String): Boolean;
type
  TStrongFindEvent = procedure(const Num: String) of object;

procedure StrongsPopup(Owner: TForm; const Th: TTheme; const Title, Body: String; Pt: TPoint;
  const Nums: String = ''; OnFind: TStrongFindEvent = nil; OnStudy: TStrongFindEvent = nil);
  { a Strong's entry; with Nums ('G26 H1254') and OnFind a button for each number finds the verses that have it;
    OnStudy adds a Word study button for the first number }
procedure WordStudyDialog(Owner: TForm; const Th: TTheme; const Title, Body, Num: String; OnFind: TStrongFindEvent);
  { the word study: the use of a Strong's number, how it is translated and its dictionary entry }
function DownloadDialog(Owner: TForm; const Th: TTheme): Boolean;
  { the module download list; True if something was installed }
function FirstRunDialog(Owner: TForm; const Th: TTheme; out FirstBible: String): Boolean;
  { the welcome of a first run: a few suggested modules to tick and download; True if something was installed,
    FirstBible the module name of the first Bible that was (''= none, or the user used the full list) }
function NoteDialog(Owner: TForm; const Th: TTheme; const Title: String; var Text: String): Boolean;
function TagsDialog(Owner: TForm; const Th: TTheme; const Title: String; var Text: String): Boolean;
  { the tags of a verse: words separated by commas; the tags already in use are shown to pick from }
  { edit a note; True = Save (an empty text deletes the note) }
procedure DictionaryDialog(Owner: TForm; const Th: TTheme; const Paths: TStringArray);
procedure ModulesDialog(Owner: TForm; const Th: TTheme; const Paths, OpenSpecs: TStringArray; const CurrentSpec: String);
  { every installed module (Bibles, commentaries, dictionaries) with its details, and Remove; modules open in a tab cannot be removed }
  { browse the dictionaries found in the module paths: their words in pages, a go-to-word box and a text search }

type
  TRefLink = record
    Caption, Body: String;     { 'John 3:16' and the verse text }
    B, C, V: Integer;          { B = 0: not a location we could resolve (shown as plain text) }
  end;
  TRefOpenEvent = procedure(B, C, V: Integer; NewTab: Boolean) of object;

procedure RefsPopup(Owner: TForm; const Th: TTheme; const Title: String; const Links: array of TRefLink; Pt: TPoint;
  OnOpen: TRefOpenEvent);
  { cross references: each one shows its verse text and two links, to go there in this tab or to open it in a new tab }
procedure XrefDialog(Owner: TForm; const Th: TTheme; Bib: AbsBibPtr; const Title, Source: String; const Groups: TXGroups; OnGo: TRefOpenEvent; OnFind: TStrongFindEvent);
  { the places that say something about a verse, in groups under the words of the verse they are about: read them, go to one, tag them,
    copy them, search for the words of a group }
procedure AidsDialog(Owner: TForm; const Th: TTheme; Bib: AbsBibPtr; OnGo: TRefOpenEvent);
  { all bookmarks, highlights and notes: go to one, remove it, export and import them }
procedure CompareDialog(Owner: TForm; const Th: TTheme; const Title: String; const Names, Texts: array of String);
  { one verse in every version: the name of the version and its text }
procedure VotdDialog(Owner: TForm; const Th: TTheme; const Heading, Text, Version: String; B, C, V: Integer; OnGo: TRefOpenEvent);
  { the verse of the day }
procedure PlansDialog(Owner: TForm; const Th: TTheme; Bib: AbsBibPtr; OnGo: TRefOpenEvent);
  { the reading plans: choose one, see what to read next, tick the days off }

implementation

uses mkbibtext, mkbiblerepo, mkbiblecfg, mkbiblescan, mkbibaids, mkbibexport, mkbibplans, mkbibsync, MKBibMod, MKBibAny, MKBibDic, MKDicAny, BGRABitmap, BGRABitmapTypes, BGRAVirtualScreen, LCLIntf, CheckLst, Clipbrd;

type
  TDlg = class(TForm)
  public
    Th: TTheme;
    FindEv, StudyEv: TStrongFindEvent;
    List: TListBox;
    Filter: TEdit;
    Preview: TLabel;
    SizeLbl: TLabel;
    Size: Integer;
    Chosen: String;
    Fonts: TStringList;
    GreekLbl, HebrewLbl: TLabel;
    Greek, Hebrew: String;
    WasActive: Boolean;
    RepoBox, LangBox: TComboBox;
    LangNames: TStringList;
    StatusLbl: TLabel;
    InstBtn: TBCButton;
    Repos: TRepoArray;
    Items: TRepoItems;
    ModList: TListBox;
    NoteMemo: TMemo;
    AidIdx: array of Integer;          { Aids index behind each list item }
    AiFilterBox: TComboBox;
    AiSearch: TEdit;
    AiTagNames: TTagNames;
    AidBib: AbsBibPtr;
    AidGo: TRefOpenEvent;
    XrData: TXGroups;
    XrRowG, XrRowR: array of Integer;      { the group and the place (-1: a heading) of each row of the list }
    ModMemo: TMemo;
    ModEntries: TModEntries;
    ModKinds: array of Integer;       { 0 Bible, 1 commentary, 2 dictionary }
    ModOpen: TStringArray;
    ModPaths: TStringArray;
    RemoveBtn: TBCButton;
    ModCount: TLabel;
    DictBox: TComboBox;
    DictEdit: TEdit;
    DictList: TListBox;
    DictMemo: TMemo;
    DictStatus: TLabel;
    PrevBtn, NextBtn, BackBtn: TBCButton;
    Dict: AbsDictPtr;
    DictMods: TModEntries;
    PageStart: LongInt;
    ResultMode: Boolean;
    ResultIdx: array of LongInt;
    Shown: array of Integer;
    RepoIdx: Integer;
    LangDone: Boolean;
    Busy, Installed: Boolean;
    FrList: TCheckListBox;
    FrNote: TLabel;
    FrFirst: String;
    FrWhat: String;
    RefOpen: TRefOpenEvent;
    RefB, RefC, RefV: array of Integer;
    SyLbl, SyState: TLabel;
    SyOnSynced: TNotifyEvent;
    CmpText: String;
    VtB, VtC, VtV: Integer;
    VtGo: TRefOpenEvent;
    PlBib: AbsBibPtr;
    PlGo: TRefOpenEvent;
    PlDays: TPlanDays;
    PlPlan: Integer;
    PlHead, PlNext, PlDesc: TLabel;
    PlList, PlChaps: TListBox;
    PlBtns: array of TBCButton;
    procedure AiTagFill;
    procedure AiTagsEdit(Sender: TObject);
    procedure AiChanged(Sender: TObject);
    function AiPass(const A: TAid): Boolean;
    procedure SyChoose(Sender: TObject);
    procedure SyNow(Sender: TObject);
    procedure SyOff(Sender: TObject);
    procedure SyShow;
    procedure CmpCopy(Sender: TObject);
    procedure VtRead(Sender: TObject);
    procedure PlShow;
    procedure PlFill;
    procedure PlPickPlan(Sender: TObject);
    procedure PlStartClick(Sender: TObject);
    procedure PlDayPick(Sender: TObject);
    procedure PlGoClick(Sender: TObject);
    procedure PlToggle(Sender: TObject);
    procedure PlReadNext(Sender: TObject);
    procedure PlCatchUp(Sender: TObject);
    procedure PlStopClick(Sender: TObject);
    function PlNextDay: Integer;
    procedure FrPick(Sender: TObject);
    procedure FrDownload(Sender: TObject);
    procedure FrMore(Sender: TObject);
    procedure FrProgress(Done, Total: Int64);
    procedure RefHere(Sender: TObject);
    procedure RefNew(Sender: TObject);
    procedure RefClick(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure DlDraw(Control: TWinControl; Index: Integer; ARect: TRect; State: TOwnerDrawState);
    procedure DlLoad(Sender: TObject);
    procedure DlFillLangs;
    procedure DlShow(Sender: TObject);
    procedure DlFilter(Sender: TObject);
    procedure DlInstall(Sender: TObject);
    procedure DlProgress(Done, Total: Int64);
    procedure DlSetBusy(B: Boolean);
    procedure DlAddPath(const P: String);
    procedure AiPick(Sender: TObject);
    procedure AiFill;
    procedure AiGo(Sender: TObject);
    procedure AiRemove(Sender: TObject);
    procedure AiExport(Sender: TObject);
    procedure AiHandout(Sender: TObject);
    procedure XrFill;
    procedure XrPick(Sender: TObject);
    procedure XrGoClick(Sender: TObject);
    procedure XrTagClick(Sender: TObject);
    procedure XrCopyClick(Sender: TObject);
    procedure XrFindClick(Sender: TObject);
    procedure XrAllClick(Sender: TObject);
    procedure AiImport(Sender: TObject);
    procedure MoPick(Sender: TObject);    procedure MoRemove(Sender: TObject);
    procedure MoFill(const Select: String);
    procedure DiOpen(Sender: TObject);
    procedure DiFill;
    procedure DiPick(Sender: TObject);
    procedure DiGo(Sender: TObject);
    procedure DiSearch(Sender: TObject);
    procedure DiBack(Sender: TObject);
    procedure DiPage(Sender: TObject);
    function DiIndex(Item: Integer): LongInt;
    procedure PopupActivate(Sender: TObject);
    procedure ListDraw(Control: TWinControl; Index: Integer; ARect: TRect; State: TOwnerDrawState);
    procedure FilterChange(Sender: TObject);
    procedure PickChange(Sender: TObject);
    procedure SmallerClick(Sender: TObject);
    procedure BiggerClick(Sender: TObject);
    procedure DefaultClick(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure EditClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure UpdatePreview;
    procedure ChooseGreek(Sender: TObject);
    procedure ChooseHebrew(Sender: TObject);
    procedure ChooseDict(var Spec: String; L: TLabel; const What: String);
    procedure PopupKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure PopupDeactivate(Sender: TObject);
    procedure PopupClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure CloseClick(Sender: TObject);
    procedure FindNumClick(Sender: TObject);
    procedure StudyNumClick(Sender: TObject);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  end;

function NewDlg(Owner: TForm; const Th: TTheme; const Title: String; W, H: Integer): TDlg;
begin
  Result := TDlg.CreateNew(Owner);
  Result.Th := Th;
  Result.Caption := Title;
  Result.BorderStyle := bsDialog;
  Result.Position := poOwnerFormCenter;
  Result.Scaled := False;
  Result.ClientWidth := S_(W);
  Result.ClientHeight := S_(H);
  Result.Color := Th.Bg;
  Result.Font.Name := Th.SansName;
  Result.Font.Color := Th.Text;
end;

function MakeBtn(D: TDlg; const Cap: String; X, Y, W: Integer; Accent: Boolean; Click: TNotifyEvent; Modal: Integer): TBCButton;
begin
  { mkgui's button: it also shows when it is disabled; the colors are this window's own }
  Result := FlatButton(D, Cap, S_(X), S_(Y), S_(W), Accent);
  StyleBtn(Result, D.Th, Accent);
  Result.OnClick := Click;
  if Modal = mrOK then Result.OnClick := @D.OkClick
  else if Modal = mrCancel then Result.OnClick := @D.CancelClick;
end;

function MakeLabel(D: TDlg; const Cap: String; X, Y, Size: Integer; Bold: Boolean; C: TColor): TLabel;
begin
  Result := TLabel.Create(D);
  Result.Parent := D;
  Result.Caption := Cap;
  Result.Left := S_(X);
  Result.Top := S_(Y);
  Result.Font.Name := D.Th.SansName;
  Result.Font.Size := Size;
  Result.Font.Color := C;
  if Bold then Result.Font.Style := [fsBold];
end;

procedure TDlg.OkClick(Sender: TObject);
begin
  ModalResult := mrOK;
end;

procedure TDlg.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

{ ---------------------------------------------------------------- module paths }

procedure TDlg.AddClick(Sender: TObject);
var
  Sel: TSelectDirectoryDialog;
begin
  Sel := TSelectDirectoryDialog.Create(Self);
  try
    Sel.Title := 'Add a module folder';
    if Sel.Execute then List.Items.Add(Sel.FileName);
  finally
    Sel.Free;
  end;
end;

procedure TDlg.EditClick(Sender: TObject);
var
  Sel: TSelectDirectoryDialog;
begin
  if List.ItemIndex < 0 then Exit;
  Sel := TSelectDirectoryDialog.Create(Self);
  try
    Sel.Title := 'Change the module folder';
    Sel.InitialDir := List.Items[List.ItemIndex];
    if Sel.Execute then List.Items[List.ItemIndex] := Sel.FileName;
  finally
    Sel.Free;
  end;
end;

procedure TDlg.RemoveClick(Sender: TObject);
begin
  if List.ItemIndex >= 0 then List.Items.Delete(List.ItemIndex);
end;

function PathsDialog(Owner: TForm; const Th: TTheme; var Paths: TStringArray): Boolean;
var
  D: TDlg;
  i: Integer;
begin
  D := NewDlg(Owner, Th, 'Module folders', 560, 360);
  try
    MakeLabel(D, 'Module folders', 20, 16, 13, True, Th.Text);
    MakeLabel(D, 'Folders searched for Bible modules (Sword, theWord, MySword, USFM, USX, OSIS, ...).', 20, 44, 10, False, Th.Muted);
    D.List := TListBox.Create(D);
    D.List.Parent := D;
    D.List.SetBounds(S_(20), S_(72), S_(400), S_(220));
    D.List.Color := Th.Panel;
    D.List.Font.Color := Th.Text;
    D.List.Font.Size := 11;
    D.List.BorderStyle := bsNone;
    for i := 0 to High(Paths) do D.List.Items.Add(Paths[i]);
    MakeBtn(D, 'Add…', 436, 72, 104, False, @D.AddClick, 0);
    MakeBtn(D, 'Change…', 436, 114, 104, False, @D.EditClick, 0);
    MakeBtn(D, 'Remove', 436, 156, 104, False, @D.RemoveClick, 0);
    MakeBtn(D, 'Cancel', 316, 310, 104, False, nil, mrCancel);
    MakeBtn(D, 'OK', 436, 310, 104, True, nil, mrOK);
    Result := D.ShowModal = mrOK;
    if Result then
      begin
      SetLength(Paths, D.List.Items.Count);
      for i := 0 to D.List.Items.Count - 1 do Paths[i] := D.List.Items[i];
      end;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- reading font }

procedure TDlg.UpdatePreview;
begin
  if Chosen <> '' then Preview.Font.Name := Chosen else Preview.Font.Name := 'serif';
  Preview.Font.Size := Round(Size * 0.75);
  SizeLbl.Caption := IntToStr(Size) + ' px';
end;

procedure TDlg.ListDraw(Control: TWinControl; Index: Integer; ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
begin
  C := List.Canvas;
  if odSelected in State then C.Brush.Color := Th.AccentSoft else C.Brush.Color := Th.Panel;
  C.FillRect(ARect);
  C.Font.Name := List.Items[Index];
  C.Font.Size := 12;
  C.Font.Color := Th.Text;
  C.TextOut(ARect.Left + S_(10), ARect.Top + S_(4), List.Items[Index]);
end;

procedure TDlg.FilterChange(Sender: TObject);
var
  i: Integer;
  F: String;
begin
  F := LowerCase(Trim(Filter.Text));
  List.Items.BeginUpdate;
  try
    List.Items.Clear;
    for i := 0 to Fonts.Count - 1 do
      if (F = '') or (Pos(F, LowerCase(Fonts[i])) > 0) then List.Items.Add(Fonts[i]);
    if Chosen <> '' then List.ItemIndex := List.Items.IndexOf(Chosen);
  finally
    List.Items.EndUpdate;
  end;
end;

procedure TDlg.PickChange(Sender: TObject);
begin
  if List.ItemIndex >= 0 then Chosen := List.Items[List.ItemIndex];
  UpdatePreview;
end;

procedure TDlg.SmallerClick(Sender: TObject);
begin
  if Size > 13 then Dec(Size);
  UpdatePreview;
end;

procedure TDlg.BiggerClick(Sender: TObject);
begin
  if Size < 32 then Inc(Size);
  UpdatePreview;
end;

procedure TDlg.DefaultClick(Sender: TObject);
begin
  Chosen := '';
  List.ItemIndex := -1;
  UpdatePreview;
end;

function FontDialog(Owner: TForm; const Th: TTheme; var FontName: String; var FontSize: Integer; const SampleText: String): Boolean;
var
  D: TDlg;
  i: Integer;
begin
  D := NewDlg(Owner, Th, 'Reading font', 640, 470);
  D.Fonts := TStringList.Create;
  try
    D.Fonts.Assign(Screen.Fonts);
    D.Fonts.Sorted := True;
    for i := D.Fonts.Count - 1 downto 0 do
      if (D.Fonts[i] = '') or (D.Fonts[i][1] = '@') then D.Fonts.Delete(i);
    D.Chosen := FontName;
    D.Size := FontSize;
    MakeLabel(D, 'Reading font', 20, 16, 13, True, Th.Text);
    D.Filter := TEdit.Create(D);
    D.Filter.Parent := D;
    D.Filter.SetBounds(S_(20), S_(48), S_(250), S_(28));
    D.Filter.Color := Th.Panel;
    D.Filter.Font.Color := Th.Text;
    D.Filter.TextHint := 'Filter fonts';
    D.Filter.OnChange := @D.FilterChange;
    D.List := TListBox.Create(D);
    D.List.Parent := D;
    D.List.SetBounds(S_(20), S_(84), S_(250), S_(310));
    D.List.Style := lbOwnerDrawFixed;
    D.List.ItemHeight := S_(32);
    D.List.Color := Th.Panel;
    D.List.BorderStyle := bsNone;
    D.List.OnDrawItem := @D.ListDraw;
    D.List.OnSelectionChange := nil;
    D.Preview := TLabel.Create(D);
    D.Preview.Parent := D;
    D.Preview.SetBounds(S_(290), S_(84), S_(330), S_(240));
    D.Preview.AutoSize := False;
    D.Preview.WordWrap := True;
    D.Preview.Font.Color := Th.Text;
    D.Preview.Caption := SampleText;
    D.SizeLbl := MakeLabel(D, '', 290, 336, 11, False, Th.Muted);
    MakeBtn(D, 'A−', 400, 328, 56, False, @D.SmallerClick, 0);
    MakeBtn(D, 'A+', 462, 328, 56, False, @D.BiggerClick, 0);
    MakeBtn(D, 'Default', 524, 328, 96, False, @D.DefaultClick, 0);
    MakeBtn(D, 'Cancel', 400, 420, 104, False, nil, mrCancel);
    MakeBtn(D, 'OK', 516, 420, 104, True, nil, mrOK);
    D.FilterChange(nil);
    D.List.OnClick := @D.PickChange;
    D.UpdatePreview;
    Result := D.ShowModal = mrOK;
    if Result then
      begin
      FontName := D.Chosen;
      FontSize := D.Size;
      end;
  finally
    D.Fonts.Free;
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- information }

procedure InfoDialog(Owner: TForm; const Th: TTheme; const Title, Text: String; Wide: Boolean);
var
  D: TDlg;
  L: TLabel;
  W, H: Integer;
begin
  if Wide then begin W := 640; H := 580; end else begin W := 520; H := 380; end;
  D := NewDlg(Owner, Th, Title, W, H);
  try
    MakeLabel(D, Title, 20, 16, 13, True, Th.Text);
    L := MakeLabel(D, Text, 20, 52, 11, False, Th.Text);
    L.AutoSize := False;
    L.WordWrap := True;
    L.Width := S_(W - 40);
    L.Height := S_(H - 110);
    MakeBtn(D, 'OK', W - 124, H - 48, 104, True, nil, mrOK);
    D.ShowModal;
  finally
    D.Free;
  end;
end;


{ ---------------------------------------------------------------- Strong's dictionaries }

procedure TDlg.ChooseDict(var Spec: String; L: TLabel; const What: String);
var
  O: TOpenDialog;
begin
  O := TOpenDialog.Create(Self);
  try
    O.Title := 'Choose the Strong''s ' + What + ' dictionary (a Sword .conf, or a theWord / MySword dictionary file)';
    if Spec <> '' then O.InitialDir := ExtractFilePath(Spec);
    if O.Execute then
      begin
      Spec := O.FileName;
      L.Caption := ExtractFileName(Spec);
      end;
  finally
    O.Free;
  end;
end;

procedure TDlg.ChooseGreek(Sender: TObject);
begin
  ChooseDict(Greek, GreekLbl, 'Greek');
end;

procedure TDlg.ChooseHebrew(Sender: TObject);
begin
  ChooseDict(Hebrew, HebrewLbl, 'Hebrew');
end;

function StrongsDialog(Owner: TForm; const Th: TTheme; var Greek, Hebrew: String; const GreekNow, HebrewNow: String): Boolean;
var
  D: TDlg;
  function Shown(const Spec, Now_: String): String;
  begin
    if Spec <> '' then Result := ExtractFileName(Spec)
    else if Now_ <> '' then Result := ExtractFileName(Now_) + ' (found automatically)'
    else Result := 'none found';
  end;
begin
  D := NewDlg(Owner, Th, 'Strong''s dictionaries', 560, 300);
  try
    D.Greek := Greek;
    D.Hebrew := Hebrew;
    MakeLabel(D, 'Strong''s dictionaries', 20, 16, 13, True, Th.Text);
    MakeLabel(D, 'Used when you click a word that carries a Strong''s number.', 20, 44, 10, False, Th.Muted);
    MakeLabel(D, 'Greek', 20, 92, 11, True, Th.Text);
    D.GreekLbl := MakeLabel(D, Shown(Greek, GreekNow), 20, 116, 11, False, Th.Muted);
    MakeBtn(D, 'Change…', 436, 98, 104, False, @D.ChooseGreek, 0);
    MakeLabel(D, 'Hebrew', 20, 160, 11, True, Th.Text);
    D.HebrewLbl := MakeLabel(D, Shown(Hebrew, HebrewNow), 20, 184, 11, False, Th.Muted);
    MakeBtn(D, 'Change…', 436, 166, 104, False, @D.ChooseHebrew, 0);
    MakeBtn(D, 'Cancel', 316, 250, 104, False, nil, mrCancel);
    MakeBtn(D, 'OK', 436, 250, 104, True, nil, mrOK);
    Result := D.ShowModal = mrOK;
    if Result then begin Greek := D.Greek; Hebrew := D.Hebrew; end;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- the Strong's pop-up window }

var
  CurPopup: TDlg = nil;

procedure TDlg.PopupKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then Close;
end;

procedure TDlg.PopupActivate(Sender: TObject);
begin
  WasActive := True;
end;

procedure TDlg.PopupDeactivate(Sender: TObject);
begin
  if WasActive then Close;
end;

procedure TDlg.PopupClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caFree;
  CurPopup := nil;
end;

procedure TDlg.CloseClick(Sender: TObject);
begin
  Close;
end;

procedure TDlg.StudyNumClick(Sender: TObject);
var N: String; Ev: TStrongFindEvent;
begin
  N := TControl(Sender).Hint;
  Ev := StudyEv;
  Close;
  if Assigned(Ev) then Ev(N);
end;

procedure TDlg.FindNumClick(Sender: TObject);
var N: String; Ev: TStrongFindEvent;
begin
  N := TControl(Sender).Hint;
  Ev := FindEv;
  Close;
  if Assigned(Ev) then Ev(N);
end;

procedure StrongsPopup(Owner: TForm; const Th: TTheme; const Title, Body: String; Pt: TPoint;
  const Nums: String; OnFind: TStrongFindEvent; OnStudy: TStrongFindEvent);
var
  NL: TStringList;
  k, X: Integer;
  FB: TBCButton;
  F: TDlg;
  Inner: TPanel;
  M: TMemo;
  B: TBCButton;
  T: TLabel;
  W, H: Integer;
begin
  if CurPopup <> nil then CurPopup.Close;
  W := S_(440);
  H := S_(300);
  F := TDlg.CreateNew(Owner);
  CurPopup := F;
  F.Th := Th;
  F.Scaled := False;
  F.BorderStyle := bsNone;
  F.FormStyle := fsStayOnTop;
  F.Position := poDesigned;
  F.Color := Th.Line;
  F.Width := W;
  F.Height := H;
  F.Left := Max(0, Min(Pt.X + S_(12), Screen.Width - W - S_(8)));
  F.Top := Max(0, Min(Pt.Y + S_(12), Screen.Height - H - S_(8)));
  F.KeyPreview := True;
  F.OnKeyDown := @F.PopupKey;
  F.OnActivate := @F.PopupActivate;
  F.OnDeactivate := @F.PopupDeactivate;
  F.OnClose := @F.PopupClose;
  Inner := TPanel.Create(F);
  Inner.Parent := F;
  Inner.BevelOuter := bvNone;
  Inner.SetBounds(1, 1, W - 2, H - 2);
  Inner.Color := Th.Bg;
  T := TLabel.Create(F);
  T.Parent := Inner;
  T.Caption := Title;
  T.Left := S_(18);
  T.Top := S_(14);
  T.Font.Name := Th.SansName;
  T.Font.Size := 14;
  T.Font.Style := [fsBold];
  T.Font.Color := Th.Accent;
  M := TMemo.Create(F);
  M.Parent := Inner;
  M.SetBounds(S_(18), S_(48), W - S_(38), H - S_(48) - S_(60));
  M.ReadOnly := True;
  M.BorderStyle := bsNone;
  M.ScrollBars := ssAutoVertical;
  M.WordWrap := True;
  M.Color := Th.Bg;
  M.Font.Name := Th.SansName;
  M.Font.Size := 11;
  M.Font.Color := Th.Text;
  M.Text := Body;
  B := TBCButton.Create(F);
  B.Parent := Inner;
  B.Caption := 'Close';
  B.SetBounds(W - S_(18) - S_(84), H - S_(52), S_(84), S_(34));
  StyleBtn(B, Th, False);
  B.OnClick := @F.CloseClick;
  if Assigned(OnFind) and (Trim(Nums) <> '') then
  begin
    F.FindEv := OnFind;
    NL := TStringList.Create;
    try
      NL.Delimiter := ' '; NL.StrictDelimiter := True; NL.DelimitedText := Trim(Nums);
      X := S_(18);
      for k := 0 to Min(NL.Count, 2) - 1 do
        if NL[k] <> '' then
        begin
          FB := TBCButton.Create(F);
          FB.Parent := Inner;
          FB.Caption := 'Find ' + NL[k];
          FB.Hint := NL[k];
          FB.SetBounds(X, H - S_(52), S_(100), S_(34));
          StyleBtn(FB, Th, True);
          FB.OnClick := @F.FindNumClick;
          Inc(X, S_(108));
        end;
      if Assigned(OnStudy) and (NL.Count > 0) and (NL[0] <> '') then
        begin
        F.StudyEv := OnStudy;
        FB := TBCButton.Create(F);
        FB.Parent := Inner;
        FB.Caption := 'Word study';
        FB.Hint := NL[0];
        FB.SetBounds(X, H - S_(52), S_(108), S_(34));
        StyleBtn(FB, Th, True);
        FB.OnClick := @F.StudyNumClick;
        end;
    finally
      NL.Free;
    end;
  end;
  F.Show;
end;

{ ---------------------------------------------------------------- module downloads }

procedure TDlg.DlSetBusy(B: Boolean);
begin
  Busy := B;
  RepoBox.Enabled := not B;
  LangBox.Enabled := not B;
  Filter.Enabled := not B;
  List.Enabled := not B;
  InstBtn.Enabled := not B;
  if B then Screen.Cursor := crHourGlass else Screen.Cursor := crDefault;
  Application.ProcessMessages;
end;

procedure TDlg.DlProgress(Done, Total: Int64);
begin
  if Total > 0 then StatusLbl.Caption := 'Downloading… ' + IntToStr(Done * 100 div Total) + '%'
  else StatusLbl.Caption := 'Downloading… ' + IntToStr(Done div 1024) + ' KB';
  Application.ProcessMessages;
end;

procedure TDlg.DlShow(Sender: TObject);
begin
  OnShow := nil;
  DlLoad(nil);
end;

{ the language drop-down: every language the list has, with a count; keeps the current pick, else the system language }
procedure TDlg.DlFillLangs;
var
  i, K, Pick: Integer;
  Cnt: TStringList;
  Want: String;
begin
  if LangBox.ItemIndex > 0 then Want := LangNames[LangBox.ItemIndex]
  else if not LangDone then Want := SystemLangName
  else Want := '';
  Cnt := TStringList.Create;
  try
    Cnt.Sorted := True;
    Cnt.CaseSensitive := False;
    for i := 0 to High(Items) do
      begin
      K := Cnt.IndexOf(Items[i].Lang);
      if K < 0 then Cnt.AddObject(Items[i].Lang, TObject(PtrInt(1)))
      else Cnt.Objects[K] := TObject(PtrInt(Cnt.Objects[K]) + 1);
      end;
    LangNames.Clear;
    LangBox.Items.Clear;
    LangNames.Add('');
    LangBox.Items.Add('All languages (' + IntToStr(Length(Items)) + ')');
    Pick := 0;
    for i := 0 to Cnt.Count - 1 do
      begin
      LangNames.Add(Cnt[i]);
      LangBox.Items.Add(Cnt[i] + ' (' + IntToStr(PtrInt(Cnt.Objects[i])) + ')');
      if SameText(Cnt[i], Want) then Pick := LangBox.Items.Count - 1;
      end;
    LangBox.ItemIndex := Pick;
    LangDone := True;
  finally
    Cnt.Free;
  end;
end;

procedure TDlg.DlFilter(Sender: TObject);
var
  i: Integer;
  F, Hay: String;
begin
  F := LowerCase(Trim(Filter.Text));
  SetLength(Shown, 0);
  List.Items.BeginUpdate;
  try
    List.Items.Clear;
    for i := 0 to High(Items) do
      begin
      Hay := LowerCase(Items[i].Id + ' ' + Items[i].Title + ' ' + Items[i].Lang + ' ' + Items[i].Kind);
      if ((F = '') or (Pos(F, Hay) > 0)) and
         ((LangBox.ItemIndex <= 0) or (Items[i].Lang = LangNames[LangBox.ItemIndex])) then
        begin
        SetLength(Shown, Length(Shown) + 1);
        Shown[High(Shown)] := i;
        List.Items.Add(Items[i].Id);
        end;
      end;
  finally
    List.Items.EndUpdate;
  end;
end;

procedure TDlg.DlLoad(Sender: TObject);
var
  Err: String;
begin
  if Busy or (RepoBox.ItemIndex < 0) then Exit;
  { empty the list first: a repaint while the new list loads must not look up the old items in the new (empty) array }
  SetLength(Shown, 0);
  List.Items.Clear;
  SetLength(Items, 0);
  DlSetBusy(True);
  try
    StatusLbl.Caption := 'Loading the list from ' + Repos[RepoBox.ItemIndex].Url + ' …';
    SetLength(Items, 0);
    if ListRepo(Repos[RepoBox.ItemIndex], Items, Err) then
      StatusLbl.Caption := IntToStr(Length(Items)) + ' modules available. Select one and press Install.'
    else
      StatusLbl.Caption := 'Could not load the list: ' + Err;
    RepoIdx := RepoBox.ItemIndex;
  finally
    DlSetBusy(False);
  end;
  DlFillLangs;
  DlFilter(nil);
end;

procedure TDlg.DlDraw(Control: TWinControl; Index: Integer; ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  It: TRepoItem;
  L2: String;
begin
  C := List.Canvas;
  if odSelected in State then C.Brush.Color := Th.AccentSoft else C.Brush.Color := Th.Panel;
  C.FillRect(ARect);
  if (Index < 0) or (Index > High(Shown)) then Exit;
  if (Shown[Index] < 0) or (Shown[Index] > High(Items)) or (RepoIdx < 0) or (RepoIdx > High(Repos)) then Exit;
  It := Items[Shown[Index]];
  C.Font.Name := Th.SansName;
  C.Font.Size := 11;
  C.Font.Style := [fsBold];
  C.Font.Color := Th.Text;
  C.TextOut(ARect.Left + S_(10), ARect.Top + S_(4), It.Title);
  L2 := It.Id;
  if It.Lang <> '' then L2 := L2 + '  ·  ' + It.Lang;
  L2 := L2 + '  ·  ' + It.Kind;
  if It.SizeKB > 0 then L2 := L2 + '  ·  ' + IntToStr(It.SizeKB) + ' KB';
  if IsInstalled(Repos[RepoIdx], It) then L2 := L2 + '  ·  installed';
  C.Font.Style := [];
  C.Font.Size := 9;
  C.Font.Color := Th.Muted;
  C.TextOut(ARect.Left + S_(10), ARect.Top + S_(24), L2);
end;

procedure TDlg.DlAddPath(const P: String);
var
  A: TStringArray;
  i: Integer;
begin
  A := LoadPaths;
  for i := 0 to High(A) do
    if SameText(ExcludeTrailingPathDelimiter(A[i]), ExcludeTrailingPathDelimiter(P)) then Exit;
  SetLength(A, Length(A) + 1);
  A[High(A)] := P;
  SavePaths(A);
end;

procedure TDlg.DlInstall(Sender: TObject);
var
  It: TRepoItem;
  Dest, Err: String;
  R: TRepo;
begin
  if Busy or (List.ItemIndex < 0) or (List.ItemIndex > High(Shown)) then Exit;
  It := Items[Shown[List.ItemIndex]];
  R := Repos[RepoIdx];
  if IsInstalled(R, It) then
    begin
    StatusLbl.Caption := It.Id + ' is already installed (installing again replaces it).';
    end;
  DlSetBusy(True);
  try
    OnProgress := @DlProgress;
    if InstallItem(R, It, Dest, Err) then
      begin
      if R.Kind = rkSword then DlAddPath(Dest) else DlAddPath(ExtractFilePath(ExcludeTrailingPathDelimiter(Dest)));
      Installed := True;
      StatusLbl.Caption := 'Installed ' + It.Id + ' into ' + Dest;
      end
    else StatusLbl.Caption := 'Install failed: ' + Err;
  finally
    OnProgress := nil;
    DlSetBusy(False);
  end;
  List.Invalidate;
end;

function DownloadDialog(Owner: TForm; const Th: TTheme): Boolean;
var
  D: TDlg;
  i: Integer;
begin
  D := NewDlg(Owner, Th, 'Download modules', 700, 560);
  try
    D.RepoIdx := -1;
    D.LangNames := TStringList.Create;
    GetRepos(D.Repos);
    MakeLabel(D, 'Download modules', 20, 16, 13, True, Th.Text);
    MakeLabel(D, 'Sword modules install into ' + SwordInstallDir, 20, 38, 10, False, Th.Muted);
    MakeLabel(D, 'Other kinds (USFM) install into ' + LocalModuleDir, 20, 54, 10, False, Th.Muted);
    D.RepoBox := TComboBox.Create(D);
    D.RepoBox.Parent := D;
    D.RepoBox.SetBounds(S_(20), S_(78), S_(208), S_(30));
    D.RepoBox.Style := csDropDownList;
    for i := 0 to High(D.Repos) do D.RepoBox.Items.Add(D.Repos[i].Name);
    D.RepoBox.ItemIndex := 0;
    D.RepoBox.OnChange := @D.DlLoad;
    D.LangBox := TComboBox.Create(D);
    D.LangBox.Parent := D;
    D.LangBox.SetBounds(S_(240), S_(78), S_(210), S_(30));
    D.LangBox.Style := csDropDownList;
    D.LangBox.OnChange := @D.DlFilter;
    D.LangBox.Items.Add('All languages');
    D.LangBox.ItemIndex := 0;
    D.LangNames.Add('');
    D.Filter := TEdit.Create(D);
    D.Filter.Parent := D;
    D.Filter.SetBounds(S_(462), S_(78), S_(218), S_(30));
    D.Filter.Color := Th.Panel;
    D.Filter.Font.Color := Th.Text;
    D.Filter.TextHint := 'Search the list';
    D.Filter.OnChange := @D.DlFilter;
    D.List := TListBox.Create(D);
    D.List.Parent := D;
    D.List.SetBounds(S_(20), S_(112), S_(660), S_(350));
    D.List.Style := lbOwnerDrawFixed;
    D.List.ItemHeight := S_(46);
    D.List.Color := Th.Panel;
    D.List.BorderStyle := bsNone;
    D.List.OnDrawItem := @D.DlDraw;
    D.StatusLbl := MakeLabel(D, '', 20, 476, 10, False, Th.Muted);
    D.InstBtn := MakeBtn(D, 'Install', 456, 508, 104, True, @D.DlInstall, 0);
    MakeBtn(D, 'Close', 576, 508, 104, False, nil, mrCancel);
    D.OnShow := @D.DlShow;
    D.ShowModal;
    Result := D.Installed;
  finally
    D.LangNames.Free;
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- the first run: suggested modules }

type
  TFrOffer = record
    Id, Title, Note: String;
    Repo, KB: Integer;          { index in GetRepos; the size of the download }
    Bible, Pre: Boolean;        { a Bible (not a dictionary); ticked to begin with }
  end;

const
  FrOffers: array[0..5] of TFrOffer = (
    (Id: 'engwebu2025eb'; Title: 'World English Bible'; Note: 'A modern English translation in the public domain.'; Repo: 5; KB: 3880; Bible: True; Pre: True),
    (Id: 'KJV'; Title: 'King James Version with Strong''s numbers'; Note: 'The classic English Bible. Click a word for its Strong''s entry (needs the two dictionaries below). Also what a search falls back on when your translation lacks an old word like "charity".'; Repo: 0; KB: 3932; Bible: True; Pre: True),
    (Id: 'ASV'; Title: 'American Standard Version (1901)'; Note: 'Public domain.'; Repo: 0; KB: 3209; Bible: True; Pre: False),
    (Id: 'NASB1995'; Title: 'New American Standard Bible 1995'; Note: 'Copyright The Lockman Foundation; CrossWire has their permission to distribute it. The module''s information shows its copyright terms.'; Repo: 4; KB: 4367; Bible: True; Pre: False),
    (Id: 'StrongsGreek'; Title: 'Strong''s Greek dictionary'; Note: 'Needed to click Strong''s numbers in the New Testament.'; Repo: 0; KB: 548; Bible: False; Pre: True),
    (Id: 'StrongsHebrew'; Title: 'Strong''s Hebrew dictionary'; Note: 'Needed to click Strong''s numbers in the Old Testament.'; Repo: 0; KB: 520; Bible: False; Pre: True));

procedure TDlg.FrPick(Sender: TObject);
begin
  if (FrList.ItemIndex >= 0) and (FrList.ItemIndex <= High(FrOffers)) then FrNote.Caption := FrOffers[FrList.ItemIndex].Note;
end;

procedure TDlg.FrProgress(Done, Total: Int64);
begin
  if Total > 0 then StatusLbl.Caption := 'Downloading ' + FrWhat + '… ' + IntToStr(Done * 100 div Total) + '%'
  else StatusLbl.Caption := 'Downloading ' + FrWhat + '… ' + IntToStr(Done div 1024) + ' KB';
  Application.ProcessMessages;
end;

procedure TDlg.FrDownload(Sender: TObject);
var
  i, N, K: Integer;
  It: TRepoItem;
  Dest, Err, Fails: String;
begin
  if Busy then Exit;
  N := 0;
  for i := 0 to High(FrOffers) do if FrList.Checked[i] then Inc(N);
  if N = 0 then begin StatusLbl.Caption := 'Tick the modules you want, or press Skip.'; Exit; end;
  Busy := True;
  FrList.Enabled := False;
  InstBtn.Enabled := False;
  Screen.Cursor := crHourGlass;
  OnProgress := @FrProgress;
  Fails := '';
  K := 0;
  try
    for i := 0 to High(FrOffers) do
      if FrList.Checked[i] then
        begin
        Inc(K);
        FrWhat := FrOffers[i].Title + ' (' + IntToStr(K) + ' of ' + IntToStr(N) + ')';
        StatusLbl.Caption := 'Downloading ' + FrWhat + '…';
        Application.ProcessMessages;
        It := Default(TRepoItem);
        It.Id := FrOffers[i].Id;
        if InstallItem(Repos[FrOffers[i].Repo], It, Dest, Err) then
          begin
          DlAddPath(Dest);
          Installed := True;
          FrList.Checked[i] := False;
          if (FrFirst = '') and FrOffers[i].Bible then FrFirst := FrOffers[i].Id;
          end
        else Fails := Fails + FrOffers[i].Title + ': ' + Err + '  ';
        end;
  finally
    OnProgress := nil;
    Busy := False;
    FrList.Enabled := True;
    InstBtn.Enabled := True;
    Screen.Cursor := crDefault;
  end;
  if Fails = '' then ModalResult := mrOK
  else StatusLbl.Caption := 'Not everything downloaded (' + Trim(Fails) + ')  Press Download to try the rest again, or Skip.';
end;

procedure TDlg.FrMore(Sender: TObject);
begin
  if DownloadDialog(Self, Th) then begin Installed := True; ModalResult := mrOK; end;
end;

function FirstRunDialog(Owner: TForm; const Th: TTheme; out FirstBible: String): Boolean;
var
  D: TDlg;
  L: TLabel;
  i: Integer;
begin
  FirstBible := '';
  D := NewDlg(Owner, Th, 'Welcome to MKBible', 640, 470);
  try
    GetRepos(D.Repos);
    MakeLabel(D, 'Welcome to MKBible', 20, 16, 14, True, Th.Text);
    L := MakeLabel(D, 'No Bible modules are installed yet. Tick the ones you would like and press Download; nothing is downloaded unless ' +
      'you do. You can add more at any time with Settings, Download modules…', 20, 48, 10, False, Th.Text);
    L.WordWrap := True; L.AutoSize := False; L.Width := S_(600); L.Height := S_(48);
    D.FrList := TCheckListBox.Create(D);
    D.FrList.Parent := D;
    D.FrList.SetBounds(S_(20), S_(104), S_(600), S_(204));
    D.FrList.Color := Th.Panel;
    D.FrList.Font.Color := Th.Text;
    D.FrList.BorderStyle := bsNone;
    D.FrList.ItemHeight := S_(34);
    for i := 0 to High(FrOffers) do
      begin
      D.FrList.Items.Add(FrOffers[i].Title + '   (' + FormatFloat('0.0', FrOffers[i].KB / 1024) + ' MB)');
      D.FrList.Checked[i] := FrOffers[i].Pre;
      end;
    D.FrList.ItemIndex := 0;
    D.FrList.OnClick := @D.FrPick;
    D.FrNote := MakeLabel(D, FrOffers[0].Note, 20, 318, 10, False, Th.Muted);
    D.FrNote.WordWrap := True; D.FrNote.AutoSize := False; D.FrNote.Width := S_(600); D.FrNote.Height := S_(52);
    D.StatusLbl := MakeLabel(D, '', 20, 372, 10, False, Th.Text);
    D.StatusLbl.WordWrap := True; D.StatusLbl.AutoSize := False; D.StatusLbl.Width := S_(600); D.StatusLbl.Height := S_(56);
    MakeBtn(D, 'More modules…', 20, 424, 150, False, @D.FrMore, 0);
    D.InstBtn := MakeBtn(D, 'Download', 396, 424, 104, True, @D.FrDownload, 0);
    MakeBtn(D, 'Skip', 516, 424, 104, False, nil, mrCancel);
    D.ShowModal;
    Result := D.Installed;
    FirstBible := D.FrFirst;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- the dictionary browser }

const
  DictPage = 400;

{ the entry number behind an item of the key list }
function TDlg.DiIndex(Item: Integer): LongInt;
begin
  if ResultMode then
    begin
    if (Item >= 0) and (Item <= High(ResultIdx)) then Result := ResultIdx[Item] else Result := 0;
    end
  else Result := PageStart + Item;
end;

procedure TDlg.DiFill;
var
  i, N, Last: LongInt;
begin
  DictList.Items.BeginUpdate;
  try
    DictList.Items.Clear;
    if Dict = nil then Exit;
    N := Dict^.GetEntryCount;
    if ResultMode then
      begin
      for i := 0 to High(ResultIdx) do DictList.Items.Add(Dict^.GetKeyAt(ResultIdx[i]));
      DictStatus.Caption := IntToStr(Length(ResultIdx)) + IfThen(Length(ResultIdx) = 1, ' entry found', ' entries found') + IfThen(Length(ResultIdx) >= DictPage, ' (the first ' + IntToStr(DictPage) + ')', '');
      end
    else
      begin
      Last := Min(N, PageStart + DictPage - 1);
      for i := PageStart to Last do DictList.Items.Add(Dict^.GetKeyAt(i));
      DictStatus.Caption := 'Entries ' + IntToStr(PageStart) + ' to ' + IntToStr(Last) + ' of ' + IntToStr(N);
      end;
  finally
    DictList.Items.EndUpdate;
  end;
  BackBtn.Visible := ResultMode;
  PrevBtn.Visible := not ResultMode;
  NextBtn.Visible := not ResultMode;
  DictMemo.Clear;
end;

procedure TDlg.DiOpen(Sender: TObject);
begin
  FreeDictObj(Dict);
  ResultMode := False;
  PageStart := 1;
  if (DictBox.ItemIndex >= 0) and (DictBox.ItemIndex <= High(DictMods)) then
    begin
    Dict := NewDictObj(DictMods[DictBox.ItemIndex].Spec);
    if Dict^.OpenBible <> bibOk then FreeDictObj(Dict);
    end;
  DiFill;
end;

procedure TDlg.DiPick(Sender: TObject);
var
  I: LongInt;
begin
  if (Dict = nil) or (DictList.ItemIndex < 0) then Exit;
  I := DiIndex(DictList.ItemIndex);
  if I > 0 then DictMemo.Text := Trim(Dict^.GetEntryTextAt(I));
end;

{ type the start of a word: the list shows the page that holds it, with the word selected }
procedure TDlg.DiGo(Sender: TObject);
var
  I: LongInt;
begin
  if (Dict = nil) or (Trim(DictEdit.Text) = '') then Exit;
  ResultMode := False;
  I := Dict^.FindKeyPrefix(Trim(DictEdit.Text));
  if I <= 0 then begin DictStatus.Caption := 'No word starts with that.'; Exit; end;
  PageStart := Max(1, I - 5);
  DiFill;
  DictList.ItemIndex := I - PageStart;
  DiPick(nil);
end;

procedure TDlg.DiSearch(Sender: TObject);
var
  N: Integer;
begin
  if (Dict = nil) or (Trim(DictEdit.Text) = '') then Exit;
  Screen.Cursor := crHourGlass;
  try
    SetLength(ResultIdx, 0);
    N := 0;
    Dict^.SearchFirst(Trim(DictEdit.Text), False, dsBoth);
    while Dict^.SearchFound and (N < DictPage) do
      begin
      SetLength(ResultIdx, N + 1);
      ResultIdx[N] := Dict^.GetCurIndex;
      Inc(N);
      Dict^.SearchNext;
      end;
  finally
    Screen.Cursor := crDefault;
  end;
  ResultMode := True;
  DiFill;
end;

procedure TDlg.DiBack(Sender: TObject);
begin
  ResultMode := False;
  DiFill;
end;

procedure TDlg.DiPage(Sender: TObject);
begin
  if Dict = nil then Exit;
  if (Sender as TControl).Tag = 0 then PageStart := Max(1, PageStart - DictPage)
  else if PageStart + DictPage <= Dict^.GetEntryCount then PageStart := PageStart + DictPage;
  DiFill;
end;

procedure DictionaryDialog(Owner: TForm; const Th: TTheme; const Paths: TStringArray);
var
  D: TDlg;
  i: Integer;
begin
  D := NewDlg(Owner, Th, 'Dictionaries', 780, 580);
  try
    D.Dict := nil;
    SetLength(D.DictMods, 0);
    Screen.Cursor := crHourGlass;
    try
      for i := 0 to High(Paths) do ScanDictDir(Paths[i], D.DictMods);
    finally
      Screen.Cursor := crDefault;
    end;
    MakeLabel(D, 'Dictionaries', 20, 16, 13, True, Th.Text);
    if Length(D.DictMods) = 0 then
      begin
      MakeLabel(D, 'No dictionary was found in the module folders. Settings, Download modules... lists dictionaries too.', 20, 48, 10, False, Th.Muted);
      MakeBtn(D, 'Close', 656, 528, 104, False, nil, mrCancel);
      D.ShowModal;
      Exit;
      end;
    D.DictBox := TComboBox.Create(D);
    D.DictBox.Parent := D;
    D.DictBox.SetBounds(S_(20), S_(44), S_(740), S_(30));
    D.DictBox.Style := csDropDownList;
    for i := 0 to High(D.DictMods) do D.DictBox.Items.Add(D.DictMods[i].Disp);
    D.DictBox.ItemIndex := 0;
    D.DictBox.OnChange := @D.DiOpen;
    D.DictEdit := TEdit.Create(D);
    D.DictEdit.Parent := D;
    D.DictEdit.SetBounds(S_(20), S_(84), S_(400), S_(30));
    D.DictEdit.Color := Th.Panel;
    D.DictEdit.Font.Color := Th.Text;
    D.DictEdit.TextHint := 'Type the start of a word';
    D.DictEdit.OnChange := @D.DiGo;
    MakeBtn(D, 'Search text', 432, 82, 120, False, @D.DiSearch, 0);
    D.BackBtn := MakeBtn(D, 'Back to the list', 560, 82, 150, False, @D.DiBack, 0);
    D.DictList := TListBox.Create(D);
    D.DictList.Parent := D;
    D.DictList.SetBounds(S_(20), S_(124), S_(280), S_(350));
    D.DictList.Color := Th.Panel;
    D.DictList.Font.Color := Th.Text;
    D.DictList.BorderStyle := bsNone;
    D.DictList.OnClick := @D.DiPick;
    D.DictMemo := TMemo.Create(D);
    D.DictMemo.Parent := D;
    D.DictMemo.SetBounds(S_(312), S_(124), S_(448), S_(350));
    D.DictMemo.ReadOnly := True;
    D.DictMemo.WordWrap := True;
    D.DictMemo.ScrollBars := ssVertical;
    D.DictMemo.BorderStyle := bsNone;
    D.DictMemo.Color := Th.Panel;
    D.DictMemo.Font.Color := Th.Text;
    D.DictMemo.Font.Size := 11;
    D.DictStatus := MakeLabel(D, '', 20, 486, 10, False, Th.Muted);
    D.PrevBtn := MakeBtn(D, 'Previous page', 20, 528, 130, False, @D.DiPage, 0);
    D.PrevBtn.Tag := 0;
    D.NextBtn := MakeBtn(D, 'Next page', 160, 528, 130, False, @D.DiPage, 0);
    D.NextBtn.Tag := 1;
    MakeBtn(D, 'Close', 656, 528, 104, False, nil, mrCancel);
    D.DiOpen(nil);
    D.ShowModal;
  finally
    FreeDictObj(D.Dict);
    D.Free;
  end;
end;

function ConfirmDialog(Owner: TForm; const Th: TTheme; const Title, Text, YesCap, NoCap: String): Boolean;
var
  D: TDlg;
  Lbl: TLabel;
  Yes: TBCButton;
begin
  D := NewDlg(Owner, Th, Title, 560, 300);
  try
    Lbl := MakeLabel(D, Text, 20, 20, 11, False, Th.Text);
    Lbl.AutoSize := False;
    Lbl.WordWrap := True;
    Lbl.SetBounds(S_(20), S_(20), S_(520), S_(210));
    Yes := MakeBtn(D, YesCap, 296, 248, 120, False, nil, mrOK);
    MakeBtn(D, NoCap, 428, 248, 120, True, nil, mrCancel);
    D.KeyPreview := True;
    Result := D.ShowModal = mrOK;
  finally
    D.Free;
  end;
end;

function RemoveChoiceDialog(Owner: TForm; const Th: TTheme; const Title, Text: String): Integer;
var
  D: TDlg;
  Lbl: TLabel;
  R: Integer;
begin
  Result := 0;
  D := NewDlg(Owner, Th, Title, 600, 300);
  try
    Lbl := MakeLabel(D, Text, 20, 20, 11, False, Th.Text);
    Lbl.AutoSize := False;
    Lbl.WordWrap := True;
    Lbl.SetBounds(S_(20), S_(20), S_(560), S_(190));
    MakeBtn(D, 'Remove on all devices', 20, 248, 210, False, nil, mrOK);
    MakeBtn(D, 'Remove here only', 240, 248, 170, False, nil, mrYes);
    MakeBtn(D, 'Keep', 476, 248, 104, True, nil, mrCancel);
    R := D.ShowModal;
    if R = mrOK then Result := 2 else if R = mrYes then Result := 1;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- sync }

procedure TDlg.SyShow;
begin
  if SyncOn then
    begin
    SyLbl.Caption := 'Sync folder: ' + SyncFolder;
    if SyncLast <> '' then SyState.Caption := SyncLast else SyState.Caption := 'Not synced yet.';
    end
  else
    begin
    SyLbl.Caption := 'Syncing is off.';
    SyState.Caption := 'Choose a folder that your own sync tool (Syncthing, Nextcloud, Dropbox, OneDrive ...) carries to your other devices.';
    end;
end;

procedure TDlg.SyChoose(Sender: TObject);
var
  Sel: TSelectDirectoryDialog;
  Msg: String;
begin
  Sel := TSelectDirectoryDialog.Create(Self);
  try
    Sel.Title := 'The folder to sync in';
    Sel.InitialDir := SyncFolder;
    if Sel.Execute then
      begin
      SetSyncFolder(Sel.FileName);
      SyncNow(Msg);
      if Assigned(SyOnSynced) then SyOnSynced(Self);
      end;
  finally
    Sel.Free;
  end;
  SyShow;
end;

procedure TDlg.SyNow(Sender: TObject);
var Msg: String;
begin
  if not SyncOn then begin SyChoose(nil); Exit; end;
  Screen.Cursor := crHourGlass;
  try
    SyncNow(Msg);
  finally
    Screen.Cursor := crDefault;
  end;
  if Assigned(SyOnSynced) then SyOnSynced(Self);
  SyShow;
end;

procedure TDlg.SyOff(Sender: TObject);
begin
  if not SyncOn then Exit;
  if not ConfirmDialog(Self, Th, 'Turn syncing off', 'Stop syncing? Nothing is deleted: the file stays in the folder and your bookmarks, notes and plan stay on this device.', 'Turn off', 'Keep syncing') then Exit;
  SetSyncFolder('');
  SyShow;
end;

procedure SyncDialog(Owner: TForm; const Th: TTheme; OnSynced: TNotifyEvent);
var
  D: TDlg;
  L: TLabel;
begin
  D := NewDlg(Owner, Th, 'Sync', 640, 420);
  try
    D.SyOnSynced := OnSynced;
    MakeLabel(D, 'Sync your bookmarks, highlights, notes, tags and reading plan', 20, 16, 13, True, Th.Text);
    L := MakeLabel(D, 'There is no server and no account. MKBible keeps one small file, mkbible-sync.txt, in a folder you choose, and ' +
      'merges it with what is on this device when it starts, when you come back to the window and when you change something. ' +
      'Your own tool (Syncthing, Nextcloud, Dropbox, OneDrive, a memory stick ...) carries that folder to your other devices; ' +
      'choose the same folder in the app there.' + LineEnding + LineEnding +
      'The version changed last wins for each verse. Removing a verse from the list asks whether to remove it on every device or only here.',
      20, 52, 11, False, Th.Muted);
    L.AutoSize := False;
    L.WordWrap := True;
    L.SetBounds(S_(20), S_(52), S_(600), S_(170));
    D.SyLbl := MakeLabel(D, '', 20, 236, 11, False, Th.Text);
    D.SyLbl.AutoSize := False;
    D.SyLbl.SetBounds(S_(20), S_(236), S_(600), S_(24));
    D.SyState := MakeLabel(D, '', 20, 262, 10, False, Th.Muted);
    D.SyState.AutoSize := False;
    D.SyState.WordWrap := True;
    D.SyState.SetBounds(S_(20), S_(262), S_(600), S_(60));
    MakeBtn(D, 'Choose folder…', 20, 350, 160, True, @D.SyChoose, 0);
    MakeBtn(D, 'Sync now', 190, 350, 120, False, @D.SyNow, 0);
    MakeBtn(D, 'Turn off', 320, 350, 110, False, @D.SyOff, 0);
    MakeBtn(D, 'Close', 516, 350, 104, False, nil, mrCancel);
    D.SyShow;
    D.ShowModal;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- reading aids: the note editor and the list of all of them }

function NoteDialog(Owner: TForm; const Th: TTheme; const Title: String; var Text: String): Boolean;
var
  D: TDlg;
begin
  D := NewDlg(Owner, Th, Title, 520, 300);
  try
    D.NoteMemo := TMemo.Create(D);
    D.NoteMemo.Parent := D;
    D.NoteMemo.SetBounds(S_(20), S_(20), S_(480), S_(212));
    D.NoteMemo.WordWrap := True;
    D.NoteMemo.ScrollBars := ssVertical;
    D.NoteMemo.Color := Th.Panel;
    D.NoteMemo.Font.Color := Th.Text;
    D.NoteMemo.Font.Size := 11;
    D.NoteMemo.Text := Text;
    MakeBtn(D, 'Save', 276, 248, 110, True, nil, mrOK);
    MakeBtn(D, 'Cancel', 396, 248, 104, False, nil, mrCancel);
    D.ActiveControl := D.NoteMemo;
    Result := D.ShowModal = mrOK;
    if Result then Text := Trim(D.NoteMemo.Text);
  finally
    D.Free;
  end;
end;

function TagsDialog(Owner: TForm; const Th: TTheme; const Title: String; var Text: String): Boolean;
var
  D: TDlg;
  E: TEdit;
  N: TTagNames;
  C: TTagCounts;
  L: TLabel;
  i: Integer;
  Known: String;
begin
  D := NewDlg(Owner, Th, Title, 560, 250);
  try
    MakeLabel(D, 'Tags: a few words of your own, separated by commas (prayer, hope, to memorize).', 20, 18, 10, False, Th.Muted);
    E := TEdit.Create(D);
    E.Parent := D;
    E.SetBounds(S_(20), S_(46), S_(520), S_(32));
    E.Color := Th.Panel;
    E.Font.Color := Th.Text;
    E.Text := Text;
    AidTagList(N, C);
    Known := '';
    for i := 0 to High(N) do
      begin
      if i >= 30 then Break;
      if Known <> '' then Known := Known + ', ';
      Known := Known + N[i] + ' (' + IntToStr(C[i]) + ')';
      end;
    if Known = '' then Known := 'none yet';
    L := MakeLabel(D, 'In use: ' + Known, 20, 92, 10, False, Th.Muted);
    L.AutoSize := False;
    L.WordWrap := True;
    L.SetBounds(S_(20), S_(92), S_(520), S_(80));
    MakeBtn(D, 'Save', 316, 190, 110, True, nil, mrOK);
    MakeBtn(D, 'Cancel', 436, 190, 104, False, nil, mrCancel);
    D.ActiveControl := E;
    Result := D.ShowModal = mrOK;
    if Result then Text := Trim(E.Text);
  finally
    D.Free;
  end;
end;

{ the order of the Bible: the book's place in Bib, 9999 when the module does not have it }
function BookIndexOf(Bib: AbsBibPtr; const Osis: String): Integer;
var
  i: Integer;
begin
  Result := 9999;
  for i := 1 to Bib^.GetBookCount do
    if SameText(Bib^.GetBookOSIS(i), Osis) then begin Result := i; Exit; end;
end;

procedure TDlg.AiFill;
var
  i, j, K: Integer;
  Keys: array of Int64;
  T: Integer;
  Cap, Nm: String;
  A: TAid;
begin
  SetLength(AidIdx, 0);
  SetLength(Keys, Length(Aids));
  for i := 0 to High(Aids) do
    begin
    Keys[i] := Int64(BookIndexOf(AidBib, Aids[i].Osis)) * 100000000 + Int64(Aids[i].Chapter) * 10000 + Aids[i].Verse;
    if AiPass(Aids[i]) then begin SetLength(AidIdx, Length(AidIdx) + 1); AidIdx[High(AidIdx)] := i; end;
    end;
  { insertion sort by the order of the Bible }
  for i := 1 to High(AidIdx) do
    begin
    j := i;
    while (j > 0) and (Keys[AidIdx[j - 1]] > Keys[AidIdx[j]]) do
      begin T := AidIdx[j - 1]; AidIdx[j - 1] := AidIdx[j]; AidIdx[j] := T; Dec(j); end;
    end;
  ModList.Items.BeginUpdate;
  try
    ModList.Items.Clear;
    for K := 0 to High(AidIdx) do
      begin
      A := Aids[AidIdx[K]];
      i := BookIndexOf(AidBib, A.Osis);
      if i < 9999 then Nm := AidBib^.GetBookName(i) else Nm := A.Osis;
      Cap := Nm + ' ' + IntToStr(A.Chapter) + ':' + IntToStr(A.Verse);
      if A.Bookmark > 0 then Cap := Cap + '  ★';
      if A.Color > 0 then Cap := Cap + '  ●';
      if A.NoteText <> '' then Cap := Cap + '  ✎';
      if A.Tags <> '' then Cap := Cap + '   #' + StringReplace(A.Tags, ', ', ' #', [rfReplaceAll]);
      ModList.Items.Add(Cap);
      end;
  finally
    ModList.Items.EndUpdate;
  end;
  if ModList.Items.Count > 0 then ModList.ItemIndex := 0;
  AiPick(nil);
end;

{ the list is filtered by the chosen kind or tag and by the words typed (in the reference, the note and the tags) }
function TDlg.AiPass(const A: TAid): Boolean;
var K: Integer; Q, Nm: String;
begin
  Result := True;
  if AiFilterBox <> nil then
    begin
    K := AiFilterBox.ItemIndex;
    case K of
      1: Result := A.Bookmark > 0;
      2: Result := A.Color > 0;
      3: Result := A.NoteText <> '';
      4..8: Result := A.Color = K - 3;                  { one colour of highlight }
      9..9999: if K - 9 <= High(AiTagNames) then Result := AidHasTag(A, AiTagNames[K - 9]);
    end;
    end;
  if not Result then Exit;
  if (AiSearch <> nil) and (Trim(AiSearch.Text) <> '') then
    begin
    Q := LowerCase(Trim(AiSearch.Text));
    K := BookIndexOf(AidBib, A.Osis);
    if K < 9999 then Nm := AidBib^.GetBookName(K) else Nm := A.Osis;
    Result := Pos(Q, LowerCase(Nm + ' ' + IntToStr(A.Chapter) + ':' + IntToStr(A.Verse) + ' ' + A.NoteText + ' ' + A.Tags)) > 0;
    end;
end;

procedure TDlg.AiChanged(Sender: TObject);
begin
  AiFill;
end;

{ the drop-down: what to show, then the tags with their counts }
procedure TDlg.AiTagFill;
var
  C: TTagCounts;
  i, Keep: Integer;
begin
  Keep := AiFilterBox.ItemIndex;
  AidTagList(AiTagNames, C);
  AiFilterBox.Items.BeginUpdate;
  try
    AiFilterBox.Items.Clear;
    AiFilterBox.Items.Add('Everything');
    AiFilterBox.Items.Add('Bookmarks');
    AiFilterBox.Items.Add('Highlights');
    AiFilterBox.Items.Add('Notes');
    for i := 1 to AidColors do AiFilterBox.Items.Add(AidColorLabel[i] + ' highlights');
    for i := 0 to High(AiTagNames) do AiFilterBox.Items.Add('#' + AiTagNames[i] + ' (' + IntToStr(C[i]) + ')');
  finally
    AiFilterBox.Items.EndUpdate;
  end;
  if (Keep < 0) or (Keep >= AiFilterBox.Items.Count) then Keep := 0;
  AiFilterBox.ItemIndex := Keep;
end;

procedure TDlg.AiTagsEdit(Sender: TObject);
var
  A: TAid;
  T: String;
  B: Integer;
begin
  if (ModList.ItemIndex < 0) or (ModList.ItemIndex > High(AidIdx)) then Exit;
  A := Aids[AidIdx[ModList.ItemIndex]];
  T := A.Tags;
  B := BookIndexOf(AidBib, A.Osis);
  if TagsDialog(Self, Th, 'Tags on ' + ModList.Items[ModList.ItemIndex], T) then
    begin
    AidSetTags(A.Osis, A.Chapter, A.Verse, T);
    AiTagFill;
    AiFill;
    end;
  if B = 0 then;
end;

procedure TDlg.AiPick(Sender: TObject);
var
  I, B: Integer;
  A: TAid;
  S: String;
begin
  if (ModList.ItemIndex < 0) or (ModList.ItemIndex > High(AidIdx)) then
    begin
    if Length(Aids) = 0 then NoteMemo.Text := 'Nothing yet. Right-click a verse to bookmark it, highlight it, add a note or tags.' else NoteMemo.Clear;
    Exit;
    end;
  A := Aids[AidIdx[ModList.ItemIndex]];
  B := BookIndexOf(AidBib, A.Osis);
  S := '';
  if B < 9999 then
    if AidBib^.SetRef(B, A.Chapter, A.Verse) then S := AidBib^.GetVerseText;
  if S = '' then S := '(this module does not have that verse)';
  if A.NoteText <> '' then S := S + LineEnding + LineEnding + '✎ ' + A.NoteText;
  if A.Tags <> '' then S := S + LineEnding + LineEnding + 'Tags: ' + A.Tags;
  NoteMemo.Text := S;
  I := 0;
  if I = 0 then;
end;

procedure TDlg.AiGo(Sender: TObject);
var
  A: TAid;
  B: Integer;
begin
  if (ModList.ItemIndex < 0) or (ModList.ItemIndex > High(AidIdx)) then Exit;
  A := Aids[AidIdx[ModList.ItemIndex]];
  B := BookIndexOf(AidBib, A.Osis);
  if B >= 9999 then Exit;
  ModalResult := mrOK;
  if Assigned(AidGo) then AidGo(B, A.Chapter, A.Verse, False);
end;

procedure TDlg.AiRemove(Sender: TObject);
begin
  if (ModList.ItemIndex < 0) or (ModList.ItemIndex > High(AidIdx)) then Exit;
  if SyncOn then
    begin
    case RemoveChoiceDialog(Self, Th, 'Remove', 'Remove the bookmark, highlight, note and tags on ' + ModList.Items[ModList.ItemIndex] + '?' + LineEnding + LineEnding +
      'Syncing is on: remove it on all your devices, or only on this one (the others keep it).') of
      1: AidRemoveAt(AidIdx[ModList.ItemIndex], False);
      2: AidRemoveAt(AidIdx[ModList.ItemIndex], True);
      else Exit;
    end;
    end
  else
    begin
    if not ConfirmDialog(Self, Th, 'Remove', 'Remove the bookmark, highlight, note and tags on ' + ModList.Items[ModList.ItemIndex] + '?', 'Remove', 'Keep') then Exit;
    AidRemoveAt(AidIdx[ModList.ItemIndex], True);
    end;
  AiFill;
end;

procedure TDlg.AiExport(Sender: TObject);
var
  Sd: TSaveDialog;
  L: TStringList;
begin
  Sd := TSaveDialog.Create(Self);
  try
    Sd.Title := 'Export bookmarks and notes';
    Sd.FileName := 'mkbible-notes.txt';
    Sd.Options := Sd.Options + [ofOverwritePrompt];
    if Sd.Execute then
      begin
      L := TStringList.Create;
      try
        L.Text := AidsExportText;
        L.SaveToFile(Sd.FileName);
      finally
        L.Free;
      end;
      InfoDialog(Self, Th, 'Export', 'Exported ' + IntToStr(Length(Aids)) + ' verses to ' + Sd.FileName);
      end;
  finally
    Sd.Free;
  end;
end;

{ what the handout of the notes is: its heading, with or without the words of the verses, PDF or Markdown, the paper }
function HandoutDialog(Owner: TForm; const Th: TTheme; var Title: String; var WithText, AsPdf, Letter: Boolean): Boolean;
var
  D: TDlg;
  E: TEdit;
  Ck: TCheckBox;
  Fmt, Paper: TComboBox;

  function Combo(X, Y, W: Integer; const A, B: String; Index: Integer): TComboBox;
  begin
    Result := TComboBox.Create(D);
    Result.Parent := D;
    Result.SetBounds(S_(X), S_(Y), S_(W), S_(30));
    Result.Style := csDropDownList;
    Result.Items.Add(A);
    Result.Items.Add(B);
    Result.ItemIndex := Index;
  end;

begin
  D := NewDlg(Owner, Th, 'Handout', 520, 290);
  try
    MakeLabel(D, 'Make a handout of the verses in the list', 20, 16, 13, True, Th.Text);
    MakeLabel(D, 'Heading', 20, 54, 10, False, Th.Muted);
    E := TEdit.Create(D);
    E.Parent := D;
    E.SetBounds(S_(20), S_(76), S_(480), S_(30));
    E.Color := Th.Panel;
    E.Font.Color := Th.Text;
    E.Text := Title;
    Ck := TCheckBox.Create(D);
    Ck.Parent := D;
    Ck.Caption := 'The words of each verse (from the Bible that is open)';
    Ck.SetBounds(S_(20), S_(118), S_(480), S_(24));
    Ck.Checked := WithText;
    Ck.Font.Color := Th.Text;
    MakeLabel(D, 'File', 20, 156, 10, False, Th.Muted);
    Fmt := Combo(20, 178, 280, 'PDF, to print or hand out', 'Markdown, for a notes program', IfThen(AsPdf, 0, 1));
    MakeLabel(D, 'Paper (PDF)', 320, 156, 10, False, Th.Muted);
    Paper := Combo(320, 178, 180, 'A4', 'US Letter', IfThen(Letter, 1, 0));
    MakeBtn(D, 'Save…', 276, 236, 110, True, nil, mrOK);
    MakeBtn(D, 'Cancel', 396, 236, 104, False, nil, mrCancel);
    D.ActiveControl := E;
    Result := D.ShowModal = mrOK;
    if Result then
    begin
      Title := Trim(E.Text);
      WithText := Ck.Checked;
      AsPdf := Fmt.ItemIndex = 0;
      Letter := Paper.ItemIndex = 1;
    end;
  finally
    D.Free;
  end;
end;

procedure TDlg.AiHandout(Sender: TObject);
var
  Sd: TSaveDialog;
  Idx: array of Integer;
  O: TExportOpts;
  Title, Base, Path, Md: String;
  WithText, AsPdf, Letter, Done: Boolean;
  i: Integer;
  L: TStringList;
begin
  if Length(AidIdx) = 0 then begin InfoDialog(Self, Th, 'Handout', 'There are no verses in the list. Change the filter to show the ones you want.'); Exit; end;
  SetLength(Idx, Length(AidIdx));
  for i := 0 to High(AidIdx) do Idx[i] := AidIdx[i];
  Title := 'Bookmarks and notes';
  if (AiFilterBox <> nil) and (AiFilterBox.ItemIndex > 0) then Title := Title + ': ' + AiFilterBox.Text;
  if (AiSearch <> nil) and (Trim(AiSearch.Text) <> '') then Title := Title + ' (' + Trim(AiSearch.Text) + ')';
  WithText := GetSetting('export.text', 'yes') = 'yes';
  AsPdf := GetSetting('export.format', 'pdf') = 'pdf';
  if GetSetting('export.paper', '') = '' then Letter := LetterPaperHere else Letter := GetSetting('export.paper', '') = 'letter';
  if not HandoutDialog(Self, Th, Title, WithText, AsPdf, Letter) then Exit;
  PutSetting('export.text', IfThen(WithText, 'yes', 'no'));
  PutSetting('export.format', IfThen(AsPdf, 'pdf', 'md'));
  PutSetting('export.paper', IfThen(Letter, 'letter', 'a4'));
  O := DefaultExportOpts;
  O.Title := Title; O.WithText := WithText; O.Letter := Letter;
  Base := Trim(Title);
  for i := 1 to Length(Base) do if Base[i] in ['/', '\', ':', '*', '?', '"', '<', '>', '|'] then Base[i] := '-';
  if Base = '' then Base := 'mkbible-notes';
  Sd := TSaveDialog.Create(Self);
  try
    Sd.Title := 'Save the handout';
    if AsPdf then begin Sd.Filter := 'PDF|*.pdf'; Sd.DefaultExt := 'pdf'; Sd.FileName := Base + '.pdf'; end
    else begin Sd.Filter := 'Markdown|*.md'; Sd.DefaultExt := 'md'; Sd.FileName := Base + '.md'; end;
    Sd.Options := Sd.Options + [ofOverwritePrompt];
    if not Sd.Execute then Exit;
    Path := Sd.FileName;
  finally
    Sd.Free;
  end;
  Done := False;
  try
    if AsPdf then Done := AidsPdf(AidBib, Idx, O, Path)
    else
      begin
      Md := AidsMarkdown(AidBib, Idx, O);
      L := TStringList.Create;
      try
        L.Text := Md;
        L.SaveToFile(Path);
        Done := True;
      finally
        L.Free;
      end;
      end;
  except
    Done := False;
  end;
  if not Done then begin InfoDialog(Self, Th, 'Handout', 'The file could not be saved: ' + Path); Exit; end;
  if ConfirmDialog(Self, Th, 'Handout', 'Saved ' + IntToStr(Length(Idx)) + ' verses to' + LineEnding + Path, 'Open it', 'Close') then OpenDocument(Path);
end;

procedure TDlg.AiImport(Sender: TObject);
var
  Od: TOpenDialog;
  L: TStringList;
  N: Integer;
begin
  Od := TOpenDialog.Create(Self);
  try
    Od.Title := 'Import bookmarks and notes';
    if Od.Execute then
      begin
      L := TStringList.Create;
      try
        L.LoadFromFile(Od.FileName);
        N := AidsImportText(L.Text);
      finally
        L.Free;
      end;
      if N < 0 then InfoDialog(Self, Th, 'Import', 'That is not a mkbible bookmarks and notes file.')
      else begin InfoDialog(Self, Th, 'Import', 'Imported ' + IntToStr(N) + ' verses.'); AiFill; end;
      end;
  finally
    Od.Free;
  end;
end;

procedure AidsDialog(Owner: TForm; const Th: TTheme; Bib: AbsBibPtr; OnGo: TRefOpenEvent);
var
  D: TDlg;
begin
  if Bib = nil then Exit;
  D := NewDlg(Owner, Th, 'Bookmarks and notes', 780, 560);
  try
    D.AidBib := Bib;
    D.AidGo := OnGo;
    MakeLabel(D, 'Bookmarks, highlights and notes', 20, 16, 13, True, Th.Text);
    MakeLabel(D, '★ bookmark   ● highlight   ✎ note   #tag.  They belong to the verse, so they show in every module.', 20, 40, 10, False, Th.Muted);
    D.AiFilterBox := TComboBox.Create(D);
    D.AiFilterBox.Parent := D;
    D.AiFilterBox.SetBounds(S_(20), S_(64), S_(280), S_(30));
    D.AiFilterBox.Style := csDropDownList;
    D.AiTagFill;
    D.AiFilterBox.OnChange := @D.AiChanged;
    D.AiSearch := TEdit.Create(D);
    D.AiSearch.Parent := D;
    D.AiSearch.SetBounds(S_(312), S_(64), S_(448), S_(30));
    D.AiSearch.Color := Th.Panel;
    D.AiSearch.Font.Color := Th.Text;
    D.AiSearch.TextHint := 'Search the references, notes and tags';
    D.AiSearch.OnChange := @D.AiChanged;
    D.ModList := TListBox.Create(D);
    D.ModList.Parent := D;
    D.ModList.SetBounds(S_(20), S_(102), S_(280), S_(346));
    D.ModList.Color := Th.Panel;
    D.ModList.Font.Color := Th.Text;
    D.ModList.BorderStyle := bsNone;
    D.ModList.OnClick := @D.AiPick;
    D.ModList.OnDblClick := @D.AiGo;
    D.NoteMemo := TMemo.Create(D);
    D.NoteMemo.Parent := D;
    D.NoteMemo.SetBounds(S_(312), S_(102), S_(448), S_(346));
    D.NoteMemo.ReadOnly := True;
    D.NoteMemo.WordWrap := True;
    D.NoteMemo.ScrollBars := ssVertical;
    D.NoteMemo.BorderStyle := bsNone;
    D.NoteMemo.Color := Th.Panel;
    D.NoteMemo.Font.Color := Th.Text;
    D.NoteMemo.Font.Size := 11;
    MakeBtn(D, 'Go to', 20, 504, 90, True, @D.AiGo, 0);
    MakeBtn(D, 'Tags…', 120, 504, 80, False, @D.AiTagsEdit, 0);
    MakeBtn(D, 'Remove…', 210, 504, 100, False, @D.AiRemove, 0);
    MakeBtn(D, 'Handout…', 320, 504, 110, False, @D.AiHandout, 0).Hint := 'A PDF or Markdown file of the verses in the list, with their notes, to print or hand out';
    MakeBtn(D, 'Export…', 440, 504, 90, False, @D.AiExport, 0).Hint := 'All bookmarks and notes in a file, to keep or to move to another device';
    MakeBtn(D, 'Import…', 540, 504, 90, False, @D.AiImport, 0);
    MakeBtn(D, 'Close', 656, 504, 104, False, nil, mrCancel);
    D.AiFill;
    D.ShowModal;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- cross references }

{ how a place is written in the open Bible: 'John 3:16', 'John 3:16-18', 'Psalms 23'; B = 0 when the Bible has no such place }
function XrLabel(Bib: AbsBibPtr; const R: TXRef; out B, V2: Integer): String;
var Nv: Integer;
begin
  B := BookIndexOf(Bib, R.Osis);
  V2 := 0;
  Result := R.Osis + ' ' + IntToStr(R.Chapter) + ':' + IntToStr(R.V1);
  if B >= 9999 then begin B := 0; Exit; end;
  if (R.Chapter > Bib^.GetChapterCount(B)) then begin B := 0; Exit; end;
  Nv := Bib^.GetVerseCount(B, R.Chapter);
  if (R.V1 > Nv) then begin B := 0; Exit; end;
  V2 := R.V2;
  if V2 > Nv then V2 := Nv;
  if V2 < R.V1 then V2 := R.V1;
  Result := Bib^.GetBookName(B) + ' ' + IntToStr(R.Chapter);
  if (R.V1 = 1) and (R.V2 >= 999) then Exit;                               { a whole chapter }
  Result := Result + ':' + IntToStr(R.V1);
  if V2 > R.V1 then Result := Result + '–' + IntToStr(V2);
end;

{ the words of the verses R.V1..V2 (at most Most of them) }
function XrVerses(Bib: AbsBibPtr; B, C, V1, V2, Most: Integer; Numbers: Boolean = True): String;
var V: Integer; T: String;
begin
  Result := '';
  for V := V1 to V2 do
  begin
    if V - V1 >= Most then begin Result := Result + ' …'; Break; end;
    if not Bib^.SetRef(B, C, V) then Continue;
    T := Trim(Bib^.GetVerseText);
    if Copy(T, 1, 2) = #$C2#$B6 then T := Trim(Copy(T, 3, MaxInt));
    if T = '' then Continue;
    if Result <> '' then Result := Result + ' ';
    if Numbers and (V2 > V1) then Result := Result + IntToStr(V) + ' ';
    Result := Result + T;
  end;
end;

procedure TDlg.XrFill;
var
  g, r, B, V2: Integer;
  Lbl, T: String;
begin
  SetLength(XrRowG, 0); SetLength(XrRowR, 0);
  ModList.Items.BeginUpdate;
  try
    ModList.Items.Clear;
    for g := 0 to High(XrData) do
    begin
      if XrData[g].Phrase <> '' then
      begin
        ModList.Items.Add('▸ ' + XrData[g].Phrase + '  (' + IntToStr(Length(XrData[g].Refs)) + ')');
        SetLength(XrRowG, Length(XrRowG) + 1); SetLength(XrRowR, Length(XrRowR) + 1);
        XrRowG[High(XrRowG)] := g; XrRowR[High(XrRowR)] := -1;
      end;
      for r := 0 to High(XrData[g].Refs) do
      begin
        Lbl := XrLabel(AidBib, XrData[g].Refs[r], B, V2);
        if B = 0 then Continue;                                            { the open Bible has no such verse: left out }
        T := XrVerses(AidBib, B, XrData[g].Refs[r].Chapter, XrData[g].Refs[r].V1, V2, 1, False);
        if Length(T) > 70 then T := Copy(T, 1, 70) + '…';
        ModList.Items.Add('    ' + Lbl + '   ' + T);
        SetLength(XrRowG, Length(XrRowG) + 1); SetLength(XrRowR, Length(XrRowR) + 1);
        XrRowG[High(XrRowG)] := g; XrRowR[High(XrRowR)] := r;
      end;
    end;
  finally
    ModList.Items.EndUpdate;
  end;
end;

procedure TDlg.XrPick(Sender: TObject);
var
  i, B, V2: Integer;
  Txt, Lbl: String;
  R: TXRef;
begin
  Txt := '';
  for i := 0 to ModList.Items.Count - 1 do
    if ModList.Selected[i] and (i <= High(XrRowR)) then
    begin
      if XrRowR[i] < 0 then Continue;
      R := XrData[XrRowG[i]].Refs[XrRowR[i]];
      Lbl := XrLabel(AidBib, R, B, V2);
      if B = 0 then Continue;
      if Txt <> '' then Txt := Txt + LineEnding + LineEnding;
      Txt := Txt + Lbl + LineEnding + XrVerses(AidBib, B, R.Chapter, R.V1, V2, 12);
    end;
  if Txt = '' then Txt := 'Select one or more places (Ctrl+click, Shift+click) to read them here.';
  NoteMemo.Text := Txt;
end;

procedure TDlg.XrAllClick(Sender: TObject);
var i: Integer;
begin
  ModList.Items.BeginUpdate;
  try
    for i := 0 to ModList.Items.Count - 1 do ModList.Selected[i] := (i <= High(XrRowR)) and (XrRowR[i] >= 0);
  finally
    ModList.Items.EndUpdate;
  end;
  XrPick(nil);
end;

procedure TDlg.XrGoClick(Sender: TObject);
var i, B, V2: Integer; R: TXRef;
begin
  for i := 0 to ModList.Items.Count - 1 do
    if ModList.Selected[i] and (i <= High(XrRowR)) and (XrRowR[i] >= 0) then
    begin
      R := XrData[XrRowG[i]].Refs[XrRowR[i]];
      XrLabel(AidBib, R, B, V2);
      if B = 0 then Continue;
      ModalResult := mrOK;
      if Assigned(AidGo) then AidGo(B, R.Chapter, R.V1, False);
      Exit;
    end;
end;

procedure TDlg.XrTagClick(Sender: TObject);
var
  i, B, V2, V, N: Integer;
  R: TXRef;
  T, Old, Tags: String;
begin
  N := 0;
  for i := 0 to ModList.Items.Count - 1 do
    if ModList.Selected[i] and (i <= High(XrRowR)) and (XrRowR[i] >= 0) then Inc(N);
  if N = 0 then begin InfoDialog(Self, Th, 'Tags', 'Select the places to tag first (Ctrl+click or Shift+click for several, or All).'); Exit; end;
  T := '';
  if not TagsDialog(Self, Th, 'Tag ' + IntToStr(N) + ' selected places (added to the tags they have)', T) then Exit;
  Tags := Trim(T);
  if Tags = '' then Exit;
  N := 0;
  for i := 0 to ModList.Items.Count - 1 do
    if ModList.Selected[i] and (i <= High(XrRowR)) and (XrRowR[i] >= 0) then
    begin
      R := XrData[XrRowG[i]].Refs[XrRowR[i]];
      XrLabel(AidBib, R, B, V2);
      if B = 0 then Continue;
      for V := R.V1 to Min(V2, R.V1 + 11) do
      begin
        Old := AidTags(R.Osis, R.Chapter, V);
        if Old <> '' then AidSetTags(R.Osis, R.Chapter, V, Old + ', ' + Tags) else AidSetTags(R.Osis, R.Chapter, V, Tags);
        Inc(N);
      end;
    end;
  InfoDialog(Self, Th, 'Tags', 'Tagged ' + IntToStr(N) + ' verses with "' + Tags + '". View, Bookmarks and notes... lists them, and Handout... makes a document of them.');
end;

procedure TDlg.XrCopyClick(Sender: TObject);
var
  i, B, V2: Integer;
  Txt, Lbl: String;
  R: TXRef;
begin
  Txt := '';
  for i := 0 to ModList.Items.Count - 1 do
    if ModList.Selected[i] and (i <= High(XrRowR)) and (XrRowR[i] >= 0) then
    begin
      R := XrData[XrRowG[i]].Refs[XrRowR[i]];
      Lbl := XrLabel(AidBib, R, B, V2);
      if B = 0 then Continue;
      if Txt <> '' then Txt := Txt + LineEnding;
      Txt := Txt + Lbl + ' ' + XrVerses(AidBib, B, R.Chapter, R.V1, V2, 12);
    end;
  if Txt = '' then begin InfoDialog(Self, Th, 'Copy', 'Select the places to copy first (or All).'); Exit; end;
  Clipboard.AsText := Txt;
end;

procedure TDlg.XrFindClick(Sender: TObject);
var i, g: Integer;
begin
  g := -1;
  i := ModList.ItemIndex;
  if (i >= 0) and (i <= High(XrRowG)) then g := XrRowG[i];
  if (g < 0) or (XrData[g].Phrase = '') then begin InfoDialog(Self, Th, 'Search', 'Select a group of places (or one place in it): its words are searched for.'); Exit; end;
  ModalResult := mrOK;
  if Assigned(FindEv) then FindEv(XrData[g].Phrase);
end;

procedure XrefDialog(Owner: TForm; const Th: TTheme; Bib: AbsBibPtr; const Title, Source: String; const Groups: TXGroups; OnGo: TRefOpenEvent; OnFind: TStrongFindEvent);
var
  D: TDlg;
begin
  if Bib = nil then Exit;
  D := NewDlg(Owner, Th, 'Cross references', 780, 560);
  try
    D.AidBib := Bib;
    D.AidGo := OnGo;
    D.FindEv := OnFind;
    D.XrData := Groups;
    MakeLabel(D, 'Cross references: ' + Title, 20, 16, 13, True, Th.Text);
    MakeLabel(D, IntToStr(XrefCount(Groups)) + ' places, in groups under the words of the verse they are about.  Source: ' + Source, 20, 40, 10, False, Th.Muted);
    D.ModList := TListBox.Create(D);
    D.ModList.Parent := D;
    D.ModList.SetBounds(S_(20), S_(68), S_(420), S_(380));
    D.ModList.Color := Th.Panel;
    D.ModList.Font.Color := Th.Text;
    D.ModList.BorderStyle := bsNone;
    D.ModList.MultiSelect := True;
    D.ModList.ExtendedSelect := True;
    D.ModList.OnSelectionChange := nil;
    D.ModList.OnClick := @D.XrPick;
    D.ModList.OnDblClick := @D.XrGoClick;
    D.NoteMemo := TMemo.Create(D);
    D.NoteMemo.Parent := D;
    D.NoteMemo.SetBounds(S_(452), S_(68), S_(308), S_(380));
    D.NoteMemo.ReadOnly := True;
    D.NoteMemo.WordWrap := True;
    D.NoteMemo.ScrollBars := ssVertical;
    D.NoteMemo.BorderStyle := bsNone;
    D.NoteMemo.Color := Th.Panel;
    D.NoteMemo.Font.Color := Th.Text;
    D.NoteMemo.Font.Size := 11;
    MakeBtn(D, 'Go to', 20, 504, 90, True, @D.XrGoClick, 0);
    MakeBtn(D, 'All', 120, 504, 60, False, @D.XrAllClick, 0).Hint := 'Select every place';
    MakeBtn(D, 'Tag…', 190, 504, 80, False, @D.XrTagClick, 0).Hint := 'Add a tag to the selected places, to find them again or to make a handout of them';
    MakeBtn(D, 'Copy', 280, 504, 80, False, @D.XrCopyClick, 0).Hint := 'Copy the selected places with their words';
    MakeBtn(D, 'Search these words', 370, 504, 170, False, @D.XrFindClick, 0).Hint := 'Search the Bible for the words of the selected group';
    MakeBtn(D, 'Close', 656, 504, 104, False, nil, mrCancel);
    D.XrFill;
    D.XrPick(nil);
    D.ShowModal;
  finally
    D.Free;
  end;
end;

procedure WordStudyDialog(Owner: TForm; const Th: TTheme; const Title, Body, Num: String; OnFind: TStrongFindEvent);
var
  D: TDlg;
  M: TMemo;
begin
  D := NewDlg(Owner, Th, 'Word study', 700, 560);
  try
    D.FindEv := OnFind;
    MakeLabel(D, Title, 20, 16, 13, True, Th.Accent);
    M := TMemo.Create(D);
    M.Parent := D;
    M.SetBounds(S_(20), S_(52), S_(660), S_(436));
    M.ReadOnly := True;
    M.WordWrap := True;
    M.ScrollBars := ssVertical;
    M.BorderStyle := bsNone;
    M.Color := Th.Panel;
    M.Font.Color := Th.Text;
    M.Font.Size := 11;
    M.Text := Body;
    MakeBtn(D, 'Find the verses', 20, 504, 160, True, @D.FindNumClick, 0).Hint := Num;
    MakeBtn(D, 'Close', 576, 504, 104, False, nil, mrCancel);
    D.ShowModal;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- one verse in every version }

procedure TDlg.CmpCopy(Sender: TObject);
begin
  Clipboard.AsText := CmpText;
end;

procedure CompareDialog(Owner: TForm; const Th: TTheme; const Title: String; const Names, Texts: array of String);
var
  D: TDlg;
  M: TMemo;
  i: Integer;
begin
  D := NewDlg(Owner, Th, 'Compare versions', 780, 560);
  try
    MakeLabel(D, Title, 20, 16, 13, True, Th.Text);
    MakeLabel(D, IntToStr(Length(Names)) + ' versions', 20, 42, 10, False, Th.Muted);
    M := TMemo.Create(D);
    M.Parent := D;
    M.SetBounds(S_(20), S_(68), S_(740), S_(420));
    M.ReadOnly := True;
    M.WordWrap := True;
    M.ScrollBars := ssVertical;
    M.BorderStyle := bsNone;
    M.Color := Th.Panel;
    M.Font.Color := Th.Text;
    M.Font.Size := 11;
    D.CmpText := Title + LineEnding + LineEnding;
    for i := 0 to High(Names) do
      begin
      M.Lines.Add(Names[i]);
      M.Lines.Add(Texts[i]);
      M.Lines.Add('');
      D.CmpText := D.CmpText + Names[i] + ': ' + Texts[i] + LineEnding;
      end;
    MakeBtn(D, 'Copy all', 20, 504, 110, True, @D.CmpCopy, 0);
    MakeBtn(D, 'Close', 656, 504, 104, False, nil, mrCancel);
    D.ShowModal;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- verse of the day }

procedure TDlg.VtRead(Sender: TObject);
begin
  ModalResult := mrOK;
  if Assigned(VtGo) then VtGo(VtB, VtC, VtV, False);
end;

procedure VotdDialog(Owner: TForm; const Th: TTheme; const Heading, Text, Version: String; B, C, V: Integer; OnGo: TRefOpenEvent);
var
  D: TDlg;
  L: TLabel;
begin
  D := NewDlg(Owner, Th, 'Verse of the day', 620, 340);
  try
    D.VtB := B; D.VtC := C; D.VtV := V; D.VtGo := OnGo;
    D.CmpText := Heading + ' (' + Version + ')' + LineEnding + Text;
    MakeLabel(D, FormatDateTime('dddd, d mmmm yyyy', Date), 24, 16, 10, False, Th.Muted);
    MakeLabel(D, Heading, 24, 42, 15, True, Th.Accent);
    L := MakeLabel(D, Text, 24, 84, 13, False, Th.Text);
    L.AutoSize := False;
    L.WordWrap := True;
    L.SetBounds(S_(24), S_(84), S_(572), S_(160));
    MakeLabel(D, Version, 24, 252, 10, False, Th.Muted);
    MakeBtn(D, 'Read in context', 24, 286, 150, True, @D.VtRead, 0);
    MakeBtn(D, 'Copy', 184, 286, 90, False, @D.CmpCopy, 0);
    MakeBtn(D, 'Close', 492, 286, 104, False, nil, mrCancel);
    D.ShowModal;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- reading plans }

function TDlg.PlNextDay: Integer;
begin
  for Result := 1 to Length(PlDays) do
    if not DayRead(Result) then Exit;
  Result := 0;
end;

procedure TDlg.PlShow;
var HasPlan: Boolean; i: Integer;
begin
  PlPlan := PlanActive;
  HasPlan := PlPlan >= 0;
  PlDesc.Visible := not HasPlan;
  for i := 0 to High(PlBtns) do PlBtns[i].Visible := (i = 0) <> HasPlan;      { button 0 starts a plan, the others work on the plan in use }
  PlNext.Visible := HasPlan;
  PlChaps.Visible := HasPlan;
  if HasPlan then
    begin
    BuildPlan(PlPlan, PlBib, PlDays);
    PlFill;
    end
  else
    begin
    SetLength(PlDays, 0);
    PlHead.Caption := 'Pick a plan. Your place is kept; you can read at your own pace.';
    PlList.Items.BeginUpdate;
    try
      PlList.Items.Clear;
      for i := 0 to PlanCount - 1 do PlList.Items.Add(PlanName(i));
    finally
      PlList.Items.EndUpdate;
    end;
    PlList.ItemIndex := 0;
    PlPickPlan(nil);
    end;
end;

procedure TDlg.PlFill;
var
  i, Today, Nxt, Behind, Keep: Integer;
  Mark: String;
begin
  Today := TodayNumber - PlanStartDay + 1;
  if Today < 1 then Today := 1;
  if Today > Length(PlDays) then Today := Length(PlDays);
  Nxt := PlNextDay;
  PlHead.Caption := PlanName(PlPlan) + ':  ' + IntToStr(DaysRead) + ' of ' + IntToStr(Length(PlDays)) + ' days read (' + IntToStr(DaysRead * 100 div Length(PlDays)) + '%)';
  if Nxt = 0 then PlNext.Caption := 'You have finished this plan.'
  else
    begin
    Behind := Today - Nxt;
    if Behind > 0 then PlNext.Caption := 'Next to read: day ' + IntToStr(Nxt) + '  (' + IntToStr(Behind) + ' day(s) behind; the plan is at day ' + IntToStr(Today) + ')'
    else if Behind < 0 then PlNext.Caption := 'Next to read: day ' + IntToStr(Nxt) + '  (ahead of the plan)'
    else PlNext.Caption := 'Today: day ' + IntToStr(Nxt);
    PlBtns[3].Visible := Behind > 0;
    end;
  if Nxt = 0 then PlBtns[3].Visible := False;
  Keep := PlList.ItemIndex;
  PlList.Items.BeginUpdate;
  try
    PlList.Items.Clear;
    for i := 1 to Length(PlDays) do
      begin
      if DayRead(i) then Mark := '☑ ' else Mark := '☐ ';
      PlList.Items.Add(Mark + 'Day ' + IntToStr(i) + '   ' + DayLabel(PlBib, PlDays[i - 1]));
      end;
  finally
    PlList.Items.EndUpdate;
  end;
  if Keep < 0 then Keep := Nxt - 1;
  if Keep < 0 then Keep := 0;
  if Keep < PlList.Items.Count then PlList.ItemIndex := Keep;
  PlDayPick(nil);
end;

procedure TDlg.PlPickPlan(Sender: TObject);
begin
  if PlPlan >= 0 then Exit;
  if (PlList.ItemIndex >= 0) and (PlList.ItemIndex < PlanCount) then PlDesc.Caption := PlanText(PlList.ItemIndex);
end;

procedure TDlg.PlStartClick(Sender: TObject);
begin
  if PlList.ItemIndex < 0 then Exit;
  PlanStart(PlList.ItemIndex);
  PlList.ItemIndex := -1;
  PlShow;
end;

procedure TDlg.PlDayPick(Sender: TObject);
var i, D: Integer;
begin
  PlChaps.Items.Clear;
  D := PlList.ItemIndex;
  if (PlPlan < 0) or (D < 0) or (D > High(PlDays)) then Exit;
  for i := 0 to High(PlDays[D]) do
    if PlDays[D][i].V1 > 0 then PlChaps.Items.Add(PlBib^.GetBookName(PlDays[D][i].B) + ' ' + IntToStr(PlDays[D][i].C) + ':' + IntToStr(PlDays[D][i].V1) + '-' + IntToStr(PlDays[D][i].V2))
    else PlChaps.Items.Add(PlBib^.GetBookName(PlDays[D][i].B) + ' ' + IntToStr(PlDays[D][i].C));
  if PlChaps.Items.Count > 0 then PlChaps.ItemIndex := 0;
end;

procedure TDlg.PlGoClick(Sender: TObject);
var D, K: Integer;
begin
  D := PlList.ItemIndex;
  K := PlChaps.ItemIndex;
  if (PlPlan < 0) or (D < 0) or (D > High(PlDays)) then Exit;
  if (K < 0) or (K > High(PlDays[D])) then Exit;
  ModalResult := mrOK;
  if Assigned(PlGo) then PlGo(PlDays[D][K].B, PlDays[D][K].C, Max(1, PlDays[D][K].V1), False);
end;

procedure TDlg.PlToggle(Sender: TObject);
var D: Integer;
begin
  D := PlList.ItemIndex;
  if (PlPlan < 0) or (D < 0) or (D > High(PlDays)) then Exit;
  SetDayRead(D + 1, not DayRead(D + 1));
  PlFill;
end;

procedure TDlg.PlReadNext(Sender: TObject);
var N: Integer;
begin
  N := PlNextDay;
  if N = 0 then Exit;
  SetDayRead(N, True);
  PlList.ItemIndex := -1;
  PlFill;
end;

procedure TDlg.PlCatchUp(Sender: TObject);
var N: Integer;
begin
  N := PlNextDay;
  if N = 0 then Exit;
  PlanSetStartDay(TodayNumber - (N - 1));
  PlFill;
end;

procedure TDlg.PlStopClick(Sender: TObject);
begin
  if not ConfirmDialog(Self, Th, 'Stop the plan', 'Stop this plan? Your progress in it is forgotten.', 'Stop the plan', 'Keep it') then Exit;
  PlanStop;
  PlShow;
end;

procedure PlansDialog(Owner: TForm; const Th: TTheme; Bib: AbsBibPtr; OnGo: TRefOpenEvent);
var
  D: TDlg;
  B: TBCButton;
begin
  if Bib = nil then Exit;
  D := NewDlg(Owner, Th, 'Reading plans', 780, 560);
  try
    D.PlBib := Bib;
    D.PlGo := OnGo;
    D.PlHead := MakeLabel(D, '', 20, 16, 13, True, Th.Text);
    D.PlNext := MakeLabel(D, '', 20, 44, 11, False, Th.Accent);
    D.PlDesc := MakeLabel(D, '', 312, 76, 11, False, Th.Muted);
    D.PlDesc.AutoSize := False;
    D.PlDesc.WordWrap := True;
    D.PlDesc.SetBounds(S_(312), S_(76), S_(448), S_(200));
    D.PlList := TListBox.Create(D);
    D.PlList.Parent := D;
    D.PlList.SetBounds(S_(20), S_(76), S_(440), S_(372));
    D.PlList.Color := Th.Panel;
    D.PlList.Font.Color := Th.Text;
    D.PlList.BorderStyle := bsNone;
    D.PlList.OnClick := @D.PlDayPick;
    D.PlList.OnSelectionChange := nil;
    D.PlList.OnDblClick := @D.PlToggle;
    D.PlChaps := TListBox.Create(D);
    D.PlChaps.Parent := D;
    D.PlChaps.SetBounds(S_(472), S_(76), S_(288), S_(372));
    D.PlChaps.Color := Th.Panel;
    D.PlChaps.Font.Color := Th.Text;
    D.PlChaps.BorderStyle := bsNone;
    D.PlChaps.OnDblClick := @D.PlGoClick;
    SetLength(D.PlBtns, 6);
    D.PlBtns[0] := MakeBtn(D, 'Start this plan', 20, 504, 150, True, @D.PlStartClick, 0);
    D.PlBtns[1] := MakeBtn(D, 'Read this chapter', 472, 456, 150, True, @D.PlGoClick, 0);
    D.PlBtns[2] := MakeBtn(D, 'Day read', 20, 504, 110, True, @D.PlReadNext, 0);
    D.PlBtns[3] := MakeBtn(D, 'Start today from here', 140, 504, 190, False, @D.PlCatchUp, 0);
    D.PlBtns[4] := MakeBtn(D, 'Tick / untick the day', 340, 504, 170, False, @D.PlToggle, 0);
    D.PlBtns[5] := MakeBtn(D, 'Stop this plan…', 520, 504, 130, False, @D.PlStopClick, 0);
    MakeBtn(D, 'Close', 656, 504, 104, False, nil, mrCancel);
    D.PlShow;
    D.ShowModal;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- module details and removal }

function SizeText(B: Int64): String;
begin
  if B >= 1000000 then Result := FormatFloat('0.0', B / 1000000) + ' MB'
  else if B >= 1000 then Result := IntToStr(B div 1000) + ' KB'
  else Result := IntToStr(B) + ' bytes';
end;

function ModuleInfoText(const Spec: String; Kind: Integer): String;
var
  B: AbsBibPtr;
  D: AbsDictPtr;
  Name, Desc, Lang, Ver, Copy, About: String;
  Ok: Boolean;
  Kinds: array[0..2] of String = ('Bible', 'Commentary', 'Dictionary');
begin
  Name := ''; Desc := ''; Lang := ''; Ver := ''; Copy := ''; About := '';
  Ok := False;
  if Kind = 2 then
    begin
    D := NewDictObj(Spec);
    try
      if D^.OpenBible = bibOk then
        begin
        Ok := True;
        Name := D^.GetName; Desc := D^.GetDescription; Lang := D^.GetLang; Ver := D^.GetVersion;
        Copy := D^.GetCopyright; About := D^.GetAbout;
        Desc := Desc + '';
        D^.CloseBible;
        end;
    finally
      FreeDictObj(D);
    end;
    end
  else
    begin
    B := NewBibObj(Spec);
    try
      if B^.OpenBible = bibOk then
        begin
        Ok := True;
        Name := B^.GetName; Desc := B^.GetDescription; Lang := B^.GetLang; Ver := B^.GetVersion;
        Copy := B^.GetCopyright; About := B^.GetAbout;
        B^.CloseBible;
        end;
    finally
      FreeBibObj(B);
    end;
    end;
  Result := '';
  if not Ok then Result := 'This module could not be read.' + LineEnding + LineEnding
  else if Desc <> '' then Result := Desc + LineEnding + LineEnding;
  Result := Result + 'Kind: ' + Kinds[Kind] + LineEnding;
  if Name <> '' then Result := Result + 'Name: ' + Name + LineEnding;
  if Lang <> '' then Result := Result + 'Language: ' + Lang + LineEnding;
  if Ver <> '' then Result := Result + 'Version: ' + Ver + LineEnding;
  Result := Result + 'Size on disk: ' + SizeText(ModuleSize(Spec)) + LineEnding;
  if Copy <> '' then Result := Result + 'Copyright: ' + Copy + LineEnding;
  Result := Result + 'Location: ' + ModuleWhere(Spec);
  About := PlainAbout(About);
  if About <> '' then Result := Result + LineEnding + LineEnding + 'About and terms of use' + LineEnding + About;
end;

procedure TDlg.MoFill(const Select: String);
var
  i, Sel: Integer;
  Cap: String;
begin
  Sel := 0;
  ModList.Items.BeginUpdate;
  try
    ModList.Items.Clear;
    for i := 0 to High(ModEntries) do
      begin
      Cap := ModEntries[i].Disp;
      if ModKinds[i] = 2 then Cap := Cap + ' (dictionary)';
      ModList.Items.Add(Cap);
      if ModEntries[i].Spec = Select then Sel := i;
      end;
  finally
    ModList.Items.EndUpdate;
  end;
  if Length(ModEntries) > 0 then ModList.ItemIndex := Sel;
  MoPick(nil);
end;

procedure TDlg.MoPick(Sender: TObject);
var
  i: Integer;
begin
  i := ModList.ItemIndex;
  RemoveBtn.Enabled := i >= 0;
  if (i < 0) or (i > High(ModEntries)) then begin ModMemo.Clear; Exit; end;
  Screen.Cursor := crHourGlass;
  try
    ModMemo.Text := ModuleInfoText(ModEntries[i].Spec, ModKinds[i]);
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TDlg.MoRemove(Sender: TObject);
var
  i, k: Integer;
  Spec, Err: String;
begin
  i := ModList.ItemIndex;
  if (i < 0) or (i > High(ModEntries)) then Exit;
  Spec := ModEntries[i].Spec;
  for k := 0 to High(ModOpen) do
    if ModOpen[k] = Spec then
      begin
      InfoDialog(Self, Th, 'Remove module', 'This module is open in a tab. Close the tabs that show it first.');
      Exit;
      end;
  if not ConfirmDialog(Self, Th, 'Remove module', 'Delete ' + ModEntries[i].Disp + ' from this computer?' + LineEnding + LineEnding +
     ModuleWhere(Spec) + LineEnding + LineEnding + 'This cannot be undone (you can download it again if it came from a repository).',
     'Remove', 'Keep') then Exit;
  if RemoveModule(Spec, ModPaths, Err) then
    begin
    for k := i to High(ModEntries) - 1 do begin ModEntries[k] := ModEntries[k + 1]; ModKinds[k] := ModKinds[k + 1]; end;
    SetLength(ModEntries, Length(ModEntries) - 1);
    SetLength(ModKinds, Length(ModKinds) - 1);
    MoFill('');
    ModCount.Caption := IntToStr(Length(ModEntries)) + ' modules';
    end
  else InfoDialog(Self, Th, 'Remove module', Err);
end;

procedure ModulesDialog(Owner: TForm; const Th: TTheme; const Paths, OpenSpecs: TStringArray; const CurrentSpec: String);
var
  D: TDlg;
  i, N: Integer;
  Dicts: TModEntries;
begin
  D := NewDlg(Owner, Th, 'Modules', 820, 580);
  try
    D.ModOpen := OpenSpecs;
    D.ModPaths := Paths;
    SetLength(D.ModEntries, 0);
    SetLength(Dicts, 0);
    Screen.Cursor := crHourGlass;
    try
      for i := 0 to High(Paths) do begin ScanDir(Paths[i], D.ModEntries); ScanDictDir(Paths[i], Dicts); end;
    finally
      Screen.Cursor := crDefault;
    end;
    N := Length(D.ModEntries);
    SetLength(D.ModKinds, N);
    for i := 0 to N - 1 do
      if Copy(D.ModEntries[i].Disp, Length(D.ModEntries[i].Disp) - 12, 13) = '(commentary)' then D.ModKinds[i] := 1 else D.ModKinds[i] := 0;
    for i := 0 to High(Dicts) do
      begin
      AddModEntry(D.ModEntries, Dicts[i].Disp, Dicts[i].Spec);
      SetLength(D.ModKinds, Length(D.ModEntries));
      D.ModKinds[High(D.ModKinds)] := 2;
      end;
    MakeLabel(D, 'Installed modules', 20, 16, 13, True, Th.Text);
    MakeLabel(D, 'Bibles, commentaries and dictionaries found in the module folders. Details are on the right.', 20, 40, 10, False, Th.Muted);
    D.ModList := TListBox.Create(D);
    D.ModList.Parent := D;
    D.ModList.SetBounds(S_(20), S_(68), S_(300), S_(400));
    D.ModList.Color := Th.Panel;
    D.ModList.Font.Color := Th.Text;
    D.ModList.BorderStyle := bsNone;
    D.ModList.OnClick := @D.MoPick;
    D.ModMemo := TMemo.Create(D);
    D.ModMemo.Parent := D;
    D.ModMemo.SetBounds(S_(332), S_(68), S_(468), S_(400));
    D.ModMemo.ReadOnly := True;
    D.ModMemo.WordWrap := True;
    D.ModMemo.ScrollBars := ssVertical;
    D.ModMemo.BorderStyle := bsNone;
    D.ModMemo.Color := Th.Panel;
    D.ModMemo.Font.Color := Th.Text;
    D.ModMemo.Font.Size := 11;
    D.RemoveBtn := MakeBtn(D, 'Remove…', 20, 528, 130, False, @D.MoRemove, 0);
    MakeBtn(D, 'Close', 696, 528, 104, False, nil, mrCancel);
    D.ModCount := MakeLabel(D, IntToStr(Length(D.ModEntries)) + ' modules', 20, 482, 10, False, Th.Muted);
    D.MoFill(CurrentSpec);
    D.ShowModal;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- the cross reference pop-up }

procedure TDlg.RefHere(Sender: TObject);
var I: Integer;
begin
  I := (Sender as TControl).Tag;
  Close;
  if Assigned(RefOpen) then RefOpen(RefB[I], RefC[I], RefV[I], False);
end;

procedure TDlg.RefNew(Sender: TObject);
var I: Integer;
begin
  I := (Sender as TControl).Tag;
  Close;
  if Assigned(RefOpen) then RefOpen(RefB[I], RefC[I], RefV[I], True);
end;

{ the reference's own name: a click goes there, Ctrl+click or the middle button opens a new tab }
procedure TDlg.RefClick(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button = mbMiddle) or ((Button = mbLeft) and (ssCtrl in Shift)) then RefNew(Sender)
  else if Button = mbLeft then RefHere(Sender);
end;

{ the height of Text word wrapped to Width pixels in Font }
function WrapHeight(C: TCanvas; Font: TFont; const Text: String; Width: Integer): Integer;
var
  Lines, P: Integer;
  Line, Word, Rest: String;
begin
  C.Font.Assign(Font);
  Lines := 0;
  Rest := StringReplace(Text, LineEnding, ' ' + LineEnding + ' ', [rfReplaceAll]);
  Line := '';
  while Rest <> '' do
    begin
    P := Pos(' ', Rest);
    if P = 0 then begin Word := Rest; Rest := ''; end
    else begin Word := Copy(Rest, 1, P - 1); Rest := Copy(Rest, P + 1, Length(Rest)); end;
    if Word = LineEnding then begin Inc(Lines); Line := ''; Continue; end;
    if Word = '' then Continue;
    if (Line <> '') and (C.TextWidth(Line + ' ' + Word) > Width) then begin Inc(Lines); Line := Word; end
    else if Line = '' then Line := Word
    else Line := Line + ' ' + Word;
    end;
  if Line <> '' then Inc(Lines);
  Result := Max(1, Lines) * (C.TextHeight('Ag') + S_(2));
end;

procedure RefsPopup(Owner: TForm; const Th: TTheme; const Title: String; const Links: array of TRefLink; Pt: TPoint;
  OnOpen: TRefOpenEvent);
var
  F: TDlg;
  Inner: TPanel;
  Box: TScrollBox;
  B: TBCButton;
  T, L, N, Bd: TLabel;
  W, H, Y, i: Integer;
begin
  if CurPopup <> nil then CurPopup.Close;
  W := S_(460);
  H := S_(340);
  F := TDlg.CreateNew(Owner);
  CurPopup := F;
  F.Th := Th;
  F.RefOpen := OnOpen;
  SetLength(F.RefB, Length(Links)); SetLength(F.RefC, Length(Links)); SetLength(F.RefV, Length(Links));
  F.Scaled := False;
  F.BorderStyle := bsNone;
  F.FormStyle := fsStayOnTop;
  F.Position := poDesigned;
  F.Color := Th.Line;
  F.Width := W;
  F.Height := H;
  F.Left := Max(0, Min(Pt.X + S_(12), Screen.Width - W - S_(8)));
  F.Top := Max(0, Min(Pt.Y + S_(12), Screen.Height - H - S_(8)));
  F.KeyPreview := True;
  F.OnKeyDown := @F.PopupKey;
  F.OnActivate := @F.PopupActivate;
  F.OnDeactivate := @F.PopupDeactivate;
  F.OnClose := @F.PopupClose;
  Inner := TPanel.Create(F);
  Inner.Parent := F;
  Inner.BevelOuter := bvNone;
  Inner.SetBounds(1, 1, W - 2, H - 2);
  Inner.Color := Th.Bg;
  T := TLabel.Create(F);
  T.Parent := Inner;
  T.Caption := Title;
  T.Left := S_(18);
  T.Top := S_(14);
  T.Font.Name := Th.SansName;
  T.Font.Size := 14;
  T.Font.Style := [fsBold];
  T.Font.Color := Th.Accent;
  Box := TScrollBox.Create(F);
  Box.Parent := Inner;
  Box.SetBounds(S_(10), S_(48), W - S_(22), H - S_(48) - S_(60));
  Box.BorderStyle := bsNone;
  Box.Color := Th.Bg;
  Box.VertScrollBar.Smooth := True;
  Box.HorzScrollBar.Visible := False;
  Y := S_(4);
  for i := 0 to High(Links) do
    begin
    F.RefB[i] := Links[i].B; F.RefC[i] := Links[i].C; F.RefV[i] := Links[i].V;
    L := TLabel.Create(F);
    L.Parent := Box;
    L.Caption := Links[i].Caption;
    L.Left := S_(8);
    L.Top := Y;
    L.Font.Name := Th.SansName;
    L.Font.Size := 12;
    L.Font.Style := [fsBold];
    if Links[i].B > 0 then
      begin
      L.Font.Color := Th.Accent;
      L.Cursor := crHandPoint;
      L.Tag := i;
      L.OnMouseUp := @F.RefClick;
      L.Hint := 'Click to go there, Ctrl+click for a new tab';
      L.ShowHint := True;
      N := TLabel.Create(F);
      N.Parent := Box;
      N.Caption := 'new tab ↗';
      N.Font.Name := Th.SansName;
      N.Font.Size := 10;
      N.Font.Color := Th.Muted;
      N.Cursor := crHandPoint;
      N.Tag := i;
      N.OnClick := @F.RefNew;
      N.Left := Box.ClientWidth - S_(24) - N.Width;
      N.Top := Y + S_(2);
      end
    else L.Font.Color := Th.Text;
    Y := Y + L.Height + S_(2);
    if Links[i].Body <> '' then
      begin
      Bd := TLabel.Create(F);
      Bd.Parent := Box;
      Bd.AutoSize := False;
      Bd.WordWrap := True;
      Bd.Font.Name := Th.SansName;
      Bd.Font.Size := 12;
      Bd.Font.Color := Th.Text;
      Bd.Caption := Links[i].Body;
      Bd.SetBounds(S_(8), Y, Box.ClientWidth - S_(30), WrapHeight(F.Canvas, Bd.Font, Links[i].Body, Box.ClientWidth - S_(30)));
      Y := Y + Bd.Height;
      end;
    Y := Y + S_(14);
    end;
  B := TBCButton.Create(F);
  B.Parent := Inner;
  B.Caption := 'Close';
  B.SetBounds(W - S_(18) - S_(96) - 2, H - S_(52), S_(96), S_(34));
  StyleBtn(B, Th, False);
  B.OnClick := @F.CloseClick;
  F.Show;
end;

end.
