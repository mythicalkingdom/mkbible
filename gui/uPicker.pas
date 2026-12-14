unit uPicker;
{$mode objfpc}{$H+}
{ the window of the helper: a reference, a module, a few options and the text as it will be inserted }

interface

uses
  Classes, SysUtils, Graphics, Forms, Controls, StdCtrls, ExtCtrls, Math, LCLType, BCButton,
  uTheme, mkbibhelp;

function PickVerse(const Mods: THelpMods; var P: TPick): Boolean;

implementation

uses MKBibAbs, MKBibAny, MKBibMod;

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

end.
