@echo off
setlocal

set "PREVIEW_ROOT=%~dp0..\lb-tablet"
set "PREVIEW_SCRIPT=%~dp0tablet-preview-server.ps1"
set "PREVIEW_URL=http://127.0.0.1:4173/ui/dist/index.html?demo"

start "LB Tablet Preview Server" powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PREVIEW_SCRIPT%" -Root "%PREVIEW_ROOT%" -Port 4173
timeout /t 1 /nobreak >nul
start "" "%PREVIEW_URL%"

endlocal
