$ErrorActionPreference='Stop'
# Checks the language files: valid UTF-8 JSON, meta.code matches the file name,
# en-US contains every key and placeholders like %s/%d match en-US.
# Prüft die Sprachdateien: gültiges UTF-8-JSON, meta.code passt zum Dateinamen,
# en-US enthält jeden Schlüssel und Platzhalter wie %s/%d stimmen mit en-US überein.
$langDir=Join-Path (Split-Path $PSScriptRoot -Parent) 'lang'
$utf8=New-Object Text.UTF8Encoding($false,$true)
function ReadLang([string]$path){
 $text=$utf8.GetString([IO.File]::ReadAllBytes($path)).TrimStart([char]0xFEFF)
 return $text | ConvertFrom-Json
}
function Placeholders([string]$s){
 return (([regex]::Matches($s,'%(\d+:)?-?\d*(\.\d+)?[dsfegnmpuxDSFEGNMPUX]')|ForEach-Object{$_.Value.ToLowerInvariant()}) | Sort-Object) -join ' '
}
$files=Get-ChildItem -LiteralPath $langDir -Filter '*.json'
$refPath=Join-Path $langDir 'en-US.json'
if(-not (Test-Path -LiteralPath $refPath)){throw 'en-US.json is missing'}
$ref=ReadLang $refPath
$refKeys=@($ref.strings.PSObject.Properties.Name)
$failures=New-Object 'Collections.Generic.List[string]'
foreach($file in $files){
 $code=[IO.Path]::GetFileNameWithoutExtension($file.Name)
 $lang=ReadLang $file.FullName
 if($lang.meta.code -ne $code){$failures.Add("${code}: meta.code is '$($lang.meta.code)'")}
 if([string]::IsNullOrWhiteSpace($lang.meta.name)){$failures.Add("${code}: meta.name is empty")}
 foreach($p in $lang.strings.PSObject.Properties){
  if($p.Value -isnot [string]){$failures.Add("${code}: $($p.Name) is not a string");continue}
  if($refKeys -notcontains $p.Name){$failures.Add("${code}: $($p.Name) missing in en-US.json");continue}
  if((Placeholders $p.Value) -ne (Placeholders $ref.strings.($p.Name))){$failures.Add("${code}: $($p.Name) placeholders differ from en-US")}
 }
 $missing=@($refKeys | Where-Object {@($lang.strings.PSObject.Properties.Name) -notcontains $_})
 # Missing translations fall back to en-US at runtime; report them without failing.
 # Fehlende Übersetzungen fallen zur Laufzeit auf en-US zurück; nur melden, nicht abbrechen.
 if($missing.Count -gt 0){Write-Output "INFO ${code}: $($missing.Count) untranslated key(s): $($missing -join ', ')"}
 Write-Output "CHECKED $code"
}
# Every language file must be embedded through LanguageFiles.rc and listed in AppLanguage.pas.
# Jede Sprachdatei muss über LanguageFiles.rc eingebettet und in AppLanguage.pas aufgeführt sein.
$root=Split-Path $PSScriptRoot -Parent
$rc=[IO.File]::ReadAllText((Join-Path $root 'LanguageFiles.rc'))
$unit=[IO.File]::ReadAllText((Join-Path $root 'AppLanguage.pas'))
$listed=[regex]::Match($unit,"EmbeddedLanguageCodes\s*:[^=]*=\s*\(([^)]*)\)").Groups[1].Value
foreach($file in $files){
 $code=[IO.Path]::GetFileNameWithoutExtension($file.Name)
 $res='LANG_'+$code.ToUpperInvariant().Replace('-','_')
 if($rc -notmatch ('(?m)^\s*'+[regex]::Escape($res)+'\s+RCDATA\s+"lang\\\\'+[regex]::Escape($file.Name)+'"')){$failures.Add("${code}: missing in LanguageFiles.rc")}
 if($listed -notmatch ("'"+[regex]::Escape($code)+"'")){$failures.Add("${code}: missing in EmbeddedLanguageCodes")}
}
if($failures.Count -gt 0){throw ($failures -join "`n")}
Write-Output 'PASS language files'
