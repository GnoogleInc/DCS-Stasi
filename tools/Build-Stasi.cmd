@echo off
setlocal
cd /d "%~dp0.."
set "SDK=%TEMP%\stasi-webview-1.0.3537.50"
powershell -NoProfile -Command "$ErrorActionPreference='Stop';$zip=$env:SDK+'.zip';Invoke-WebRequest -UseBasicParsing 'https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.3537.50/microsoft.web.webview2.1.0.3537.50.nupkg' -OutFile $zip;if((Get-FileHash $zip).Hash -ne '5ea526bbd728adda0da4d31219267e96460494a427e4894c4e09d9f320f4b9aa'){throw 'Incorrect WebView2 SDK digest'};Expand-Archive -Force $zip $env:SDK;Copy-Item ($env:SDK+'\build\native\x64\WebView2Loader.dll') rebuild\native;Copy-Item ($env:SDK+'\LICENSE.txt'),($env:SDK+'\NOTICE.txt') rebuild\native"
if errorlevel 1 exit /b 1
set "HEADERS=%SDK%\build\native\include"
where cl.exe >nul 2>&1
if not errorlevel 1 (
 cl /std:c++20 /EHsc /nologo /O2 /MT /W3 /I"%HEADERS%" tools\stasi_app.cpp /Fe:Stasi.exe user32.lib gdi32.lib shell32.lib ole32.lib uuid.lib /link /SUBSYSTEM:WINDOWS /MACHINE:X64
 exit /b
)
py -3 -m ziglang c++ -std=c++20 -I"%HEADERS%" -target x86_64-windows-gnu -Os -s -municode -Wl,--subsystem,windows tools\stasi_app.cpp -o Stasi.exe -luser32 -lgdi32 -lshell32 -lole32 -luuid

