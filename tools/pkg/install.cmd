@echo off
setlocal
echo.
echo  TXLauncher installer
echo  1. Plug the radio in by USB and pick "USB Storage (SD)" on the radio.
echo  2. Find the radio's drive letter in File Explorer.
echo.
set /p SD=Drive letter of the radio (e.g. E): 
set SD=%SD::=%
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\install.ps1" -Sd %SD%: -CreateModel
if errorlevel 1 goto end
echo.
set /p OK=Back up the whole card to this folder, then install? (y/n): 
if /i "%OK%"=="y" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\install.ps1" -Sd %SD%: -Go -CreateModel
:end
echo.
pause
