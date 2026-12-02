@echo off
title OpenCode handoff - ket thuc viec o may nay
rem Double-click when you finish working: pushes the chat session,
rem the config and the workspace repo so the other machine can continue.
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.config\opencode\handoff.ps1"
echo.
pause
