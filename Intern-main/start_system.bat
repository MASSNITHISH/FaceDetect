@echo off
setlocal
echo ==========================================
echo   Starting Face Recognition System...
echo ==========================================

:: Check if web app is built
if not exist "face_rec_web\build\web\index.html" (
    echo [1/3] Building Web Interface (First time setup, this might take a minute...^)
    cd face_rec_web
    call flutter build web
    cd ..
) else (
    echo [1/3] Web Interface already built, skipping build...
)

:: Start Python Backend (Hidden Mode)
echo [2/3] Starting Backend Server in background (Hidden mode)...
cd face_rec_system
if not exist "..\.venv" (
    echo [.venv] Virtual environment not found. Creating...
    python -m venv ..\.venv
    call ..\.venv\Scripts\activate.bat
    python -m pip install -r requirements.txt
) else (
    call ..\.venv\Scripts\activate.bat
)

:: Use powershell to start python hidden
powershell -WindowStyle Hidden -Command "Start-Process '..\.venv\Scripts\python.exe' -ArgumentList 'main.py' -WorkingDirectory '.' -WindowStyle Hidden"
cd ..

:: Wait a moment for server to start before opening browser
echo [3/3] Opening Web Interface in default browser...
timeout /t 5 /nobreak >nul
start http://localhost:8000

echo ==========================================
echo   System is running in BACKGROUND!
echo   To stop the system, run 'stop_system.bat'.
echo ==========================================
pause