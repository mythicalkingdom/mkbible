Unit MKBibSqlLd;     {Load the SQLite library at run time, trying two names}

{$MODE OBJFPC}{$H+}
{$WARN SYMBOL_DEPRECATED OFF}

{
  FPC's InitialiseSQLite raises an exception when the library it is asked for is not there, instead of returning 0.
  The first name of a pair was therefore the only one ever tried: libsqlite3.so.0 before libsqlite3.so (an Android
  app ships libsqlite3.so only) and sqlite3.dll before Windows' own winsqlite3.dll.  This unit catches that.
}

Interface

Function LoadSqlite2(Const First, Second: String): Boolean;
  {True when SQLite loaded: the first name is tried, then the second}

Implementation

Uses sqlite3dyn;

Function TryOne(Const Name: String): Boolean;
  Begin
  Result := False;
  Try
    Result := InitialiseSQLite(Name) > 0;
  Except
    Result := False;
  End;
  End;

Function LoadSqlite2(Const First, Second: String): Boolean;
  Begin
  Result := TryOne(First);
  If Not Result Then Result := TryOne(Second);
  End;

End.
