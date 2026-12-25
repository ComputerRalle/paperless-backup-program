$ErrorActionPreference='Stop'
# The generated scripts take their texts from the language files with PsMsg, ShMsg, PyMsg, PsError and PsStepError.
# Every key must exist, the number of arguments must match, and no German text may be written directly in a script.
# Die erzeugten Skripte holen ihre Texte mit PsMsg, ShMsg, PyMsg, PsError und PsStepError aus den Sprachdateien.
# Jeder Schlüssel muss vorhanden sein, die Zahl der Argumente passen, und kein Skript darf deutschen Text direkt enthalten.
$root=Split-Path $PSScriptRoot -Parent
$utf8=New-Object Text.UTF8Encoding($false,$true)
function ReadText([string]$name){return $utf8.GetString([IO.File]::ReadAllBytes((Join-Path $root $name))).TrimStart([char]0xFEFF)}
$names='ScriptGenerator.pas','SetupForm.pas','BackupRestoreServer.pas','LocalRestoreWorker.inc','ServerBackupWorker.inc','ServerInstallWorker.inc','ServerMaintenanceJob.inc','ServerRestoreWorker.inc','ServerUpdateWorker.inc'
$strings=(ReadText 'lang\de-DE.json' | ConvertFrom-Json).strings
$failures=New-Object 'Collections.Generic.List[string]'
$calls=[regex]"\b(PsMsg|ShMsg|PyMsg|PsError|PsStepError)\('([\w.]+)'(?:,\s*'(script\.[\w.]+)')?(,\s*\[)?"
# Count the top-level arguments of an open array that starts at $start.
# Die Argumente der obersten Ebene eines offenen Arrays ab $start zählen.
function CountArguments([string]$text,[int]$start){
 $depth=0;$count=1;$quoted=$false
 for($i=$start;$i -lt $text.Length;$i++){
  $c=$text[$i]
  if($c -eq "'"){$quoted=-not $quoted;continue}
  if($quoted){continue}
  if($c -eq ']' -and $depth -eq 0){return $count}
  if('([' -match [regex]::Escape($c)){$depth++}elseif(')]' -match [regex]::Escape($c)){$depth--}
  elseif($c -eq ',' -and $depth -eq 0){$count++}
 }
 throw 'Argument list has no end'
}
$count=0
foreach($name in $names){
 $source=ReadText $name
 foreach($m in $calls.Matches($source)){
  $count++
  $key=$m.Groups[2].Value;if($m.Groups[3].Success){$key=$m.Groups[3].Value}
  $property=$strings.PSObject.Properties[$key]
  if(-not $property){$failures.Add("${name}: $key is missing in de-DE.json");continue}
  $expected=[regex]::Matches($property.Value.Replace('%%',''),'%s').Count
  $actual=0;if($m.Groups[4].Success){$actual=CountArguments $source ($m.Index+$m.Length)}
  if($actual -ne $expected){$failures.Add("${name}: $key has $actual argument(s), expected $expected")}
 }
 $number=0
 foreach($line in ($source -split "`r?`n")){
  $number++
  if($line -match '\.Add\(' -and $line -match '[\u00E4\u00F6\u00FC\u00DF\u00C4\u00D6\u00DC]|\b(Fehler|fehlgeschlagen|konnte|wurde|nicht|Bitte)\b'){$failures.Add("${name}:$number contains German text")}
 }
}
if($count -eq 0){throw 'No script texts found'}
if($failures.Count -gt 0){throw ($failures -join "`n")}
Write-Output "PASS script messages ($count)"
