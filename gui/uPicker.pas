unit uPicker;
{$mode objfpc}{$H+}
{ the window of the helper: a reference, a module, a few options and the text as it will be inserted }

interface

uses
  Classes, SysUtils, Graphics, Forms, Controls, StdCtrls, ExtCtrls, CheckLst, Math, LCLType, BCButton,
  uTheme, mkbibhelp;

function PickVerse(const Mods: THelpMods; var P: TPick): Boolean;
function PickStrongs(var P: TStrongsPick): Boolean;
function PickFind(const Mods: THelpMods; var P: TFindPick): Boolean;

implementation

uses StrUtils, mkbibsearch, MKBibAbs, MKBibAny, MKBibMod;

type
  TPickForm = class(TForm)
  public
    Th: TTheme;
    Mods: THelpMods;
    EdRef: TEdit;
    CbMod: TComboBox;
    CbNum, CbLay, CbPos: TComboBox;
    LbStatus: TLabel;
    Memo, Terms: TMemo;
    BtOk, BtCancel, BtAbout: TBCButton;
    Timer: TTimer;
    ShownTerms: Integer;
    constructor CreatePicker(const AMods: THelpMods; const P: TPick);
    procedure RefChange(Sender: TObject);
    procedure Refresh(Sender: TObject);
    procedure ShowTerms(Mi: Integer);
    procedure KeyDownForm(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure AboutClick(Sender: TObject);
    procedure CloseAbout(Sender: TObject);
    procedure ShowForm(Sender: TObject);
    function Valid: Boolean;
  end;

const
  NumVals: array[0..2] of String = ('auto', 'yes', 'no');
  LayVals: array[0..1] of String = ('one', 'verse');
  PosVals: array[0..1] of String = ('after', 'before');

function IndexIn(const A: array of String; const V: String): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to High(A) do if A[i] = V then Result := i;
end;

function MkLabel(F: TForm; const Cap: String; X, Y: Integer; Muted: Boolean; const Th: TTheme): TLabel;
begin
  Result := TLabel.Create(F);
  Result.Parent := F;
  Result.Caption := Cap;
  Result.Left := S_(X);
  Result.Top := S_(Y);
  Result.Font.Name := Th.SansName;
  Result.Font.Size := 10;
  if Muted then Result.Font.Color := Th.Muted else Result.Font.Color := Th.Text;
end;

function MkCombo(F: TForm; X, Y, W: Integer; const Items: array of String): TComboBox;
var i: Integer;
begin
  Result := TComboBox.Create(F);
  Result.Parent := F;
  Result.Style := csDropDownList;
  Result.SetBounds(S_(X), S_(Y), S_(W), S_(28));
  for i := 0 to High(Items) do Result.Items.Add(Items[i]);
  Result.ItemIndex := 0;
end;

function MkBtn(F: TPickForm; const Cap: String; X, Y, W: Integer; Accent: Boolean; Click: TNotifyEvent): TBCButton;
begin
  Result := TBCButton.Create(F);
  Result.Parent := F;
  Result.Caption := Cap;
  Result.SetBounds(S_(X), S_(Y), S_(W), S_(34));
  StyleBtn(Result, F.Th, Accent);
  Result.OnClick := Click;
  Result.Anchors := [akRight, akBottom];
end;

constructor TPickForm.CreatePicker(const AMods: THelpMods; const P: TPick);
var i: Integer;
begin
  inherited CreateNew(nil);
  Mods := AMods;
  ShownTerms := -1;
  Sc := Max(1.0, Screen.PixelsPerInch / 96);
  if MkbibleSetting('gui.dark', '0') = '1' then Th := DarkTheme else Th := LightTheme;
  Scaled := False;
  if P.Edit then Caption := 'Change Bible Verse' else Caption := 'Insert Bible Verse';
  BorderStyle := bsSizeable;
  Position := poScreenCenter;
  ClientWidth := S_(660);
  ClientHeight := S_(560);
  Constraints.MinWidth := S_(520);
  Constraints.MinHeight := S_(460);
  Color := Th.Bg;
  Font.Name := Th.SansName;
  Font.Color := Th.Text;
  KeyPreview := True;
  OnKeyDown := @KeyDownForm;
  OnShow := @ShowForm;

  MkLabel(Self, 'Reference', 20, 16, True, Th);
  EdRef := TEdit.Create(Self);
  EdRef.Parent := Self;
  EdRef.SetBounds(S_(20), S_(36), S_(620), S_(32));
  EdRef.Anchors := [akLeft, akTop, akRight];
  EdRef.Font.Size := 12;
  EdRef.Text := P.RefText;
  EdRef.OnChange := @RefChange;
  LbStatus := MkLabel(Self, ' ', 20, 74, True, Th);
  LbStatus.AutoSize := False;
  LbStatus.SetBounds(S_(20), S_(74), S_(620), S_(22));
  LbStatus.Anchors := [akLeft, akTop, akRight];

  MkLabel(Self, 'Bible', 20, 104, True, Th);
  CbMod := TComboBox.Create(Self);
  CbMod.Parent := Self;
  CbMod.Style := csDropDownList;
  CbMod.SetBounds(S_(20), S_(124), S_(520), S_(30));
  CbMod.Anchors := [akLeft, akTop, akRight];
  for i := 0 to High(Mods) do CbMod.Items.Add(Mods[i].Disp);
  CbMod.ItemIndex := Max(0, FindModule(Mods, P.Module));
  CbMod.OnChange := @RefChange;
  BtAbout := MkBtn(Self, 'About', 550, 122, 90, False, @AboutClick);
  BtAbout.Anchors := [akRight, akTop];

  Terms := TMemo.Create(Self);
  Terms.Parent := Self;
  Terms.SetBounds(S_(20), S_(162), S_(620), S_(56));
  Terms.Anchors := [akLeft, akTop, akRight];
  Terms.ReadOnly := True;
  Terms.ScrollBars := ssAutoVertical;
  Terms.WordWrap := True;
  Terms.Color := Th.Panel;
  Terms.Font.Color := Th.Muted;
  Terms.Font.Size := 9;
  Terms.BorderStyle := bsNone;

  MkLabel(Self, 'Verse numbers', 20, 230, True, Th);
  CbNum := MkCombo(Self, 20, 250, 190, ['Automatic', 'Always', 'Never']);
  CbNum.ItemIndex := IndexIn(NumVals, P.Opts.Numbers);
  CbNum.OnChange := @RefChange;
  MkLabel(Self, 'Paragraphs', 230, 230, True, Th);
  CbLay := MkCombo(Self, 230, 250, 190, ['One paragraph', 'One per verse']);
  CbLay.ItemIndex := IndexIn(LayVals, P.Opts.Layout);
  CbLay.OnChange := @RefChange;
  MkLabel(Self, 'Reference', 440, 230, True, Th);
  CbPos := MkCombo(Self, 440, 250, 200, ['After the quote', 'Before the quote']);
  CbPos.ItemIndex := IndexIn(PosVals, P.Opts.RefPos);
  CbPos.OnChange := @RefChange;

  MkLabel(Self, 'Text', 20, 290, True, Th);
  Memo := TMemo.Create(Self);
  Memo.Parent := Self;
  Memo.SetBounds(S_(20), S_(310), S_(620), S_(182));
  Memo.Anchors := [akLeft, akTop, akRight, akBottom];
  Memo.ReadOnly := True;
  Memo.ScrollBars := ssAutoVertical;
  Memo.WordWrap := True;
  Memo.Color := Th.Panel;
  Memo.Font.Color := Th.Text;
  Memo.Font.Size := 11;
  Memo.BorderStyle := bsNone;

  if P.Edit then BtOk := MkBtn(Self, 'Change', 410, 506, 110, True, @OkClick)
  else BtOk := MkBtn(Self, 'Insert', 410, 506, 110, True, @OkClick);
  BtCancel := MkBtn(Self, 'Cancel', 530, 506, 110, False, @CancelClick);

  Timer := TTimer.Create(Self);
  Timer.Enabled := False;
  Timer.Interval := 250;
  Timer.OnTimer := @Refresh;
end;

procedure TPickForm.ShowForm(Sender: TObject);
begin
  Refresh(nil);
  EdRef.SetFocus;
  EdRef.SelectAll;
end;

procedure TPickForm.RefChange(Sender: TObject);
begin
  Timer.Enabled := False;
  Timer.Enabled := True;
end;

function TPickForm.Valid: Boolean;
begin
  Result := BtOk.Enabled;
end;

procedure TPickForm.ShowTerms(Mi: Integer);
var B: AbsBibPtr;
begin
  if Mi = ShownTerms then Exit;
  ShownTerms := Mi;
  Terms.Text := '';
  B := NewBibObj(Mods[Mi].Spec);
  try
    if B^.OpenBible = bibOk then
    begin
      Terms.Text := ModuleTerms(B);
      B^.CloseBible;
    end;
  finally
    FreeBibObj(B);
  end;
end;

procedure TPickForm.Refresh(Sender: TObject);
var Lbl, Txt, Err: String; Ok: Boolean; Mi: Integer;
begin
  Timer.Enabled := False;
  Mi := CbMod.ItemIndex;
  if Mi < 0 then Exit;
  Ok := Preview(Mods, Mods[Mi].Name, EdRef.Text, 60, Lbl, Txt, Err);
  if Ok then
  begin
    LbStatus.Font.Color := Th.Muted;
    LbStatus.Caption := Lbl + '  (' + Mods[Mi].Name + ')';
    Memo.Text := Txt;
  end
  else
  begin
    LbStatus.Font.Color := Th.Red;
    LbStatus.Caption := Err;
    Memo.Text := '';
  end;
  BtOk.Enabled := Ok;
  ShowTerms(Mi);
end;

procedure TPickForm.KeyDownForm(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then begin Key := 0; ModalResult := mrCancel; end
  else if (Key = VK_RETURN) and (ActiveControl = EdRef) then
  begin
    Key := 0;
    Refresh(nil);
    if Valid then ModalResult := mrOK;
  end;
end;

procedure TPickForm.OkClick(Sender: TObject);
begin
  Refresh(nil);
  if Valid then ModalResult := mrOK;
end;

procedure TPickForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TPickForm.CloseAbout(Sender: TObject);
begin
  TForm(TControl(Sender).Parent).ModalResult := mrOK;
end;

procedure TPickForm.AboutClick(Sender: TObject);
var
  B: AbsBibPtr;
  T: String;
  D: TForm;
  M: TMemo;
  Bt: TBCButton;
begin
  if CbMod.ItemIndex < 0 then Exit;
  B := NewBibObj(Mods[CbMod.ItemIndex].Spec);
  try
    if B^.OpenBible <> bibOk then Exit;
    T := Mods[CbMod.ItemIndex].Disp + LineEnding + LineEnding + Trim(B^.GetCopyright) + LineEnding + LineEnding + ModuleAboutText(B);
    B^.CloseBible;
  finally
    FreeBibObj(B);
  end;
  D := TForm.CreateNew(Self);
  try
    D.Caption := 'About this Bible';
    D.Scaled := False;
    D.Position := poOwnerFormCenter;
    D.ClientWidth := S_(560);
    D.ClientHeight := S_(420);
    D.Color := Th.Bg;
    M := TMemo.Create(D);
    M.Parent := D;
    M.SetBounds(S_(16), S_(16), S_(528), S_(340));
    M.Anchors := [akLeft, akTop, akRight, akBottom];
    M.ReadOnly := True;
    M.ScrollBars := ssAutoVertical;
    M.WordWrap := True;
    M.Color := Th.Panel;
    M.Font.Color := Th.Text;
    M.Text := T;
    Bt := TBCButton.Create(D);
    Bt.Parent := D;
    Bt.Caption := 'Close';
    Bt.SetBounds(S_(444), S_(370), S_(100), S_(34));
    Bt.Anchors := [akRight, akBottom];
    StyleBtn(Bt, Th, True);
    Bt.OnClick := @CloseAbout;
    D.ShowModal;
  finally
    D.Free;
  end;
end;

{ ---------------------------------------------------------------- Strong's }

type
  TStrongsForm = class(TForm)
  public
    Th: TTheme;
    EdNum: TEdit;
    ChPron, ChOrigin, ChUsage: TCheckBox;
    LbStatus: TLabel;
    Memo: TMemo;
    BtOk, BtCancel: TBCButton;
    Timer: TTimer;
    constructor CreateStrongs(const P: TStrongsPick);
    procedure Changed(Sender: TObject);
    procedure Refresh(Sender: TObject);
    procedure KeyDownForm(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure ShowForm(Sender: TObject);
    function Opts: TStrongsOpts;
  end;

function MkCheck(F: TForm; const Cap: String; X, Y, W: Integer; On: Boolean; const Th: TTheme): TCheckBox;
begin
  Result := TCheckBox.Create(F);
  Result.Parent := F;
  Result.Caption := Cap;
  Result.SetBounds(S_(X), S_(Y), S_(W), S_(24));
  Result.Checked := On;
  Result.Font.Name := Th.SansName;
  Result.Font.Size := 10;
  Result.Font.Color := Th.Text;
end;

constructor TStrongsForm.CreateStrongs(const P: TStrongsPick);
begin
  inherited CreateNew(nil);
  Sc := Max(1.0, Screen.PixelsPerInch / 96);
  if MkbibleSetting('gui.dark', '0') = '1' then Th := DarkTheme else Th := LightTheme;
  Scaled := False;
  if P.Edit then Caption := 'Change Strong''s Definition' else Caption := 'Insert Strong''s Definition';
  BorderStyle := bsSizeable;
  Position := poScreenCenter;
  ClientWidth := S_(640);
  ClientHeight := S_(420);
  Constraints.MinWidth := S_(500);
  Constraints.MinHeight := S_(360);
  Color := Th.Bg;
  Font.Name := Th.SansName;
  Font.Color := Th.Text;
  KeyPreview := True;
  OnKeyDown := @KeyDownForm;
  OnShow := @ShowForm;

  MkLabel(Self, 'Strong''s number (G26 for Greek, H1254 for Hebrew)', 20, 16, True, Th);
  EdNum := TEdit.Create(Self);
  EdNum.Parent := Self;
  EdNum.SetBounds(S_(20), S_(36), S_(600), S_(32));
  EdNum.Anchors := [akLeft, akTop, akRight];
  EdNum.Font.Size := 12;
  EdNum.Text := P.Number;
  EdNum.OnChange := @Changed;
  LbStatus := MkLabel(Self, ' ', 20, 74, True, Th);
  LbStatus.AutoSize := False;
  LbStatus.SetBounds(S_(20), S_(74), S_(600), S_(22));
  LbStatus.Anchors := [akLeft, akTop, akRight];

  ChPron := MkCheck(Self, 'Pronunciation', 20, 106, 160, P.Opts.Pron, Th);
  ChPron.OnChange := @Changed;
  ChOrigin := MkCheck(Self, 'Origin (from G25;)', 200, 106, 180, P.Opts.Origin, Th);
  ChOrigin.OnChange := @Changed;
  ChUsage := MkCheck(Self, 'KJV usage', 400, 106, 160, P.Opts.Usage, Th);
  ChUsage.OnChange := @Changed;

  MkLabel(Self, 'Text', 20, 140, True, Th);
  Memo := TMemo.Create(Self);
  Memo.Parent := Self;
  Memo.SetBounds(S_(20), S_(160), S_(600), S_(190));
  Memo.Anchors := [akLeft, akTop, akRight, akBottom];
  Memo.ReadOnly := True;
  Memo.ScrollBars := ssAutoVertical;
  Memo.WordWrap := True;
  Memo.Color := Th.Panel;
  Memo.Font.Color := Th.Text;
  Memo.Font.Size := 11;
  Memo.BorderStyle := bsNone;

  BtOk := TBCButton.Create(Self);
  BtOk.Parent := Self;
  if P.Edit then BtOk.Caption := 'Change' else BtOk.Caption := 'Insert';
  BtOk.SetBounds(S_(390), S_(366), S_(110), S_(34));
  StyleBtn(BtOk, Th, True);
  BtOk.OnClick := @OkClick;
  BtOk.Anchors := [akRight, akBottom];
  BtCancel := TBCButton.Create(Self);
  BtCancel.Parent := Self;
  BtCancel.Caption := 'Cancel';
  BtCancel.SetBounds(S_(510), S_(366), S_(110), S_(34));
  StyleBtn(BtCancel, Th, False);
  BtCancel.OnClick := @CancelClick;
  BtCancel.Anchors := [akRight, akBottom];

  Timer := TTimer.Create(Self);
  Timer.Enabled := False;
  Timer.Interval := 250;
  Timer.OnTimer := @Refresh;
end;

function TStrongsForm.Opts: TStrongsOpts;
begin
  Result.Pron := ChPron.Checked;
  Result.Origin := ChOrigin.Checked;
  Result.Usage := ChUsage.Checked;
end;

procedure TStrongsForm.ShowForm(Sender: TObject);
begin
  Refresh(nil);
  EdNum.SetFocus;
  EdNum.SelectAll;
end;

procedure TStrongsForm.Changed(Sender: TObject);
begin
  Timer.Enabled := False;
  Timer.Enabled := True;
end;

procedure TStrongsForm.Refresh(Sender: TObject);
var E: TStrongsEntry; Err: String; Ok: Boolean;
begin
  Timer.Enabled := False;
  if Trim(EdNum.Text) = '' then
  begin
    Ok := False;
    Err := 'Type a Strong''s number, for example G26 or H1254.';
  end
  else Ok := LookupStrongs(EdNum.Text, E, Err);
  if Ok then
  begin
    LbStatus.Font.Color := Th.Muted;
    LbStatus.Caption := E.Key + '  (' + E.Dict + ')';
    Memo.Text := StrongsPlain(E, Opts);
  end
  else
  begin
    LbStatus.Font.Color := Th.Red;
    LbStatus.Caption := Err;
    Memo.Text := '';
  end;
  BtOk.Enabled := Ok;
end;

procedure TStrongsForm.KeyDownForm(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then begin Key := 0; ModalResult := mrCancel; end
  else if (Key = VK_RETURN) and (ActiveControl = EdNum) then
  begin
    Key := 0;
    Refresh(nil);
    if BtOk.Enabled then ModalResult := mrOK;
  end;
end;

procedure TStrongsForm.OkClick(Sender: TObject);
begin
  Refresh(nil);
  if BtOk.Enabled then ModalResult := mrOK;
end;

procedure TStrongsForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

function PickStrongs(var P: TStrongsPick): Boolean;
var F: TStrongsForm;
begin
  F := TStrongsForm.CreateStrongs(P);
  try
    Result := F.ShowModal = mrOK;
    if Result then
    begin
      P.Number := Trim(F.EdNum.Text);
      P.Opts := F.Opts;
    end;
  finally
    F.Free;
  end;
end;

function PickVerse(const Mods: THelpMods; var P: TPick): Boolean;
var F: TPickForm;
begin
  F := TPickForm.CreatePicker(Mods, P);
  try
    Result := F.ShowModal = mrOK;
    if Result then
    begin
      P.RefText := Trim(F.EdRef.Text);
      P.Module := Mods[F.CbMod.ItemIndex].Name;
      P.Opts.Numbers := NumVals[Max(0, F.CbNum.ItemIndex)];
      P.Opts.Layout := LayVals[Max(0, F.CbLay.ItemIndex)];
      P.Opts.RefPos := PosVals[Max(0, F.CbPos.ItemIndex)];
    end;
  finally
    F.Free;
  end;
end;

{ ---------------------------------------------------------------- finding verses by their words }

{ the scope list of the window has no "this book" (3): its entries 3.. are the scopes 4.. }
function ScopeToIndex(Scope: Integer): Integer;
begin
  if Scope >= 4 then Result := Scope - 1 else Result := Max(0, Min(2, Scope));
end;

function IndexToScope(I: Integer): Integer;
begin
  if I >= 3 then Result := I + 1 else Result := Max(0, I);
end;

type
  TFindForm = class(TForm)
  public
    Th: TTheme;
    Mods: THelpMods;
    EdQ: TEdit;
    BtFind, BtOk, BtCancel: TBCButton;
    Sugg: array[0..2] of TBCButton;
    LbStatus, LbChosen, LbDid: TLabel;
    CbMod, CbScope, CbNum, CbLay, CbPos: TComboBox;
    ChStart, ChInside, ChWhole, ChCase, ChPop, ChAll: TCheckBox;
    List: TCheckListBox;
    Memo: TMemo;
    Timer: TTimer;
    Hits: array of THelpHit;
    Chosen: THelpVerses;
    Busy: Boolean;
    constructor CreateFind(const AMods: THelpMods; const P: TFindPick);
    procedure DoFind(Sender: TObject);
    procedure Later(Sender: TObject);
    procedure ModeChange(Sender: TObject);
    procedure SuggClick(Sender: TObject);
    procedure ListCheck(Sender: TObject);
    procedure ListSelect(Sender: TObject; User: Boolean);
    procedure KeyDownForm(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure ShowForm(Sender: TObject);
    procedure ShowChosen;
    function IsChosen(B, C, V: Integer): Integer;
    procedure ToggleChosen(B, C, V: Integer; On: Boolean);
  end;

function FindBtn(F: TFindForm; const Cap: String; X, Y, W: Integer; Accent: Boolean; Click: TNotifyEvent; Right: Boolean): TBCButton;
begin
  Result := TBCButton.Create(F);
  Result.Parent := F;
  Result.Caption := Cap;
  Result.SetBounds(S_(X), S_(Y), S_(W), S_(34));
  StyleBtn(Result, F.Th, Accent);
  Result.OnClick := Click;
  if Right then Result.Anchors := [akRight, akBottom] else Result.Anchors := [akRight, akTop];
end;

constructor TFindForm.CreateFind(const AMods: THelpMods; const P: TFindPick);
var
  i: Integer;
  Old: THelpVerses;
begin
  inherited CreateNew(nil);
  Mods := AMods;
  Sc := Max(1.0, Screen.PixelsPerInch / 96);
  if MkbibleSetting('gui.dark', '0') = '1' then Th := DarkTheme else Th := LightTheme;
  Scaled := False;
  if P.Edit then Caption := 'Change Bible Verse (found by its words)' else Caption := 'Find Bible Verse';
  BorderStyle := bsSizeable;
  Position := poScreenCenter;
  ClientWidth := S_(700);
  ClientHeight := S_(660);
  Constraints.MinWidth := S_(600);
  Constraints.MinHeight := S_(560);
  Color := Th.Bg;
  Font.Name := Th.SansName;
  Font.Color := Th.Text;
  KeyPreview := True;
  OnKeyDown := @KeyDownForm;
  OnShow := @ShowForm;

  MkLabel(Self, 'Words to look for (a "quoted phrase" must match exactly)', 20, 14, True, Th);
  EdQ := TEdit.Create(Self);
  EdQ.Parent := Self;
  EdQ.SetBounds(S_(20), S_(34), S_(560), S_(32));
  EdQ.Anchors := [akLeft, akTop, akRight];
  EdQ.Font.Size := 12;
  EdQ.Text := P.Query;
  BtFind := FindBtn(Self, 'Find', 590, 32, 90, True, @DoFind, False);
  LbStatus := MkLabel(Self, ' ', 20, 72, True, Th);
  LbStatus.AutoSize := False;
  LbStatus.SetBounds(S_(20), S_(72), S_(660), S_(22));
  LbStatus.Anchors := [akLeft, akTop, akRight];
  LbDid := MkLabel(Self, 'Did you mean', 20, 100, True, Th);
  LbDid.Visible := False;
  for i := 0 to 2 do
  begin
    Sugg[i] := TBCButton.Create(Self);
    Sugg[i].Parent := Self;
    Sugg[i].SetBounds(S_(120 + i * 190), S_(94), S_(180), S_(30));
    StyleBtn(Sugg[i], Th, False);
    Sugg[i].OnClick := @SuggClick;
    Sugg[i].Tag := i;
    Sugg[i].Visible := False;
  end;

  MkLabel(Self, 'Bible', 20, 132, True, Th);
  CbMod := TComboBox.Create(Self);
  CbMod.Parent := Self;
  CbMod.Style := csDropDownList;
  CbMod.SetBounds(S_(20), S_(152), S_(330), S_(30));
  for i := 0 to High(Mods) do CbMod.Items.Add(Mods[i].Disp);
  CbMod.ItemIndex := Max(0, FindModule(Mods, P.Module));
  CbMod.OnChange := @ModeChange;
  MkLabel(Self, 'Look in', 370, 132, True, Th);
  CbScope := MkCombo(Self, 370, 152, 190, ['Whole Bible', 'Old Testament', 'New Testament', 'Law', 'History', 'Wisdom and poetry',
    'Prophets', 'Gospels', 'Letters']);
  CbScope.ItemIndex := ScopeToIndex(P.Scope);
  CbScope.OnChange := @ModeChange;
  ChInside := MkCheck(Self, 'Inside words', 20, 190, 130, P.Inside, Th);
  ChStart := MkCheck(Self, 'Word starts', 155, 190, 120, P.Starts, Th);
  ChWhole := MkCheck(Self, 'Exact', 280, 190, 80, P.Whole, Th);
  ChCase := MkCheck(Self, 'Match case', 365, 190, 120, P.CaseSens, Th);
  ChPop := MkCheck(Self, 'Well known first', 495, 190, 150, P.Popular, Th);
  ChPop.OnChange := @ModeChange;
  ChAll := MkCheck(Self, 'All Bibles', 580, 154, 110, P.All, Th);
  ChAll.OnChange := @ModeChange;
  ChStart.OnChange := @ModeChange;
  ChInside.OnChange := @ModeChange;
  ChWhole.OnChange := @ModeChange;
  ChCase.OnChange := @ModeChange;

  MkLabel(Self, 'Verses found (tick the ones to insert)', 20, 222, True, Th);
  List := TCheckListBox.Create(Self);
  List.Parent := Self;
  List.SetBounds(S_(20), S_(244), S_(660), S_(170));
  List.Anchors := [akLeft, akTop, akRight, akBottom];
  List.Color := Th.Panel;
  List.Font.Color := Th.Text;
  List.BorderStyle := bsNone;
  List.OnClickCheck := @ListCheck;
  List.OnSelectionChange := @ListSelect;
  Memo := TMemo.Create(Self);
  Memo.Parent := Self;
  Memo.SetBounds(S_(20), S_(422), S_(660), S_(64));
  Memo.Anchors := [akLeft, akRight, akBottom];
  Memo.ReadOnly := True;
  Memo.ScrollBars := ssAutoVertical;
  Memo.WordWrap := True;
  Memo.Color := Th.Panel;
  Memo.Font.Color := Th.Text;
  Memo.Font.Size := 11;
  Memo.BorderStyle := bsNone;
  LbChosen := MkLabel(Self, ' ', 20, 494, False, Th);
  LbChosen.AutoSize := False;
  LbChosen.WordWrap := True;
  LbChosen.SetBounds(S_(20), S_(494), S_(660), S_(40));
  LbChosen.Anchors := [akLeft, akRight, akBottom];

  with MkLabel(Self, 'Verse numbers', 20, 542, True, Th) do Anchors := [akLeft, akBottom];
  CbNum := MkCombo(Self, 20, 562, 190, ['Automatic', 'Always', 'Never']);
  CbNum.ItemIndex := IndexIn(NumVals, P.Opts.Numbers);
  CbNum.Anchors := [akLeft, akBottom];
  with MkLabel(Self, 'Paragraphs', 230, 542, True, Th) do Anchors := [akLeft, akBottom];
  CbLay := MkCombo(Self, 230, 562, 190, ['One paragraph', 'One per verse']);
  CbLay.ItemIndex := IndexIn(LayVals, P.Opts.Layout);
  CbLay.Anchors := [akLeft, akBottom];
  with MkLabel(Self, 'Reference', 440, 542, True, Th) do Anchors := [akLeft, akBottom];
  CbPos := MkCombo(Self, 440, 562, 200, ['After the quote', 'Before the quote']);
  CbPos.ItemIndex := IndexIn(PosVals, P.Opts.RefPos);
  CbPos.Anchors := [akLeft, akBottom];

  if P.Edit then BtOk := FindBtn(Self, 'Change', 450, 608, 110, True, @OkClick, True)
  else BtOk := FindBtn(Self, 'Insert', 450, 608, 110, True, @OkClick, True);
  BtCancel := FindBtn(Self, 'Cancel', 570, 608, 110, False, @CancelClick, True);

  Timer := TTimer.Create(Self);
  Timer.Enabled := False;
  Timer.Interval := 300;
  Timer.OnTimer := @Later;

  { when changing: the verses of the stored quote are the chosen ones }
  SetLength(Chosen, 0);
  if (P.RefText <> '') and VersesOfRef(Mods, P.Module, P.RefText, Old) then Chosen := Old;
  ShowChosen;
end;

procedure TFindForm.ShowForm(Sender: TObject);
begin
  EdQ.SetFocus;
  EdQ.SelectAll;
  if Trim(EdQ.Text) <> '' then DoFind(nil);
end;

function TFindForm.IsChosen(B, C, V: Integer): Integer;
var i: Integer;
begin
  Result := -1;
  for i := 0 to High(Chosen) do
    if (Chosen[i].B = B) and (Chosen[i].C = C) and (Chosen[i].V = V) then Exit(i);
end;

procedure TFindForm.ToggleChosen(B, C, V: Integer; On: Boolean);
var i, j: Integer; T: THelpVerse;
begin
  i := IsChosen(B, C, V);
  if (not On) and (i >= 0) then
  begin
    for j := i to High(Chosen) - 1 do Chosen[j] := Chosen[j + 1];
    SetLength(Chosen, Length(Chosen) - 1);
  end
  else if On and (i < 0) then
  begin
    SetLength(Chosen, Length(Chosen) + 1);
    Chosen[High(Chosen)].B := B; Chosen[High(Chosen)].C := C; Chosen[High(Chosen)].V := V;
    { Bible order }
    i := High(Chosen);
    while (i > 0) and ((Chosen[i - 1].B > Chosen[i].B) or ((Chosen[i - 1].B = Chosen[i].B) and ((Chosen[i - 1].C > Chosen[i].C) or
          ((Chosen[i - 1].C = Chosen[i].C) and (Chosen[i - 1].V > Chosen[i].V))))) do
    begin
      T := Chosen[i - 1]; Chosen[i - 1] := Chosen[i]; Chosen[i] := T;
      Dec(i);
    end;
  end;
end;

procedure TFindForm.ShowChosen;
var Txt: String; N, i: Integer;
begin
  if Length(Chosen) = 0 then
  begin
    LbChosen.Font.Color := Th.Muted;
    LbChosen.Caption := 'Nothing chosen yet.';
    BtOk.Enabled := False;
    Exit;
  end;
  Txt := RefTextOf(Chosen);
  N := 1;
  for i := 1 to Length(Txt) - 1 do if (Txt[i] = ';') then Inc(N);
  if (N > 20) or (Length(Chosen) > 300) then
  begin
    LbChosen.Font.Color := Th.Red;
    LbChosen.Caption := 'Too many separate verses (at most 20 places and 300 verses): ' + Txt;
    BtOk.Enabled := False;
    Exit;
  end;
  LbChosen.Font.Color := Th.Text;
  LbChosen.Caption := 'To insert (' + IntToStr(Length(Chosen)) + IfThen(Length(Chosen) = 1, ' verse', ' verses') + '): ' + Txt;
  BtOk.Enabled := True;
end;

procedure TFindForm.DoFind(Sender: TObject);
var
  R: THelpFind;
  i: Integer;
  Line, Mn: String;
begin
  Timer.Enabled := False;
  if (CbMod.ItemIndex < 0) or Busy then Exit;
  Busy := True;
  Screen.Cursor := crHourGlass;
  try
    FindVerses(Mods, Mods[CbMod.ItemIndex].Name, EdQ.Text, IndexToScope(CbScope.ItemIndex), ChCase.Checked, ChWhole.Checked, ChStart.Checked, ChPop.Checked, MaxFindHits, R, ChAll.Checked, ChInside.Checked);
  finally
    Screen.Cursor := crDefault;
    Busy := False;
  end;
  List.Items.Clear;
  SetLength(Hits, Length(R.Hits));
  for i := 0 to High(R.Hits) do
  begin
    Hits[i] := R.Hits[i];
    Line := Copy(R.Hits[i].Txt, 1, 110);
    if Length(R.Hits[i].Txt) > 110 then Line := Line + '…';
    List.Items.Add(IfThen(R.Hits[i].Topic, '◆ ', '') + IfThen(R.Hits[i].Popular, '★ ', '') + R.Hits[i].Ref + IfThen(R.Hits[i].Bibles <> '', '   ' + Trim(R.Hits[i].Bibles), '') + '   ' + Line);
    List.Checked[i] := IsChosen(R.Hits[i].B, R.Hits[i].C, R.Hits[i].V) >= 0;
  end;
  LbDid.Visible := False;
  for i := 0 to 2 do Sugg[i].Visible := False;
  Mn := R.ModLabel;
  if Mn = '' then Mn := Mods[CbMod.ItemIndex].Name;
  if R.Err <> '' then
  begin
    LbStatus.Font.Color := Th.Red;
    LbStatus.Caption := R.Err;
  end
  else
  begin
    LbStatus.Font.Color := Th.Muted;
    if Length(R.Hits) = 0 then LbStatus.Caption := 'No verse has these words in ' + Mn + '.'
    else if R.TopicName <> '' then LbStatus.Caption := 'About “' + R.TopicName + '” (◆), then the verses with these words.'
    else if R.IsRef then LbStatus.Caption := 'This is a place, not words: its verses are listed.'
    else if R.ViaFallback then
      LbStatus.Caption := 'No verse of ' + Mn + ' has these words, but ' + R.FallbackName + ' does: its verses are shown here in ' + Mn + '.'
    else if R.AnyWord then LbStatus.Caption := 'No verse has all the words; these have some of them.'
    else LbStatus.Caption := IntToStr(Length(R.Hits)) + IfThen(Length(R.Hits) = 1, ' verse', ' verses') + ' in ' + Mn + '.';
    if R.Truncated then LbStatus.Caption := LbStatus.Caption + '  Only the first ' + IntToStr(MaxFindHits) + ' are listed: add words, or use Word starts / Whole words.';
    for i := 0 to High(R.Suggestions) do
      if i <= 2 then
      begin
        Sugg[i].Caption := R.Suggestions[i];
        Sugg[i].Visible := True;
        LbDid.Visible := True;
      end;
  end;
  if List.Count > 0 then begin List.ItemIndex := 0; ListSelect(nil, False); end else Memo.Text := '';
end;

procedure TFindForm.ModeChange(Sender: TObject);
begin
  { Inside words, Word starts and Exact exclude each other (none: whole words and their other forms) }
  if (Sender = ChStart) and ChStart.Checked then begin ChWhole.Checked := False; ChInside.Checked := False; end;
  if (Sender = ChWhole) and ChWhole.Checked then begin ChStart.Checked := False; ChInside.Checked := False; end;
  if (Sender = ChInside) and ChInside.Checked then begin ChStart.Checked := False; ChWhole.Checked := False; end;
  Timer.Enabled := False;
  Timer.Enabled := Trim(EdQ.Text) <> '';
end;

procedure TFindForm.Later(Sender: TObject);
begin
  DoFind(nil);
end;

procedure TFindForm.SuggClick(Sender: TObject);
begin
  EdQ.Text := (Sender as TBCButton).Caption;
  DoFind(nil);
end;

procedure TFindForm.ListCheck(Sender: TObject);
var i: Integer;
begin
  for i := 0 to High(Hits) do
    if i < List.Count then ToggleChosen(Hits[i].B, Hits[i].C, Hits[i].V, List.Checked[i]);
  ShowChosen;
end;

procedure TFindForm.ListSelect(Sender: TObject; User: Boolean);
begin
  if (List.ItemIndex >= 0) and (List.ItemIndex <= High(Hits)) then Memo.Text := Hits[List.ItemIndex].Ref + LineEnding + Hits[List.ItemIndex].Txt
  else Memo.Text := '';
end;

procedure TFindForm.KeyDownForm(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then begin Key := 0; ModalResult := mrCancel; end
  else if (Key = VK_RETURN) and (ActiveControl = EdQ) then begin Key := 0; DoFind(nil); end
  else if (Key = VK_RETURN) and (ssCtrl in Shift) and BtOk.Enabled then begin Key := 0; ModalResult := mrOK; end;
end;

procedure TFindForm.OkClick(Sender: TObject);
begin
  if BtOk.Enabled then ModalResult := mrOK;
end;

procedure TFindForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

function PickFind(const Mods: THelpMods; var P: TFindPick): Boolean;
var F: TFindForm;
begin
  F := TFindForm.CreateFind(Mods, P);
  try
    Result := F.ShowModal = mrOK;
    if Result then
    begin
      P.Module := Mods[F.CbMod.ItemIndex].Name;
      P.Query := Trim(F.EdQ.Text);
      P.Scope := IndexToScope(F.CbScope.ItemIndex);
      P.CaseSens := F.ChCase.Checked;
      P.Whole := F.ChWhole.Checked;
      P.Starts := F.ChStart.Checked;
      P.Inside := F.ChInside.Checked;
      P.Popular := F.ChPop.Checked;
      P.All := F.ChAll.Checked;
      P.RefText := RefTextOf(F.Chosen);
      P.Opts.Numbers := NumVals[Max(0, F.CbNum.ItemIndex)];
      P.Opts.Layout := LayVals[Max(0, F.CbLay.ItemIndex)];
      P.Opts.RefPos := PosVals[Max(0, F.CbPos.ItemIndex)];
    end;
  finally
    F.Free;
  end;
end;

end.
