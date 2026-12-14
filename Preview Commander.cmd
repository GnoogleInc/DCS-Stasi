@echo off
cd /d "%~dp0"
py -3 rebuild\commander03.py --preview --port 8766 --open
pause
