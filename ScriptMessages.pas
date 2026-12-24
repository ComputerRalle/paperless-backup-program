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
// Translate the known lines of a script log. Call this only after the result of the script has been read.
// Logs are for reading only; a log that is still in use or cannot be translated stays German.
// Die bekannten Zeilen eines Skriptprotokolls übersetzen. Erst aufrufen, wenn das Skriptergebnis gelesen ist.
// Protokolle dienen nur zum Lesen; ein noch benutztes oder nicht übersetzbares Protokoll bleibt deutsch.
procedure TranslateScriptLogFile(const FileName: string);

implementation

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.Generics.Collections, System.Generics.Defaults,
  AppLanguage, AppLogger;

const
  ScriptLanguageCode = 'de-DE';
  // Markers such as "FEHLER: " are always removed first, so the rest is matched as a whole line.
  // Markierungen wie "FEHLER: " werden immer zuerst abgetrennt, damit der Rest als ganze Zeile erkannt wird.
  PrefixKeys = 'script.msg.prefix.';
  ExitCodeKeys = 'script.msg.exitCode';
  MaxNesting = 4;
  MaxJoinedLength = 2000;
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
  Result := False;
  // Compare one character first; long logs have thousands of lines that match no pattern.
  // Zuerst ein Zeichen vergleichen; lange Protokolle haben Tausende Zeilen ohne passendes Muster.
  if (Line = '') or ((Parts[0] <> '') and (Line[1] <> Parts[0][1])) then Exit;
  I := High(Parts);
  if (Parts[I] <> '') and (Line[Length(Line)] <> Parts[I][Length(Parts[I])]) then Exit;
  Values := nil;
  if I = 0 then Exit(Line = Parts[0]);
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

function TryTranslateLine(const Line: string; Nesting: Integer; out Translated: string): Boolean; forward;

function TryTranslateMessage(const Line: string; Nesting: Integer; out Translated: string): Boolean;
var
  Values, Target: TArray<string>;
  Key, Value: string;
  Index, I, ExitCode: Integer;
begin
  Translated := Line;
  Result := False;
  for Index := 0 to High(Patterns) do
  begin
    if not MatchPattern(Line, Patterns[Index].Parts, Values) then Continue;
    Key := Patterns[Index].Key;
    // Several joined messages are not one message with an exit code.
    // Mehrere aneinandergehängte Meldungen sind nicht eine Meldung mit Exitcode.
    if Key.StartsWith(ExitCodeKeys) and not TryStrToInt(Values[High(Values)], ExitCode) then Continue;
    Target := SplitPlaceholders(Tr(Key));
    if Length(Target) <> Length(Values) + 1 then Continue;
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
end;

// Translate messages that a script has joined with spaces, such as all errors of a failed rollback.
// Unknown sentences in between, for example from Windows, are kept.
// Meldungen übersetzen, die ein Skript mit Leerzeichen verbunden hat, etwa alle Fehler einer misslungenen Rückkehr.
// Unbekannte Sätze dazwischen, zum Beispiel von Windows, bleiben erhalten.
function TryTranslateSentences(const Line: string; Nesting: Integer; out Translated: string): Boolean;
var
  Ends: TArray<Integer>;
  Start, Finish, I, First: Integer;
  Value: string;
  Found: Boolean;
begin
  Translated := '';
  Result := False;
  if Length(Line) > MaxJoinedLength then Exit;
  // A sentence ends before a space, but an exit code in brackets still belongs to it.
  // Ein Satz endet vor einem Leerzeichen, ein Exitcode in Klammern gehört aber noch dazu.
  for Finish := 1 to Length(Line) - 1 do
    if CharInSet(Line[Finish], ['.', ')']) and (Line[Finish + 1] = ' ') and
       (Copy(Line, Finish + 2, 1) <> '(') then Ends := Ends + [Finish];
  if Ends = nil then Exit;
  Ends := Ends + [Length(Line)];
  Start := 1;
  First := 0;
  while First <= High(Ends) do
  begin
    Found := False;
    for I := First to High(Ends) do
    begin
      if (Start = 1) and (I = High(Ends)) then Break;
      Found := TryTranslateMessage(Copy(Line, Start, Ends[I] - Start + 1), Nesting, Value);
      if Found then
      begin
        First := I;
        Result := True;
        Break;
      end;
    end;
    if not Found then Value := Copy(Line, Start, Ends[First] - Start + 1);
    Translated := Translated + Value;
    if First < High(Ends) then Translated := Translated + ' ';
    Start := Ends[First] + 2;
    Inc(First);
  end;
end;

function TryTranslateLine(const Line: string; Nesting: Integer; out Translated: string): Boolean;
var
  Value: string;
  Position: Integer;
begin
  Translated := Line;
  Result := False;
  if (Line = '') or (Nesting > MaxNesting) then Exit;
  if TryTranslateMessage(Line, Nesting, Translated) then Exit(True);
  // Keep another short prefix, such as the warning prefix of a non-German Windows, and translate the rest.
  // Ein anderes kurzes Präfix, etwa das Warnungspräfix eines nicht deutschen Windows, behalten und den Rest übersetzen.
  Position := Pos(': ', Line);
  if (Position > 1) and (Position <= MaxPrefixLength) and
     TryTranslateLine(Copy(Line, Position + 2, MaxInt), Nesting + 1, Value) then
  begin
    Translated := Copy(Line, 1, Position + 1) + Value;
    Exit(True);
  end;
  if Line.EndsWith('.') and TryTranslateMessage(Copy(Line, 1, Length(Line) - 1), Nesting, Value) then
  begin
    Translated := Value + '.';
    Exit(True);
  end;
  if TryTranslateSentences(Line, Nesting, Value) then
  begin
    Translated := Value;
    Result := True;
  end;
end;

// Check for the "yyyy-mm-ddThh:nn:ss " at the start of each line in the backup logs.
// Auf "yyyy-mm-ddThh:nn:ss " am Anfang jeder Zeile der Backup-Protokolle prüfen.
function StartsWithTimestamp(const Line: string): Boolean;
const
  Mask = '0000-00-00T00:00:00 ';
var
  I: Integer;
begin
  Result := Length(Line) > Length(Mask);
  if Result then
    for I := 1 to Length(Mask) do
      if ((Mask[I] = '0') and not CharInSet(Line[I], ['0'..'9'])) or
         ((Mask[I] <> '0') and (Line[I] <> Mask[I])) then Exit(False);
end;

// Position of the message after a timestamp, a step marker or PowerShell's own error prefix.
// Position der Meldung nach Zeitstempel, Schrittmarkierung oder PowerShell-eigenem Fehlerpräfix.
function LogMessageStart(const Line: string): Integer;
const
  Markers: array[0..1] of string = ('PAPERLESS_STEP:', 'PAPERLESS_ERROR:');
  TimestampLength = 20;
  TerminatingStart = 'TerminatingError(';
  TerminatingEnd = '): "';
var
  Marker: string;
  Position: Integer;
begin
  Result := 1;
  for Marker in Markers do
    if Line.StartsWith(Marker) then Exit(Length(Marker) + 1);
  if StartsWithTimestamp(Line) then Exit(TimestampLength + 1);
  // Start-Transcript writes, for example: PS>TerminatingError(): "message"
  // Start-Transcript schreibt zum Beispiel: PS>TerminatingError(): "Meldung"
  Position := Pos(TerminatingStart, Line);
  if (Position < 1) or (Position > MaxPrefixLength) then Exit;
  Position := Pos(TerminatingEnd, Line, Position);
  if Position > 0 then Result := Position + Length(TerminatingEnd);
end;

function TranslateLogLine(const Line: string; LineNumber: Integer): string;
const
  // The head of a server restore log; elsewhere such lines can be Docker output.
  // Der Kopf eines Protokolls der Server-Wiederherstellung; sonst können solche Zeilen von Docker stammen.
  HeadLines = 3;
  HeadLabels: array[0..1] of string = ('Backup: ', 'Status: ');
  HeadKeys: array[0..1] of string = ('script.log.backup', 'script.log.status');
var
  I, Start: Integer;
  Value, Translated, Quote: string;
begin
  if LineNumber <= HeadLines then
    for I := Low(HeadLabels) to High(HeadLabels) do
      if Line.StartsWith(HeadLabels[I]) then
      begin
        TryTranslateLine(Copy(Line, Length(HeadLabels[I]) + 1, MaxInt), 1, Translated);
        Exit(TrFmt(HeadKeys[I], [Translated]));
      end;
  Start := LogMessageStart(Line);
  Value := Copy(Line, Start, MaxInt);
  Quote := '';
  if (Start > 1) and (Line[Start - 1] = '"') and Value.EndsWith('"') then
  begin
    Quote := '"';
    Delete(Value, Length(Value), 1);
  end;
  TryTranslateLine(Value, 1, Translated);
  Result := Copy(Line, 1, Start - 1) + Translated + Quote;
end;

function TranslateLines(const Text: string; IsLog: Boolean): string;
var
  Start, Finish, LineNumber: Integer;
  Translated: string;
begin
  // German output is shown exactly as written by the script.
  // Deutsche Ausgabe genau so anzeigen, wie das Skript sie geschrieben hat.
  if (Text = '') or SameText(CurrentLanguageCode, ScriptLanguageCode) then Exit(Text);
  if not PatternsLoaded then LoadPatterns;
  Result := '';
  Start := 1;
  LineNumber := 0;
  while Start <= Length(Text) do
  begin
    Finish := Start;
    while (Finish <= Length(Text)) and not CharInSet(Text[Finish], [#10, #13]) do
      Inc(Finish);
    Inc(LineNumber);
    if IsLog then
      Translated := TranslateLogLine(Copy(Text, Start, Finish - Start), LineNumber)
    else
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

function TranslateScriptText(const Text: string): string;
begin
  Result := TranslateLines(Text, False);
end;

procedure TranslateScriptLogFile(const FileName: string);
var
  Stream: TFileStream;
  Bytes: TBytes;
  Encoding, StrictUtf8: TEncoding;
  PreambleLength: Integer;
  Text, Translated: string;
begin
  if SameText(CurrentLanguageCode, ScriptLanguageCode) or not FileExists(FileName) then Exit;
  StrictUtf8 := nil;
  try
    try
      // Exclusive access: a log that a script is still writing is left alone, and no new line can get lost.
      // Exklusiver Zugriff: Ein noch beschriebenes Protokoll bleibt unberührt, und keine neue Zeile geht verloren.
      Stream := TFileStream.Create(FileName, fmOpenReadWrite or fmShareExclusive);
      try
        if Stream.Size = 0 then Exit;
        SetLength(Bytes, Stream.Size);
        Stream.ReadBuffer(Bytes, Length(Bytes));
        // Without a byte order mark the server logs are UTF-8; anything else raises an error and is kept.
        // Ohne Bytereihenfolge-Markierung sind Serverprotokolle UTF-8; anderes löst einen Fehler aus und bleibt.
        StrictUtf8 := TUTF8Encoding.Create(CP_UTF8, MB_ERR_INVALID_CHARS, 0);
        Encoding := nil;
        PreambleLength := TEncoding.GetBufferEncoding(Bytes, Encoding, StrictUtf8);
        Text := Encoding.GetString(Bytes, PreambleLength, Length(Bytes) - PreambleLength);
        Translated := TranslateLines(Text, True);
        if Translated = Text then Exit;
        Bytes := Copy(Bytes, 0, PreambleLength) + Encoding.GetBytes(Translated);
        // Reserve the space first, so a full disk cannot leave a half-written log.
        // Zuerst den Platz reservieren, damit ein voller Datenträger kein halbes Protokoll hinterlässt.
        if Length(Bytes) > Stream.Size then Stream.Size := Length(Bytes);
        Stream.Position := 0;
        Stream.WriteBuffer(Bytes, Length(Bytes));
        Stream.Size := Length(Bytes);
      finally
        Stream.Free;
      end;
    except
      on E: Exception do
        LogWarning('Script log could not be translated: ' + E.Message);
    end;
  finally
    StrictUtf8.Free;
  end;
end;

end.
