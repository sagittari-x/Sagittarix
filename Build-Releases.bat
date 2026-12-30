@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0build_releases.ps1"
set "result=%ERRORLEVEL%"
echo.
if "%result%"=="0" (
    echo Release builds finished.
) else (
    echo Release build failed with exit code %result%.
)
pause
exit /b %result%
