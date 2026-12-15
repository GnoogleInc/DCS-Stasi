@echo off
setlocal
cd /d "%~dp0"
where py.exe >nul 2>&1
if not errorlevel 1 (
    py -3 -c "import sys; sys.exit(sys.version_info < (3,9))" >nul 2>&1
    if not errorlevel 1 (
        py -3 "%~dp0rebuild\launch03.py" %*
        goto finished
    )
)
where python.exe >nul 2>&1
if not errorlevel 1 (
    python -c "import sys; sys.exit(sys.version_info < (3,9))" >nul 2>&1
    if not errorlevel 1 (
        python "%~dp0rebuild\launch03.py" %*
        goto finished
    )
)
echo Python 3.9 or newer is required. Install Python and try again.
pause
exit /b 1
:finished
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" pause
exit /b %RESULT%
