@echo off
setlocal enabledelayedexpansion
pushd "%~dp0"

echo ============================================================
echo   SM64 Wii 60FPS - Windows Builder (Docker or WSL)
echo ============================================================
echo.
echo   1) Low Poly Promo Mario + 60 FPS  [recommended]
echo   2) Vanilla N64 Mario + 60 FPS
echo   3) Build BOTH variants
echo.

set "CHOICE=1"
if "%~1"=="" (
    set /p CHOICE="Choose build [1/2/3, default=1]: "
) else (
    set "CHOICE=%~1"
)

set "MODEL=promo"
if "%CHOICE%"=="2" set "MODEL=vanilla"
if /I "%CHOICE%"=="vanilla" set "MODEL=vanilla"
if "%CHOICE%"=="3" set "MODEL=both"
if /I "%CHOICE%"=="both" set "MODEL=both"
if /I "%CHOICE%"=="promo" set "MODEL=promo"

echo.
echo Selected model: %MODEL%
echo.

REM Prefer Docker Desktop if running
docker info >nul 2>&1
if %errorlevel%==0 (
    echo [Docker] Detected running Docker daemon. Checking ROM and building image...
    docker build -t sm64-wii-builder .
    if errorlevel 1 goto :fail
    docker run --rm -v "%CD%:/sm64" sm64-wii-builder ./build-wii.sh --backend native --non-interactive --model %MODEL%
    if errorlevel 1 goto :fail
    goto :done
)

REM Fall back to WSL
where wsl.exe >nul 2>&1
if %errorlevel%==0 (
    wsl.exe -l -q >nul 2>&1
    if !errorlevel!==0 (
        echo [WSL] Detected WSL. Launching Linux builder...
        echo       (If devkitPPC is not installed in WSL yet, it will prompt to install it.)
        wsl.exe bash -c "bash build-wii.sh --model %MODEL%"
        if errorlevel 1 goto :fail
        goto :done
    )
)

echo.
echo ERROR: Neither Docker Desktop nor WSL was found.
echo Install ONE of the two:
echo   - Option A (WSL, recommended): open PowerShell as Admin, run:  wsl --install
echo     Reboot, open Ubuntu once to create a user, then double-click build-wii.bat again.
echo   - Option B (Docker Desktop): install Docker Desktop for Windows, start it, and re-run build-wii.bat.
echo.
goto :fail

:done
echo.
echo ============================================================
echo   BUILD COMPLETE!
echo   Look inside the "dist\" folder for your SD card files:
if "%MODEL%"=="both" (
    echo     dist\sm64-wii-promo60\apps\sm64\boot.dol
    echo     dist\sm64-wii-vanilla60\apps\sm64\boot.dol
) else (
    echo     dist\sm64-wii-%MODEL%60\apps\sm64\boot.dol
)
echo   Copy the "apps" folder onto the root of your Wii SD card.
echo ============================================================
popd
pause
exit /b 0

:fail
echo.
echo Build failed. See messages above.
popd
pause
exit /b 1
