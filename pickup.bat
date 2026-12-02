@echo off
title OpenCode pickup - bat dau viec o may nay
rem Double-click when you start working: pulls the config and the workspace,
rem imports the latest chat session and reopens the OpenCode TUI with it.
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.config\opencode\pickup.ps1" -Resume
echo.
pause
