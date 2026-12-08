unit mkbibversion;
{$mode objfpc}{$H+}
{ The version of the desktop programs (mkbible, mkbiblet and the packages built from them).  The Android app's version is
  versionName in android/proof/app/build.gradle.kts: the two are kept the same.  tools/mkdeb.sh and installer/build-installer.bat
  read the constant below, so keep it as one line of the form name = 'number'; and do not write that pattern anywhere else in this file. }

interface

const
  MkVersion = '0.4.10';

implementation

end.
