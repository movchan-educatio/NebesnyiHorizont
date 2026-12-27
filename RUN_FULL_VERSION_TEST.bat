@echo off
setlocal
cd /d "%~dp0"
set "GODOT=qa_shots\g48\Godot_v4.8-stable_win64_console.exe"
if not exist "%GODOT%" set "GODOT=godot"
set "APPDATA=%CD%\qa_shots\full_qa\interactive"
if not exist "%APPDATA%" mkdir "%APPDATA%"
set "MOBILE_UI=1"
set "QA_SIMULATE_IOS=1"
"%GODOT%" --path . --rendering-method mobile --rendering-driver d3d12 -- --full-version-test
