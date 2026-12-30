// --------------------------------------------------------------
// Paperless Backup Program / Paperless Backup Programm
//
// Copyright (C) 2025-2026 Ralf-Peter Kleinert (#ComputerRalle / DIGITAL-easy)
// Website: https://ralf-peter-kleinert.de
// Website: https://computerralle.de
// YouTube: https://www.youtube.com/@ComputerRalle
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.fsf.org/licenses/>
// or check LICENSE.txt in this repository.
// --------------------------------------------------------------

// Language files: UTF-8 JSON files. de-DE, en-US and ko-KR are embedded in the EXE as resources
// (LanguageFiles.rc), so the program stays a single file. When the installation folder exists, they are
// written to its "lang" folder. A file there is read first; without it, or for keys it lacks, the embedded text is used.
// Screen texts are read with Tr('key'); missing keys fall back to en-US, then to the key itself.
// Sprachdateien: UTF-8-JSON-Dateien. de-DE, en-US und ko-KR sind als Ressourcen in der EXE enthalten
// (LanguageFiles.rc), damit das Programm eine einzelne Datei bleibt. Sobald der Installationsordner existiert,
// werden sie in dessen Ordner "lang" geschrieben. Eine Datei dort wird zuerst gelesen; fehlt sie oder
// fehlt darin ein Schlüssel, gilt der eingebettete Text.
// Bildschirmtexte werden mit Tr('Schlüssel') gelesen; fehlende Schlüssel fallen auf en-US, dann auf den Schlüssel zurück.
unit AppLanguage;

interface

uses
  System.Generics.Collections;

type
  // Code and native name of an installed language file.
  // Code und Eigenname einer vorhandenen Sprachdatei.
  TLanguageInfo = record
    Code: string;
    Name: string;
  end;

const
  // en-US is the reference language and must always contain every key.
  // en-US ist die Referenzsprache und muss immer alle Schlüssel enthalten.
  FallbackLanguageCode = 'en-US';
  LanguageFolderName = 'lang';
  LanguageSettingsFileName = 'Sprache.ini';
  // Records which embedded files were last written to the lang folder.
  // Hält fest, welcher Stand der eingebetteten Dateien zuletzt in den Ordner lang geschrieben wurde.
  LanguageStampFileName = 'Sprachstand.txt';
  // Languages embedded in the EXE. Each needs a line in LanguageFiles.rc.
  // In die EXE eingebettete Sprachen. Jede braucht eine Zeile in LanguageFiles.rc.
  EmbeddedLanguageCodes: array[0..2] of string = ('de-DE', 'en-US', 'ko-KR');

// Load the saved language, or on first start the Windows display language.
// Uses the lang folder of the saved or default installation folder if that folder exists.
// Gespeicherte Sprache laden, beim ersten Start die Windows-Anzeigesprache.
// Nutzt den Ordner lang des gespeicherten oder Standard-Installationsordners, wenn dieser existiert.
procedure InitLanguage;
// Use <InstallationFolder>\lang and write the embedded files there when they are missing or older.
// Creates nothing if the installation folder itself does not exist yet. Errors are ignored:
// the embedded texts are then used.
// <Installationsordner>\lang verwenden und die eingebetteten Dateien dorthin schreiben, wenn sie fehlen
// oder älter sind. Legt nichts an, solange der Installationsordner selbst noch nicht existiert.
// Fehler werden ignoriert; dann gelten die eingebetteten Texte.
procedure PrepareLanguageFiles(const InstallationFolder: string);
// Load a language and save it as the user's choice. False if the file is missing or invalid.
// Eine Sprache laden und als Benutzerwahl speichern. False bei fehlender oder ungültiger Datei.
function SetLanguage(const Code: string): Boolean;
// True if the user has already chosen a language that is still available.
// True, wenn der Benutzer bereits eine weiterhin vorhandene Sprache gewählt hat.
function LanguageChosen: Boolean;
function CurrentLanguageCode: string;
function Tr(const Key: string): string;
function TrFmt(const Key: string; const Args: array of const): string;
// Languages whose JSON file is present, sorted by code.
// Sprachen mit vorhandener JSON-Datei, nach Code sortiert.
function AvailableLanguages: TArray<TLanguageInfo>;
// All texts of one language file, independent of the selected language.
// Alle Texte einer Sprachdatei, unabhängig von der gewählten Sprache.
function ReadLanguageTexts(const Code: string): TArray<TPair<string, string>>;
function DetectWindowsLanguageCode: string;
function LanguageFolder: string;
function LanguageSettingsFile: string;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON, System.IniFiles,
  System.Generics.Defaults, System.Hash, Winapi.Windows, AppConfig;

const
  IniSectionLanguage = 'Sprache';
  IniKeyLanguageCode = 'Code';

var
  CurrentStrings: TDictionary<string, string>;
  FallbackStrings: TDictionary<string, string>;
  CurrentCode: string;
  // Installation folder whose lang folder is used; empty until it is known to exist.
  // Installationsordner, dessen Ordner lang genutzt wird; leer, solange er nicht sicher existiert.
  LanguageBaseFolder: string;

// Accept only codes like "de-DE" so a saved value cannot point outside the language folder.
// Nur Codes wie "de-DE" annehmen, damit ein gespeicherter Wert nicht aus dem Sprachordner zeigt.
function IsValidLanguageCode(const Code: string): Boolean;
var
  C: Char;
begin
  Result := (Length(Code) >= 2) and (Length(Code) <= 15);
  if not Result then Exit;
  for C in Code do
    if not (CharInSet(C, ['a'..'z', 'A'..'Z', '0'..'9', '-'])) then
      Exit(False);
end;

function LanguageFolder: string;
begin
  if LanguageBaseFolder = '' then
    Result := ''
  else
    Result := TPath.Combine(LanguageBaseFolder, LanguageFolderName);
end;

function IsEmbeddedLanguage(const Code: string): Boolean;
var
  Embedded: string;
begin
  for Embedded in EmbeddedLanguageCodes do
    if SameText(Embedded, Code) then Exit(True);
  Result := False;
end;

// Resource name in LanguageFiles.rc, e.g. LANG_DE_DE for de-DE.
// Ressourcenname in LanguageFiles.rc, z. B. LANG_DE_DE für de-DE.
function LanguageResourceName(const Code: string): string;
begin
  Result := 'LANG_' + UpperCase(StringReplace(Code, '-', '_', [rfReplaceAll]));
end;

// Raw bytes of an embedded language file. Empty if it is not embedded.
// Rohdaten einer eingebetteten Sprachdatei. Leer, wenn sie nicht eingebettet ist.
function EmbeddedLanguageBytes(const Code: string): TBytes;
var
  Stream: TResourceStream;
  Name: string;
begin
  Result := nil;
  if not IsEmbeddedLanguage(Code) then Exit;
  Name := LanguageResourceName(Code);
  if FindResource(HInstance, PChar(Name), RT_RCDATA) = 0 then Exit;
  Stream := TResourceStream.Create(HInstance, Name, RT_RCDATA);
  try
    SetLength(Result, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Result[0], Stream.Size);
  finally
    Stream.Free;
  end;
end;

// Fingerprint of all embedded files. It changes whenever a new EXE brings changed texts.
// Fingerabdruck aller eingebetteten Dateien. Er ändert sich, sobald eine neue EXE geänderte Texte mitbringt.
function EmbeddedLanguageStamp: string;
var
  Hash: THashSHA2;
  Code: string;
  Bytes: TBytes;
begin
  Hash := THashSHA2.Create;
  for Code in EmbeddedLanguageCodes do
  begin
    Bytes := EmbeddedLanguageBytes(Code);
    Hash.Update(TEncoding.UTF8.GetBytes(Code + ':' + IntToStr(Length(Bytes)) + ';'));
    if Length(Bytes) > 0 then Hash.Update(Bytes);
  end;
  Result := Hash.HashAsString;
end;

// Stored per user under LOCALAPPDATA, so it is readable before the installation path is chosen.
// Pro Benutzer unter LOCALAPPDATA gespeichert, damit sie vor der Wahl des Installationspfads lesbar ist.
function LanguageSettingsFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) +
    AppDataFolderName + PathDelim + LanguageSettingsFileName;
end;

function LanguageFilePath(const Code: string): string;
begin
  if LanguageFolder = '' then
    Result := ''
  else
    Result := TPath.Combine(LanguageFolder, Code + '.json');
end;

function LanguageFileExists(const Code: string): Boolean;
var
  FileName: string;
begin
  FileName := LanguageFilePath(Code);
  Result := (FileName <> '') and FileExists(FileName);
end;

// True if the language can be loaded from the lang folder or from the EXE.
// True, wenn die Sprache aus dem Ordner lang oder aus der EXE geladen werden kann.
function LanguageAvailable(const Code: string): Boolean;
begin
  Result := IsValidLanguageCode(Code) and (IsEmbeddedLanguage(Code) or LanguageFileExists(Code));
end;

// Parse JSON text into an object. Returns nil if it is not a JSON object.
// JSON-Text in ein Objekt umwandeln. Liefert nil, wenn es kein JSON-Objekt ist.
function ParseLanguageContent(Content: string): TJSONObject;
var
  Value: TJSONValue;
begin
  Result := nil;
  // Tolerate a UTF-8 byte order mark written by some editors.
  // Ein von manchen Editoren geschriebenes UTF-8-BOM tolerieren.
  if (Content <> '') and (Content[1] = #$FEFF) then Delete(Content, 1, 1);
  try
    Value := TJSONObject.ParseJSONValue(Content);
  except
    Exit;
  end;
  if Value is TJSONObject then
    Result := TJSONObject(Value)
  else
    Value.Free;
end;

// Parse the copy of a language in the EXE. Returns nil if there is none.
// Die Kopie einer Sprache in der EXE parsen. Liefert nil, wenn es keine gibt.
function ReadEmbeddedLanguageRoot(const Code: string): TJSONObject;
var
  Bytes: TBytes;
begin
  Result := nil;
  Bytes := EmbeddedLanguageBytes(Code);
  if Length(Bytes) = 0 then Exit;
  try
    Result := ParseLanguageContent(TEncoding.UTF8.GetString(Bytes));
  except
    Result := nil;
  end;
end;

// Read and parse a language: first the file in the lang folder, then the copy in the EXE.
// Returns nil if neither is a valid JSON object.
// Eine Sprache lesen und parsen: zuerst die Datei im Ordner lang, dann die Kopie in der EXE.
// Liefert nil, wenn keine von beiden ein gültiges JSON-Objekt ist.
function ReadLanguageRoot(const Code: string): TJSONObject;
begin
  Result := nil;
  if not IsValidLanguageCode(Code) then Exit;
  if LanguageFileExists(Code) then
  begin
    try
      Result := ParseLanguageContent(TFile.ReadAllText(LanguageFilePath(Code), TEncoding.UTF8));
    except
      Result := nil;
    end;
    if Result <> nil then Exit;
  end;
  Result := ReadEmbeddedLanguageRoot(Code);
end;

procedure PrepareLanguageFiles(const InstallationFolder: string);
var
  Folder, StampFile, Stamp, OldStamp, Code: string;
  Bytes: TBytes;
  Missing: Boolean;
begin
  if (InstallationFolder = '') or not DirectoryExists(InstallationFolder) then Exit;
  LanguageBaseFolder := ExcludeTrailingPathDelimiter(InstallationFolder);
  Folder := LanguageFolder;
  StampFile := TPath.Combine(Folder, LanguageStampFileName);
  try
    Stamp := EmbeddedLanguageStamp;
    OldStamp := '';
    if FileExists(StampFile) then
      OldStamp := Trim(TFile.ReadAllText(StampFile, TEncoding.UTF8));
    Missing := False;
    for Code in EmbeddedLanguageCodes do
      if not LanguageFileExists(Code) then Missing := True;
    if (OldStamp = Stamp) and not Missing then Exit;
    ForceDirectories(Folder);
    // Write the files of this EXE. Other files in the folder, e.g. an added language, stay as they are.
    // Die Dateien dieser EXE schreiben. Andere Dateien im Ordner, z. B. eine ergänzte Sprache, bleiben unverändert.
    for Code in EmbeddedLanguageCodes do
    begin
      Bytes := EmbeddedLanguageBytes(Code);
      if Length(Bytes) > 0 then
        TFile.WriteAllBytes(LanguageFilePath(Code), Bytes);
    end;
    TFile.WriteAllText(StampFile, Stamp, TEncoding.ASCII);
  except
    // The embedded texts are used when the folder cannot be written.
    // Kann der Ordner nicht beschrieben werden, gelten die eingebetteten Texte.
  end;
end;

// Add the texts of the "strings" object to Target and free Root. Non-string values are ignored.
// Die Texte des Objekts "strings" in Target übernehmen und Root freigeben. Nicht-Text-Werte werden ignoriert.
function AddLanguageTexts(Root: TJSONObject; Target: TDictionary<string, string>): Boolean;
var
  StringsValue: TJSONValue;
  Pair: TJSONPair;
begin
  Result := False;
  if Root = nil then Exit;
  try
    StringsValue := Root.GetValue('strings');
    if not (StringsValue is TJSONObject) then Exit;
    for Pair in TJSONObject(StringsValue) do
      if Pair.JsonValue is TJSONString then
        Target.AddOrSetValue(Pair.JsonString.Value, Pair.JsonValue.Value);
    Result := True;
  finally
    Root.Free;
  end;
end;

// Load the texts of a language. The file in the lang folder overrides the texts in the EXE, so keys missing
// in an older file still have a text, e.g. when the folder cannot be written.
// Die Texte einer Sprache laden. Die Datei im Ordner lang hat Vorrang vor den Texten in der EXE. Fehlen in einer
// älteren Datei Schlüssel, z. B. weil der Ordner nicht beschreibbar ist, gibt es dafür trotzdem einen Text.
function LoadLanguageFile(const Code: string; Target: TDictionary<string, string>): Boolean;
begin
  Target.Clear;
  Result := AddLanguageTexts(ReadEmbeddedLanguageRoot(Code), Target);
  if AddLanguageTexts(ReadLanguageRoot(Code), Target) then
    Result := True;
end;

function ReadLanguageTexts(const Code: string): TArray<TPair<string, string>>;
var
  Texts: TDictionary<string, string>;
begin
  Result := nil;
  Texts := TDictionary<string, string>.Create;
  try
    if LoadLanguageFile(Code, Texts) then
      Result := Texts.ToArray;
  finally
    Texts.Free;
  end;
end;

// Map the Windows UI language to a supported code. Regional variants use the main language.
// Die Windows-Anzeigesprache einem unterstützten Code zuordnen. Regionale Varianten nutzen die Hauptsprache.
function DetectWindowsLanguageCode: string;
begin
  case GetUserDefaultUILanguage and $3FF of
    LANG_GERMAN: Result := 'de-DE';
    LANG_KOREAN: Result := 'ko-KR';
    LANG_JAPANESE: Result := 'ja-JP';
  else
    Result := FallbackLanguageCode;
  end;
end;

function ReadSavedLanguageCode: string;
var
  Ini: TMemIniFile;
begin
  Result := '';
  if not FileExists(LanguageSettingsFile) then Exit;
  try
    Ini := TMemIniFile.Create(LanguageSettingsFile, TEncoding.UTF8);
    try
      Result := Ini.ReadString(IniSectionLanguage, IniKeyLanguageCode, '').Trim;
    finally
      Ini.Free;
    end;
  except
    Result := '';
  end;
end;

procedure SaveLanguageCode(const Code: string);
var
  Ini: TMemIniFile;
begin
  ForceDirectories(ExtractFilePath(LanguageSettingsFile));
  Ini := TMemIniFile.Create(LanguageSettingsFile, TEncoding.UTF8);
  try
    Ini.WriteString(IniSectionLanguage, IniKeyLanguageCode, Code);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

// Load Code as current language; en-US is used when the file is missing or invalid.
// Code als aktuelle Sprache laden; bei fehlender oder ungültiger Datei gilt en-US.
function LoadCurrent(const Code: string): Boolean;
begin
  if SameText(Code, FallbackLanguageCode) then
    Result := FallbackStrings.Count > 0
  else
    Result := LoadLanguageFile(Code, CurrentStrings);
  if Result and SameText(Code, FallbackLanguageCode) then
    CurrentCode := FallbackLanguageCode
  else if Result then
    CurrentCode := Code
  else
  begin
    CurrentStrings.Clear;
    CurrentCode := FallbackLanguageCode;
  end;
end;

procedure InitLanguage;
var
  Code, Folder: string;
begin
  try
    Folder := LoadInstallationFolder;
  except
    // An invalid saved path is reported later by the main window.
    // Ein ungültiger gespeicherter Pfad wird später vom Hauptfenster gemeldet.
    Folder := DefaultInstallationFolder;
  end;
  PrepareLanguageFiles(Folder);
  LoadLanguageFile(FallbackLanguageCode, FallbackStrings);
  Code := ReadSavedLanguageCode;
  if not IsValidLanguageCode(Code) then
    Code := DetectWindowsLanguageCode;
  LoadCurrent(Code);
end;

function SetLanguage(const Code: string): Boolean;
begin
  Result := LanguageAvailable(Code) and LoadCurrent(Code);
  if not Result then Exit;
  try
    SaveLanguageCode(CurrentCode);
  except
    // The language stays active for this session even if it cannot be saved.
    // Die Sprache bleibt für diese Sitzung aktiv, auch wenn sie nicht gespeichert werden kann.
  end;
end;

function LanguageChosen: Boolean;
var
  Code: string;
begin
  Code := ReadSavedLanguageCode;
  Result := LanguageAvailable(Code);
end;

function CurrentLanguageCode: string;
begin
  Result := CurrentCode;
end;

function Tr(const Key: string): string;
begin
  if (CurrentCode <> FallbackLanguageCode) and CurrentStrings.TryGetValue(Key, Result) then Exit;
  if FallbackStrings.TryGetValue(Key, Result) then Exit;
  // Show the key so a missing text is visible during testing.
  // Den Schlüssel anzeigen, damit ein fehlender Text beim Testen auffällt.
  Result := Key;
end;

// A broken placeholder in a translation must not stop the program.
// Ein fehlerhafter Platzhalter in einer Übersetzung darf das Programm nicht anhalten.
function TrFmt(const Key: string; const Args: array of const): string;
var
  Pattern: string;
begin
  Pattern := Tr(Key);
  try
    Result := Format(Pattern, Args);
  except
    on EConvertError do
      Result := Pattern;
  end;
end;

function AvailableLanguages: TArray<TLanguageInfo>;
var
  Codes: TList<string>;
  Code, FileName: string;
  Info: TLanguageInfo;
  Root: TJSONObject;
  Meta: TJSONValue;
  List: TList<TLanguageInfo>;

  procedure AddCode(const Value: string);
  var
    Known: string;
  begin
    if not IsValidLanguageCode(Value) then Exit;
    for Known in Codes do
      if SameText(Known, Value) then Exit;
    Codes.Add(Value);
  end;

begin
  List := TList<TLanguageInfo>.Create;
  Codes := TList<string>.Create;
  try
    // Embedded languages plus any further file in the lang folder.
    // Eingebettete Sprachen und jede weitere Datei im Ordner lang.
    for Code in EmbeddedLanguageCodes do AddCode(Code);
    if (LanguageFolder <> '') and TDirectory.Exists(LanguageFolder) then
      for FileName in TDirectory.GetFiles(LanguageFolder, '*.json') do
        AddCode(TPath.GetFileNameWithoutExtension(FileName));
    for Code in Codes do
    begin
      Info.Code := Code;
      Root := ReadLanguageRoot(Code);
      if Root = nil then Continue;
      try
        Info.Name := Code;
        Meta := Root.GetValue('meta');
        if Meta is TJSONObject then
          Info.Name := TJSONObject(Meta).GetValue<string>('name', Code);
        List.Add(Info);
      finally
        Root.Free;
      end;
    end;
    List.Sort(TComparer<TLanguageInfo>.Construct(
      function(const Left, Right: TLanguageInfo): Integer
      begin
        Result := CompareText(Left.Code, Right.Code);
      end));
    Result := List.ToArray;
  finally
    Codes.Free;
    List.Free;
  end;
end;

initialization
  CurrentStrings := TDictionary<string, string>.Create;
  FallbackStrings := TDictionary<string, string>.Create;
  CurrentCode := FallbackLanguageCode;
  LanguageBaseFolder := '';

finalization
  CurrentStrings.Free;
  FallbackStrings.Free;

end.
