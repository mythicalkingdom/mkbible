unit mkbibexport;
{$mode objfpc}{$H+}
{ mkbibexport - the verses with a bookmark, highlight, note or tags (mkbibaids) as a document to read, print or hand out:
  Markdown (a text file that most note programs and Markdown viewers show with headings and quotations) and PDF (A4 or Letter,
  the standard Times and Helvetica fonts, so no font is needed on the machine that reads it).  The verses are given as indexes
  into Aids, in the order to print: the dialog passes the list it shows, so what it is filtered by (a tag, a colour, a word)
  decides what is in the handout.  The text of a verse is taken from the Bible B; its name and the date are in the heading.
  A PDF with the standard fonts has the letters of Western European languages; any other letter is printed as ?  }

interface

uses
  Classes, SysUtils, MKBibAbs, mkbibaids;

type
  TExportOpts = record
    Title: String;            { the heading; '' = Bookmarks and notes }
    WithText: Boolean;        { the words of each verse, from the Bible, under its reference }
    Letter: Boolean;          { PDF: US Letter paper, else A4 }
    Source: String;           { the name of the Bible to put in the heading; '' = the module's own short name }
  end;

function DefaultExportOpts: TExportOpts;
{ US Letter for the English of the United States and Canada, else A4 (from the language of the session) }
function LetterPaperHere: Boolean;

function AidsMarkdown(B: AbsBibPtr; const Idx: array of Integer; const O: TExportOpts): String;
{ False when the file cannot be written }
function AidsPdf(B: AbsBibPtr; const Idx: array of Integer; const O: TExportOpts; const FileName: String): Boolean;

type
  TAidList = array of TAid;
{ the same for verses that are not in Aids (the Android app keeps its own list and hands the verses over) }
function AidListMarkdown(B: AbsBibPtr; const L0: TAidList; const O: TExportOpts): String;
function AidListPdf(B: AbsBibPtr; const L0: TAidList; const O: TExportOpts; const FileName: String): Boolean;

implementation

uses
  fppdf;

{$I mkbibpdfwidths.inc}

type
  TEntry = record
    Book, Ref: String;        { 'Genesis', 'Genesis 1:1' }
    Marks: String;            { 'Bookmark, highlight (yellow)' }
    Color: Integer;
    Text, Note, Tags: String;
  end;
  TEntries = array of TEntry;

function DefaultExportOpts: TExportOpts;
begin
  Result.Title := '';
  Result.WithText := True;
  Result.Letter := False;
  Result.Source := '';
end;

function SourceName(B: AbsBibPtr; const O: TExportOpts): String;
begin
  if O.Source <> '' then Result := O.Source else Result := B^.GetName;
end;

function LetterPaperHere: Boolean;
var L: String;
begin
  L := GetEnvironmentVariable('LC_PAPER');
  if L = '' then L := GetEnvironmentVariable('LC_ALL');
  if L = '' then L := GetEnvironmentVariable('LANG');
  Result := (Copy(L, 1, 5) = 'en_US') or (Copy(L, 1, 5) = 'en_CA') or (Copy(L, 1, 5) = 'es_MX');
end;

function BookNo(B: AbsBibPtr; const Osis: String): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 1 to B^.GetBookCount do
    if SameText(B^.GetBookOSIS(i), Osis) then Exit(i);
end;

function Entries(B: AbsBibPtr; const List: TAidList; WithText: Boolean): TEntries;
var
  i, K: Integer;
  A: TAid;
  E: TEntry;
  T: String;
begin
  SetLength(Result, 0);
  for i := 0 to High(List) do
  begin
    A := List[i];
    K := BookNo(B, A.Osis);
    if K > 0 then E.Book := B^.GetBookName(K) else E.Book := A.Osis;
    E.Ref := E.Book + ' ' + IntToStr(A.Chapter) + ':' + IntToStr(A.Verse);
    E.Marks := '';
    if A.Bookmark > 0 then E.Marks := 'Bookmark';
    E.Color := A.Color;
    if (A.Color >= 1) and (A.Color <= AidColors) then
    begin
      if E.Marks <> '' then E.Marks := E.Marks + ', ';
      E.Marks := E.Marks + 'highlight (' + LowerCase(AidColorLabel[A.Color]) + ')';
    end;
    E.Text := '';
    if WithText and (K > 0) and B^.SetRef(K, A.Chapter, A.Verse) then
    begin
      T := Trim(B^.GetVerseText);
      if Copy(T, 1, 2) = #$C2#$B6 then T := Trim(Copy(T, 3, MaxInt));
      E.Text := T;
    end;
    E.Note := Trim(A.NoteText);
    E.Tags := A.Tags;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := E;
  end;
end;

function PickAids(const Idx: array of Integer): TAidList;
var i: Integer;
begin
  SetLength(Result, 0);
  for i := 0 to High(Idx) do
    if (Idx[i] >= 0) and (Idx[i] <= High(Aids)) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Aids[Idx[i]];
    end;
end;

function HeadingOf(const O: TExportOpts): String;
begin
  if Trim(O.Title) <> '' then Result := Trim(O.Title) else Result := 'Bookmarks and notes';
end;

function Plural(N: Integer; const One, Many: String): String;
begin
  if N = 1 then Result := IntToStr(N) + ' ' + One else Result := IntToStr(N) + ' ' + Many;
end;

function TagsWithHash(const Tags: String): String;
begin
  Result := '#' + StringReplace(Trim(Tags), ', ', ' #', [rfReplaceAll]);
end;

{ ---------------------------------------------------------------- Markdown }

function AidsMarkdown(B: AbsBibPtr; const Idx: array of Integer; const O: TExportOpts): String;
begin
  Result := AidListMarkdown(B, PickAids(Idx), O);
end;

function AidListMarkdown(B: AbsBibPtr; const L0: TAidList; const O: TExportOpts): String;
var
  L: TEntries;
  i, j: Integer;
  Last: String;
  Lines: TStringList;
begin
  L := Entries(B, L0, O.WithText);
  Result := '# ' + HeadingOf(O) + LineEnding + LineEnding +
    '*' + Plural(Length(L), 'verse', 'verses') + ', ' + SourceName(B, O) + ', ' + FormatDateTime('yyyy-mm-dd', Now) + '*' + LineEnding;
  Last := #1;
  for i := 0 to High(L) do
  begin
    if L[i].Book <> Last then
    begin
      Result := Result + LineEnding + '## ' + L[i].Book + LineEnding;
      Last := L[i].Book;
    end;
    Result := Result + LineEnding + '### ' + L[i].Ref + LineEnding;
    if L[i].Marks <> '' then Result := Result + LineEnding + '*' + L[i].Marks + '*' + LineEnding;
    if L[i].Text <> '' then Result := Result + LineEnding + '> ' + L[i].Text + LineEnding;
    if L[i].Note <> '' then
    begin
      Lines := TStringList.Create;
      try
        Lines.Text := L[i].Note;
        Result := Result + LineEnding;
        for j := 0 to Lines.Count - 1 do
        begin
          { a line of the note that is empty ends a paragraph; the note is the writer's own Markdown or plain text }
          if j = 0 then Result := Result + '**Note:** ' + Lines[j] + LineEnding
          else Result := Result + Lines[j] + LineEnding;
        end;
      finally
        Lines.Free;
      end;
    end;
    if L[i].Tags <> '' then Result := Result + LineEnding + 'Tags: ' + TagsWithHash(L[i].Tags) + LineEnding;
  end;
end;

{ ---------------------------------------------------------------- PDF }

{ the Windows-1252 byte of a code point, -1 when the standard fonts have no such letter }
function AnsiByte(Cp: Integer): Integer;
begin
  case Cp of
    32..126, 160..255: Exit(Cp);
    $20AC: Exit($80); $201A: Exit($82); $0192: Exit($83); $201E: Exit($84); $2026: Exit($85); $2020: Exit($86); $2021: Exit($87);
    $02C6: Exit($88); $2030: Exit($89); $0160: Exit($8A); $2039: Exit($8B); $0152: Exit($8C); $017D: Exit($8E);
    $2018: Exit($91); $2019: Exit($92); $201C: Exit($93); $201D: Exit($94); $2022: Exit($95); $2013: Exit($96); $2014: Exit($97);
    $02DC: Exit($98); $2122: Exit($99); $0161: Exit($9A); $203A: Exit($9B); $0153: Exit($9C); $017E: Exit($9E); $0178: Exit($9F);
  end;
  Result := -1;
end;

{ the code point at S[i] (UTF-8); i moves past it }
function NextCp(const S: String; var i: Integer): Integer;
var Lead, N, k: Integer;
begin
  Lead := Ord(S[i]);
  if Lead < $80 then begin Inc(i); Exit(Lead); end;
  if (Lead and $E0) = $C0 then begin Result := Lead and $1F; N := 1; end
  else if (Lead and $F0) = $E0 then begin Result := Lead and $0F; N := 2; end
  else if (Lead and $F8) = $F0 then begin Result := Lead and $07; N := 3; end
  else begin Inc(i); Exit(63); end;
  Inc(i);
  for k := 1 to N do
  begin
    if (i > Length(S)) or ((Ord(S[i]) and $C0) <> $80) then Exit(63);
    Result := (Result shl 6) or (Ord(S[i]) and $3F);
    Inc(i);
  end;
end;

{ S (UTF-8) as a string of Windows-1252 bytes, one byte a letter, which is what the standard fonts of a PDF are written in: spaces for
  tabs and line breaks, ? for a letter that is not there }
function Printable(const S: String): String;
var i, Cp: Integer;
begin
  Result := '';
  i := 1;
  while i <= Length(S) do
  begin
    Cp := NextCp(S, i);
    if (Cp = 9) or (Cp = 10) or (Cp = 13) or (Cp = $A0) or (Cp = $2009) or (Cp = $200A) then Result := Result + ' '
    else if Cp < 32 then Continue
    else if AnsiByte(Cp) < 0 then Result := Result + '?'
    else Result := Result + Chr(AnsiByte(Cp));
  end;
end;

type
  TFace = (fcTimes, fcTimesBold, fcTimesItalic, fcSans, fcSansBold);

const
  FaceName: array[TFace] of String = ('Times-Roman', 'Times-Bold', 'Times-Italic', 'Helvetica', 'Helvetica-Bold');
  { the soft colours of the highlights (yellow, green, blue, pink, orange) }
  SwatchColor: array[1..5] of Cardinal = ($FFF0A0, $B9E8B0, $B0D4FF, $FFC2DC, $FFD1A0);

function CharWidth(Face: TFace; B: Integer): Integer;
begin
  case Face of
    fcTimes: Result := WTimes[B];
    fcTimesBold: Result := WTimesBold[B];
    fcTimesItalic: Result := WTimesItalic[B];
    fcSans: Result := WSans[B];
    else Result := WSansBold[B];
  end;
end;

{ the width in points of S (a Printable string) in a face and size }
function TextWidth(const S: String; Face: TFace; Size: Double): Double;
var i, Sum: Integer;
begin
  Sum := 0;
  for i := 1 to Length(S) do Sum := Sum + CharWidth(Face, Ord(S[i]));
  Result := Sum * Size / 2048;
end;

{ the lines of Text (paragraphs at line breaks) that fit in MaxW points }
procedure WrapText(const Text: String; Face: TFace; Size, MaxW: Double; Lines: TStrings);
var
  Paras: TStringList;
  p, i, Start: Integer;
  Para, Cur, Word, Try_: String;

  procedure TakeWord;
  begin
    if Word = '' then Exit;
    if Cur = '' then Try_ := Word else Try_ := Cur + ' ' + Word;
    if (Cur <> '') and (TextWidth(Try_, Face, Size) > MaxW) then
    begin
      Lines.Add(Cur);
      Cur := Word;
    end
    else Cur := Try_;
    Word := '';
  end;

begin
  Paras := TStringList.Create;
  try
    Paras.Text := Text;
    if Paras.Count = 0 then Paras.Add('');
    for p := 0 to Paras.Count - 1 do
    begin
      Para := Printable(Paras[p]);
      Cur := ''; Word := '';
      Start := 1;
      for i := 1 to Length(Para) do
        if Para[i] = ' ' then begin Word := Copy(Para, Start, i - Start); TakeWord; Start := i + 1; end;
      Word := Copy(Para, Start, Length(Para)); TakeWord;
      Lines.Add(Cur);
    end;
  finally
    Paras.Free;
  end;
end;

type
  { the text of a standard font as it is: bytes of Windows-1252.  fppdf's own text object passes the text through Utf8ToAnsi, which
    turns every letter that is not ASCII into ? when the conversion of the system is not there }
  TRawText = class(TPDFBaseText)
  protected
    procedure Write(const AStream: TStream); override;
  public
    Value: RawByteString;
  end;

procedure TRawText.Write(const AStream: TStream);
var T: String;
begin
  inherited Write(AStream);
  T := StringReplace(StringReplace(StringReplace(Value, '\', '\\', [rfReplaceAll]), '(', '\(', [rfReplaceAll]), ')', '\)', [rfReplaceAll]);
  WriteString('BT' + #13#10 + FloatStr(X) + ' ' + FloatStr(Y) + ' TD' + #13#10 + '(' + T + ') Tj' + #13#10 + 'ET' + #13#10, AStream);
end;

type
  TPdfWriter = class
  private
    Doc: TPDFDocument;
    Sec: TPDFSection;
    Pg: TPDFPage;
    Font: array[TFace] of Integer;
    PW, PH: Double;
    Y: Double;                 { the top of the free space on the page, from the top edge }
    PageNo: Integer;
    Head: String;
    procedure NewPage;
    procedure Put(X, BaseY: Double; const S: String; Face: TFace; Size: Double; Color: Cardinal);
    function Free: Double;
  public
    constructor Create(const Title: String; Letter: Boolean);
    destructor Destroy; override;
    procedure Heading(const Title, Sub: String);
    procedure BookHeading(const Name: String);
    procedure Entry(const E: TEntry);
    procedure Save(const FileName: String);
  end;

const
  Margin = 54.0;
  Foot = 40.0;

constructor TPdfWriter.Create(const Title: String; Letter: Boolean);
var F: TFace;
begin
  Head := Title;
  Doc := TPDFDocument.Create(nil);
  Doc.Infos.Title := Title;
  Doc.Infos.Producer := 'MKBible';
  Doc.Options := [poPageOriginAtTop, poCompressText];
  Doc.StartDocument;
  Sec := Doc.Sections.AddSection;
  for F := Low(TFace) to High(TFace) do Font[F] := Doc.AddFont(FaceName[F]);
  if Letter then begin PW := 612; PH := 792; end else begin PW := 595; PH := 842; end;
  PageNo := 0;
  NewPage;
end;

destructor TPdfWriter.Destroy;
begin
  Doc.Free;
  inherited;
end;

procedure TPdfWriter.Put(X, BaseY: Double; const S: String; Face: TFace; Size: Double; Color: Cardinal);
var C: TPDFCoord; T: TRawText;
begin
  if S = '' then Exit;
  Pg.SetFont(Font[Face], Round(Size));
  Pg.SetColor(Color, False);
  C := Pg.Matrix.Transform(X, BaseY);
  T := TRawText.Create(Doc);
  T.X := C.X; T.Y := C.Y;
  T.Font := Pg.LastFont;
  T.Value := S;
  Pg.AddObject(T);
end;

procedure TPdfWriter.NewPage;
begin
  Pg := Doc.Pages.AddPage;
  if PW > 600 then Pg.PaperType := ptLetter else Pg.PaperType := ptA4;
  Pg.UnitOfMeasure := uomPixels;
  Sec.AddPage(Pg);
  Inc(PageNo);
  Y := Margin;
  { the foot: the heading at the left, the number of the page at the right }
  Put(Margin, PH - Foot + 6, Printable(Head), fcSans, 8, $808080);
  Put(PW - Margin - TextWidth(IntToStr(PageNo), fcSans, 8), PH - Foot + 6, IntToStr(PageNo), fcSans, 8, $808080);
end;

function TPdfWriter.Free: Double;
begin
  Result := PH - Foot - 12 - Y;
end;

procedure TPdfWriter.Heading(const Title, Sub: String);
begin
  Put(Margin, Y + 22, Printable(Title), fcSans, 22, $9B3D3D);
  Y := Y + 32;
  Put(Margin, Y + 8, Printable(Sub), fcSans, 9, $666666);
  Y := Y + 22;
end;

procedure TPdfWriter.BookHeading(const Name: String);
begin
  if Free < 110 then NewPage;
  Y := Y + 12;
  Put(Margin, Y + 14, Printable(Name), fcSansBold, 14, $3D5A8A);
  Y := Y + 20;
  Pg.SetColor($D0D0D0, True);
  Pg.DrawLine(Margin, Y, PW - Margin, Y, 0.6);
  Y := Y + 8;
end;

procedure TPdfWriter.Entry(const E: TEntry);
const
  Indent = 14.0;
var
  TextL, NoteL: TStringList;
  W, H: Double;
  i: Integer;
  Lines: Integer;
  X: Double;
begin
  W := PW - 2 * Margin - Indent;
  TextL := TStringList.Create;
  NoteL := TStringList.Create;
  try
    if E.Text <> '' then WrapText(E.Text, fcTimes, 11, W, TextL);
    if E.Note <> '' then WrapText('Note: ' + E.Note, fcSans, 9.5, W, NoteL);
    H := 16;
    if E.Marks <> '' then H := H + 12;
    H := H + TextL.Count * 14.5 + NoteL.Count * 12.5;
    if E.Tags <> '' then H := H + 13;
    H := H + 10;
    { an entry stays on one page unless it is longer than a page }
    if (H <= PH - 2 * Margin - Foot) and (H > Free) then NewPage
    else if Free < 60 then NewPage;
    Put(Margin, Y + 11, Printable(E.Ref), fcSansBold, 11, $222222);
    if (E.Color >= 1) and (E.Color <= 5) then
    begin
      X := Margin + TextWidth(Printable(E.Ref), fcSansBold, 11) + 8;
      Pg.SetColor(SwatchColor[E.Color], False);
      Pg.DrawRect(X, Y + 12.5, 22, 11, 0, True, False);
    end;
    Y := Y + 16;
    if E.Marks <> '' then
    begin
      Put(Margin, Y + 9, Printable(E.Marks), fcSans, 8.5, $666666);
      Y := Y + 12;
    end;
    for i := 0 to TextL.Count - 1 do
    begin
      if Free < 16 then NewPage;
      Put(Margin + Indent, Y + 11, TextL[i], fcTimes, 11, $333333);
      Y := Y + 14.5;
    end;
    Lines := 0;
    for i := 0 to NoteL.Count - 1 do
    begin
      if Free < 14 then NewPage;
      if (i = 0) and (Copy(NoteL[i], 1, 6) = 'Note: ') then
      begin
        Put(Margin + Indent, Y + 10, 'Note:', fcSansBold, 9.5, $3D5A8A);
        Put(Margin + Indent + TextWidth('Note: ', fcSansBold, 9.5), Y + 10, Copy(NoteL[i], 7, MaxInt), fcSans, 9.5, $333333);
      end
      else Put(Margin + Indent, Y + 10, NoteL[i], fcSans, 9.5, $333333);
      Y := Y + 12.5;
      Inc(Lines);
    end;
    if E.Tags <> '' then
    begin
      Put(Margin + Indent, Y + 10, Printable(TagsWithHash(E.Tags)), fcSans, 8.5, $666666);
      Y := Y + 13;
    end;
    Y := Y + 10;
  finally
    NoteL.Free;
    TextL.Free;
  end;
end;

procedure TPdfWriter.Save(const FileName: String);
begin
  Doc.SaveToFile(FileName);
end;

function AidsPdf(B: AbsBibPtr; const Idx: array of Integer; const O: TExportOpts; const FileName: String): Boolean;
begin
  Result := AidListPdf(B, PickAids(Idx), O, FileName);
end;

function AidListPdf(B: AbsBibPtr; const L0: TAidList; const O: TExportOpts; const FileName: String): Boolean;
var
  L: TEntries;
  W: TPdfWriter;
  i: Integer;
  Last: String;
begin
  Result := False;
  L := Entries(B, L0, O.WithText);
  W := TPdfWriter.Create(HeadingOf(O), O.Letter);
  try
    W.Heading(HeadingOf(O), Plural(Length(L), 'verse', 'verses') + '  ·  ' + SourceName(B, O) + '  ·  ' + FormatDateTime('yyyy-mm-dd', Now));
    Last := #1;
    for i := 0 to High(L) do
    begin
      if L[i].Book <> Last then begin W.BookHeading(L[i].Book); Last := L[i].Book; end;
      W.Entry(L[i]);
    end;
    try
      W.Save(FileName);
      Result := True;
    except
      on E: Exception do Result := False;
    end;
  finally
    W.Free;
  end;
end;

end.
