@echo off
title ARTHA - Personal Finance App
cd /d "%~dp0backend"

echo ==========================================================
echo    ARTHA - Personal Finance App
echo ----------------------------------------------------------
echo    1. Wait for "Application startup complete." below.
echo    2. Then open your browser at:  http://localhost:8000
echo    3. KEEP THIS WINDOW OPEN while using the app.
echo    4. To stop: press Ctrl+C here (or just close it).
echo    5. Your OTP / verification codes appear in this window.
echo ==========================================================
echo.

REM ---------- Step 1: check Python ----------
python --version >nul 2>nul
if errorlevel 1 (
    echo [X] Python is NOT installed on this device.
    echo.
    echo     Fix it in 2 minutes:
    echo     1. Open your browser and go to:  https://www.python.org/downloads/
    echo     2. Download Python and run the installer.
    echo     3. VERY IMPORTANT: on the first installer screen,
    echo        tick the checkbox   "Add Python to PATH"
    echo     4. Click Install, wait for it to finish,
    echo        then double-click START-ARTHA.bat again.
    echo.
    pause
    exit /b
)

for /f "tokens=*" %%i in ('python --version') do set "PYVER=%%i"
echo [OK] %PYVER% found.
echo.

REM ---------- safety check: are we inside the right folder? ----------
if not exist requirements.txt (
    echo [X] Cannot find "requirements.txt" in this folder.
    echo     Please run START-ARTHA.bat from the extracted ARTHA
    echo     folder that contains the "backend" folder.
    echo.
    pause
    exit /b
)

REM ---------- Step 2: install required packages (auto first-time setup) ----------
echo [1/2] Checking ARTHA packages...
echo       FIRST RUN ONLY: this downloads packages and needs internet,
echo       takes 2-3 minutes. Please WAIT, do not close this window.
echo       (Next runs will be fast - everything is already installed.)
echo.
python -m pip install -r requirements.txt --disable-pip-version-check
if errorlevel 1 (
    echo.
    echo [X] Package installation failed.
    echo     - Check your internet connection and double-click START-ARTHA.bat again.
    echo     - If it still fails, take a screenshot of this window.
    echo.
    pause
    exit /b
)
echo.

REM ---------- Step 3: start ARTHA ----------
echo [2/2] Starting ARTHA server...
echo.

python -m uvicorn app.main:app

echo.
echo ARTHA has stopped. Press any key to close this window.
pause >nul
