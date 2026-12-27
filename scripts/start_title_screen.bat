@echo off
chcp 65001 >nul
setlocal

set "ROOT_DIR=%~dp0.."
set "NODE_EXE=C:\Program Files\nodejs\node.exe"
set "GODOT_EXE=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64.exe"
set "GODOT_CONSOLE=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64_console.exe"

echo Loading new models and scripts into Godot. This takes a few seconds...
"%GODOT_CONSOLE%" --headless --import --path "%ROOT_DIR%\game" >nul 2>&1
if errorlevel 1 echo [WARNING] Godot could not load everything. Run scripts\import_hd_models.bat to see why.

start "MMORPG Backend API (Port 3000)" /D "%ROOT_DIR%\backend" "%NODE_EXE%" --no-warnings src/server.ts
timeout /t 1 /nobreak >nul

start "MMORPG Zone Server (UDP 7777)" "%GODOT_CONSOLE%" --headless --path "%ROOT_DIR%\game" -- --server
timeout /t 1 /nobreak >nul

start "Eternia Life Online" "%GODOT_EXE%" --path "%ROOT_DIR%\game" --resolution 1280x720
