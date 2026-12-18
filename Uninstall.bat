@echo off
setlocal
cd /d "%~dp0"
echo.
echo  Removes Speedio posting drives from this PC. Nothing on the machines is touched.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File ".\Uninstall-SpeedioDrive.ps1"
echo.
pause
