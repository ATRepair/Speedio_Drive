@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"
echo.
echo  Brother Speedio posting drive for Fusion 360 - setup
echo  ----------------------------------------------------
echo  Run this by double-clicking it. Do NOT use "Run as administrator".
echo  Set up one machine at a time. Run it again any time to add another
echo  machine or to change one.
echo.
set COUNT=0
:next
set /a COUNT+=1
set NAME=& set IP=& set FTPUSER=& set LETTER=& set BROWSE=& set RECONF=
if %COUNT%==1 (set DEFNAME=Speedio& set DEFLETTER=S& set DEFBROWSE=M) else (set DEFNAME=Speedio%COUNT%& set DEFLETTER=& set DEFBROWSE=)
echo  ---- Machine %COUNT% ----
set /p NAME=  Machine name, letters/digits only [%DEFNAME%]: 
if "!NAME!"=="" set NAME=%DEFNAME%
set /p IP=  Machine IP address (e.g. 192.168.1.50): 
if "!IP!"=="" ( echo  No IP entered. & goto again )
set /p FTPUSER=  FTP user name (blank for anonymous): 
:askletter
set /p LETTER=  Posting drive letter for Fusion [%DEFLETTER%]: 
if "!LETTER!"=="" set LETTER=%DEFLETTER%
if "!LETTER!"=="" ( echo  Please enter a letter, for example T. & goto askletter )
set /p BROWSE=  Read-only view drive letter, or NONE [%DEFBROWSE%]: 
if "!BROWSE!"=="" set BROWSE=%DEFBROWSE%
if "!BROWSE!"=="" set BROWSE=NONE
set /p RECONF=  Re-enter the password if this machine was set up before? (Y/N) [N]: 
set EXTRA=
if /i "!RECONF!"=="Y" set EXTRA=-Reconfigure
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File ".\Install-SpeedioDrive.ps1" -Name "!NAME!" -MachineIP "!IP!" -User "!FTPUSER!" -DriveLetter "!LETTER!" -BrowseLetter "!BROWSE!" !EXTRA!
echo.
:again
set MORE=
set /p MORE=  Set up another machine on this PC? (Y/N) [N]: 
if /i "!MORE!"=="Y" ( echo. & goto next )
echo.
pause
