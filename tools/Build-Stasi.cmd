@echo off
setlocal
cd /d "%~dp0.."
where cl.exe >nul 2>&1
if not errorlevel 1 (
 cl /nologo /O2 /MT /W3 tools\stasi_app.c /Fe:Stasi.exe user32.lib gdi32.lib shell32.lib /link /SUBSYSTEM:WINDOWS
 exit /b
)
py -3 -m ziglang cc -target x86_64-windows-gnu -Os -s -municode -Wl,--subsystem,windows tools\stasi_app.c -o Stasi.exe -luser32 -lgdi32 -lshell32
