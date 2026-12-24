$ErrorActionPreference='Stop'
# The program recognizes script output by the German texts of script.msg.* and script.log.* in de-DE.json.
# Every fixed part of these texts must still exist in the script sources.
# Das Programm erkennt die Skriptausgabe an den deutschen Texten von script.msg.* und script.log.* in de-DE.json.
# Jeder feste Teil dieser Texte muss in den Skriptquellen weiterhin vorkommen.
$root=Split-Path $PSScriptRoot -Parent
$utf8=New-Object Text.UTF8Encoding($false,$true)
$names='ScriptGenerator.pas','SetupForm.pas','BackupRestoreServer.pas','LocalRestoreWorker.inc','ServerBackupWorker.inc','ServerInstallWorker.inc','ServerMaintenanceJob.inc','ServerRestoreWorker.inc','ServerUpdateWorker.inc'
$source=($names | ForEach-Object {$utf8.GetString([IO.File]::ReadAllBytes((Join-Path $root $_)))}) -join "`n"
$source=$source.Replace("''","'")
$strings=($utf8.GetString([IO.File]::ReadAllBytes((Join-Path $root 'lang\de-DE.json'))).TrimStart([char]0xFEFF) | ConvertFrom-Json).strings
$count=0;$failures=New-Object 'Collections.Generic.List[string]'
foreach($p in $strings.PSObject.Properties){
 if($p.Name -notmatch '^script\.(msg|log)\.'){continue}
 $count++
 foreach($part in ($p.Value -split '%s')){
  $text=$part.Replace('%%','%').Trim()
  if($text -and $source.IndexOf($text,[StringComparison]::Ordinal) -lt 0){$failures.Add("$($p.Name): '$text' not found in the script sources")}
 }
}
if($count -eq 0){throw 'No script.msg texts found'}
if($failures.Count -gt 0){throw ($failures -join "`n")}
Write-Output "PASS script messages ($count)"
