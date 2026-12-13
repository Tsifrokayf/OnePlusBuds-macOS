@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1" %*
echo.
if %errorlevel% neq 0 (
    echo Build FAILED with error %errorlevel%.
) else (
    echo Done! EXE: "%~dp0dist\OnePlusBuds.exe"
)
pause
