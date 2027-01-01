Unit MKBibAny;       {Pick the right Bible object for a path}

{$I MKBib.Def}

Interface

{$IFDEF CPUWASM32} {the program for browsers (mkbwasm.pas) reads Sword modules only: no SQLite there}
Uses MKBibMod, MKBibAbs, MKBibSwd;
{$ELSE}
Uses MKBibMod, MKBibAbs, MKBibSwd, MKBibMys, MKBibStp, MKBibTwd, MKBibVpl, MKBibOsi, MKBibZef, MKBibUfx, MKBibUsf, MKBibUsx, MKBibBeb, MKBibUnb;
{$ENDIF}

Type BibKind = (bkSword, bkMySword, bkStep, bkTheWord, bkVpl, bkOsis, bkZefania, bkUsfx, bkUsfm, bkUsx, bkBeblia, bkUnbound);

Function DetectBibKind(Path: String): BibKind;
  {.mybible file -> MySword;  .ont / .ot / .nt / .ontx file -> theWord;  .vpl file -> verse per line;
   directory holding Book.dat (any case) -> STEP;  directory with .usfm / .sfm files, one such file or a
   .zip -> USFM (a .usx file, a directory of them or a .zip with usx in its name -> USX);  an .xml / .osis file whose start has <osis, <XMLBIBLE or <usfx -> OSIS / Zefania / USFX;
   anything else -> Sword}
Function NewBibObj(Path: String): AbsBibPtr;
  {A new, initialised object of the right kind with SetBibPath(Path) done.  Dispose with FreeBibObj.}
Procedure FreeBibObj(Var B: AbsBibPtr);
Function BibPathOf(B: AbsBibPtr): String;
  {The Path an object was made with by NewBibObj ('' when it was not made by it).}

Implementation

Uses SysUtils;

Var
  RegLock: TRTLCriticalSection;
  RegObj: Array Of Pointer;
  RegPath: Array Of String;

Function BibPathOf(B: AbsBibPtr): String;
  Var I: LongInt;
  Begin
  BibPathOf := '';
  EnterCriticalSection(RegLock);
  For I := 0 To High(RegObj) Do
    If RegObj[I] = Pointer(B) Then BibPathOf := RegPath[I];
  LeaveCriticalSection(RegLock);
  End;

{$IFDEF CPUWASM32}
Function DetectBibKind(Path: String): BibKind;
  Begin
  DetectBibKind := bkSword;
  End;
{$ELSE}
{ the first 3 KB of a file, lower case, for telling the XML Bible formats apart }
Function Sniff(Const Path: String): BibStr;
  Var
    F: File;
    Buf: BibStr;
    N: LongInt;
    SaveMode: Byte;
  Begin
  Sniff := '';
  SaveMode := FileMode;
  FileMode := 0;
  Assign(F, Path);
  Reset(F, 1);
  FileMode := SaveMode;
  If IOResult <> 0 Then Exit;
  SetLength(Buf, 3000);
  BlockRead(F, Buf[1], 3000, N);
  Close(F);
  SetLength(Buf, N);
  Sniff := LowerCase(Buf);
  End;

Function HasFilesWithExt(Dir: String; Const Ext1, Ext2: String): Boolean;
  Var
    SR: TSearchRec;
    E: String;
    Hit: Boolean;
  Begin
  Hit := False;
  If Dir[Length(Dir)] <> '/' Then Dir := Dir + '/';
  If FindFirst(Dir + '*', faAnyFile, SR) = 0 Then
    Begin
    Repeat
      E := LowerCase(ExtractFileExt(SR.Name));
      If (E = Ext1) Or (E = Ext2) Then Hit := True;
    Until Hit Or (FindNext(SR) <> 0);
    FindClose(SR);
    End;
  HasFilesWithExt := Hit;
  End;

Function DetectBibKind(Path: String): BibKind;
  Var
    SR: TSearchRec;
    Head: BibStr;
    Kind: BibKind;
  Begin
  Kind := bkSword;
  If Pos('mybible', LowerCase(Path)) > 0 Then
    Kind := bkMySword
  Else If (Not DirectoryExists(Path)) And (Pos(LowerCase(ExtractFileExt(Path)), '.ont.ontx.ot.nt') > 0) And (ExtractFileExt(Path) <> '') Then
    Kind := bkTheWord
  Else If (Not DirectoryExists(Path)) And (LowerCase(ExtractFileExt(Path)) = '.vpl') Then
    Kind := bkVpl
  Else If (Not DirectoryExists(Path)) And ((LowerCase(ExtractFileExt(Path)) = '.usx') Or
          ((LowerCase(ExtractFileExt(Path)) = '.zip') And (Pos('usx', LowerCase(ExtractFileName(Path))) > 0))) Then
    Kind := bkUsx
  Else If (Not DirectoryExists(Path)) And ((LowerCase(ExtractFileExt(Path)) = '.usfm') Or (LowerCase(ExtractFileExt(Path)) = '.sfm') Or
          (LowerCase(ExtractFileExt(Path)) = '.zip')) Then
    Kind := bkUsfm
  Else If (Not DirectoryExists(Path)) And FileExists(Path) And
          ((LowerCase(ExtractFileExt(Path)) = '.xml') Or (LowerCase(ExtractFileExt(Path)) = '.osis')) Then
    Begin
    Head := Sniff(Path);
    If Pos('<osis', Head) > 0 Then Kind := bkOsis
    Else If Pos('<xmlbible', Head) > 0 Then Kind := bkZefania
    Else If Pos('<usfx', Head) > 0 Then Kind := bkUsfx
    Else If (Pos('<bible', Head) > 0) And (Pos('<testament', Head) > 0) Then Kind := bkBeblia;
    End
  Else If (Not DirectoryExists(Path)) And FileExists(Path) And (LowerCase(ExtractFileExt(Path)) = '.txt') And
          ((Pos('#the unbound bible', Sniff(Path)) > 0) Or (Pos('#columns', Sniff(Path)) > 0)) Then
    Kind := bkUnbound
  Else If DirectoryExists(Path) Then
    Begin
    If Path[Length(Path)] <> '/' Then Path := Path + '/';
    If FindFirst(Path + '*', faAnyFile, SR) = 0 Then
      Begin
      Repeat
        If LowerCase(SR.Name) = 'book.dat' Then
          Begin
          Kind := bkStep;
          Break;
          End;
      Until FindNext(SR) <> 0;
      FindClose(SR);
      End;
    If (Kind = bkSword) And (Not DirectoryExists(Path + 'mods.d')) And HasFilesWithExt(Path, '.usfm', '.sfm') Then Kind := bkUsfm;
    If (Kind = bkSword) And (Not DirectoryExists(Path + 'mods.d')) And HasFilesWithExt(Path, '.usx', '.usx') Then Kind := bkUsx;
    End;
  DetectBibKind := Kind;
  End;
{$ENDIF}

Function NewBibObj(Path: String): AbsBibPtr;
  Var
    S: SwordBibPtr;
    {$IFNDEF CPUWASM32}
    M: MySwordBibPtr;
    T: StepBibPtr;
    W: TheWordBibPtr;
    P: VplBibPtr;
    O: OsisBibPtr;
    Z: ZefaniaBibPtr;
    X: UsfxBibPtr;
    U: UsfmBibPtr;
    Y: UsxBibPtr;
    Be: BebliaBibPtr;
    Ub: UnboundBibPtr;
    {$ENDIF}
    Res: AbsBibPtr;
  Begin
  {$IFDEF CPUWASM32}
  New(S, Init); Res := S;
  {$ELSE}
  Case DetectBibKind(Path) Of
    bkMySword: Begin New(M, Init); Res := M; End;
    bkStep: Begin New(T, Init); Res := T; End;
    bkTheWord: Begin New(W, Init); Res := W; End;
    bkVpl: Begin New(P, Init); Res := P; End;
    bkOsis: Begin New(O, Init); Res := O; End;
    bkZefania: Begin New(Z, Init); Res := Z; End;
    bkUsfx: Begin New(X, Init); Res := X; End;
    bkUsfm: Begin New(U, Init); Res := U; End;
    bkUsx: Begin New(Y, Init); Res := Y; End;
    bkBeblia: Begin New(Be, Init); Res := Be; End;
    bkUnbound: Begin New(Ub, Init); Res := Ub; End;
    Else Begin New(S, Init); Res := S; End;
    End;
  {$ENDIF}
  Res^.SetBibPath(Path);
  NewBibObj := Res;
  EnterCriticalSection(RegLock);
  SetLength(RegObj, Length(RegObj) + 1);
  SetLength(RegPath, Length(RegObj));
  RegObj[High(RegObj)] := Pointer(Res);
  RegPath[High(RegObj)] := Path;
  LeaveCriticalSection(RegLock);
  End;

Procedure FreeBibObj(Var B: AbsBibPtr);
  Var I, J: LongInt;
  Begin
  If B <> Nil Then
    Begin
    EnterCriticalSection(RegLock);
    For I := High(RegObj) DownTo 0 Do
      If RegObj[I] = Pointer(B) Then
        Begin
        For J := I To High(RegObj) - 1 Do Begin RegObj[J] := RegObj[J + 1]; RegPath[J] := RegPath[J + 1]; End;
        SetLength(RegObj, Length(RegObj) - 1);
        SetLength(RegPath, Length(RegObj));
        End;
    LeaveCriticalSection(RegLock);
    B^.Done;
    FreeMem(B);
    B := Nil;
    End;
  End;

Begin
  InitCriticalSection(RegLock);
End.
