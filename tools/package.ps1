# QuadDeck · © 2026 Eden Banim
# Builds dist\QuadDeck-<version>.zip, one download for every radio: install.cmd + INSTALL.txt + guide + SD# (colour radios) + installer scripts, and Mono\ (radios without a colour screen: the same core files, telemetry
# screen + Find tool, INSTALL-mono.txt).
param([string]$Version)
if (-not $Version) {                                     # the widget's own VERSION
  $Version = (Select-String -Path (Join-Path (Split-Path $PSScriptRoot -Parent) "src\WIDGETS\QuadDeck\main.lua") -Pattern '^local VERSION = "(.+)"').Matches[0].Groups[1].Value
}
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$name = "QuadDeck-$Version"
$out = Join-Path (Join-Path $root "dist") $name
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
$sdW = Join-Path $out "SD\WIDGETS\QuadDeck"; $sdI = Join-Path $out "SD\IMAGES"; $t = Join-Path $out "tools"
New-Item -ItemType Directory -Force $sdW, $sdI, $t | Out-Null
Copy-Item (Join-Path $root "src\WIDGETS\QuadDeck\*") $sdW -Recurse
Copy-Item (Join-Path $root "src\IMAGES\quaddeck.png") $sdI
$sdT = Join-Path $out "SD\SCRIPTS\TOOLS"; New-Item -ItemType Directory -Force $sdT | Out-Null
Copy-Item (Join-Path $root "src\SCRIPTS\TOOLS\QD_Find.lua") $sdT
Copy-Item (Join-Path $PSScriptRoot "pkg\install.cmd"), (Join-Path $PSScriptRoot "pkg\INSTALL.txt") $out
Copy-Item (Join-Path $root "docs\guide.html") $out
# installer reads src\ next to tools\: point it at SD\ instead
(Get-Content (Join-Path $PSScriptRoot "install.ps1") -Raw).Replace('"src"', '"SD"').Replace('"src', '"SD') |
  Set-Content (Join-Path $t "install.ps1") -Encoding UTF8
Copy-Item (Join-Path $PSScriptRoot "txmodel.ps1") $t
# lite (mono radios): core files in SCRIPTS\QD, the screen in SCRIPTS\TELEMETRY, Find in SCRIPTS\TOOLS. Manual copy.
$lout = Join-Path $out "Mono"
$lc = Join-Path $lout "SD\SCRIPTS\QD"; $lt = Join-Path $lout "SD\SCRIPTS\TELEMETRY"; $lf = Join-Path $lout "SD\SCRIPTS\TOOLS"
New-Item -ItemType Directory -Force $lc, $lt, $lf | Out-Null
foreach ($m in "flight", "alerts", "find", "elrs", "lights") { Copy-Item (Join-Path $root "src\WIDGETS\QuadDeck\$m.lua") $lc }
Copy-Item (Join-Path $root "src\SCRIPTS\QD\*.lua") $lc                # the lite pages (LINK, LEDS), loaded when opened
Copy-Item (Join-Path $root "src\SCRIPTS\TELEMETRY\qd.lua") $lt
Copy-Item (Join-Path $root "src\SCRIPTS\TOOLS\QD_Find.lua") $lf
Copy-Item (Join-Path $PSScriptRoot "pkg\INSTALL-lite.txt") (Join-Path $lout "INSTALL-mono.txt")
Get-ChildItem $out -Recurse -Filter *.luac | Remove-Item -Force
$zip = "$out.zip"; if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path $out -DestinationPath $zip
Write-Host "Package: $zip"
