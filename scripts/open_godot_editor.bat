@echo off
chcp 65001 >nul
set "ROOT_DIR=%~dp0.."
set "GODOT_EXE=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64.exe"

start "" "%GODOT_EXE%" --editor --path "%ROOT_DIR%\game"
