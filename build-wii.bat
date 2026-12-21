@echo off
setlocal enabledelayedexpansion
pushd "%~dp0"

echo ============================================================
echo   SM64 Wii 60FPS - Windows Builder (MSYS2 / Docker / WSL)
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
echo   Video output mode:
echo     1) Auto  (480p on Component/Dolphin, PAL60 480i on PAL CRT)  [default]
echo     2) 240p  (True 240p 60Hz CRT scanlines - authentic N64 look)
echo     3) 480p  (Force 480p Progressive 60Hz - Component / HDMI / Dolphin)
echo     4) PAL60 (Force EURGB60 480i 60Hz - European CRT / RGB SCART)
echo.

set "VCHOICE=1"
if "%~2"=="" (
    set /p VCHOICE="Choose video mode [1/2/3/4, default=1]: "
) else (
    set "VCHOICE=%~2"
)

set "VIDEO=auto"
if "%VCHOICE%"=="2" set "VIDEO=240p"
if /I "%VCHOICE%"=="240p" set "VIDEO=240p"
if "%VCHOICE%"=="3" set "VIDEO=480p"
if /I "%VCHOICE%"=="480p" set "VIDEO=480p"
if "%VCHOICE%"=="4" set "VIDEO=pal60"
if /I "%VCHOICE%"=="pal60" set "VIDEO=pal60"
if /I "%VCHOICE%"=="auto" set "VIDEO=auto"

echo.
echo Selected model: %MODEL% ^| Video mode: %VIDEO%
echo.

REM 1) Prefer canonical devkitPro MSYS2 (installed by official devkitProUpdater)
set "MSYS_BASH="
if exist "C:\devkitPro\msys2\usr\bin\bash.exe" set "MSYS_BASH=C:\devkitPro\msys2\usr\bin\bash.exe"
if not defined MSYS_BASH if exist "C:\msys64\usr\bin\bash.exe" set "MSYS_BASH=C:\msys64\usr\bin\bash.exe"
if defined MSYS_BASH (
    echo [MSYS2] Detected MSYS2 at "%MSYS_BASH%". Launching native builder...
    echo         (If host tools or wii-dev are missing, it will offer to install them via pacman.)
    set "CHERE_INVOKING=1"
    set "MSYSTEM=MINGW64"
    "%MSYS_BASH%" -lc "bash build-wii.sh --model %MODEL% --video %VIDEO%"
    if errorlevel 1 goto :fail
    goto :done
)

REM 2) Fall back to Docker Desktop if running
docker info >nul 2>&1
if %errorlevel%==0 (
    echo [Docker] Detected running Docker daemon. Checking ROM and building image...
    docker build -t sm64-wii-builder .
    if errorlevel 1 goto :fail
    docker run --rm -v "%CD%:/sm64" sm64-wii-builder ./build-wii.sh --backend native --non-interactive --model %MODEL% --video %VIDEO%
    if errorlevel 1 goto :fail
    goto :done
)

REM 3) Fall back to WSL (verify a real Linux shell works, not just docker-desktop-data)
where wsl.exe >nul 2>&1
if %errorlevel%==0 (
    wsl.exe bash -c "true" >nul 2>&1
    if !errorlevel!==0 (
        echo [WSL] Detected WSL. Launching Linux builder...
        echo       (If devkitPPC is not installed in WSL yet, it will prompt to install it.)
        wsl.exe bash -c "bash build-wii.sh --model %MODEL% --video %VIDEO%"
        if errorlevel 1 goto :fail
        goto :done
    )
)

echo.
echo ERROR: Neither devkitPro MSYS2, Docker Desktop, nor WSL was found.
echo Install ONE of the following:
echo   - Option A (MSYS2 / devkitPro, canonical on Windows):
echo       Install devkitProUpdater (select Wii development): https://github.com/devkitPro/installer/releases
echo       Then double-click build-wii.bat again.
echo   - Option B (WSL):
echo       Open PowerShell as Admin, run:  wsl --install
echo       Reboot, open Ubuntu once to create a user, then double-click build-wii.bat again.
echo   - Option C (Docker Desktop):
echo       Install Docker Desktop for Windows, start it, and re-run build-wii.bat.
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
