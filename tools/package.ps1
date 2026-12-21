# QuadDeck · © 2026 Eden Banim
# Builds dist\QuadDeck-<version>.zip, one download for every radio: install.cmd + INSTALL.txt + guide + SD (the card files) + installer scripts + QuadDeck-installer.html.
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
# the web installer (one page with every file inside): python tools\installer\build.py
& python (Join-Path $PSScriptRoot "installer\build.py") | Out-Null
Copy-Item (Join-Path (Join-Path $root "dist") "QuadDeck-installer.html") $out
Get-ChildItem $out -Recurse -Filter *.luac | Remove-Item -Force
$zip = "$out.zip"; if (Test-Path $zip) { Remove-Item $zip }
# zip with forward slashes inside (Compress-Archive and .NET on PowerShell 5 write backslashes: broken on Mac / Linux)
& python -c "import os,sys,zipfile;o,z=sys.argv[1],sys.argv[2];b=os.path.dirname(o);zf=zipfile.ZipFile(z,'w',zipfile.ZIP_DEFLATED);[zf.write(os.path.join(r,f),os.path.relpath(os.path.join(r,f),b).replace(os.sep,'/')) for r,_,fs in os.walk(o) for f in fs];zf.close()" $out $zip
Write-Host "Package: $zip"
