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

// Hinweisfenster und Ersteinrichtung. Prüft Docker, übernimmt Versions-/Secret-Key-Einstellungen und stößt Compose-Erzeugung und Skriptstart an.
unit SetupForm;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls, System.IOUtils, ShellAPI, System.IniFiles;

type
  TSetupFrm = class(TForm)
    HinweisVerstandenBtn: TButton;
    Panel14: TPanel;
    Label8: TLabel;
    Label9: TLabel;
    StatusBar1: TStatusBar;
    PaperlessInstallierenBtn: TButton;
    DockerGefundenLbl: TLabel;
    BitteBestaetigenLbl: TLabel;
    SieBenoetigenDockerLbl: TLabel;
    LinkKlickLbl: TLabel;
    HinweisMemo: TMemo;
    Label1: TLabel;
    KeePassXCLbl: TLabel;
    WillkommenLbl: TLabel;
    ComputerRalleLbl: TLabel;
    InstallLbl: TLabel;
    ProgressBar2: TProgressBar;
    InstallationCancelBtn: TButton;
    procedure NoticeAcceptedBtnClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure InstallPaperlessBtnClick(Sender: TObject);
    function RunCommand(const ExeName, Params: string; out ExitCode: Cardinal): Boolean;
    function IsDockerInPath: Boolean;
    procedure CreateDockerComposeFile;
    procedure StartDockerCompose;
    procedure LinkClickLblClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    function RunCommandAndCapture(const ExeName: string; const Params: array of string; Output: TStrings): Boolean;
    procedure CheckPaperlessContainerStatus;
    procedure KeePassXCLblClick(Sender: TObject);
    procedure CheckDockerAvailable;
    procedure ComputerRalleLblClick(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure WriteImageVersion(const TargetPath: string);
    procedure InstallationCancelBtnClick(Sender: TObject);

  private
    FInstallationRunning: Boolean;
    procedure ApplyLanguage;
    { Private declarations }
    { Private Deklarationen }
  public
    // Additional setup returns to server mode instead of closing the application.
    // Nachträgliches Setup kehrt zum Servermodus zurück, statt die Anwendung zu beenden.
    AdditionalLocalInstallation: Boolean;
    InstallationSucceeded: Boolean;
    { Public declarations }
    { Öffentliche Deklarationen }
  end;

var
  SetupFrm: TSetupFrm;
  // Current Docker/Paperless status shown on the notice form.
  // Aktueller Docker-/Paperless-Status, der im Hinweisfenster angezeigt wird.
  PaperlessContainerExists: Boolean;
  PaperlessContainerRunning: Boolean;
  DockerAvailable: Boolean;
  TerminateApplicationOnClose: Boolean;
  // True when the form is shown by the 30-day reminder instead of first setup.
  // Wahr, wenn das Formular durch die 30-Tage-Erinnerung statt der Ersteinrichtung angezeigt wird.
  NoticeReminderMode: Boolean;
  // Docker image versions
  // Docker-Image-Versionen
  paperless_ngx_version: string;
  postgresql_version: string;
  redis_version: string;
  gotenberg_version: string;
  tika_version: string;
  alpine_version: string;
  busybox_version: string;

implementation

{$R *.dfm}

uses
  Mainform, DockerComposeGenerator, ScriptGenerator, AppConfig, AppLogger, AppDialogs, AppLanguage, ScriptMessages;
// Ein erzeugtes Setup-PowerShell-Skript als versteckt markieren.
procedure MarkSetupScriptHidden(const ScriptPath: string);
var
  // Preserve all other Windows attributes when changing hidden/read-only flags.
  // Alle anderen Windows-Attribute beim Ändern von Hidden/ReadOnly erhalten.
  Attributes: DWORD;
begin
  if (ScriptPath.Trim = '') or not FileExists(ScriptPath) then Exit;
  Attributes := Winapi.Windows.GetFileAttributes(PChar(ScriptPath));
  if Attributes <> INVALID_FILE_ATTRIBUTES then
    Winapi.Windows.SetFileAttributes(PChar(ScriptPath), Attributes or FILE_ATTRIBUTE_HIDDEN);
end;
// Ein vorhandenes erzeugtes Setup-Skript löschen, bevor es neu geschrieben wird.
procedure PrepareSetupScriptWrite(const ScriptPath: string);
var
  // Preserve all other Windows attributes when changing hidden/read-only flags.
  // Alle anderen Windows-Attribute beim Ändern von Hidden/ReadOnly erhalten.
  Attributes: DWORD;
begin
  if (ScriptPath.Trim = '') or not FileExists(ScriptPath) then Exit;
  Attributes := Winapi.Windows.GetFileAttributes(PChar(ScriptPath));
  if Attributes <> INVALID_FILE_ATTRIBUTES then
    Winapi.Windows.SetFileAttributes(PChar(ScriptPath), Attributes and not FILE_ATTRIBUTE_HIDDEN and not FILE_ATTRIBUTE_READONLY);
  DeleteFile(ScriptPath);
end;
// Einen Paperless Secret Key pro Installation erzeugen.
function GeneratePaperlessSecretKey: string;
var
  Guid: TGUID;
begin
  Result := '';
  while Length(Result) < 64 do
  begin
    CreateGUID(Guid);
    Result := Result + StringReplace(StringReplace(GUIDToString(Guid), '{', '', []), '}', '', []);
    Result := StringReplace(Result, '-', '', [rfReplaceAll]);
  end;
  Result := Copy(Result, 1, 64);
end;
// Einen vorhandenen Paperless Secret Key aus docker-compose.yml lesen.
function ReadPaperlessSecretKeyFromCompose(const ComposePath: string): string;
const
  SecretPrefix = 'PAPERLESS_SECRET_KEY:';
var
  Lines: TStringList;
  I, PrefixPos: Integer;
  Line: string;
begin
  Result := '';
  if not FileExists(ComposePath) then Exit;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(ComposePath, TEncoding.UTF8);
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      PrefixPos := Pos(SecretPrefix, Line);
      if PrefixPos = 1 then
      begin
        Result := Trim(Copy(Line, Length(SecretPrefix) + 1, MaxInt));
        Result := StringReplace(Result, '"', '', [rfReplaceAll]);
        Exit;
      end;
    end;
  finally
    Lines.Free;
  end;
end;
// Gespeicherten Key verwenden, vorhandenen Compose-Key importieren, Legacy-Key migrieren oder neuen Key erzeugen.
function GetOrCreatePaperlessSecretKey(const Ini: TAppSettingsIni; const ComposePath: string): string;
var
  StoredKey, ComposeKey, LegacyStoredKey: string;
begin
  StoredKey := Ini.ReadString(IniSectionSecurity, IniKeyPaperlessSecretKey, '').Trim;
  LegacyStoredKey := Ini.ReadString(IniSectionSecurity, IniKeyLegacyPaperlessSecretKey, '').Trim;
  if (StoredKey <> '') and (StoredKey <> LegacyPaperlessSecretKey) then
  begin
    Result := StoredKey;
    Exit;
  end;
  // During restore, the selected legacy key must take precedence over the old Compose value.
  // Beim Restore hat der gewählte Legacy-Schlüssel Vorrang vor dem alten Compose-Wert.
  if ShouldWriteNewCompose and (LegacyStoredKey <> '') then
    Exit(LegacyStoredKey);
  ComposeKey := ReadPaperlessSecretKeyFromCompose(ComposePath);
  if ComposeKey <> '' then
  begin
    Result := ComposeKey;
    if ComposeKey = LegacyPaperlessSecretKey then
    begin
      Ini.WriteString(IniSectionSecurity, IniKeyLegacyPaperlessSecretKey, ComposeKey);
      Ini.DeleteKey(IniSectionSecurity, IniKeyPaperlessSecretKey);
      LogWarning('Legacy Paperless secret key imported from docker-compose.yml.');
    end
    else
    begin
      Ini.WriteString(IniSectionSecurity, IniKeyPaperlessSecretKey, ComposeKey);
      LogInfo('Existing Paperless secret key imported from docker-compose.yml.');
    end;
    Ini.UpdateFile;
    Exit;
  end;
  if LegacyStoredKey <> '' then
  begin
    Result := LegacyStoredKey;
    LogWarning('Legacy Paperless secret key reused from Einstellungen.ini.');
    Exit;
  end;
  if StoredKey = LegacyPaperlessSecretKey then
  begin
    Result := StoredKey;
    Ini.WriteString(IniSectionSecurity, IniKeyLegacyPaperlessSecretKey, StoredKey);
    Ini.DeleteKey(IniSectionSecurity, IniKeyPaperlessSecretKey);
    Ini.UpdateFile;
    LogWarning('Legacy Paperless secret key migrated to separate INI key.');
    Exit;
  end;
  Result := GeneratePaperlessSecretKey;
  Ini.WriteString(IniSectionSecurity, IniKeyPaperlessSecretKey, Result);
  Ini.UpdateFile;
  LogInfo('New Paperless secret key generated and saved.');
end;
// Den aktiven Paperless Secret Key in den Backup-Ordner schreiben.
procedure WritePaperlessSecretKeyBackup(const TargetPath: string; const Ini: TAppSettingsIni);
var
  ComposePath, SecretKey: string;
  Txt: TStringList;
begin
  SecretKey := Ini.ReadString(IniSectionSecurity, IniKeyPaperlessSecretKey, '').Trim;
  if SecretKey = LegacyPaperlessSecretKey then
    SecretKey := '';
  if SecretKey = '' then
  begin
    ComposePath := IncludeTrailingPathDelimiter(Mainform.AppDataFolder) + DockerComposeFileName;
    SecretKey := ReadPaperlessSecretKeyFromCompose(ComposePath);
  end;
  if SecretKey = '' then
    SecretKey := Ini.ReadString(IniSectionSecurity, IniKeyLegacyPaperlessSecretKey, '').Trim;
  if SecretKey = '' then
    SecretKey := Ini.ReadString(IniSectionSecurity, IniKeyPaperlessSecretKey, '').Trim;
  Txt := TStringList.Create;
  try
    Txt.Add('PAPERLESS_SECRET_KEY=' + SecretKey);
    Txt.SaveToFile(IncludeTrailingPathDelimiter(TargetPath) + PaperlessSecretKeyFileName, TEncoding.UTF8);
    LogInfo('Paperless secret key backup file written.');
  finally
    Txt.Free;
  end;
end;
// Beendet die Anwendung beim Schließen eines noch nicht bestätigten Setupfensters.
// ApplicationClosing stoppt weitere Startschritte sofort, ohne auf die verzögerte Application.Terminated-Auswertung zu warten.
procedure TSetupFrm.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  if AdditionalLocalInstallation then
  begin
    if FInstallationRunning then
    begin
      Action := caNone;
      ModalResult := mrNone;
    end;
    Exit;
  end;
  if TerminateApplicationOnClose then
  begin
    ApplicationClosing := True;
    WantsInstall := False;
    ShouldOpenPaperless := False;
    ModalResult := mrCancel;
    Application.Terminate;
  end;
end;

// Set the start texts of the form in the current language.
// Die Starttexte des Formulars in der aktuellen Sprache setzen.
procedure TSetupFrm.ApplyLanguage;
begin
  Caption := Tr('setup.title');
  DockerGefundenLbl.Caption := Tr('setup.dockerFound');
  BitteBestaetigenLbl.Caption := Tr('setup.pleaseConfirm');
  SieBenoetigenDockerLbl.Caption := Tr('setup.dockerRequired');
  Label1.Caption := Tr('setup.dockerDownload');
  KeePassXCLbl.Caption := Tr('setup.keepassVideo');
  WillkommenLbl.Caption := Tr('setup.welcome');
  // Keep the designed width; otherwise a shorter translation narrows the status line of the installation.
  // Die entworfene Breite behalten, sonst verkürzt eine kürzere Übersetzung die Statuszeile der Installation.
  InstallLbl.AutoSize := False;
  // Use the full width of the progress bar; longer lines end with an ellipsis instead of a cut letter.
  // Die volle Breite des Fortschrittsbalkens nutzen; längere Zeilen enden mit Auslassungspunkten statt mitten im Wort.
  InstallLbl.Width := ProgressBar2.Left + ProgressBar2.Width - InstallLbl.Left;
  InstallLbl.EllipsisPosition := epEndEllipsis;
  InstallLbl.Caption := Tr('main.restartRequired');
  HinweisVerstandenBtn.Caption := Tr('setup.noticeUnderstood');
  InstallationCancelBtn.Caption := Tr('setup.cancelInstallation');
  Label9.Caption := Tr('setup.testedWith');
  PaperlessInstallierenBtn.Caption := Tr('common.installPaperless');
  HinweisMemo.Text := Tr('setup.notice');
end;

// Make this form appear as a normal window in the Windows taskbar.
// Dieses Formular als normales Fenster in der Windows-Taskleiste anzeigen.
procedure TSetupFrm.FormCreate(Sender: TObject);
begin
  ApplyLanguage;
  SetWindowLong(Handle, GWL_EXSTYLE,
  GetWindowLong(Handle, GWL_EXSTYLE) or WS_EX_APPWINDOW);
  SetWindowLong(Handle, GWL_HWNDPARENT, 0);
end;

// Richtet das Hinweisfenster aus und aktualisiert Docker-/Paperless-Zustand sowie passende Bedienelemente.
// Der Erinnerungsmodus unterdrückt die Installationsaufforderung; Dockerprüfungen bleiben Teil dieses bestehenden Ablaufs.
procedure TSetupFrm.FormShow(Sender: TObject);
begin
  if ApplicationClosing or Application.Terminated then Exit;
  CenterFormOnPrimaryMonitor(Self);
  TerminateApplicationOnClose := not AdditionalLocalInstallation;
  WantsInstall := False;
  InstallationSucceeded := False;
  PaperlessContainerExists := False;
  PaperlessContainerRunning := False;
  DockerAvailable := False;
  ShouldOpenPaperless := False;
   Panel14.ParentBackground := False;
  Panel14.StyleElements := Panel14.StyleElements - [seClient];
  Panel14.Color := $00234D11;
  StatusBar1.Panels.Clear;
  StatusBar1.Height:= 25;
  StatusBar1.Font.Size:= 10;
  StatusBar1.Font.Style:= [fsBold];
  StatusBar1.Panels.Add.Text := ' ' + AppStatusTitle + MainformFrm.GetFileVersion(Application.ExeName);
  InstallLbl.Visible := False;
  InstallLbl.AutoSize := False;
  InstallLbl.Caption := '';
  ProgressBar2.Min := 0;
  ProgressBar2.Max := 100;
  ProgressBar2.Position := 0;
  ProgressBar2.Visible := False;
  InstallationCancelBtn.Visible := False;
  InstallationCancelBtn.Enabled := False;
  if AdditionalLocalInstallation then
    HinweisVerstandenBtn.Caption := Tr('setup.backToServer');
  // Make link labels readable in dark mode.
  // Link-Beschriftungen im dunklen Modus lesbar machen.
  with LinkKlickLbl do
  begin
    StyleElements := StyleElements - [seFont];
    Transparent := True;
    Font.Color := clYellow;
  end;

  with ComputerRalleLbl do
  begin
    StyleElements := StyleElements - [seFont];
    Transparent := True;
    Font.Color := clYellow;
  end;

  if FileExists(NoticeFilePath) and not AdditionalLocalInstallation then
  begin
     PaperlessInstallierenBtn.Enabled := False;
  end
  else
  begin
    PaperlessInstallierenBtn.Enabled := True;
  end;

  // Check whether Docker and Paperless are already available.
  // Prüfen, ob Docker und Paperless bereits verfügbar sind.
  CheckDockerAvailable;
  if not DockerAvailable then
  begin
    if AdditionalLocalInstallation then ModalResult := mrCancel;
    Exit;
  end;
  if DockerAvailable = True then
  begin
    if NoticeReminderMode then
    begin
      // Hide the installation prompt when this is only the recurring notice.
      // Die Installationsaufforderung ausblenden, wenn dies nur der wiederkehrende Hinweis ist.
      SieBenoetigenDockerLbl.Visible := False;
      SieBenoetigenDockerLbl.Caption := '';
      PaperlessInstallierenBtn.Enabled := False;
    end
    else
    begin
      SieBenoetigenDockerLbl.Visible := True;
      SieBenoetigenDockerLbl.Caption := Tr('setup.dockerInstalled');
    end;
    WillkommenLbl.Visible := True;
    SieBenoetigenDockerLbl.Refresh;
    Label1.Visible := False;
    LinkKlickLbl.Visible := False;
    WillkommenLbl.Visible := True;
    ComputerRalleLbl.Visible := True;
  end;

  CheckPaperlessContainerStatus;
  // An incomplete additional installation can already have containers; allow a retry.
  // Eine unvollständige Nachinstallation kann bereits Container haben; erneuten Versuch erlauben.
  if (PaperlessContainerExists = True) and not AdditionalLocalInstallation then
  begin
    // Paperless is installed, so the user can open it directly.
    // Paperless ist installiert, daher kann der Benutzer es direkt öffnen.
    DockerGefundenLbl.Caption := Tr('setup.containerFound');
    WillkommenLbl.Visible := True;
    ComputerRalleLbl.Visible := True;
    LinkKlickLbl.Caption:= PaperlessLocalUrl;
    IsPaperlessInstallation := True;
    Label1.Caption:= Tr('setup.openPaperless');
    DockerGefundenLbl.Visible := True;
    with PaperlessInstallierenBtn do
    begin
      Enabled := False;
      Default := False;
      Cancel := False;
      Visible := True;
    end;
    HinweisVerstandenBtn.Default := True;
    HinweisVerstandenBtn.SetFocus;
  end;

  if (PaperlessContainerRunning = True) and not AdditionalLocalInstallation then
  begin
    // Paperless is running, so the user can open it directly.
    // Paperless läuft, daher kann der Benutzer es direkt öffnen.
    DockerGefundenLbl.Caption := Tr('setup.containerFound');
    LinkKlickLbl.Caption:= PaperlessLocalUrl;
    IsPaperlessInstallation := True;
    Label1.Caption:= Tr('setup.openPaperless');
    DockerGefundenLbl.Visible := True;
    with PaperlessInstallierenBtn do
    begin
      Enabled := False;
      Default := False;
      Cancel := False;
      Visible := True;
    end;
    HinweisVerstandenBtn.Default := True;
    HinweisVerstandenBtn.SetFocus;
  end;
end;
// Speichert die Bestätigung und deren Zeitpunkt oder merkt sie bis zur ersten Pfadwahl nur im Arbeitsspeicher.
// Der Zeitpunkt verhindert Wiederholungen im aktuellen Intervall; er verschiebt das feste Installationsraster nicht.
procedure TSetupFrm.NoticeAcceptedBtnClick(Sender: TObject);
var
  Ini: TAppSettingsIni;
begin
  if ApplicationClosing or Application.Terminated or FInstallationRunning then Exit;
  TerminateApplicationOnClose := False;
  if AdditionalLocalInstallation and not InstallationSucceeded then
  begin
    Close;
    Exit;
  end;
  if not InstallationPathReady then
  begin
    NoticeAcceptedBeforeInstallation := True;
    Close;
    Exit;
  end;
  if not DirectoryExists(Mainform.AppDataFolder) then ForceDirectories(AppDataFolder);
  // Store this state in the INI file.
  // Diesen Zustand in der INI-Datei speichern.
  Ini := TAppSettingsIni.Create(IncludeTrailingPathDelimiter(Mainform.AppDataFolder) + SettingsFileName);
   try
    try
      Ini.WriteString('Einrichtung', 'Hinweis verstanden', 'Ja');
      // Bestätigung im aktuellen 30-Tage-Intervall merken; der Installationstag bleibt unverändert.
      Ini.WriteDateTime('Einrichtung', 'Hinweis zuletzt verstanden', Now);
      Ini.UpdateFile;
    except
      CenteredShowMessage(Tr('setup.settingsNotWritable'));
    end;
   finally
    Ini.Free;
   end;
   Close;
end;

// Die erste Paperless-Einrichtung starten, nachdem der Benutzer bestätigt hat.
procedure TSetupFrm.InstallPaperlessBtnClick(Sender: TObject);
var
  ExitCode: Cardinal;
  Ini: TAppSettingsIni;
begin
  // Route the setup button through the same server installation as the settings button.
  // Den Einrichtungsbutton im Servermodus über denselben Ablauf wie in den Einstellungen führen.
  if ExternalInstallationSelected then
  begin
    MainformFrm.InstallServerPaperlessBtnClick(Sender);
    Exit;
  end;
  if ApplicationClosing or Application.Terminated or FInstallationRunning then Exit;
  FInstallationRunning := True;
  try
  WantsInstall := False;
  if not MainformFrm.SelectInstallationFolder then Exit;
  WantsInstall := True;
  BorderIcons := [];
  BorderStyle := bsSingle;
  // Step 1: Check whether Docker is available in the system PATH.
  // Schritt 1: Prüfen, ob Docker im System-PATH verfügbar ist.
  if not IsDockerInPath then
  begin
    CenteredMessageBox(
    Tr('setup.dockerMissing'),
    Tr('common.error'),
    MB_OK or MB_ICONERROR or MB_TOPMOST);
    WantsInstall := False;
    ComputerRalleLbl.Visible := False;
    HinweisVerstandenBtn.Enabled := False;
    WillkommenLbl.Visible := False;
    LinkKlickLbl.Visible := False;
    Exit;
  end else
  begin
    DockerGefundenLbl.Visible := True;
    DockerAvailable := True;
  end;
  // Step 2: Ask for confirmation before installation.
  // Schritt 2: Vor der Installation nach Bestätigung fragen.
  if CenteredMessageDlg(Tr('setup.installConfirm'), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
  begin
    WantsInstall := False;
    IsPaperlessInstallation := False;
    ShouldOpenPaperless := False;
    Exit;
  end;
  if ApplicationClosing or Application.Terminated then Exit;
  IsPaperlessInstallation := True;
  ShouldOpenPaperless := True;
  PaperlessInstallierenBtn.Enabled := False;
  HinweisVerstandenBtn.Enabled := False;
  //InstallationCancelBtn.Visible := True;
  //InstallationCancelBtn.Enabled := True;

  // Create the desktop consume folder if it does not exist.
  // Den Consume-Ordner auf dem Desktop erstellen, falls er nicht existiert.
  PaperlessInput := IncludeTrailingPathDelimiter(GetEnvironmentVariable('USERPROFILE')) + 'Desktop\' + PaperlessInputFolderName;
  if not DirectoryExists(PaperlessInput) then ForceDirectories(PaperlessInput);

  // Step 3: Check whether Docker is working.
  // Schritt 3: Prüfen, ob Docker funktioniert.
  if not Self.RunCommand('docker', 'info', ExitCode) or (ExitCode <> 0) then
  begin
    CenteredMessageBox(
      Tr('setup.dockerNotRunning'),
      Tr('common.error'),
      MB_OK or MB_ICONERROR or MB_TOPMOST);
      WantsInstall := False;
      ComputerRalleLbl.Visible := False;
      HinweisVerstandenBtn.Enabled := False;
      WillkommenLbl.Visible := False;
      LinkKlickLbl.Visible := False;
      ShellExecute(0, 'open', DockerDesktopUrl, nil, nil, SW_SHOWNORMAL);
      if not AdditionalLocalInstallation then Application.Terminate;
      // Keep this Exit in case code is added below later.
      // Dieses Exit beibehalten, falls später darunter Code ergänzt wird.
      Exit;
  end else
  begin
    // Docker is ready.
    // Docker ist bereit.
    DockerAvailable := True;
  end;

  if ApplicationClosing or Application.Terminated then Exit;
  if AdditionalLocalInstallation then
  begin
    // A failed retry must not inherit the completion flag of an older installation.
    // Ein fehlgeschlagener neuer Versuch darf keinen alten Installationsabschluss übernehmen.
    Ini := TAppSettingsIni.Create(IncludeTrailingPathDelimiter(AppDataFolder) + SettingsFileName);
    try
      Ini.WriteString('Einrichtung', 'Installation abgeschlossen', 'Nein');
      Ini.WriteString('Einrichtung', 'Lokale Installation abgeschlossen', 'Nein');
    finally
      Ini.Free;
    end;
  end;
  CreateDockerComposeFile;
  InstallationCancelBtn.Visible := False;
  InstallationCancelBtn.Enabled := False;
  IsPaperlessInstallation:= False;
  BorderIcons := [biSystemMenu, biMinimize, biMaximize];
  BorderStyle := bsSizeable;
  finally
    FInstallationRunning := False;
    if AdditionalLocalInstallation then
    begin
      IsPaperlessInstallation := False;
      BorderIcons := [biSystemMenu, biMinimize, biMaximize];
      BorderStyle := bsSizeable;
      HinweisVerstandenBtn.Enabled := True;
      PaperlessInstallierenBtn.Enabled := not InstallationSucceeded;
      if not InstallationSucceeded then ModalResult := mrCancel;
    end;
  end;
end;
// Eine laufende Erstinstallation abbrechen und bereits von Compose geladene Images entfernen.
procedure TSetupFrm.InstallationCancelBtnClick(Sender: TObject);
begin
  InstallationCancelBtn.Enabled := False;
  InstallLbl.Visible := True;
  InstallLbl.Caption := Tr('status.installCancelling');
  ProgressBar2.Visible := True;
  MainformFrm.CancelPaperlessInstallation;
  HinweisVerstandenBtn.Enabled := False;
end;

// Prüfen, ob Docker auf "docker info" antworten kann.
procedure TSetupFrm.CheckDockerAvailable;
var
  ExitCode: Cardinal;
begin
  // Check whether Docker is working.
  // Prüfen, ob Docker funktioniert.
  if not Self.RunCommand('docker', 'info', ExitCode) or (ExitCode <> 0) then
  begin
    CenteredMessageBox(
      Tr('setup.dockerNotRunning'),
      Tr('common.error'),
      MB_OK or MB_ICONERROR or MB_TOPMOST);
      DockerAvailable := False;
      WantsInstall := False;
      ComputerRalleLbl.Visible := False;
      HinweisVerstandenBtn.Enabled := False;
      WillkommenLbl.Visible := False;
      LinkKlickLbl.Visible := False;
      ShellExecute(0, 'open', DockerDesktopUrl, nil, nil, SW_SHOWNORMAL);
      if not AdditionalLocalInstallation then Application.Terminate;
      // Keep this Exit in case code is added below later.
      // Dieses Exit beibehalten, falls später darunter Code ergänzt wird.
      Exit;
  end
  else
  begin
    DockerAvailable := True;
  end;

end;

// Einen externen Befehl starten, darauf warten und den Exit-Code zurückgeben.
function TSetupFrm.RunCommand(const ExeName, Params: string; out ExitCode: Cardinal): Boolean;
const
  CommandTimeoutMs = 120000;
var
  SEInfo: TShellExecuteInfo;
  ProcHandle: THandle;
  WaitResult: DWORD;
begin
  // Clear the ShellExecuteInfo structure before use.
  // Die ShellExecuteInfo-Struktur vor der Verwendung leeren.
  ZeroMemory(@SEInfo, SizeOf(SEInfo));
  // Set the structure size.
  // Die Strukturgröße setzen.
  SEInfo.cbSize := SizeOf(TShellExecuteInfo);
  // Keep the process handle open so we can wait for the command to finish.
  // Das Prozess-Handle offen halten, damit auf das Befehlsende gewartet werden kann.
  SEInfo.fMask := SEE_MASK_NOCLOSEPROCESS;
  // No owner window.
  // Kein Besitzerfenster.
  SEInfo.Wnd := 0;
  // Start the program like a normal shell launch.
  // Das Programm wie einen normalen Shell-Start ausführen.
  SEInfo.lpVerb := 'open';
  // Executable name, for example "docker".
  // Name der ausführbaren Datei, zum Beispiel "docker".
  SEInfo.lpFile := PChar(ExeName);
  // Command parameters, for example "--version".
  // Befehlsparameter, zum Beispiel "--version".
  SEInfo.lpParameters := PChar(Params);
  // No special working directory.
  // Kein spezielles Arbeitsverzeichnis.
  SEInfo.lpDirectory := nil;
  // Start hidden.
  // Versteckt starten.
  SEInfo.nShow := SW_HIDE;
  // Try to start the process.
  // Versuchen, den Prozess zu starten.
  Result := ShellExecuteEx(@SEInfo);
  if Result then
  begin
    // Read the process handle.
    // Das Prozess-Handle lesen.
    ProcHandle := SEInfo.hProcess;
    // Wait until the process exits.
    // Warten, bis der Prozess beendet ist.
    WaitResult := WaitForSingleObject(ProcHandle, CommandTimeoutMs);
    if WaitResult = WAIT_TIMEOUT then
    begin
      TerminateProcess(ProcHandle, DWORD(-1));
      ExitCode := DWORD(-1);
      CloseHandle(ProcHandle);
      Result := False;
      Exit;
    end;
    // Read the process exit code.
    // Den Exit-Code des Prozesses lesen.
    GetExitCodeProcess(ProcHandle, ExitCode);
    // Close the process handle.
    // Das Prozess-Handle schließen.
    CloseHandle(ProcHandle);
  end
  else
  begin
    // Use -1 when the process could not be started.
    // -1 verwenden, wenn der Prozess nicht gestartet werden konnte.
    ExitCode := DWORD(-1);
  end;
end;

// Prüfen, ob Windows docker.exe über die PATH-Variable finden kann.
function TSetupFrm.IsDockerInPath: Boolean;
var
  Buffer: array[0..MAX_PATH - 1] of Char;
  Dummy: PChar;
begin
  // Search for docker.exe in the current PATH.
  // Im aktuellen PATH nach docker.exe suchen.
  Result := SearchPath(nil, 'docker.exe', nil, MAX_PATH, Buffer, Dummy) > 0;
end;


// Das KeePassXC-Hilfevideo öffnen.
procedure TSetupFrm.KeePassXCLblClick(Sender: TObject);
begin
  ShellExecute(0, 'open', KeePassHelpVideoUrl, nil, nil, SW_SHOWNORMAL);
end;

// Je nach aktuellem Formularzustand Paperless oder Docker öffnen.
procedure TSetupFrm.LinkClickLblClick(Sender: TObject);
begin
  // During installation the link opens Paperless; otherwise it opens Docker.
  // Während der Installation öffnet der Link Paperless, sonst öffnet er Docker.
  if ShouldOpenPaperless then
  ShellExecute(0, 'open', PaperlessLocalUrlWithSlash, nil, nil, SW_SHOWNORMAL) else
  ShellExecute(0, 'open', DockerDesktopUrl, nil, nil, SW_SHOWNORMAL);
end;

// Die ComputerRalle-Webseite öffnen.
procedure TSetupFrm.ComputerRalleLblClick(Sender: TObject);
begin
  ShellExecute(0, 'open', ComputerRalleSetupUrl, nil, nil, SW_SHOWNORMAL);
end;

// Übernimmt INI-/UI-Versionen und Secret Key und lässt den separaten Compose-Generator das YAML schreiben.
// Je nach Modus entsteht das Installations-/Updateskript oder ein Neustart. Diese Methode kann echte Docker-Aktionen anstoßen.
procedure TSetupFrm.CreateDockerComposeFile;
var
  ComposePath, ComposeContent, CandidatePath: string;
  PaperlessSecretKey: string;
  CmdFile: TStringList;
  Ini: TAppSettingsIni;
  Versions: TDockerImageVersions;
begin
  // External operations are not implemented yet.
  // Externe Vorgaenge sind noch nicht implementiert.
  if ExternalInstallationSelected then
  begin
    CenteredShowMessage(Tr('common.externalUnavailable'));
    Exit;
  end;
  if ApplicationClosing or Application.Terminated then Exit;
  ComposePath := IncludeTrailingPathDelimiter(AppDataFolder) + DockerComposeFileName;
  // Read image versions from the INI file and apply defaults when empty.
  // Image-Versionen aus der INI-Datei lesen und bei leeren Werten Standardwerte verwenden.
  Ini := TAppSettingsIni.Create(IncludeTrailingPathDelimiter(AppDataFolder) + SettingsFileName);
  try
    MainformFrm.redis_version_edit.Text := Ini.ReadString(IniSectionVersions, IniKeyRedisVersion, '');
    if MainformFrm.redis_version_edit.Text = '' then
      MainformFrm.redis_version_edit.Text := DefaultRedisVersion;

    MainformFrm.paperless_version_edit.Text := Ini.ReadString(IniSectionVersions, IniKeyPaperlessVersion, '');
    if MainformFrm.paperless_version_edit.Text = '' then
      MainformFrm.paperless_version_edit.Text := DefaultPaperlessVersion;

    MainformFrm.postgres_version_edit.Text := Ini.ReadString(IniSectionVersions, IniKeyPostgresVersion, '');
    if MainformFrm.postgres_version_edit.Text = '' then
      MainformFrm.postgres_version_edit.Text := DefaultPostgresVersion;

    // Compose respects custom tags; missing values use Gotenberg 8 and Tika 3.2.3.0.
    // Compose berücksichtigt eigene Tags; fehlende Werte erhalten Gotenberg 8 und Tika 3.2.3.0.
    MainformFrm.gotenberg_version_edit.Text := Ini.ReadString(IniSectionVersions, IniKeyGotenbergVersion, '');
    if MainformFrm.gotenberg_version_edit.Text = '' then
      MainformFrm.gotenberg_version_edit.Text := DefaultGotenbergVersion;

    MainformFrm.tika_version_edit.Text := Ini.ReadString(IniSectionVersions, IniKeyTikaVersion, '');
    if MainformFrm.tika_version_edit.Text = '' then
      MainformFrm.tika_version_edit.Text := DefaultTikaVersion;

    MainformFrm.alpine_version_edit.Text := Ini.ReadString(IniSectionVersions, IniKeyAlpineVersion, '');
    if MainformFrm.alpine_version_edit.Text = '' then
      MainformFrm.alpine_version_edit.Text := DefaultAlpineVersion;

    MainformFrm.busybox_version_edit.Text := Ini.ReadString(IniSectionVersions, IniKeyBusyboxVersion, '');
    if MainformFrm.busybox_version_edit.Text = '' then
      MainformFrm.busybox_version_edit.Text := DefaultBusyboxVersion;

    redis_version := MainformFrm.redis_version_edit.Text;
    paperless_ngx_version := MainformFrm.paperless_version_edit.Text;
    postgresql_version := MainformFrm.postgres_version_edit.Text;
    gotenberg_version := MainformFrm.gotenberg_version_edit.Text;
    tika_version := MainformFrm.tika_version_edit.Text;
    alpine_version := MainformFrm.alpine_version_edit.Text;
    busybox_version := MainformFrm.busybox_version_edit.Text;
    PaperlessSecretKey := GetOrCreatePaperlessSecretKey(Ini, ComposePath);
  finally
    Ini.Free;
  end;
  Versions.Paperless := paperless_ngx_version;
  Versions.Postgres := postgresql_version;
  Versions.Redis := redis_version;
  Versions.Gotenberg := gotenberg_version;
  Versions.Tika := tika_version;
  Versions.Alpine := alpine_version;
  Versions.Busybox := busybox_version;
  EnsurePaperlessScripts(AppDataFolder);
  ComposeContent := CreateDockerComposeContent(Versions, PaperlessInput, PaperlessSecretKey,
    TrashRetentionDays);

  // Write docker-compose.yml.
  // docker-compose.yml schreiben.
  CandidatePath := ComposePath;
  if IsUpdate and not CustomFileProtected(ComposePath) then
  begin
    if not FileExists(ComposePath) then
      raise Exception.Create(Tr('setup.previousComposeMissing'));
    CandidatePath := TPath.Combine(AppDataFolder, '.paperless-update-' + TGUID.NewGuid.ToString + '.yml');
  end;
  SaveDockerComposeFile(CandidatePath, ComposeContent);

  // Write the compose path marker file. It is migrated into the INI on startup.
  // Die Markerdatei für den Compose-Pfad schreiben. Sie wird beim Start in die INI migriert.
  if AdditionalLocalInstallation then
  begin
    // A mode switch does not rerun startup migration; publish the local path directly.
    // Ein Moduswechsel wiederholt die Startmigration nicht; den lokalen Pfad direkt speichern.
    Ini := TAppSettingsIni.Create(IncludeTrailingPathDelimiter(AppDataFolder) + SettingsFileName);
    try
      Ini.WriteString('Pfade', 'DockerComposePfad', ComposePath);
    finally
      Ini.Free;
    end;
    if FileExists(IncludeTrailingPathDelimiter(AppDataFolder) + ComposePathFileName) then
      TFile.Delete(IncludeTrailingPathDelimiter(AppDataFolder) + ComposePathFileName);
  end
  else
    TFile.WriteAllText(IncludeTrailingPathDelimiter(AppDataFolder) + ComposePathFileName, ComposePath);


  // Do not start here when the main form only needs to create a new compose file.
  // Hier nicht starten, wenn das Hauptformular nur eine neue Compose-Datei erstellen soll.
  if (ShouldWriteNewCompose = False) and (IsUpdate = False) then
  begin
    // Create and save the PowerShell script that starts docker-compose.yml.
    // Das PowerShell-Skript erstellen und speichern, das docker-compose.yml startet.
    CmdTargetPath := IncludeTrailingPathDelimiter(AppDataFolder) + 'starte_paperless.ps1';
    // Recreate the installation script on each generation.
    // Das Installationsskript bei jeder Erzeugung aktualisieren.
    begin
    PrepareSetupScriptWrite(CmdTargetPath);
    CmdFile := TStringList.Create;
    try
      CmdFile.Add('[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)');
      CmdFile.Add('$ErrorActionPreference = ''Stop''');
      AddPsFailureFunctions(CmdFile);
      CmdFile.Add('$ComposeDir = $PSScriptRoot');
      CmdFile.Add('try {');
      AddLocalOperationLock(CmdFile);
      CmdFile.Add('    $ComposeFile = Join-Path $PSScriptRoot ''docker-compose.yml''');
      CmdFile.Add('    $EmailFile = Join-Path $PSScriptRoot ''email-versand.env''');
      CmdFile.Add('');
      CmdFile.Add('    $null = Get-Command docker -CommandType Application -ErrorAction Stop');
      CmdFile.Add('');
      CmdFile.Add('    foreach ($File in @($ComposeFile, $EmailFile)) {');
      CmdFile.Add('        if (-not (Test-Path -LiteralPath $File -PathType Leaf)) {');
      CmdFile.Add('            throw ' + PsError('script.error.fileMissing', 'script.msg.fileMissing', ['$File']));
      CmdFile.Add('        }');
      CmdFile.Add('    }');
      CmdFile.Add('');
      CmdFile.Add('    Set-Location -LiteralPath $PSScriptRoot');
      CmdFile.Add('');
      CmdFile.Add('    docker info | Out-Null');
      CmdFile.Add('    if ($LASTEXITCODE -ne 0) {');
      CmdFile.Add('        throw ' + PsError('script.error.dockerEngine'));
      CmdFile.Add('    }');
      CmdFile.Add('');
      CmdFile.Add('    docker compose version');
      CmdFile.Add('    if ($LASTEXITCODE -ne 0) {');
      CmdFile.Add('        throw ' + PsError('script.error.dockerCompose'));
      CmdFile.Add('    }');
      CmdFile.Add('');
      CmdFile.Add('    docker compose -f $ComposeFile config --quiet');
      CmdFile.Add('    if ($LASTEXITCODE -ne 0) {');
      CmdFile.Add('        throw ' + PsError('script.error.composeInvalid'));
      CmdFile.Add('    }');
      CmdFile.Add('');
      // Set and verify Linux permissions in a temporary container before application startup.
      // Linux-Rechte vor dem Anwendungsstart in einem kurzlebigen Container setzen und prüfen.
      begin
        CmdFile.Add('    docker compose -f $ComposeFile run --rm --no-deps -T --user 0 --entrypoint /bin/sh paperless -c "chmod 755 /usr/src/paperless/scripts/master_pre_consume.sh ' +
          '&& test -x /usr/src/paperless/scripts/master_pre_consume.sh"');
        CmdFile.Add('    if ($LASTEXITCODE -ne 0) { throw ' + PsError('script.error.scriptRights') + ' }');
      end;
      CmdFile.Add('    docker compose --progress plain -f $ComposeFile up -d');
      CmdFile.Add('    if ($LASTEXITCODE -ne 0) {');
      CmdFile.Add('        throw ' + PsError('script.error.containerStart', 'script.msg.containerExit',
        [PsMsg('script.error.containerStart'), '$LASTEXITCODE']));
      CmdFile.Add('    }');
      CmdFile.Add('');
      CmdFile.Add('    $webReady = $false');
      CmdFile.Add('    $deadline = [DateTime]::UtcNow.AddMinutes(3)');
      CmdFile.Add('    $probe = "import http.client,sys; c=http.client.HTTPConnection(''127.0.0.1'',8000,timeout=3); c.request(''GET'',''/''); r=c.getresponse(); sys.exit(0 if 200 <= r.status < 400 or r.status in (401,403) else 1)"');
      CmdFile.Add('    $oldPreference = $ErrorActionPreference');
      CmdFile.Add('    try {');
      CmdFile.Add('      $ErrorActionPreference = ''Continue''');
      CmdFile.Add('      do {');
      CmdFile.Add('        docker compose -f $ComposeFile exec -T paperless python3 -c $probe 2>$null | Out-Null');
      CmdFile.Add('        if ($LASTEXITCODE -eq 0) { $webReady = $true; break }');
      CmdFile.Add('        Start-Sleep -Seconds 2');
      CmdFile.Add('      } while ([DateTime]::UtcNow -lt $deadline)');
      CmdFile.Add('    } finally { $ErrorActionPreference = $oldPreference }');
      CmdFile.Add('    if (-not $webReady) { throw ' + PsMsg('script.msg.webNotReady') + ' }');
      CmdFile.Add('    exit 0');
      CmdFile.Add('} catch {');
      CmdFile.Add('    Write-PaperlessFailure $_.Exception.Data[''PaperlessCode''] $_.Exception.Message');
      CmdFile.Add('    exit 1');
      CmdFile.Add('} finally {');
      CmdFile.Add('    if ($OperationLock) { $OperationLock.Dispose() }');
      CmdFile.Add('}');
      CmdFile.SaveToFile(CmdTargetPath, TEncoding.UTF8);
      MarkSetupScriptHidden(CmdTargetPath);
    finally
      CmdFile.Free;
    end;
    end;
    MainformFrm.StartAndMonitorCmdScript;
  end;

  // Update mode: rebuild the compose setup and restart Paperless.
  // Update-Modus: Compose-Konfiguration neu erstellen und Paperless neu starten.
  if IsUpdate = True then
  begin
    // Create and save the PowerShell script for the Docker restart.
    // Das PowerShell-Skript für den Docker-Neustart erstellen und speichern.
    CmdTargetPath := IncludeTrailingPathDelimiter(AppDataFolder) + 'update_paperless.ps1';
    // Recreate the update script on each generation.
    // Das Updateskript bei jeder Erzeugung aktualisieren.
    begin
      PrepareSetupScriptWrite(CmdTargetPath);
      CmdFile := TStringList.Create;
      try
        CmdFile.Add('[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)');
        CmdFile.Add('$ErrorActionPreference = ''Stop''');
        AddPsFailureFunctions(CmdFile);
        CmdFile.Add('function Invoke-Step([scriptblock]$Command, [string]$ErrorMessage, [string]$ErrorCode) {');
        CmdFile.Add('  & $Command');
        CmdFile.Add('  if ($LASTEXITCODE -ne 0) { throw (New-PaperlessError $ErrorCode ' + PsMsg('script.msg.exitCode', ['$ErrorMessage', '$LASTEXITCODE']) + ') }');
        CmdFile.Add('}');
        CmdFile.Add('function Wait-Countdown([int]$Seconds) {');
        CmdFile.Add('  for ($i = $Seconds; $i -ge 1; $i--) { Write-Host $i; Start-Sleep -Seconds 1 }');
        CmdFile.Add('}');

        CmdFile.Add('$ActiveCompose = ' + #39 +
          StringReplace(ComposePath, #39, #39#39, [rfReplaceAll]) + #39);
        CmdFile.Add('$Candidate = ' + #39 + StringReplace(CandidatePath, #39, #39#39, [rfReplaceAll]) + #39);
        CmdFile.Add('$ComposeDir = Split-Path -Parent $ActiveCompose');
        CmdFile.Add('$activate = $false');
        CmdFile.Add('$MigrationMayHaveRun = $false');
        CmdFile.Add('try {');
        AddLocalOperationLock(CmdFile);
        CmdFile.Add('  Set-Location -LiteralPath $ComposeDir');
        CmdFile.Add('  Invoke-Step { docker compose -f $Candidate config --quiet } ' + PsMsg('script.msg.preparedComposeInvalid'));
        CmdFile.Add('  Invoke-Step { docker compose --progress plain -f $Candidate pull } ' + PsMsg('script.msg.imagesNotLoaded'));
        CmdFile.Add('  Invoke-Step { docker compose -f $Candidate run --rm --no-deps -T --user 0 --entrypoint chmod paperless 755 /usr/src/paperless/scripts/master_pre_consume.sh } ' + PsStepError('script.error.scriptRights'));
        CmdFile.Add('  $activate = $true');
        CmdFile.Add('  Invoke-Step { docker compose -f $ActiveCompose stop paperless } ' + PsMsg('script.msg.paperlessNotStopped'));
        CmdFile.Add('  Invoke-Step { docker compose --progress plain -f $Candidate up -d db broker gotenberg tika } ' + PsMsg('script.msg.baseServices'));
        CmdFile.Add('  $ready = $false');
        CmdFile.Add('  for ($i = 0; $i -lt 60; $i++) {');
        CmdFile.Add('    docker compose -f $Candidate exec -T db pg_isready -q -U paperless -d paperless');
        CmdFile.Add('    if ($LASTEXITCODE -eq 0) { $ready = $true; break }');
        CmdFile.Add('    Start-Sleep -Seconds 2');
        CmdFile.Add('  }');
        CmdFile.Add('  if (-not $ready) { throw ' + PsError('script.error.dbTimeout') + ' }');
        CmdFile.Add('  $MigrationMayHaveRun = $true');
        CmdFile.Add('  Invoke-Step { docker compose -f $Candidate run --rm --no-deps -T --entrypoint python3 paperless /usr/src/paperless/src/manage.py migrate --noinput } ' + PsMsg('script.msg.djangoFailed'));
        CmdFile.Add('  Invoke-Step { docker compose -f $Candidate exec -T db psql -X -w -U paperless -d paperless -v ON_ERROR_STOP=1 -c ''ALTER DATABASE paperless REFRESH COLLATION VERSION;'' } ' + PsMsg('script.msg.collationFailed'));
        CmdFile.Add('  Invoke-Step { docker compose -f $Candidate up -d paperless } ' + PsMsg('script.msg.paperlessNotStarted'));
        CmdFile.Add('  $webReady = $false');
        CmdFile.Add('  $deadline = [DateTime]::UtcNow.AddMinutes(3)');
        CmdFile.Add('  $probe = "import http.client,sys; c=http.client.HTTPConnection(''127.0.0.1'',8000,timeout=3); c.request(''GET'',''/''); r=c.getresponse(); sys.exit(0 if 200 <= r.status < 400 or r.status in (401,403) else 1)"');
        CmdFile.Add('  $oldPreference = $ErrorActionPreference');
        CmdFile.Add('  try {');
        CmdFile.Add('    $ErrorActionPreference = ''Continue''');
        CmdFile.Add('    do {');
        CmdFile.Add('      docker compose -f $Candidate exec -T paperless python3 -c $probe 2>$null | Out-Null');
        CmdFile.Add('      if ($LASTEXITCODE -eq 0) { $webReady = $true; break }');
        CmdFile.Add('      Start-Sleep -Seconds 2');
        CmdFile.Add('    } while ([DateTime]::UtcNow -lt $deadline)');
        CmdFile.Add('  } finally { $ErrorActionPreference = $oldPreference }');
        CmdFile.Add('  if (-not $webReady) { throw ' + PsMsg('script.msg.webNotReady') + ' }');
        CmdFile.Add('  if ($Candidate -ne $ActiveCompose) {');
        CmdFile.Add('    $previous = $Candidate + ''.old''');
        CmdFile.Add('    [IO.File]::Replace($Candidate, $ActiveCompose, $previous)');
        CmdFile.Add('    Remove-Item -LiteralPath $previous -Force -ErrorAction SilentlyContinue');
        CmdFile.Add('  }');
        CmdFile.Add('  exit 0');
        CmdFile.Add('} catch {');
        CmdFile.Add('  $detail = $_.Exception.Message');
        CmdFile.Add('  $detailCode = $_.Exception.Data[''PaperlessCode'']');
        CmdFile.Add('  if ($activate -and -not $MigrationMayHaveRun) {');
        CmdFile.Add('    try { Invoke-Step { docker compose -f $ActiveCompose up -d --pull never } ' + PsMsg('script.msg.previousServices') + ' }');
        CmdFile.Add('    catch { $detail += '' '' + $_.Exception.Message }');
        CmdFile.Add('  } elseif ($MigrationMayHaveRun) {');
        CmdFile.Add('    $detail = ' + PsMsg('script.msg.maybeMigrated', ['$detail']));
        CmdFile.Add('  }');
        CmdFile.Add('  Write-PaperlessFailure $detailCode $detail');
        CmdFile.Add('  exit 1');
        CmdFile.Add('} finally {');
        CmdFile.Add('  if ($OperationLock) { $OperationLock.Dispose() }');
        CmdFile.Add('  if ($Candidate -ne $ActiveCompose -and [IO.File]::Exists($Candidate)) {');
        CmdFile.Add('    Remove-Item -LiteralPath $Candidate -Force -ErrorAction SilentlyContinue');
        CmdFile.Add('  }');
        CmdFile.Add('}');
        CmdFile.SaveToFile(CmdTargetPath, TEncoding.UTF8);
        MarkSetupScriptHidden(CmdTargetPath);
      finally
        CmdFile.Free;
      end;
    end;
    MainformFrm.StartAndMonitorCmdScript;
  end;

end;

// Start Paperless from the generated docker-compose.yml file.
// Paperless aus der generierten docker-compose.yml-Datei starten.
procedure TSetupFrm.StartDockerCompose;
var
  ExitCode: Cardinal;
begin
  if not RunCommand('docker', 'compose -f "' + ComposePath + '" up -d', ExitCode) or (ExitCode <> 0) then
  begin
    CenteredMessageBox(
      Tr('setup.composeStartFailed'),
      Tr('common.error'),
      MB_OK or MB_ICONERROR or MB_TOPMOST);
  end
  else
  begin
    RunCommand('docker', 'image prune -f', ExitCode);
    CenteredMessageBox(
      Tr('setup.paperlessStarted'),
      Tr('common.success'),
      MB_OK or MB_ICONINFORMATION or MB_TOPMOST);
  end;
end;

// Ermittelt Existenz und Laufstatus über Compose-Projekt- und Service-Labels.
// Andere Paperless-Installationen auf derselben Docker Engine zählen damit nicht als PG18-Installation.
procedure TSetupFrm.CheckPaperlessContainerStatus;
var
  ComposePath: string;
  Output: TStringList;
begin
  // Reset status flags first.
  // Status-Flags zuerst zurücksetzen.
  PaperlessContainerExists := False;
  PaperlessContainerRunning := False;

  // Check whether docker-compose.yml exists.
  // Prüfen, ob docker-compose.yml existiert.
  ComposePath := IncludeTrailingPathDelimiter(Mainform.AppDataFolder) + DockerComposeFileName;
  if not FileExists(ComposePath) then
    Exit;

  Output := TStringList.Create;
  try
    // Ausschließlich den Paperless-Dienst des PG18-Composeprojekts berücksichtigen.
    if RunCommandAndCapture(
         'docker',
         ['ps', '-a', '--filter', 'label=com.docker.compose.project=' + ComposeProjectName, '--filter', 'label=com.docker.compose.service=paperless', '--format', '{{.Names}}'],
         Output
       ) and (Trim(Output.Text) <> '') then
      PaperlessContainerExists := True;

    // Check whether that container is running.
    // Prüfen, ob dieser Container läuft.
    Output.Clear;
    if RunCommandAndCapture(
         'docker',
         ['ps', '--filter', 'label=com.docker.compose.project=' + ComposeProjectName, '--filter', 'label=com.docker.compose.service=paperless', '--filter', 'status=running', '--format', '{{.Names}}'],
         Output
       ) and (Trim(Output.Text) <> '') then
      PaperlessContainerRunning := True;
  finally
    Output.Free;
  end;
end;

// Startet einen Prozess verdeckt und sammelt dessen stdout/stderr gemeinsam über eine Pipe.
// True bestätigt abgeschlossene Ausgabeerfassung; der native Exitcode wird hier nicht ausgewertet.
function TSetupFrm.RunCommandAndCapture(const ExeName: string; const Params: array of string; Output: TStrings): Boolean;
const
  CommandTimeoutMs = 120000;
var
  CmdLine: string;
  I: Integer;
  SecurityAttr: TSecurityAttributes;
  ReadPipe, WritePipe: THandle;
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  Buffer: array[0..2047] of AnsiChar;
  BytesRead, BytesAvailable, ReadSize: DWORD;
  WaitResult: DWORD;
  StartTick: UInt64;
  TotalOutput: string;
  Chunk: AnsiString;
begin
  Result := False;
  Output.Clear;

  // Build the command line.
  // Die Befehlszeile zusammenbauen.
  CmdLine := '"' + ExeName + '"';
  for I := Low(Params) to High(Params) do
    CmdLine := CmdLine + ' ' + Params[I];

  // Prepare inheritable pipe handles.
  // Vererbbare Pipe-Handles vorbereiten.
  ZeroMemory(@SecurityAttr, SizeOf(SecurityAttr));
  SecurityAttr.nLength := SizeOf(SecurityAttr);
  SecurityAttr.bInheritHandle := True;
  SecurityAttr.lpSecurityDescriptor := nil;

  // Create the pipe used to capture output.
  // Die Pipe zum Erfassen der Ausgabe erstellen.
  if not CreatePipe(ReadPipe, WritePipe, @SecurityAttr, 0) then Exit;
  try
    ZeroMemory(@StartupInfo, SizeOf(StartupInfo));
    StartupInfo.cb := SizeOf(StartupInfo);
    StartupInfo.dwFlags := STARTF_USESHOWWINDOW or STARTF_USESTDHANDLES;
    StartupInfo.hStdOutput := WritePipe;
    StartupInfo.hStdError := WritePipe;
    StartupInfo.wShowWindow := SW_HIDE;

    ZeroMemory(@ProcessInfo, SizeOf(ProcessInfo));

    if CreateProcess(nil, PChar(CmdLine), nil, nil, True, 0, nil, nil, StartupInfo, ProcessInfo) then
    begin
      CloseHandle(WritePipe); // Stop writing so the reader can finish.
      // Schreiben beenden, damit der Leser fertig werden kann.
      WritePipe := 0;
      TotalOutput := '';
      StartTick := GetTickCount64;
      repeat
        WaitResult := WaitForSingleObject(ProcessInfo.hProcess, 50);
        repeat
          BytesAvailable := 0;
          if not PeekNamedPipe(ReadPipe, nil, 0, nil, @BytesAvailable, nil) then
            Break;
          if BytesAvailable = 0 then
            Break;
          BytesRead := 0;
          if BytesAvailable > SizeOf(Buffer) then
            ReadSize := SizeOf(Buffer)
          else
            ReadSize := BytesAvailable;
          if ReadFile(ReadPipe, Buffer, ReadSize, BytesRead, nil) and (BytesRead > 0) then
          begin
            SetString(Chunk, PAnsiChar(@Buffer[0]), BytesRead);
            TotalOutput := TotalOutput + string(Chunk);
          end
          else
            Break;
        until False;
        if (WaitResult = WAIT_TIMEOUT) and (GetTickCount64 - StartTick > CommandTimeoutMs) then
          Break;
      until WaitResult <> WAIT_TIMEOUT;
      if WaitResult <> WAIT_OBJECT_0 then
      begin
        TerminateProcess(ProcessInfo.hProcess, DWORD(-1));
        CloseHandle(ProcessInfo.hProcess);
        CloseHandle(ProcessInfo.hThread);
        Exit;
      end;
      repeat
        BytesRead := 0;
        if ReadFile(ReadPipe, Buffer, SizeOf(Buffer) - 1, BytesRead, nil) and (BytesRead > 0) then
        begin
          SetString(Chunk, PAnsiChar(@Buffer[0]), BytesRead);
          TotalOutput := TotalOutput + string(Chunk);
        end;
      until BytesRead = 0;

      Output.Text := Trim(TotalOutput);
      CloseHandle(ProcessInfo.hProcess);
      CloseHandle(ProcessInfo.hThread);
      Result := True;
    end;
  finally
    if WritePipe <> 0 then
      CloseHandle(WritePipe);
    CloseHandle(ReadPipe);
  end;
end;

// Die Docker-Image-Versionen schreiben, die für ein Backup verwendet wurden.
procedure TSetupFrm.WriteImageVersion(const TargetPath: string);
var
  Ini: TAppSettingsIni;
  Txt: TStringList;
  Keys, Versions: array[0..6] of string;
  I: Integer;
  IniPath, FinalPath: string;
begin
  // Normalize the target path.
  // Den Zielpfad normalisieren.
  FinalPath := ExpandFileName(TargetPath);

  // Make sure the folder exists.
  // Sicherstellen, dass der Ordner existiert.
  if not DirectoryExists(FinalPath) then
    ForceDirectories(FinalPath);

  IniPath := IncludeTrailingPathDelimiter(Mainform.AppDataFolder) + SettingsFileName;
  if not FileExists(IniPath) then Exit;

  Ini := TAppSettingsIni.Create(IniPath);
  Txt := TStringList.Create;
  try
    Keys[0] := 'Paperless-Version';
    Keys[1] := 'Postgres-Version';
    Keys[2] := IniKeyRedisVersion;
    Keys[3] := 'Gotenberg-Version';
    Keys[4] := 'Tika-Version';
    Keys[5] := 'Alpine-Version';
    Keys[6] := 'Busybox-Version';

    for I := 0 to High(Keys) do
      Versions[I] := Ini.ReadString('Versionen', Keys[I], Tr('script.msg.unknown'));

    Txt.Add(Tr('script.msg.versionsTitle'));
    Txt.Add('---------------------------------------------------------');
    for I := 0 to High(Keys) do
      Txt.Add(Keys[I] + ': ' + Versions[I]);
    Txt.Add('');
    Txt.Add(TrFmt('script.msg.versionsCreated', [DateTimeToStr(Now)]));

    // Write the version file into the backup subfolder.
    // Die Versionsdatei in den Backup-Unterordner schreiben.
    Txt.SaveToFile(IncludeTrailingPathDelimiter(FinalPath) + ImageVersionsFileName, TEncoding.UTF8);
  finally
    Ini.Free;
    Txt.Free;
  end;
end;

end.
