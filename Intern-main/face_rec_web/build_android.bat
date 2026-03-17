@echo off
echo Starting Android Build... > build_log.txt
flutter build apk --release >> build_log.txt 2>&1
echo Build Finished with exit code %ERRORLEVEL% >> build_log.txt
