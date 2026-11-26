@echo off
rem Double-click to play. Runs the game with the Godot engine found next to it or in Downloads.
set "GODOT=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=%~dp0Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot 4.7.2 was not found. Put Godot_v4.7.2-stable_win64.exe next to this file.
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0"
