@echo off
cd /d "%~dp0"
py -3 -V >nul 2>&1
if errorlevel 1 (python "Commander\LaunchCampaign.py" %*) else (py -3 "Commander\LaunchCampaign.py" %*)
echo.
echo Session ended. Review Diagnostics before closing this window.
pause
