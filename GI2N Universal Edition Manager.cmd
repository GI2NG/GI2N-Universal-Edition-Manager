@echo off
setlocal
title GI2N Universal Edition Manager
if not exist "%~dpn0.ps1" (
    echo ERROR: Keep the CMD and PS1 files together.
    pause
    exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dpn0.ps1"
if errorlevel 1 (
    echo.
    echo ERROR: The manager stopped. No restoration was confirmed.
    pause
    exit /b 1
)
exit /b 0
