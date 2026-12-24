// Show the output of generated scripts in the selected language.
// Die Ausgabe der erzeugten Skripte in der gewählten Sprache anzeigen.
unit ScriptMessages;

interface

// The generated scripts always write German, so their markers and exit handling stay the same
// and scripts created by older versions or in another language can be shown as well.
// Known lines are matched with the German texts of the keys "script.msg.*" and "script.error.*" in
// de-DE.json. These German texts must therefore stay identical to the script output.
// Unknown lines, for example Docker output, are returned unchanged.
// Die erzeugten Skripte schreiben immer Deutsch. Markierungen und Exitcodes bleiben damit
// gleich, und Skripte älterer Versionen oder aus einer anderen Sprache lassen sich ebenfalls anzeigen.
// Bekannte Zeilen werden über die deutschen Texte der Schlüssel "script.msg.*" und "script.error.*" in
// de-DE.json erkannt. Diese deutschen Texte müssen daher genau der Skriptausgabe entsprechen.
// Unbekannte Zeilen, zum Beispiel Docker-Ausgaben, bleiben unverändert.
function TranslateScriptText(const Text: string): string;
// Translate the known lines of a finished script log. Call this only after the script has ended.
// The log is for reading only; if it cannot be translated, the German file stays unchanged.
// Die bekannten Zeilen eines abgeschlossenen Skriptprotokolls übersetzen. Erst nach dem Skriptende aufrufen.
// Das Protokoll dient nur zum Lesen; lässt es sich nicht übersetzen, bleibt die deutsche Datei unverändert.
procedure TranslateScriptLogFile(const FileName: string);

implementation

uses
  Winapi.Windows, System.SysUtils, System.IOUtils, System.Generics.Collections, System.Generics.Defaults,
  AppLanguage, AppLogger;

const
  ScriptLanguageCode = 'de-DE';
  // Markers such as "FEHLER: " are always removed first, so the rest is matched as a whole line.
  // Markierungen wie "FEHLER: " werden immer zuerst abgetrennt, damit der Rest als ganze Zeile erkannt wird.
  PrefixKeys = 'script.msg.prefix.';
  MaxNesting = 4;
  MaxPrefixLength = 20;

type
  TScriptPattern = record
    Key: string;
    // Fixed text before, between and after the placeholders.
    // Fester Text vor, zwischen und nach den Platzhaltern.
    Parts: TArray<string>;
    FixedLength: Integer;
  end;

var
  Patterns: TArray<TScriptPattern>;
  PatternsLoaded: Boolean;

function SplitPlaceholders(const Value: string): TArray<string>;
var
  Rest: string;
  Position: Integer;
begin
  Result := nil;
  Rest := Value;
  repeat
    Position := Pos('%s', Rest);
    if Position = 0 then Break;
    Result := Result + [StringReplace(Copy(Rest, 1, Position - 1), '%%', '%', [rfReplaceAll])];
    Delete(Rest, 1, Position + 1);
  until False;
  Result := Result + [StringReplace(Rest, '%%', '%', [rfReplaceAll])];
end;

// Sort the patterns so the one with the most fixed text is tried first.
// Die Muster so sortieren, dass das mit dem meisten festen Text zuerst geprüft wird.
procedure LoadPatterns;
var
  Entry: TPair<string, string>;
  Pattern: TScriptPattern;
  Part: string;
begin
  PatternsLoaded := True;
  Patterns := nil;
  for Entry in ReadLanguageTexts(ScriptLanguageCode) do
  begin
    if not Entry.Key.StartsWith('script.msg.') and not Entry.Key.StartsWith('script.error.') then Continue;
    Pattern.Key := Entry.Key;
    Pattern.Parts := SplitPlaceholders(Entry.Value);
    Pattern.FixedLength := 0;
    for Part in Pattern.Parts do
      Inc(Pattern.FixedLength, Length(Part));
    Patterns := Patterns + [Pattern];
  end;
  TArray.Sort<TScriptPattern>(Patterns, TComparer<TScriptPattern>.Construct(
    function(const Left, Right: TScriptPattern): Integer
    begin
      Result := Ord(Right.Key.StartsWith(PrefixKeys)) - Ord(Left.Key.StartsWith(PrefixKeys));
      if Result = 0 then Result := Right.FixedLength - Left.FixedLength;
      if Result = 0 then Result := CompareStr(Left.Key, Right.Key);
    end));
end;

function MatchPattern(const Line: string; const Parts: TArray<string>; out Values: TArray<string>): Boolean;
var
  I, Start, Position: Integer;
begin
  Values := nil;
  if Length(Parts) = 1 then Exit(Line = Parts[0]);
  Result := False;
  if (Parts[0] <> '') and not Line.StartsWith(Parts[0]) then Exit;
  Start := Length(Parts[0]) + 1;
  for I := 1 to High(Parts) do
  begin
    if I < High(Parts) then
      Position := Pos(Parts[I], Line, Start)
    else
    begin
      Position := Length(Line) - Length(Parts[I]) + 1;
      if (Position < 1) or (Copy(Line, Position, MaxInt) <> Parts[I]) then Exit;
    end;
    if Position <= Start then Exit;
    Values := Values + [Copy(Line, Start, Position - Start)];
    Start := Position + Length(Parts[I]);
  end;
  Result := True;
end;

function TryTranslateLine(const Line: string; Nesting: Integer; out Translated: string): Boolean;
var
  Pattern: TScriptPattern;
  Values, Target: TArray<string>;
  Value: string;
  I, Position: Integer;
begin
  Translated := Line;
  Result := False;
  if (Line = '') or (Nesting > MaxNesting) then Exit;
  for Pattern in Patterns do
  begin
    if not MatchPattern(Line, Pattern.Parts, Values) then Continue;
    Target := SplitPlaceholders(Tr(Pattern.Key));
    if Length(Target) <> Length(Pattern.Parts) then Continue;
    Translated := Target[0];
    for I := 0 to High(Values) do
    begin
      // An inserted value can be a known message itself, such as the failed step.
      // Ein eingesetzter Wert kann selbst eine bekannte Meldung sein, etwa der fehlgeschlagene Schritt.
      TryTranslateLine(Values[I], Nesting + 1, Value);
      Translated := Translated + Value + Target[I + 1];
    end;
    Exit(True);
  end;
  // Keep another short prefix, such as the warning prefix of a non-German Windows, and translate the rest.
  // Ein anderes kurzes Präfix, etwa das Warnungspräfix eines nicht deutschen Windows, behalten und den Rest übersetzen.
  Position := Pos(': ', Line);
  if (Position > 1) and (Position <= MaxPrefixLength) and
     TryTranslateLine(Copy(Line, Position + 2, MaxInt), Nesting + 1, Value) then
  begin
    Translated := Copy(Line, 1, Position + 1) + Value;
    Exit(True);
  end;
  if Line.EndsWith('.') and TryTranslateLine(Copy(Line, 1, Length(Line) - 1), Nesting + 1, Value) then
  begin
    Translated := Value + '.';
    Result := True;
  end;
end;

function TranslateScriptText(const Text: string): string;
var
  Start, Finish: Integer;
  Translated: string;
begin
  // German output is shown exactly as written by the script.
  // Deutsche Ausgabe genau so anzeigen, wie das Skript sie geschrieben hat.
  if (Text = '') or SameText(CurrentLanguageCode, ScriptLanguageCode) then Exit(Text);
  if not PatternsLoaded then LoadPatterns;
  Result := '';
  Start := 1;
  while Start <= Length(Text) do
  begin
    Finish := Start;
    while (Finish <= Length(Text)) and not CharInSet(Text[Finish], [#10, #13]) do
      Inc(Finish);
    TryTranslateLine(Copy(Text, Start, Finish - Start), 1, Translated);
    Result := Result + Translated;
    while (Finish <= Length(Text)) and CharInSet(Text[Finish], [#10, #13]) do
    begin
      Result := Result + Text[Finish];
      Inc(Finish);
    end;
    Start := Finish;
  end;
end;

procedure TranslateScriptLogFile(const FileName: string);
var
  Bytes: TBytes;
  Encoding: TEncoding;
  PreambleLength: Integer;
  Text, Translated, StagedFile: string;
begin
  if SameText(CurrentLanguageCode, ScriptLanguageCode) or not FileExists(FileName) then Exit;
  StagedFile := '';
  try
    try
      Bytes := TFile.ReadAllBytes(FileName);
      // Only rewrite logs with a byte order mark, as written by Start-Transcript, so the encoding is certain.
      // Nur Protokolle mit Bytereihenfolge-Markierung wie von Start-Transcript neu schreiben, damit die Kodierung feststeht.
      Encoding := nil;
      PreambleLength := TEncoding.GetBufferEncoding(Bytes, Encoding, TEncoding.ANSI);
      if PreambleLength = 0 then Exit;
      Text := Encoding.GetString(Bytes, PreambleLength, Length(Bytes) - PreambleLength);
      Translated := TranslateScriptText(Text);
      if Translated = Text then Exit;
      StagedFile := FileName + '.' + TPath.GetRandomFileName;
      TFile.WriteAllBytes(StagedFile, Encoding.GetPreamble + Encoding.GetBytes(Translated));
      if not MoveFileEx(PChar(StagedFile), PChar(FileName),
        MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then RaiseLastOSError;
    except
      on E: Exception do
        LogWarning('Script log could not be translated: ' + E.Message);
    end;
  finally
    if (StagedFile <> '') and FileExists(StagedFile) then System.SysUtils.DeleteFile(StagedFile);
  end;
end;

end.
