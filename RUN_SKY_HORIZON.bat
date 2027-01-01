@echo off
setlocal
cd /d "%~dp0"
set "GODOT=qa_shots\g48\Godot_v4.8-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=Godot_v4.8-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=godot"
set "MOBILE_UI="
set "QA_SIMULATE_IOS="
set "TOUCH_CONTROLS="
"%GODOT%" --path . res://tools/pc/desktop.tscn
if errorlevel 1 pause
