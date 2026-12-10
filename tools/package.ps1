# TXLauncher · © 2026 Eden Banim · edan107@gmail.com
# Builds dist\TXLauncher-<version>.zip: install.cmd + INSTALL.txt + guide + SD\ (for manual copy) + installer scripts.
param([string]$Version = "0.5")
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$name = "TXLauncher-$Version"
$out = Join-Path (Join-Path $root "dist") $name
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
$sdW = Join-Path $out "SD\WIDGETS\TXLauncher"; $sdI = Join-Path $out "SD\IMAGES"; $t = Join-Path $out "tools"
New-Item -ItemType Directory -Force $sdW, $sdI, $t | Out-Null
Copy-Item (Join-Path $root "src\WIDGETS\TXLauncher\*") $sdW -Recurse
Copy-Item (Join-Path $root "src\IMAGES\txlauncher.png") $sdI
Copy-Item (Join-Path $PSScriptRoot "pkg\install.cmd"), (Join-Path $PSScriptRoot "pkg\INSTALL.txt") $out
Copy-Item (Join-Path $root "docs\guide.html") $out
# installer reads src\ next to tools\: point it at SD\ instead
(Get-Content (Join-Path $PSScriptRoot "install.ps1") -Raw).Replace('"src"', '"SD"').Replace('"src\WIDGETS\TXLauncher"', '"SD\WIDGETS\TXLauncher"') |
  Set-Content (Join-Path $t "install.ps1") -Encoding UTF8
Copy-Item (Join-Path $PSScriptRoot "txmodel.ps1") $t
Get-ChildItem $out -Recurse -Filter *.luac | Remove-Item -Force
$zip = "$out.zip"; if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path $out -DestinationPath $zip
Write-Host "Package: $zip"
