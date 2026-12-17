@echo off
REM Apex Minimap Studio: HD tiles for the editor (native 4096 detail).
REM Every player downloads these files once, so only pick the maps you edit.
cd /d "%~dp0.."
where node >nul 2>nul
if errorlevel 1 (
    echo Node.js is not installed. Get it from https://nodejs.org and run this again.
    pause
    exit /b 1
)
node tools\extract_tiles.js --hd
echo.
set /p MAPS=Maps to generate in HD (names separated by spaces, or all):
if "%MAPS%"=="" exit /b 0
node tools\extract_tiles.js --hd %MAPS%
pause
