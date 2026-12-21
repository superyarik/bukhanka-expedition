@echo off
rem Bukhanka Expedition launcher for Windows. Keep Bukhanka.ps1 in the same folder.
rem Usage: Bukhanka.cmd, Bukhanka.cmd -offline or Bukhanka.cmd -previous
setlocal
set "ARG=%~1"
if /i "%ARG%"=="--offline" set "ARG=-Offline"
if /i "%ARG%"=="--previous" set "ARG=-Previous"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Bukhanka.ps1" %ARG%
exit /b %ERRORLEVEL%
