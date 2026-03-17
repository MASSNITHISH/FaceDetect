@echo off
echo ==========================================
echo   Stopping Face Recognition System...
echo ==========================================

:: Use powershell to find and kill the specific python process running main.py in this project
:: Broadened search for "main.py" and the project root directory
echo Closing project-specific backend processes...
powershell -Command "Get-CimInstance Win32_Process -Filter \"Name LIKE 'python%%.exe' AND CommandLine LIKE '%%main.py%%'\" | Invoke-CimMethod -MethodName Terminate" >nul 2>&1

:: Backup: check for flutter/web processes if any (optional but good for completeness)
taskkill /F /IM "dart.exe" /FI "WINDOWTITLE eq Security Dash*" >nul 2>&1

echo ==========================================
echo   System stopped successfully.
echo ==========================================
pause
 