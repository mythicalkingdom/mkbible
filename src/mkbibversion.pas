unit mkbibversion;
{$mode objfpc}{$H+}
{ The version of the desktop programs (mkbible, mkbiblet and the packages built from them).  The Android app's version is
  versionName in android/proof/app/build.gradle.kts: the two are kept the same.  tools/mkdeb.sh and installer/build-installer.bat
  read this line, so keep it in the form  MkVersion = 'x.y.z'; }

interface

const
  MkVersion = '0.4.5';

implementation

end.
