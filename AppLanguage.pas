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

// Language files: UTF-8 JSON files in the "lang" folder next to the program file.
// Screen texts are read with Tr('key'); missing keys fall back to en-US, then to the key itself.
// Sprachdateien: UTF-8-JSON-Dateien im Ordner "lang" neben der Programmdatei.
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

// Load the saved language, or on first start the Windows display language.
// Gespeicherte Sprache laden, beim ersten Start die Windows-Anzeigesprache.
procedure InitLanguage;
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
  System.Generics.Defaults, Winapi.Windows, AppConfig;

const
  IniSectionLanguage = 'Sprache';
  IniKeyLanguageCode = 'Code';

var
  CurrentStrings: TDictionary<string, string>;
  FallbackStrings: TDictionary<string, string>;
  CurrentCode: string;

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
  Result := TPath.Combine(ExtractFilePath(ParamStr(0)), LanguageFolderName);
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
  Result := TPath.Combine(LanguageFolder, Code + '.json');
end;

// Read and parse a language file. Returns nil if it is missing or not a JSON object.
// Eine Sprachdatei lesen und parsen. Liefert nil, wenn sie fehlt oder kein JSON-Objekt ist.
function ReadLanguageRoot(const Code: string): TJSONObject;
var
  FileName, Content: string;
  Value: TJSONValue;
begin
  Result := nil;
  Value := nil;
  if not IsValidLanguageCode(Code) then Exit;
  FileName := LanguageFilePath(Code);
  if not FileExists(FileName) then Exit;
  try
    Content := TFile.ReadAllText(FileName, TEncoding.UTF8);
    // Tolerate a UTF-8 byte order mark written by some editors.
    // Ein von manchen Editoren geschriebenes UTF-8-BOM tolerieren.
    if (Content <> '') and (Content[1] = #$FEFF) then Delete(Content, 1, 1);
    Value := TJSONObject.ParseJSONValue(Content);
  except
    Exit;
  end;
  if Value is TJSONObject then
    Result := TJSONObject(Value)
  else
    Value.Free;
end;

// Fill Target from the "strings" object. Non-string values are ignored.
// Target aus dem Objekt "strings" füllen. Nicht-Text-Werte werden ignoriert.
function LoadLanguageFile(const Code: string; Target: TDictionary<string, string>): Boolean;
var
  Root: TJSONObject;
  StringsValue: TJSONValue;
  Pair: TJSONPair;
begin
  Result := False;
  Target.Clear;
  Root := ReadLanguageRoot(Code);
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
  Code: string;
begin
  LoadLanguageFile(FallbackLanguageCode, FallbackStrings);
  Code := ReadSavedLanguageCode;
  if not IsValidLanguageCode(Code) then
    Code := DetectWindowsLanguageCode;
  LoadCurrent(Code);
end;

function SetLanguage(const Code: string): Boolean;
begin
  Result := IsValidLanguageCode(Code) and FileExists(LanguageFilePath(Code)) and LoadCurrent(Code);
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
  Result := IsValidLanguageCode(Code) and FileExists(LanguageFilePath(Code));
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
  Files: TArray<string>;
  FileName: string;
  Info: TLanguageInfo;
  Root: TJSONObject;
  Meta: TJSONValue;
  List: TList<TLanguageInfo>;
begin
  List := TList<TLanguageInfo>.Create;
  try
    if TDirectory.Exists(LanguageFolder) then
    begin
      Files := TDirectory.GetFiles(LanguageFolder, '*.json');
      for FileName in Files do
      begin
        Info.Code := TPath.GetFileNameWithoutExtension(FileName);
        Root := ReadLanguageRoot(Info.Code);
        if Root = nil then Continue;
        try
          Info.Name := Info.Code;
          Meta := Root.GetValue('meta');
          if Meta is TJSONObject then
            Info.Name := TJSONObject(Meta).GetValue<string>('name', Info.Code);
          List.Add(Info);
        finally
          Root.Free;
        end;
      end;
    end;
    List.Sort(TComparer<TLanguageInfo>.Construct(
      function(const Left, Right: TLanguageInfo): Integer
      begin
        Result := CompareText(Left.Code, Right.Code);
      end));
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

initialization
  CurrentStrings := TDictionary<string, string>.Create;
  FallbackStrings := TDictionary<string, string>.Create;
  CurrentCode := FallbackLanguageCode;

finalization
  CurrentStrings.Free;
  FallbackStrings.Free;

end.
