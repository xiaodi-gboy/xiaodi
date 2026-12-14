@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "RUNCOACH_IMAGE=%~1"
if not defined RUNCOACH_IMAGE set /p "RUNCOACH_IMAGE=PNG / JPG: "
ScreenReader.exe "%RUNCOACH_IMAGE:"=%"
pause
