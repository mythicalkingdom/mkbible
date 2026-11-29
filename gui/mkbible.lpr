program mkbible;
{$mode objfpc}{$H+}
{$IFDEF WINDOWS}{$APPTYPE GUI}{$ENDIF}      { a window program: without it Windows opens a console window next to the reader }
{ mkbible - a GUI Bible reader (Lazarus / LCL, BGRABitmap and BGRAControls) on the same Bible objects as the
  text mode reader, mkbiblet.  A simple, modern look: pop-up book picker, a centered reading column, light and dark. }
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, bgracontrols, uMain;

{$R *.res}

begin
  RequireDerivedFormResource := False;
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
