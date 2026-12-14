@echo off
chcp 65001 >nul
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -Command "[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false); $OutputEncoding=[Text.Encoding]::ASCII; & ([scriptblock]::Create([IO.File]::ReadAllText((Join-Path $PWD 'Terminal.ps1'))))"
pause
