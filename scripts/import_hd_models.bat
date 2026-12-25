@echo off
chcp 65001 >nul
setlocal

set "ROOT_DIR=%~dp0.."
set "GODOT_CONSOLE=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64_console.exe"

echo ========================================================
echo   Eternia Life Online - HD 3D Models Auto Importer
echo ========================================================
echo Importing assets in game\assets\models\hd\ ...
"%GODOT_CONSOLE%" --headless --import --path "%ROOT_DIR%\game"
echo.
echo Done! Start the game with Ctrl+Shift+B to see your new HD 3D models!
pause
