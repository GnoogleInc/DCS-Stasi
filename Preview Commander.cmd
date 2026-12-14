@echo off
cd /d "%~dp0"
start "Commander preview" http://127.0.0.1:8765
py -3 rebuild\commander03.py --preview
pause
