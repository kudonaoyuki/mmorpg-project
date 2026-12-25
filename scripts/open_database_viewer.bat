@echo off
chcp 65001 >nul
set "ROOT_DIR=%~dp0.."
set "SQLITE_BROWSER=C:\Program Files\DB Browser for SQLite\DB Browser for SQLite.exe"

start "" "%SQLITE_BROWSER%" "%ROOT_DIR%\backend\data\mmorpg.sqlite"
