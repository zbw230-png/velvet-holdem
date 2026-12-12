@echo off
setlocal
set "GAME_DIR=%~dp0"
if "%GAME_DIR:~-1%"=="\" set "GAME_DIR=%GAME_DIR:~0,-1%"
set "GODOT_BIN=%~dp0..\tools\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_BIN%" if defined GODOT_EXE set "GODOT_BIN=%GODOT_EXE%"

if exist "%GODOT_BIN%" goto run
where godot >nul 2>nul
if errorlevel 1 goto missing
set "GODOT_BIN=godot"

:run
if not exist "%GAME_DIR%\.godot\global_script_class_cache.cfg" (
    echo Preparing assets for the first run...
    "%GODOT_BIN%" --headless --path "%GAME_DIR%" --import
)
echo Starting Velvet Hold'em...
start "" "%GODOT_BIN%" --path "%GAME_DIR%" %*
exit /b 0

:missing
echo.
echo Godot 4.7 was not found.
echo Install Godot 4.7, set GODOT_EXE to its path, or put it in ..\tools.
echo.
pause
exit /b 1
