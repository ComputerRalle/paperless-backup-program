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

// Zentrale Namen, Standardversionen und Installationspfade. UTF-8-INI-Zugriffe und die reine Berechnung der 30-Tage-Erinnerung sind hier gebündelt.
unit AppConfig;

interface

uses System.IniFiles;

type
  // UTF-8 settings preserve Unicode installation paths; writes remain immediate.
  TAppSettingsIni = class(TMemIniFile)
  public
    constructor Create(const FileName: string);
    procedure WriteString(const Section, Ident, Value: string); override;
    procedure DeleteKey(const Section, Ident: string); override;
    procedure EraseSection(const Section: string); override;
  end;

const
  // Application names and folders.
  // Anwendungsnamen und Ordner.
  AppDisplayName = 'Paperless Backup Programm';
  AppStatusTitle = '#ComputerRalle - Paperless Backup Programm ';
  AppDataFolderName = 'Paperless Backup Programm PG18';
  ComposeProjectName = 'paperless-ngx-pg18';
  ServerInstallFolder = '/opt/paperless';
  // Share the installer port with the Compose generator and the browser default.
  // Den Installationsport auch für Compose und als Vorgabe für den Browser verwenden.
  ServerInstallWebPort = 8000;
  IniKeyServerWebPort = 'Web-Port';
  IniKeyServerComposeProject = 'Compose-Projekt';
  // Default and settings key for the backup directory on the external Linux server.
  // Vorgabe und Einstellungsschlüssel für das Sicherungsverzeichnis auf dem externen Linux-Server.
  DefaultServerBackupFolder = '/srv/paperless_backup';
  IniKeyServerBackupFolder = 'Backupordner';
  PaperlessInputFolderName = 'Paperless-Input-PG18';
  PaperlessBackupFolderName = 'Paperless-Backup-PG18';
  BackupTimestampFormat = 'yyyy-mm-dd_hh-nn-ss';

  // Runtime file names.
  // Dateinamen zur Laufzeit.
  SettingsFileName = 'Einstellungen.ini';
  BackupTargetFileName = 'BackupZiel.txt';
  ComposePathFileName = 'DockerComposePfad.txt';
  InstallationCompletedFileName = 'InstallationAbgeschlossen.txt';
  NoticeAcceptedFileName = 'HinweisVerstanden.txt';
  DockerComposeFileName = 'docker-compose.yml';
  EmailEnvFileName = 'email-versand.env';
  EmailEnvEncryptedFileName = 'email-versand.env.enc';
  ContainerVolumeInfoFileName = 'ContainerUndVolumesInfo.txt';
  ImageVersionsFileName = 'image_versionen.txt';
  PaperlessSecretKeyFileName = 'paperless_secret_key.txt';
  // Fixed entry point for pre-consumption hooks.
  // Fester Einstiegspunkt für Skripte vor der Verarbeitung.
  PaperlessScriptsFolderName = 'scripts';
  PaperlessPreConsumeScriptName = 'master_pre_consume.sh';
  UpdateIniFileName = 'update.ini';
  ApplicationLogFileName = 'PaperlessBackupProgram.log';

  // INI sections and keys.
  // INI-Abschnitte und Schlüssel.
  IniSectionVersions = 'Versionen';
  // Saved protection applies to existing generated files, not to creation of missing files.
  // Gespeicherter Schutz gilt für vorhandene erzeugte Dateien, nicht für fehlende Dateien.
  IniKeyProtectCustomFiles = 'Eigene Skripte und Compose schuetzen';
  IniSectionSecurity = 'Sicherheit';
  IniKeyPaperlessVersion = 'Paperless-Version';
  IniKeyPostgresVersion = 'Postgres-Version';
  IniKeyRedisVersion = 'Valkey-Version';
  IniKeyGotenbergVersion = 'Gotenberg-Version';
  IniKeyTikaVersion = 'Tika-Version';
  IniKeyAlpineVersion = 'Alpine-Version';
  IniKeyBusyboxVersion = 'Busybox-Version';
  IniKeyPaperlessSecretKey = 'Paperless-Secret-Key';
  IniKeyLegacyPaperlessSecretKey = 'Legacy-Paperless-Secret-Key';

  // Default Docker image versions.
  // Standardversionen der Docker-Images.
  // Use this Paperless tag for fresh settings and the generated Compose installer.
  // Diesen Paperless-Tag für neue Einstellungen und die erzeugte Installations-Compose-Datei verwenden.
  DefaultPaperlessVersion = '3.4.2';
  DefaultPostgresVersion = '18';
  DefaultRedisVersion = '9-alpine';
  // Follow the Gotenberg 8 release series instead of pinning a minor version.
  // Der Gotenberg-8-Versionsreihe folgen, statt eine Unterversion festzuschreiben.
  DefaultGotenbergVersion = '8';
  // Pin Tika 3.2.3.0: Paperless uses /tika/form/text, which Tika 4 removed.
  // Tika 3.2.3.0 festlegen: Paperless nutzt /tika/form/text, das in Tika 4 entfernt wurde.
  DefaultTikaVersion = '3.2.3.0';
  DefaultAlpineVersion = '3';
  DefaultBusyboxVersion = '1';
  LegacyPaperlessSecretKey = 'aksjdfhs87H/(&986jlkhgiu87659zol';

  // External links.
  // Externe Links.
  UpdateInfoUrl = 'https://ralf-peter-kleinert.de/paperless-backup-programm-update/update.ini';
  DockerDesktopUrl = 'https://www.docker.com/products/docker-desktop/';
  PaperlessLocalUrl = 'http://localhost:8001';
  PaperlessLocalUrlWithSlash = 'http://localhost:8001/';
  PaperlessFallbackLocalUrl = PaperlessLocalUrl;
  ComputerRalleUrl = 'https://ralf-peter-kleinert.de';
  ComputerRalleSetupUrl = 'https://computerralle.de';
  BuyMeACoffeeUrl = 'https://buymeacoffee.com/computerralle';
  KeePassHelpVideoUrl = 'https://www.youtube.com/watch?v=j4DWjU9XucI';
  ImprintUrl = 'https://ralf-peter-kleinert.de/impressum.html';
  PaperlessPlaylistUrl = 'https://www.youtube.com/playlist?list=PL0CRlqUkwGBm4wl1wYWen3L6jHIXhq3T7';
  YouTubeChannelUrl = 'https://www.youtube.com/@ComputerRalle';
  // PDF manual opened by the main form's manual button.
  // PDF-Anleitung für den Anleitungsbutton im Hauptformular.
  ProgramManualUrl = 'https://ralf-peter-kleinert.de/paperless-backup-programm-anleitung/Anleitung-Paperless-Backup-Programm.pdf';
  BackupGuideUrl = 'https://ralf-peter-kleinert.de/paperless-backup-programm-anleitung/Anleitung-Paperless-Backup-Programm.pdf';
  BlogUrl = 'https://blog.ralf-peter-kleinert.de';
  NewsletterUrl = 'https://dashboard.mailerlite.com/forms/1051644/128840345310988026/share';
  ProgramDownloadUrl = 'https://downloads.ralf-peter-kleinert.de/software/paperless-backup-programm.html';
  ChangelogUrl = ProgramDownloadUrl + '#_Changelog';

  // Author shown in the About window. The localization credit is in the language files (about.localizationCompany).
  // Autor im Fenster "Über dieses Programm". Die Angabe zur Übersetzung steht in den Sprachdateien (about.localizationCompany).
  AboutAuthorName = 'Ralf-Peter Kleinert';
  AboutAuthorCompany = '#ComputerRalle / DIGITAL-easy';

function ServerComposeProjectOrDefault(const Value: string): string;
function InstallationFolderUnderParent(const ParentFolder: string): string;
function DefaultInstallationFolder: string;
function InstallationPathIniFile: string;
function LoadInstallationFolder: string;
procedure SaveInstallationFolder(const Folder: string);
procedure EnsurePaperlessScripts(const RuntimeFolder: string);
function BackupCustomFiles(const RuntimeFolder: string): string;
function ReserveTimestampedScript(const Folder: string; const LogFolder: string = ''): string;
function CustomFileProtected(const TargetPath: string): Boolean;
function NoticeReminderDue(const InstallationDate, LastAccepted, Today: TDateTime): Boolean;

implementation

uses System.SysUtils, System.DateUtils, System.IOUtils, Winapi.Windows;

// Use the standard server project when no name has been entered.
// Ohne eingetragenen Namen das Standardprojekt für den Server verwenden.
function ServerComposeProjectOrDefault(const Value: string): string;
begin
  Result := Trim(Value);
  if Result = '' then Result := ComposeProjectName;
end;

// Reserve the script atomically and advance by one second when the timestamp is occupied.
// Den Skriptnamen atomar reservieren und bei belegtem Zeitstempel zur nächsten Sekunde wechseln.
function ReserveTimestampedScript(const Folder, LogFolder: string): string;
var
  StampTime: TDateTime;
  Stamp: string;
  ScriptHandle: THandle;
  ErrorCode: DWORD;
begin
  StampTime := Now;
  repeat
    Stamp := FormatDateTime(BackupTimestampFormat, StampTime);
    Result := TPath.Combine(Folder, Stamp + '.ps1');
    ScriptHandle := CreateFile(PChar(Result), GENERIC_WRITE, FILE_SHARE_READ, nil,
      CREATE_NEW, FILE_ATTRIBUTE_NORMAL, 0);
    if ScriptHandle <> INVALID_HANDLE_VALUE then
    begin
      CloseHandle(ScriptHandle);
      // Check related files after reserving the script, including results of an earlier run.
      // Zugehörige Dateien nach der Reservierung prüfen, auch Ergebnisse früherer Aufrufe.
      if not (FileExists(Result + '.result') or FileExists(Result + '.result.cancel') or
              FileExists(Result + '.hosts') or FileExists(Result + '.result.prompt') or
              FileExists(Result + '.result.prompt.tmp') or FileExists(Result + '.result.decision') or
              FileExists(Result + '.result.decision.tmp') or
              ((LogFolder <> '') and FileExists(TPath.Combine(LogFolder, Stamp + '.log')))) then
        Exit;
      if not Winapi.Windows.DeleteFile(PChar(Result)) then
        RaiseLastOSError;
    end
    else
    begin
      ErrorCode := GetLastError;
      if (ErrorCode <> ERROR_FILE_EXISTS) and (ErrorCode <> ERROR_ALREADY_EXISTS) then
        RaiseLastOSError(ErrorCode);
    end;
    StampTime := IncSecond(StampTime);
  until False;
end;

// Save each set separately so later unlocks never overwrite earlier custom edits.
// Jeden Stand separat sichern, damit späteres Entsperren ältere Bearbeitungen nicht überschreibt.
function BackupCustomFiles(const RuntimeFolder: string): string;
var
  SourcePath, TargetPath, RelativePath, ScriptsFolder, Extension: string;
begin
  if not System.SysUtils.DirectoryExists(RuntimeFolder) then
    raise Exception.Create('Der Installationsordner für die Sicherung fehlt.');
  // Use only local date and time; the user requested no GUID or extra suffix.
  // Nur lokales Datum und Uhrzeit verwenden; Benutzer wünscht keine GUID oder weiteren Zusatz.
  Result := IncludeTrailingPathDelimiter(RuntimeFolder) + 'Eigene Bearbeitungen Backup' +
    PathDelim + FormatDateTime(BackupTimestampFormat, Now);
  // Never merge into an existing backup created in the same second.
  // Niemals in eine bereits in derselben Sekunde angelegte Sicherung kopieren.
  if System.SysUtils.DirectoryExists(Result) then
    raise Exception.Create('Dieser Sicherungsordner existiert bereits. Bitte erneut versuchen.');
  TDirectory.CreateDirectory(Result);
  // Copy generated Windows scripts and Compose from the installation root.
  // Erzeugte Windows-Skripte und Compose aus dem Installationsordner kopieren.
  // Enumerate only the root here, so previous backup folders are not copied recursively.
  // Hier nur den Stamm auflisten, damit frühere Sicherungsordner nicht rekursiv mitkopiert werden.
  for SourcePath in TDirectory.GetFiles(RuntimeFolder) do
  begin
    Extension := ExtractFileExt(SourcePath);
    if SameText(Extension, '.ps1') or SameText(Extension, '.cmd') or
       SameText(Extension, '.bat') or SameText(Extension, '.sh') or
       SameText(ExtractFileName(SourcePath), DockerComposeFileName) or
       SameText(ExtractFileName(SourcePath), 'compose.yml') then
      TFile.Copy(SourcePath, IncludeTrailingPathDelimiter(Result) + ExtractFileName(SourcePath), False);
  end;
  // Keep the complete custom scripts tree, including helper files and subfolders.
  // Den gesamten eigenen Skriptbaum einschließlich Hilfsdateien und Unterordnern erhalten.
  ScriptsFolder := IncludeTrailingPathDelimiter(RuntimeFolder) + PaperlessScriptsFolderName;
  if System.SysUtils.DirectoryExists(ScriptsFolder) then
  begin
    TDirectory.CreateDirectory(IncludeTrailingPathDelimiter(Result) + PaperlessScriptsFolderName);
    for SourcePath in TDirectory.GetFiles(ScriptsFolder, '*', TSearchOption.soAllDirectories) do
    begin
      RelativePath := Copy(SourcePath, Length(IncludeTrailingPathDelimiter(RuntimeFolder)) + 1, MaxInt);
      TargetPath := IncludeTrailingPathDelimiter(Result) + RelativePath;
      TDirectory.CreateDirectory(ExtractFilePath(TargetPath));
      // Copy bytes without text conversion and never replace a destination file.
      // Bytes ohne Textkonvertierung kopieren und keine vorhandene Zieldatei ersetzen.
      TFile.Copy(SourcePath, TargetPath, False);
    end;
  end;
end;

// Preserve only existing Compose files when custom editing protection is saved.
// Nur vorhandene Compose-Dateien bei gespeicherter Bearbeitungssperre erhalten.
function CustomFileProtected(const TargetPath: string): Boolean;
var
  Ini: TAppSettingsIni;
begin
  Result := False;
  // Read the saved value beside the target; UI changes take effect after settings are saved.
  // Gespeicherten Wert neben dem Ziel lesen; UI-Änderungen gelten erst nach dem Speichern.
  if not FileExists(TargetPath) then Exit;
  if not SameText(ExtractFileName(TargetPath), DockerComposeFileName) and
     not SameText(ExtractFileName(TargetPath), 'compose.yml') then Exit;
  Ini := TAppSettingsIni.Create(ExtractFilePath(TargetPath) + SettingsFileName);
  try
    Result := Ini.ReadBool('Einstellungen', IniKeyProtectCustomFiles, False);
  finally
    Ini.Free;
  end;
end;

// Create only missing hook files in the confirmed runtime folder; preserve user content.
// Nur fehlende Hook-Dateien im bestätigten Laufzeitordner anlegen; Benutzerinhalte erhalten.
procedure EnsurePaperlessScripts(const RuntimeFolder: string);
var
  ScriptFolder, ScriptPath: string;
begin
  // Never create a missing installation folder before path selection.
  // Vor der Pfadwahl niemals einen fehlenden Installationsordner anlegen.
  if not System.SysUtils.DirectoryExists(RuntimeFolder) then Exit;
  ScriptFolder := IncludeTrailingPathDelimiter(RuntimeFolder) + PaperlessScriptsFolderName;
  if not System.SysUtils.DirectoryExists(ScriptFolder) then
    if not ForceDirectories(ScriptFolder) then
      raise Exception.Create('Skriptordner konnte nicht erstellt werden: ' + ScriptFolder);
  ScriptPath := IncludeTrailingPathDelimiter(ScriptFolder) + PaperlessPreConsumeScriptName;
  if not FileExists(ScriptPath) then
  begin
    // Use Linux LF line endings and no BOM before the shebang.
    // Linux-LF-Zeilenumbrüche und keine BOM vor der Shebang-Zeile verwenden.
    // Record hook execution using the user-supplied bilingual template.
    // Hook-Ausführung mit der vorgegebenen zweisprachigen Vorlage protokollieren.
    TFile.WriteAllBytes(ScriptPath, TEncoding.UTF8.GetBytes(
      '#!/bin/sh' + #10 +
      '# Pre-consume hook. Add commands before exit 0.' + #10 +
      '# Hook vor Verarbeitung. Befehle vor exit 0 einfügen.' + #10 +
      '#' + #10 +
      '# Wird im Ordner Paperless Backup Programm PG18/scripts die Datei script-test.log mit einem Datumseintrag angelegt,' + #10 +
      '# nachdem ein Dokument in Paperless importiert wurde, funktioniert die Verarbeitung des scripts' + #10 +
      '# das master_pre_consume.sh script kann direkt als script für gewünschte Verarbeitungen verwendet werden' + #10 +
      '# oder es können von diesem script weitere, merhrere scripte aufgerufen werden ' + #10 +
      '#####################################################################################################################' + #10 +
      '# If the file script-test.log is created with a timestamp in the Paperless Backup Programm PG18/scripts folder' + #10 +
      '# after a document has been imported into Paperless, the script processing is working' + #10 +
      '# The master_pre_consume.sh script can be used directly for desired processing,' + #10 +
      '# or additional, multiple scripts can be called from this script' + #10 +
      'date -u >> /usr/src/paperless/scripts/script-test.log' + #10 +
      '' + #10 +
      'exit 0' + #10));
  end;
end;

// Prüft feste Kalendertage ab Installation: Tag 30, 60, 90 usw. Uhrzeitanteile des Installationsdatums werden ignoriert.
// Eine Bestätigung innerhalb des aktuellen Intervalls verhindert Wiederholungen. Versäumte Intervalle ergeben einen Hinweis; der nächste Termin bleibt fest.
// Ohne Installationsdatum oder vor Tag 30 ist nichts fällig. Diese Funktion liest und schreibt keine Dateien.
function NoticeReminderDue(const InstallationDate, LastAccepted, Today: TDateTime): Boolean;
var
  ElapsedDays, CurrentPeriod: Integer;
  PeriodStart: TDateTime;
begin
  Result := False;
  if InstallationDate <= 0 then Exit;
  ElapsedDays := Trunc(Today) - Trunc(InstallationDate);
  if ElapsedDays < 30 then Exit;
  CurrentPeriod := ElapsedDays div 30;
  PeriodStart := Trunc(InstallationDate) + CurrentPeriod * 30;
  Result := LastAccepted < PeriodStart;
end;

// Liest vorhandene UTF-8-Dateien strikt; für ältere Dateien bleibt BOM-/ANSI-Erkennung als Rückfall erhalten.
// Weitere Schreibzugriffe verwenden UTF-8. Der Konstruktor legt den Laufzeitordner nicht selbst an.
constructor TAppSettingsIni.Create(const FileName: string);
var
  Bytes: TBytes;
  InputEncoding: TEncoding;
begin
  InputEncoding := TEncoding.UTF8;
  if FileExists(FileName) then
  begin
    Bytes := TFile.ReadAllBytes(FileName);
    if (Length(Bytes) > 0) and
       (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
         PAnsiChar(@Bytes[0]), Length(Bytes), nil, 0) = 0) then
      InputEncoding := nil; // Detect an existing BOM or use the legacy ANSI codepage.
  end;
  inherited Create(FileName, InputEncoding);
  Encoding := TEncoding.UTF8;
end;

// Schreibt den INI-Wert und speichert sofort, damit Einstellungen auch vor einem späteren Programmabbruch erhalten bleiben.
procedure TAppSettingsIni.WriteString(const Section, Ident, Value: string);
begin
  inherited;
  UpdateFile;
end;

// Entfernt einen einzelnen INI-Schlüssel und speichert die Änderung sofort als UTF-8.
procedure TAppSettingsIni.DeleteKey(const Section, Ident: string);
begin
  inherited;
  UpdateFile;
end;

// Entfernt den angeforderten INI-Abschnitt und speichert die Änderung sofort als UTF-8.
procedure TAppSettingsIni.EraseSection(const Section: string);
begin
  inherited;
  UpdateFile;
end;

// Bildet aus dem gewählten übergeordneten Pfad stets den festen PG18-Unterordner. Erstellt keine Verzeichnisse.
function InstallationFolderUnderParent(const ParentFolder: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ExpandFileName(ParentFolder)) + AppDataFolderName;
end;

// Liefert den PG18-Laufzeitordner unter USERPROFILE, solange kein anderer Installationspfad gespeichert ist.
function DefaultInstallationFolder: string;
begin
  Result := InstallationFolderUnderParent(GetEnvironmentVariable('USERPROFILE'));
end;

// Liefert die benutzerbezogene Pfadregistrierung unter LOCALAPPDATA, unabhängig vom gewählten Laufzeitordner.
function InstallationPathIniFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) +
    AppDataFolderName + '\Installationspfad.ini';
end;

// Lädt den gespeicherten absoluten Windows-/UNC-Pfad; ohne Registrierung gilt der Standardordner.
// Ungültige gespeicherte Pfade lösen eine Exception aus. Ein fehlender Zielordner wird hier nicht angelegt.
function LoadInstallationFolder: string;
var
  Ini: TMemIniFile;
  Folder: string;
begin
  Result := DefaultInstallationFolder;
  if not FileExists(InstallationPathIniFile) then Exit;
  Ini := TMemIniFile.Create(InstallationPathIniFile, TEncoding.UTF8);
  try
    Folder := Ini.ReadString('Pfade', 'Installationspfad', '').Trim;
    if (Folder = '') or not TPath.IsPathRooted(Folder) or
       not ((Copy(Folder, 2, 2) = ':\') or (Copy(Folder, 1, 2) = '\\')) then
      raise Exception.Create('Der gespeicherte Installationspfad ist ungültig.');
    Result := ExcludeTrailingPathDelimiter(Folder);
  finally
    Ini.Free;
  end;
end;

// Speichert den ausgewählten Laufzeitpfad als UTF-8 in der separaten Pfadregistrierung.
// Erstellt nur deren übergeordnetes Verzeichnis; vorhandene Installationen werden nicht verschoben.
procedure SaveInstallationFolder(const Folder: string);
var
  Ini: TMemIniFile;
begin
  if not ForceDirectories(ExtractFilePath(InstallationPathIniFile)) then
    raise Exception.Create('Der Installationspfad kann nicht gespeichert werden.');
  Ini := TMemIniFile.Create(InstallationPathIniFile, TEncoding.UTF8);
  try
    Ini.WriteString('Pfade', 'Installationspfad', Folder);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

end.
