@echo off
rem One-click reconcile: push this machine's OpenCode config, pull the other machine's, import.
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.config\opencode\sync.ps1"
pause
