@echo off
REM ============================================================
REM  Apex Vehicle Studio - convert your vehicle .yft files to
REM  .glb for the studio's 3D viewer.
REM
REM  Needs: Node.js. Nothing else - the .yft/.ytd are read right
REM  here (tools\rage.js): no internet, no account, no quota,
REM  NO OpenIV, NO CodeWalker, NO Blender.
REM
REM  Put your car folders under ..\templates\ (any layout), or
REM  list any other folder in sources.txt, then double-click
REM  this file.
REM
REM  THIS RUNS ON YOUR PC. If your game server is somewhere else
REM  (a VPS, or shared hosting like RocketNode/ZAP/FiveM Hosting)
REM  that is normal and supported. Read what this prints at the
REM  end: it names the two things you upload afterwards.
REM ============================================================

cd /d "%~dp0"

if exist "%~dp0ensure_node.bat" if exist "%~dp0convert.js" goto :apex_ok

REM ============================================================
REM  A file this launcher needs is not next to it. Work out WHY
REM  before saying anything: it is almost always that the .bat
REM  was opened on the remote side of an FTP client, which
REM  copies only the file you clicked.
REM ============================================================
set "APEX_MISSING="
if not exist "%~dp0ensure_node.bat" if not defined APEX_MISSING set "APEX_MISSING=ensure_node.bat"
if not exist "%~dp0convert.js" if not defined APEX_MISSING set "APEX_MISSING=convert.js"
set "APEX_WHY=unknown"
echo "%~dp0" | findstr /i /c:"\AppData\Local\Temp\" >nul
if not errorlevel 1 set "APEX_WHY=temp"
echo "%~dp0" | findstr /i /c:"\Temp\scp" >nul
if not errorlevel 1 set "APEX_WHY=winscp"
echo "%~dp0" | findstr /i /c:"fz3temp" >nul
if not errorlevel 1 set "APEX_WHY=filezilla"
echo "%~dp0" | findstr /i /c:"Rar$" >nul
if not errorlevel 1 set "APEX_WHY=archive"
echo "%~dp0" | findstr /i /c:"\Temp\7z" >nul
if not errorlevel 1 set "APEX_WHY=archive"

echo.
if "%APEX_WHY%"=="winscp"    echo  [STOP]  You opened this from inside WinSCP.
if "%APEX_WHY%"=="filezilla" echo  [STOP]  You opened this from inside FileZilla.
if "%APEX_WHY%"=="archive"   echo  [STOP]  You opened this from inside the .zip.
if "%APEX_WHY%"=="temp"      echo  [STOP]  You opened this from a temporary folder.
if "%APEX_WHY%"=="unknown"   echo  [STOP]  %APEX_MISSING% is missing next to this file.
echo.
echo  It ran from:
echo    %~dp0
echo.
if not "%APEX_WHY%"=="unknown" echo  Opening a file on the remote side of an FTP program downloads only
if not "%APEX_WHY%"=="unknown" echo  THAT ONE FILE into a temporary folder and runs it there, so
if not "%APEX_WHY%"=="unknown" echo  %APEX_MISSING% was never downloaded next to it.
if not "%APEX_WHY%"=="unknown" echo.
if not "%APEX_WHY%"=="unknown" echo  This tool is meant to run on YOUR PC, not on the server. That is
if not "%APEX_WHY%"=="unknown" echo  normal and supported: you convert here, then upload the result.
if not "%APEX_WHY%"=="unknown" echo.

REM -- Is there a complete copy on this PC already? ------------
if defined APEX_RELAUNCH goto :apex_nocopy
echo  Looking for a complete copy of apex_vehicles on this PC...
set "APEX_FOUND="
for %%R in ("%USERPROFILE%\Desktop" "%USERPROFILE%\Downloads" "%USERPROFILE%\Documents" "%USERPROFILE%\OneDrive\Desktop" "%USERPROFILE%\OneDrive\Documents" "%USERPROFILE%\OneDrive\Ambiente de Trabalho" "%USERPROFILE%\OneDrive\Documentos") do (
    if not defined APEX_FOUND if exist "%%~R" (
        for /f "delims=" %%F in ('dir /s /b "%%~R\convert.bat" 2^>nul') do (
            if not defined APEX_FOUND if exist "%%~dpFensure_node.bat" if exist "%%~dpFconvert.js" set "APEX_FOUND=%%~dpF"
        )
    )
)
if not defined APEX_FOUND goto :apex_nocopy

echo.
echo  Found one:
echo    %APEX_FOUND%
echo.
set "APEX_GO=Y"
set /p "APEX_GO=  Run it from there instead? [Y/n]: "
if /i "%APEX_GO%"=="n" goto :apex_nocopy
set "APEX_RELAUNCH=1"
call "%APEX_FOUND%convert.bat" %*
exit /b %errorlevel%

:apex_nocopy
echo.
echo  WHAT TO DO
echo  ----------
echo   1. In WinSCP/FileZilla, find the apex_vehicles folder on your server.
echo   2. Drag the WHOLE folder to your Desktop (not just this file).
echo   3. Open the copy on your Desktop, go into tools, and
echo      double-click convert.bat there.
echo   4. When it finishes, upload what it tells you back to the server.
echo.
echo  See tools\README.md for the full step by step with pictures of
echo  what the output should look like.
echo.
pause
exit /b 1

:apex_ok

REM Finds Node.js on PATH, in the usual install folders, or as a
REM portable copy - and offers to fetch one if there is none.
REM ("where node" alone fails on the very common case of Node
REM being installed but not on PATH.)
call "%~dp0ensure_node.bat"
if errorlevel 1 (
    echo.
    pause
    exit /b 1
)

"%NODE_EXE%" convert.js %*

echo.
pause
