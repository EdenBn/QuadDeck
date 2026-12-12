# QuadDeck install to the radio's SD card · © 2026 Eden Banim
# Safety: a full card backup first; only the widget folder, its model picture and a NEW model are written.
#   1. full backup of the SD card to backup\sd-<date-time>\, checked file by file count
#   2. copy src\WIDGETS\QuadDeck to <SD>\WIDGETS\QuadDeck (the widget's own craft logs on the card are kept)
#      and src\SCRIPTS\TOOLS\QD_Find.lua to <SD>\SCRIPTS\TOOLS (Find my quad in the Tools menu)
#   3. with -CreateModel: a NEW model "QuadDeck", copied from the model in use (or -Model modelN.yml), with
#      QuadDeck as its first screen. The source model is only read; nothing else on the card is changed.
# Usage: powershell -File tools\install.ps1 -Sd E:                     (shows the plan, writes nothing)
#        powershell -File tools\install.ps1 -Sd E: -Go                 (backs up, then installs)
#        powershell -File tools\install.ps1 -Sd E: -Go -CreateModel    (also adds the QuadDeck model)
param([Parameter(Mandatory = $true)][string]$Sd, [switch]$Go, [switch]$CreateModel, [string]$Model)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$sd = $Sd.TrimEnd('\') + '\'
$src = Join-Path $root "src\WIDGETS\QuadDeck"
$dst = Join-Path $sd "WIDGETS\QuadDeck"

if (-not (Test-Path (Join-Path $sd "RADIO")) -or -not (Test-Path (Join-Path $sd "MODELS"))) {
  throw "$sd does not look like an EdgeTX SD card (no RADIO and MODELS folders). Nothing done."
}
$bak = Join-Path $root ("backup\sd-" + (Get-Date -Format "yyyy-MM-dd-HHmm"))
$files = (Get-ChildItem $sd -Recurse -File -Force | Measure-Object).Count
Write-Host "SD card:   $sd ($files files)"
Write-Host "Backup to: $bak"
Write-Host "Install:   $src -> $dst"
if ($CreateModel) {
  if (-not $Model) {
    $cur = Select-String -Path (Join-Path (Join-Path $sd "RADIO") "radio.yml") -Pattern '^currModelFilename: "(.+)"' | Select-Object -First 1
    if ($cur) { $Model = $cur.Matches[0].Groups[1].Value }
  }
  if (-not $Model -or -not (Test-Path (Join-Path $sd "MODELS\$Model"))) { throw "Model to copy not found. Pass -Model modelN.yml." }
  $nm = (Get-Content (Join-Path $sd "MODELS\$Model") -TotalCount 4 | Select-String 'name: "(.*)"').Matches[0].Groups[1].Value
  Write-Host "New model: QuadDeck, copied from $Model ($nm), QuadDeck as its first screen"
}
if (-not $Go) { Write-Host "Plan only. Run again with -Go to back up and install."; exit 0 }

# 1. backup, then check the count
New-Item -ItemType Directory -Force $bak | Out-Null
Copy-Item -Path (Join-Path $sd "*") -Destination $bak -Recurse -Force
$copied = (Get-ChildItem $bak -Recurse -File -Force | Measure-Object).Count
if ($copied -lt $files) { throw "Backup has $copied of $files files. Install stopped; the card is untouched." }
Write-Host "Backup OK: $copied files."
# keep the earliest backup (the card before QuadDeck) and this one; older install backups go to the Recycle Bin
Add-Type -AssemblyName Microsoft.VisualBasic
$all = @(Get-ChildItem (Join-Path $root "backup") -Directory -Filter "sd-*" | Sort-Object Name)
$all | Where-Object { $_.Name -ne $all[0].Name -and $_.FullName -ne $bak } | ForEach-Object {
  [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($_.FullName, 'OnlyErrorDialogs', 'SendToRecycleBin')
}

# 2. install: widget files only; stale compiled .luac removed so the radio uses the new code
$was = Join-Path $sd "WIDGETS\TXLauncher"               # the old name: its crafts, logs and settings come along, then
if ((Test-Path $was) -and -not (Test-Path $dst)) {      # the old folder and Tools entry go (both are in the backup above)
  Copy-Item -Path $was -Destination $dst -Recurse -Force
  Remove-Item $was -Recurse -Force
  $wt = Join-Path $sd "SCRIPTS\TOOLS\TXL_Find.lua"
  if (Test-Path $wt) { Remove-Item $wt -Force }
  Write-Host "Moved your data from WIDGETS\TXLauncher; the old folder is removed (it is in the backup)."
}
New-Item -ItemType Directory -Force $dst | Out-Null
Get-ChildItem $dst -Filter *.luac -Recurse -ErrorAction SilentlyContinue | Remove-Item -Force
$old = Join-Path $dst "sounds"                  # voice files of older versions (EdgeTX speaks its own alarms)
if (Test-Path $old) { Remove-Item $old -Recurse -Force }
Copy-Item -Path (Join-Path $src "*") -Destination $dst -Recurse -Force
$tools = Join-Path $sd "SCRIPTS\TOOLS"                 # Find my quad in the Tools menu (QD_ name, nothing else touched)
New-Item -ItemType Directory -Force $tools | Out-Null
Copy-Item -Path (Join-Path $root "src\SCRIPTS\TOOLS\QD_Find.lua") -Destination $tools -Force
if ($CreateModel) {
  Copy-Item -Path (Join-Path (Join-Path (Join-Path $root "src") "IMAGES") "quaddeck.png") -Destination (Join-Path $sd "IMAGES") -Force   # model image
  . (Join-Path $PSScriptRoot "txmodel.ps1")
  $res = New-TXModel -Sd $sd -SourceFile $Model
  if ($res -like "exists:*") { Write-Host ("A QuadDeck model already exists (" + $res.Substring(7) + "): kept, model image set.") }
  else { Write-Host ("Model created: " + $res.Substring(8) + '. On the radio: select the model "QuadDeck", tap the widget, hold, Full screen.') }
} else {
  Write-Host "Installed. On the radio: add the QuadDeck widget to a one-zone screen of your ELRS model, then open it full screen."
}
